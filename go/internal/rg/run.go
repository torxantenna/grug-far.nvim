package rg

import (
	"bufio"
	"bytes"
	"context"
	"errors"
	"fmt"
	"io"
	"os"
	"os/exec"
	"slices"
	"strings"
	"time"

	"github.com/torxantenna/grug-far.nvim/go/internal/engine"
)

// command is a run of ripgrep.
type command struct {
	path, cwd string
	args      []string
	stdin     string
}

func (c command) build(ctx context.Context) (*exec.Cmd, *bytes.Buffer) {
	cmd := exec.CommandContext(ctx, c.path, c.args...)
	cmd.Dir = c.cwd
	cmd.WaitDelay = time.Second
	// Without a stdin ripgrep searches the directory; an empty one (that of a
	// nil Stdin, the null device) does not count as one.
	if c.stdin != "" {
		cmd.Stdin = strings.NewReader(c.stdin)
	}
	var stderr bytes.Buffer
	cmd.Stderr = &stderr
	return cmd, &stderr
}

// output runs the command. found is false when ripgrep had no match.
func (c command) output(ctx context.Context) (out []byte, found bool, err error) {
	cmd, stderr := c.build(ctx)
	out, err = cmd.Output()
	if ctx.Err() != nil {
		return nil, false, ctx.Err()
	}
	if err == nil {
		return out, true, nil
	}
	var exit *exec.ExitError
	if !errors.As(err, &exit) {
		return nil, false, fmt.Errorf("Failed to spawn command: %s\n%w", c.path, err)
	}
	if exit.ExitCode() == 1 && stderr.Len() == 0 {
		return out, false, nil
	}
	return out, false, errors.New(strings.TrimSpace(stderr.String()))
}

// checkFlags returns an error when there is a path in the flags of r: ripgrep
// would then search it too wherever a single file, or the standard input, is
// given to it, and mix its content with that.
func checkFlags(ctx context.Context, r *engine.Request) error {
	flags := strings.Fields(r.Options.ExtraArgs + " " + r.Inputs.Flags)
	if !slices.ContainsFunc(flags, func(f string) bool { return !strings.HasPrefix(f, "-") }) {
		return nil // nor can there be any
	}
	exe, err := os.Executable() // any file will do
	if err != nil {
		return err
	}
	args := append(flags, "--files", "--no-config", "--color=never", "--", exe)
	files := 0
	_, _, err = command{path: r.Options.Path, cwd: r.Cwd, args: args}.stream(ctx, func([]byte) bool {
		files++
		return files < 2
	})
	if files > 1 {
		return errors.New("replace cannot work with paths in the flags, please use the paths input for them!")
	}
	return err
}

// stream runs the command, and calls line with each line of its output until
// it returns false. warnings are the errors of a command that had an output.
func (c command) stream(ctx context.Context, line func([]byte) bool) (warnings string, found bool, err error) {
	ctx, cancel := context.WithCancel(ctx)
	defer cancel()
	cmd, stderr := c.build(ctx)
	stdout, err := cmd.StdoutPipe()
	if err != nil {
		return "", false, err
	}
	if err := cmd.Start(); err != nil {
		return "", false, fmt.Errorf("Failed to spawn command: %s\n%w", c.path, err)
	}
	r := bufio.NewReaderSize(stdout, 64*1024)
	any, stopped := false, false
	for {
		b, rerr := r.ReadBytes('\n')
		if len(b) > 0 {
			any = true
			if !line(b) {
				stopped = true
				cancel()
				break
			}
		}
		if rerr != nil {
			if !errors.Is(rerr, io.EOF) && ctx.Err() == nil {
				err = rerr
			}
			break
		}
	}
	werr := cmd.Wait()
	switch {
	case stopped:
		return "", true, nil
	case ctx.Err() != nil:
		return "", false, ctx.Err()
	case err != nil:
		return "", false, err
	case werr == nil:
		return stderr.String(), true, nil
	case stderr.Len() == 0:
		return "", false, nil
	case any:
		return stderr.String(), true, nil
	}
	return "", false, errors.New(strings.TrimSpace(stderr.String()))
}
