package rg

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"slices"
	"strings"
	"sync"

	"github.com/torxantenna/grug-far.nvim/go/internal/engine"
	"github.com/torxantenna/grug-far.nvim/go/internal/fsutil"
)

// passthrough makes ripgrep print the whole content, with the matches replaced.
var passthrough = []string{
	"--passthrough", "--no-line-number", "--no-column", "--color=never",
	"--no-heading", "--no-filename",
}

// errUnsupported is for a file that is left as it is, with a warning.
type errUnsupported struct{ msg string }

func (e errUnsupported) Error() string { return e.msg }

// Replace implements engine.Engine.
func (Engine) Replace(ctx context.Context, r *engine.Request, ed engine.Editor, p engine.Progress) engine.Outcome {
	args, err := buildArgs(r, argsOptions{
		blacklist: replaceBlacklist, noPaths: r.BufRange != nil,
		extra: []string{"--files-with-matches", "--color=never", "--null"},
	})
	if err != nil {
		return failure(err)
	}
	if args == nil {
		return engine.Outcome{Status: engine.Declined, Message: "replace cannot work with the current arguments!"}
	}
	if err := checkFlags(ctx, r); err != nil {
		return failure(err)
	}
	if r.BufRange != nil {
		if err := beforeEdit(ctx, r, ed, p, []string{r.BufRange.File}); err != nil {
			return failure(err)
		}
		if err := replaceInRange(ctx, r, ed); err != nil {
			return failure(err)
		}
		return engine.Outcome{Status: engine.Success}
	}

	if r.Script {
		args = stripReplace(args)
	}
	out, _, err := command{path: r.Options.Path, cwd: r.Cwd, args: args}.output(ctx)
	warnings := ""
	if err != nil {
		if ctx.Err() != nil || len(out) == 0 {
			return failure(err)
		}
		warnings = err.Error() // a directory without permission, say
	}
	var files []string
	for f := range strings.SplitSeq(string(out), "\x00") {
		if f != "" {
			files = append(files, f)
		}
	}
	p.Total(len(files))
	if err := beforeEdit(ctx, r, ed, p, files); err != nil {
		return failure(err)
	}
	var mu sync.Mutex
	err = parallel(ctx, r.Options.MaxWorkers, files, func(ctx context.Context, file string) error {
		err := replaceInFile(ctx, r, ed, file)
		var skipped errUnsupported
		if errors.As(err, &skipped) {
			mu.Lock()
			warnings = strings.TrimSpace(warnings + "\n" + skipped.msg)
			mu.Unlock()
			return nil
		}
		if err == nil {
			p.Done(1)
		}
		return err
	})
	if err != nil {
		return failure(err)
	}
	return engine.Outcome{Status: engine.Success, Error: warnings}
}

func beforeEdit(ctx context.Context, r *engine.Request, ed engine.Editor, p engine.Progress, files []string) error {
	if !r.HasEditHook {
		return nil
	}
	p.Message("running on before edit file hook")
	return parallel(ctx, r.Options.MaxWorkers, files, func(ctx context.Context, file string) error {
		return ed.BeforeEdit(ctx, file, r.BufRange != nil)
	})
}

// parallel calls do for each item, and stops at the first error.
func parallel[T any](ctx context.Context, workers int, items []T, do func(context.Context, T) error) error {
	ctx, cancel := context.WithCancelCause(ctx)
	defer cancel(nil)
	todo := make(chan T)
	var wg sync.WaitGroup
	for range max(1, min(workers, len(items))) {
		wg.Go(func() {
			for item := range todo {
				if ctx.Err() != nil {
					continue
				}
				if err := do(ctx, item); err != nil {
					cancel(err)
				}
			}
		})
	}
	for _, item := range items {
		todo <- item
	}
	close(todo)
	wg.Wait()
	return context.Cause(ctx)
}

func replaceInFile(ctx context.Context, r *engine.Request, ed engine.Editor, file string) error {
	path := file
	if !filepath.IsAbs(path) {
		path = filepath.Join(r.Cwd, path)
	}
	before, err := os.ReadFile(path)
	if err != nil {
		return fmt.Errorf("Could not read: %s\n%w", file, err)
	}
	if fsutil.IsUTF16(before) {
		return errUnsupported{"skipped, as it is UTF-16: " + file}
	}

	var after []byte
	if r.Script {
		body := strings.TrimPrefix(string(before), "\xef\xbb\xbf")
		s, err := evalReplace(ctx, r, ed, command{path: r.Options.Path, cwd: r.Cwd}, []string{"--", file}, body)
		if err != nil {
			return err
		}
		after = []byte(s)
		if len(body) != len(before) {
			after = append([]byte("\xef\xbb\xbf"), after...)
		}
	} else {
		req := *r
		if eol := fsutil.EOL(string(before)); eol != "\n" {
			req.Inputs.Replacement = strings.ReplaceAll(req.Inputs.Replacement, "\n", eol)
		}
		args, err := buildArgs(&req, argsOptions{
			extra: passthrough, blacklist: replaceBlacklist, forceReplace: true, noPaths: true,
		})
		if err != nil {
			return err
		}
		out, found, err := command{path: r.Options.Path, cwd: r.Cwd, args: append(args, "--", file)}.output(ctx)
		if err != nil {
			return err
		}
		if !found {
			return nil // it was changed since
		}
		after = fsutil.KeepShape(before, out)
	}
	if ctx.Err() != nil {
		return ctx.Err()
	}
	if bytes.Equal(before, after) {
		return nil
	}
	if err := fsutil.Overwrite(path, after); err != nil {
		return fmt.Errorf("Could not write: %s\n%w", file, err)
	}
	return nil
}

// evalReplace returns body with its matches replaced by what the script gives
// for them. where are the arguments that make ripgrep search body.
func evalReplace(ctx context.Context, r *engine.Request, ed engine.Editor, c command, where []string, body string) (string, error) {
	args, err := buildArgs(r, argsOptions{extra: []string{"--json"}, blacklist: nil, noPaths: true})
	if err != nil {
		return "", err
	}
	c.args = append(stripReplace(args), where...)
	out, _, err := c.output(ctx)
	if err != nil {
		return "", err
	}
	var events []event
	for line := range bytes.Lines(out) {
		var e event
		if err := json.Unmarshal(line, &e); err != nil {
			return "", fmt.Errorf("unexpected output of ripgrep: %w", err)
		}
		events = append(events, e)
	}
	if err := setReplacements(ctx, r, ed, []found{{events: events}}); err != nil {
		return "", err
	}
	return replaceContents(body, events), nil
}

func replaceInRange(ctx context.Context, r *engine.Request, ed engine.Editor) error {
	b := r.BufRange
	body := rangeText(b)
	c := command{path: r.Options.Path, cwd: r.Cwd, stdin: body}
	var after string
	if r.Script {
		var err error
		if after, err = evalReplace(ctx, r, ed, c, []string{"-"}, body); err != nil {
			return err
		}
	} else {
		req := *r
		req.Inputs.Replacement = strings.ReplaceAll(req.Inputs.Replacement, "\n", b.EOL)
		args, err := buildArgs(&req, argsOptions{
			extra: passthrough, blacklist: replaceBlacklist, forceReplace: true, noPaths: true,
		})
		if err != nil {
			return err
		}
		c.args = append(args, "-")
		out, found, err := c.output(ctx)
		if err != nil {
			return err
		}
		if !found {
			return nil
		}
		after = string(fsutil.KeepShape([]byte(body), out))
	}
	if ctx.Err() != nil {
		return ctx.Err()
	}
	if after == body {
		return nil
	}
	return ed.WriteRange(ctx, strings.Split(after, b.EOL))
}

// Sync implements engine.Engine.
func (Engine) Sync(ctx context.Context, r *engine.Request, files []engine.ChangedFile, ed engine.Editor, p engine.Progress) engine.Outcome {
	args, err := buildArgs(r, argsOptions{})
	if err != nil {
		return failure(err)
	}
	if args == nil {
		return engine.Outcome{Status: engine.Declined, Message: "sync cannot work with the current arguments!"}
	}
	if strings.Contains(r.Inputs.Replacement, "\n") ||
		slices.ContainsFunc(args, func(a string) bool { return isFlagOf(a, multilineFlags) }) {
		return engine.Outcome{Status: engine.Declined, Message: "sync disabled for multiline search/replace!"}
	}

	names := make([]string, len(files))
	for i, f := range files {
		names[i] = f.File
	}
	if err := beforeEdit(ctx, r, ed, p, names); err != nil {
		return failure(err)
	}

	if b := r.BufRange; b != nil {
		lines := slices.Clone(b.Lines)
		for _, f := range files {
			for _, c := range f.Lines {
				i := c.Lnum - b.StartRow
				if i < 0 || i >= len(lines) {
					return failure(fmt.Errorf("Buffer was changed and does not have edited row anymore: line %d in %s", c.Lnum, b.File))
				}
				lines[i] = c.Text
			}
		}
		if err := ed.WriteRange(ctx, lines); err != nil {
			return failure(err)
		}
		p.Done(1)
		return engine.Outcome{Status: engine.Success}
	}

	var mu sync.Mutex
	var errs []string
	// The other files are still written when one fails.
	err = parallel(ctx, r.Options.MaxWorkers, files, func(ctx context.Context, f engine.ChangedFile) error {
		path := f.File
		if !filepath.IsAbs(path) {
			path = filepath.Join(r.Cwd, path)
		}
		changed := make(map[int]string, len(f.Lines))
		for _, c := range f.Lines {
			changed[c.Lnum] = c.Text
		}
		if err := fsutil.SetLines(path, changed); err != nil {
			mu.Lock()
			errs = append(errs, err.Error())
			mu.Unlock()
		}
		p.Done(1)
		return nil
	})
	if err != nil {
		return failure(err)
	}
	if errs != nil {
		slices.Sort(errs)
		return engine.Outcome{Status: engine.Failure, Error: strings.Join(errs, "\n")}
	}
	return engine.Outcome{Status: engine.Success}
}
