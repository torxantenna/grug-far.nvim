// Package e2e tests the plugin in a real Vim and Neovim, in a terminal: it
// types keys, and looks at the screen and the files.
//
// The editors are those of $GODA_VIM and $GODA_NVIM, or "vim" and "nvim" in
// $PATH: a test is skipped without its editor, or without tmux.
package e2e

import (
	"encoding/json"
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/Shougo/goda.vim/sdk/e2etest"
)

const timeout = 15 * time.Second

var build = sync.OnceValues(func() (string, error) {
	dir, err := os.MkdirTemp("", "grug-far-e2e")
	if err != nil {
		return "", err
	}
	bin := filepath.Join(dir, "grug-far")
	out, err := exec.Command("go", "build", "-o", bin, "..").CombinedOutput()
	if err != nil {
		return "", fmt.Errorf("go build: %w\n%s", err, out)
	}
	return bin, nil
})

func TestMain(m *testing.M) {
	code := m.Run()
	if bin, err := build(); err == nil {
		_ = os.RemoveAll(filepath.Dir(bin))
	}
	os.Exit(code)
}

type editor struct {
	t      *testing.T
	nvim   bool
	dir    string // with the files of the test
	aux    string // with the others
	socket string
	evals  int
}

// config is that of a test: files are created in its directory, and vimrc is
// added to the configuration of the editor.
type config struct {
	files map[string]string
	vimrc string
	open  string // the command that opens the plugin: ":GrugFar" by default
}

// both runs a test in both editors.
func both(t *testing.T, c config, test func(t *testing.T, e *editor)) {
	t.Parallel()
	for _, name := range []string{"vim", "nvim"} {
		t.Run(name, func(t *testing.T) {
			t.Parallel()
			test(t, start(t, name, c))
		})
	}
}

func start(t *testing.T, name string, c config) *editor {
	t.Helper()
	path := e2etest.Editor(t, map[string]string{"vim": "GODA_VIM", "nvim": "GODA_NVIM"}[name], name)
	if _, err := exec.LookPath("tmux"); err != nil {
		t.Skip("no tmux")
	}
	bin, err := build()
	if err != nil {
		t.Fatal(err)
	}
	root, err := filepath.Abs("../..")
	if err != nil {
		t.Fatal(err)
	}
	dir, err := filepath.EvalSymlinks(t.TempDir())
	if err != nil {
		t.Fatal(err)
	}
	e := &editor{t: t, nvim: name == "nvim", dir: dir, aux: t.TempDir()}
	e.socket = filepath.Join(e.aux, "s")
	for f, text := range c.files {
		e.write(f, text)
	}

	vimrc := filepath.Join(e.aux, "vimrc")
	lines := []string{
		"set nocompatible encoding=utf-8 noloadplugins noswapfile hidden ttimeout ttimeoutlen=5",
		"set backspace=indent,eol,start laststatus=2 shortmess+=I belloff=all",
		"let &runtimepath = join(['" + e2etest.ModuleDir(t, "github.com/Shougo/goda.vim") + "', '" + root + "', $VIMRUNTIME], ',')",
		"let g:grug_far#binary = '" + bin + "'",
		"let maplocalleader = ','",
		"let g:grug_far = {'debounceMs': 30, 'icons': {'enabled': v:false}, 'spinnerStates': [], 'history': {'historyDir': '" + e.aux + "/history'}}",
		"filetype plugin on",
		"syntax on",
		"runtime plugin/grug_far.vim",
		c.vimrc,
	}
	if err := os.WriteFile(vimrc, []byte(strings.Join(lines, "\n")+"\n"), 0o644); err != nil {
		t.Fatal(err)
	}
	args := []string{"-f", "/dev/null", "new-session", "-d", "-x", "150", "-y", "45", "-c", dir, path, "-u", vimrc, "-i", "NONE"}
	cmd := exec.Command("tmux", append([]string{"-S", e.socket}, args...)...)
	cmd.Env = append(e2etest.Environ(), "TERM=xterm-256color", "LC_ALL=C.UTF-8", "TMUX=")
	if out, err := cmd.CombinedOutput(); err != nil {
		t.Fatalf("tmux: %v\n%s", err, out)
	}
	t.Cleanup(func() {
		if t.Failed() {
			t.Logf("the screen:\n%s", e.screen())
		}
		_ = exec.Command("tmux", "-S", e.socket, "kill-server").Run()
	})
	e.see("[No Name]")
	open := c.open
	if open == "" {
		open = ":GrugFar\n"
	}
	if open != "-" {
		e.keys(open)
	}
	if strings.ContainsAny(open, "\a") || strings.Contains(open, ":GrugFar") || strings.HasSuffix(open, "GrugFarWithin\n") {
		e.see("Paths:")
	}
	return e
}

func (e *editor) tmux(args ...string) string {
	out, _ := exec.Command("tmux", append([]string{"-S", e.socket}, args...)...).CombinedOutput()
	return string(out)
}

func (e *editor) screen() string { return e.tmux("capture-pane", "-p") }

// keys types: "\n" is Enter and "\x1b" is Escape, or the start of a key code
// with a "[".
func (e *editor) keys(keys ...string) {
	for _, k := range keys {
		for k != "" {
			// The first Escape, not the start of the code of a key.
			n := 0
			for n < len(k) && (k[n] != '\x1b' || strings.HasPrefix(k[n:], "\x1b[")) {
				n++
			}
			if n > 0 {
				hex := []string{"send-keys", "-H"}
				for _, b := range []byte(strings.ReplaceAll(k[:n], "\n", "\r")) {
					hex = append(hex, fmt.Sprintf("%02x", b))
				}
				e.tmux(hex...)
			}
			k = k[n:]
			if k != "" {
				// Alone, or it is the start of a key code.
				time.Sleep(20 * time.Millisecond)
				e.tmux("send-keys", "-H", "1b")
				time.Sleep(40 * time.Millisecond)
				k = k[1:]
			}
		}
		time.Sleep(20 * time.Millisecond)
	}
}

func (e *editor) wait(what string, ok func() bool) {
	e.t.Helper()
	for end := time.Now().Add(timeout); time.Now().Before(end); time.Sleep(20 * time.Millisecond) {
		if ok() {
			return
		}
	}
	e.t.Fatalf("timed out: %s", what)
}

// see waits until the screen has the text.
func (e *editor) see(text string) {
	e.t.Helper()
	e.wait("see "+text, func() bool { return strings.Contains(e.screen(), text) })
}

func (e *editor) notSee(text string) {
	e.t.Helper()
	e.wait("no longer see "+text, func() bool { return !strings.Contains(e.screen(), text) })
}

func (e *editor) write(file, text string) {
	e.t.Helper()
	path := filepath.Join(e.dir, file)
	if err := os.MkdirAll(filepath.Dir(path), 0o755); err != nil {
		e.t.Fatal(err)
	}
	if err := os.WriteFile(path, []byte(text), 0o644); err != nil {
		e.t.Fatal(err)
	}
}

func (e *editor) read(file string) string {
	b, _ := os.ReadFile(filepath.Join(e.dir, file))
	return string(b)
}

// file waits until a file has the text.
func (e *editor) file(name, want string) {
	e.t.Helper()
	for end := time.Now().Add(timeout); e.read(name) != want; time.Sleep(20 * time.Millisecond) {
		if time.Now().After(end) {
			e.t.Fatalf("%s is %q, want %q", name, e.read(name), want)
		}
	}
}

// eval evaluates a Vim script expression, from Normal mode.
func (e *editor) eval(expr string) string {
	e.t.Helper()
	e.evals++
	path := filepath.Join(e.aux, fmt.Sprint("eval", e.evals))
	e.keys(":call writefile([json_encode(" + expr + ")], '" + path + "')\n")
	var out string
	e.wait("the value of "+expr, func() bool {
		b, err := os.ReadFile(path)
		out = strings.TrimSpace(string(b))
		return err == nil && out != ""
	})
	return out
}

// is waits until an expression has a value.
func (e *editor) is(expr string, want any) {
	e.t.Helper()
	b, err := json.Marshal(want)
	if err != nil {
		e.t.Fatal(err)
	}
	var got string
	for end := time.Now().Add(timeout / 3); ; time.Sleep(50 * time.Millisecond) {
		got = e.eval(expr)
		var v any
		if json.Unmarshal([]byte(got), &v) == nil {
			if again, _ := json.Marshal(v); string(again) == string(b) {
				return
			}
		}
		if time.Now().After(end) {
			e.t.Fatalf("%s is %s, want %s", expr, got, b)
		}
	}
}

// idle waits until no search is running or about to.
func (e *editor) idle() {
	e.t.Helper()
	e.is("[len(grug_far#session#find(v:null).task), len(timer_info(grug_far#session#find(v:null).timer))]", []int{0, 0})
}

// inputs waits until the inputs have these values: the search, replacement,
// files filter, flags and paths.
func (e *editor) inputs(want ...string) {
	e.t.Helper()
	e.is("map(['search', 'replacement', 'filesFilter', 'flags', 'paths'], "+
		"{_, v -> grug_far#inputs#value(grug_far#session#find(v:null), v)})", want)
}
