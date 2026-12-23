// Package app is the goda.vim plugin: it runs the searches and edits of the
// editor, and tells it the results.
//
// The editor only sends notifications, and never waits. An answer names the
// session and the task it is for: the editor drops those of a task that is no
// longer the current one.
package app

import (
	"context"
	"errors"
	"fmt"
	"sync"
	"time"

	"github.com/Shougo/goda.vim/sdk"

	"github.com/torxantenna/grug-far.nvim/go/internal/engine"
	"github.com/torxantenna/grug-far.nvim/go/internal/rg"
)

// Name is the name of the plugin in goda.vim.
const Name = "grug_far"

// scriptVersion is that of s:version in autoload/grug_far/rpc.vim. Bump both
// when the binary and the Vim script no longer work together.
const scriptVersion = 1

// The most lines of results sent to the editor at once, for it to stay
// responsive.
const sendLines = 250

// App is the plugin.
type App struct {
	mu     sync.Mutex
	tasks  map[int]*task // of the session
	hooks  map[int]chan error
	lastID int
	wg     sync.WaitGroup
}

type task struct {
	id     int
	cancel context.CancelFunc
}

// New returns the plugin.
func New() *App {
	return &App{tasks: map[int]*task{}, hooks: map[int]chan error{}}
}

// Name implements sdk.Plugin.
func (a *App) Name() string { return Name }

// ScriptVersion implements sdk.ScriptVersioner.
func (a *App) ScriptVersion() int { return scriptVersion }

// Handlers implements sdk.Plugin.
func (a *App) Handlers() map[string]sdk.Handler {
	return map[string]sdk.Handler{
		"search": a.start(func(ctx context.Context, t *running) engine.Outcome {
			return t.engine.Search(ctx, &t.req, t, func(args []string) {
				_ = t.call(ctx, "args", args)
			}, func(res engine.Results) { t.sendResults(ctx, res) })
		}),
		"replace": a.start(func(ctx context.Context, t *running) engine.Outcome {
			return t.engine.Replace(ctx, &t.req, t, t)
		}),
		"sync": a.start(func(ctx context.Context, t *running) engine.Outcome {
			return t.engine.Sync(ctx, &t.req, t.files, t, t)
		}),
		"abort": sdk.Func1(func(_ context.Context, _ sdk.Host, session int) (any, error) {
			a.setTask(session, nil)
			return nil, nil
		}),
		"hook_done": sdk.Func2(func(_ context.Context, _ sdk.Host, id int, msg string) (any, error) {
			a.mu.Lock()
			done := a.hooks[id]
			delete(a.hooks, id)
			a.mu.Unlock()
			if done != nil {
				var err error
				if msg != "" {
					err = errors.New(msg)
				}
				done <- err
			}
			return nil, nil
		}),
	}
}

// Close implements sdk.Closer: a replace that was started is not cut in the
// middle of a file.
func (a *App) Close(ctx context.Context) error {
	a.mu.Lock()
	for _, t := range a.tasks {
		t.cancel()
	}
	a.mu.Unlock()
	done := make(chan struct{})
	go func() { a.wg.Wait(); close(done) }()
	select {
	case <-done:
		return nil
	case <-ctx.Done():
		return ctx.Err()
	}
}

// setTask makes t the task of the session, and stops the one before.
func (a *App) setTask(session int, t *task) {
	a.mu.Lock()
	defer a.mu.Unlock()
	if old := a.tasks[session]; old != nil {
		old.cancel()
	}
	if t == nil {
		delete(a.tasks, session)
	} else {
		a.tasks[session] = t
	}
}

func (a *App) start(run func(context.Context, *running) engine.Outcome) sdk.Handler {
	return sdk.Func1(func(_ context.Context, h sdk.Host, p struct {
		Session int                  `json:"session"`
		Task    int                  `json:"task"`
		Engine  string               `json:"engine"`
		Request engine.Request       `json:"request"`
		Files   []engine.ChangedFile `json:"files"`
	}) (any, error) {
		if p.Engine != "ripgrep" {
			return nil, fmt.Errorf("unknown engine: %s", p.Engine)
		}
		// Not the context of the handler: that ends when it returns.
		ctx, cancel := context.WithCancel(context.Background())
		a.setTask(p.Session, &task{id: p.Task, cancel: cancel})
		t := &running{app: a, host: h, session: p.Session, task: p.Task,
			engine: rg.Engine{}, req: p.Request, files: p.Files}
		a.wg.Go(func() {
			defer cancel()
			out := run(ctx, t)
			if ctx.Err() == nil {
				t.sendProgress(ctx, true)
				_ = t.call(ctx, "finish", string(out.Status), out.Error, out.Message)
			}
			a.mu.Lock()
			if cur := a.tasks[p.Session]; cur != nil && cur.id == p.Task {
				delete(a.tasks, p.Session)
			}
			a.mu.Unlock()
		})
		return nil, nil
	})
}

// running is a task, and what its engine sees of the editor.
type running struct {
	app           *App
	host          sdk.Host
	session, task int
	engine        engine.Engine
	req           engine.Request
	files         []engine.ChangedFile

	mu          sync.Mutex
	total, done int
	message     string
	sent        time.Time
}

func (t *running) call(ctx context.Context, fn string, args ...any) error {
	_, err := t.host.Call(ctx, "grug_far#rpc#"+fn, append([]any{t.session, t.task}, args...)...)
	return err
}

func (t *running) sendResults(ctx context.Context, res engine.Results) {
	files, matches := res.Files, res.Matches
	for lines := res.Lines; ctx.Err() == nil && len(lines) > 0; {
		n := min(sendLines, len(lines))
		_ = t.call(ctx, "results", lines[:n], files, matches)
		lines, files, matches = lines[n:], 0, 0
	}
}

func (t *running) sendProgress(ctx context.Context, now bool) {
	t.mu.Lock()
	if (t.total == 0 && t.done == 0 && t.message == "") || (!now && time.Since(t.sent) < 40*time.Millisecond) {
		t.mu.Unlock()
		return
	}
	t.sent = time.Now()
	done, total, message := t.done, t.total, t.message
	t.mu.Unlock()
	_ = t.call(ctx, "progress", done, total, message)
}

func (t *running) update(now bool, f func()) {
	t.mu.Lock()
	f()
	t.mu.Unlock()
	t.sendProgress(context.Background(), now)
}

// Total implements engine.Progress.
func (t *running) Total(n int) { t.update(false, func() { t.total += n; t.message = "" }) }

// Done implements engine.Progress.
func (t *running) Done(n int) { t.update(false, func() { t.done += n; t.message = "" }) }

// Message implements engine.Progress. It is what is waited for next, so it is
// always sent.
func (t *running) Message(msg string) { t.update(true, func() { t.message = msg }) }

// Eval implements engine.Editor.
func (t *running) Eval(ctx context.Context, script string, matches []string) ([]string, error) {
	v, err := t.host.Call(ctx, "grug_far#interpreter#eval", script, matches)
	if err != nil {
		return nil, err
	}
	var res struct {
		Results []string `json:"results"`
		Error   string   `json:"error"`
	}
	if err := sdk.Decode(v, &res); err != nil {
		return nil, err
	}
	if res.Error != "" {
		return nil, errors.New(res.Error)
	}
	return res.Results, nil
}

// BeforeEdit implements engine.Editor.
func (t *running) BeforeEdit(ctx context.Context, file string, isRange bool) error {
	done := make(chan error, 1)
	a := t.app
	a.mu.Lock()
	a.lastID++
	id := a.lastID
	a.hooks[id] = done
	a.mu.Unlock()
	if err := t.call(ctx, "before_edit", id, file, isRange); err != nil {
		return err
	}
	select {
	case err := <-done:
		return err
	case <-ctx.Done():
		a.mu.Lock()
		delete(a.hooks, id)
		a.mu.Unlock()
		return ctx.Err()
	}
}

// WriteRange implements engine.Editor.
func (t *running) WriteRange(ctx context.Context, lines []string) error {
	return t.call(ctx, "write_range", lines)
}
