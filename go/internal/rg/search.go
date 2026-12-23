package rg

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"strings"

	"github.com/torxantenna/grug-far.nvim/go/internal/engine"
)

// Engine is the ripgrep engine.
type Engine struct{}

var _ engine.Engine = Engine{}

// batchMatches is how many matches are replaced and shown together at most, as
// long as ripgrep is faster than that.
const batchMatches = 300

func failure(err error) engine.Outcome {
	return engine.Outcome{Status: engine.Failure, Error: err.Error()}
}

func rangeText(b *engine.BufRange) string { return strings.Join(b.Lines, b.EOL) }

// found is a file with matches, or some lines that are not JSON (the output of
// ripgrep with --help, say).
type found struct {
	events  []event
	matches int
	text    []engine.Line
}

// Search implements engine.Engine.
func (Engine) Search(ctx context.Context, r *engine.Request, ed engine.Editor, onArgs func([]string), emit func(engine.Results)) engine.Outcome {
	if _, err := version(r.Options.Path); err != nil {
		return engine.Outcome{Status: engine.Failure, Error: "ripgrep not found. Used command: " + r.Options.Path +
			"\nripgrep needs to be installed, see https://github.com/BurntSushi/ripgrep"}
	}
	if n := len(r.Inputs.Search); n > 0 && n < r.Options.MinSearchChars {
		return engine.Outcome{Status: engine.Success, Message: fmt.Sprintf(
			"Please enter at least %d search chars to trigger search!", r.Options.MinSearchChars)}
	}
	args, err := buildArgs(r, argsOptions{extra: []string{"--json"}, noPaths: r.BufRange != nil})
	if err != nil {
		return failure(err)
	}
	if args == nil {
		return engine.Outcome{Status: engine.Declined}
	}
	replacing := r.Script || hasReplace(args)
	if r.Script {
		args = stripReplace(args)
	}
	if replacing && !r.Script {
		if err := checkFlags(ctx, r); err != nil {
			return failure(err)
		}
	}
	if r.BufRange != nil {
		args = append(args, "-")
	}
	onArgs(args)

	c := command{path: r.Options.Path, cwd: r.Cwd, args: args}
	if r.BufRange != nil {
		// ripgrep wants a last line ending.
		c.stdin = rangeText(r.BufRange) + r.BufRange.EOL
	}

	ctx, cancel := context.WithCancel(ctx)
	defer cancel()
	files := make(chan found, 256)
	type end struct {
		warnings  string
		found     bool
		truncated bool
		err       error
	}
	ended := make(chan end, 1)
	go func() {
		defer close(files)
		var e end
		e.warnings, e.found, e.truncated, e.err = scan(ctx, c, r.Options.MaxMatches, files)
		ended <- e
	}()

	p := &parser{
		replacing: replacing, diff: r.Script || r.Options.ShowReplaceDiff,
		bufrange: r.BufRange, maxLen: r.Options.MaxLineLength,
	}
	for f := range files {
		batch, matches := []found{f}, f.matches
	drain:
		for matches < batchMatches {
			select {
			case f, ok := <-files:
				if !ok {
					break drain
				}
				batch, matches = append(batch, f), matches+f.matches
			default:
				break drain
			}
		}
		if replacing {
			if err := setReplacements(ctx, r, ed, batch); err != nil {
				return failure(err)
			}
		}
		var res engine.Results
		for _, f := range batch {
			res.Lines = append(res.Lines, f.text...)
			if f.events != nil {
				one := p.file(f.events)
				res.Lines = append(res.Lines, one.Lines...)
				res.Files += one.Files
				res.Matches += one.Matches
			}
		}
		emit(res)
	}

	e := <-ended
	switch {
	case e.err != nil:
		return failure(e.err)
	case e.truncated:
		return engine.Outcome{Status: engine.Success, Message: fmt.Sprintf(
			"exceeded %d matches, aborting early!", r.Options.MaxMatches)}
	case !e.found:
		return engine.Outcome{Status: engine.Failure, Error: "no matches"}
	}
	return engine.Outcome{Status: engine.Success, Error: strings.TrimSpace(e.warnings)}
}

// scan runs ripgrep, and sends the files it finds.
func scan(ctx context.Context, c command, maxMatches int, files chan<- found) (warnings string, ok, truncated bool, err error) {
	var cur found
	total := 0
	send := func(f found) bool {
		select {
		case files <- f:
			return true
		case <-ctx.Done():
			return false
		}
	}
	warnings, ok, err = c.stream(ctx, func(b []byte) bool {
		var e event
		if b[0] != '{' || json.Unmarshal(b, &e) != nil {
			t := strings.ToValidUTF8(strings.TrimRight(string(b), "\r\n"), "\uFFFD")
			return send(found{text: []engine.Line{{Text: t}}})
		}
		switch e.Type {
		case "summary":
			return true
		case "match":
			cur.matches += len(e.Data.Submatches)
			total += len(e.Data.Submatches)
		}
		cur.events = append(cur.events, e)
		truncated = maxMatches > 0 && total > maxMatches
		if e.Type == "end" || truncated {
			f := cur
			cur = found{}
			return send(f) && !truncated
		}
		return true
	})
	return warnings, ok, truncated, err
}

// setReplacements sets the replacements of the matches that have none.
func setReplacements(ctx context.Context, r *engine.Request, ed engine.Editor, batch []found) error {
	var todo []*submatch
	var matches []string
	for _, f := range batch {
		for i := range f.events {
			subs := f.events[i].Data.Submatches
			for j := range subs {
				if r.Script || subs[j].Replacement == nil {
					todo = append(todo, &subs[j])
					matches = append(matches, string(subs[j].Match))
				}
			}
		}
	}
	if len(todo) == 0 {
		return nil
	}
	var replaced []string
	var err error
	if r.Script {
		replaced, err = ed.Eval(ctx, r.Inputs.Replacement, matches)
	} else {
		replaced, err = replaceMatches(ctx, r, matches)
	}
	if err != nil {
		return err
	}
	for i, m := range todo {
		var t text
		if i < len(replaced) {
			t = text(replaced[i])
		}
		m.Replacement = &t
	}
	return nil
}

// replaceMatches asks ripgrep what each match is replaced with.
func replaceMatches(ctx context.Context, r *engine.Request, matches []string) ([]string, error) {
	noFilter := *r
	noFilter.Inputs.FilesFilter = ""
	args, err := buildArgs(&noFilter, argsOptions{noPaths: true, extra: []string{
		"--color=never", "--no-heading", "--no-line-number", "--no-column",
		"--no-filename", "--null-data",
		// A match may not match on its own ("foo(?=bar)"): print it all the
		// same, for the others to stay in step.
		"--passthrough", "--max-count=4294967295",
	}})
	if err != nil {
		return nil, err
	}
	const sep = "\x00"
	out, _, err := command{
		path: r.Options.Path, cwd: r.Cwd, args: append(args, "-"),
		stdin: strings.Join(matches, sep) + sep,
	}.output(ctx)
	if err != nil {
		return nil, err
	}
	replaced := strings.Split(string(out), sep)
	if len(replaced) != len(matches)+1 {
		return nil, errors.New("cannot show the replacements with the current flags!")
	}
	return replaced, nil
}
