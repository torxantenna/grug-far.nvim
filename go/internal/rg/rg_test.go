package rg

import (
	"context"
	"errors"
	"maps"
	"os"
	"os/exec"
	"path/filepath"
	"slices"
	"strings"
	"sync"
	"testing"

	"github.com/torxantenna/grug-far.nvim/go/internal/engine"
)

// GRUG_FAR_RG picks a ripgrep: 15 gives the replacements itself, 14 does not.
func rgPath(t *testing.T) string {
	if p := os.Getenv("GRUG_FAR_RG"); p != "" {
		return p
	}
	p, err := exec.LookPath("rg")
	if err != nil {
		t.Skip("no rg")
	}
	return p
}

type fakeEditor struct {
	mu     sync.Mutex
	eval   func(string) (string, error)
	hook   func(file string, isRange bool) error
	hooked []string
	ranges [][]string
}

func (e *fakeEditor) Eval(_ context.Context, _ string, matches []string) ([]string, error) {
	var out []string
	for _, m := range matches {
		s, err := e.eval(m)
		if err != nil {
			return nil, err
		}
		out = append(out, s)
	}
	return out, nil
}

func (e *fakeEditor) BeforeEdit(_ context.Context, file string, isRange bool) error {
	e.mu.Lock()
	defer e.mu.Unlock()
	e.hooked = append(e.hooked, file)
	if e.hook != nil {
		return e.hook(file, isRange)
	}
	return nil
}

func (e *fakeEditor) WriteRange(_ context.Context, lines []string) error {
	e.ranges = append(e.ranges, lines)
	return nil
}

type counter struct {
	mu          sync.Mutex
	total, done int
}

func (c *counter) Total(n int)    { c.mu.Lock(); c.total += n; c.mu.Unlock() }
func (c *counter) Done(n int)     { c.mu.Lock(); c.done += n; c.mu.Unlock() }
func (c *counter) Message(string) {}

func request(t *testing.T, files map[string]string, in engine.Inputs) *engine.Request {
	t.Helper()
	dir := t.TempDir()
	for name, content := range files {
		p := filepath.Join(dir, name)
		if err := os.MkdirAll(filepath.Dir(p), 0o755); err != nil {
			t.Fatal(err)
		}
		if err := os.WriteFile(p, []byte(content), 0o644); err != nil {
			t.Fatal(err)
		}
	}
	return &engine.Request{Cwd: dir, Inputs: in, Options: engine.Options{
		Path: rgPath(t), ExtraArgs: "--sort=path", ShowReplaceDiff: true,
		MinSearchChars: 2, MaxLineLength: 1000, MaxWorkers: 4, MaxMatches: 2000,
	}}
}

func search(t *testing.T, r *engine.Request, ed engine.Editor) (engine.Results, engine.Outcome) {
	t.Helper()
	var res engine.Results
	out := Engine{}.Search(context.Background(), r, ed, func([]string) {}, func(x engine.Results) {
		res.Lines = append(res.Lines, x.Lines...)
		res.Files += x.Files
		res.Matches += x.Matches
	})
	return res, out
}

// show writes lines as "sign lnum:col|text", with the highlights in [].
func show(lines []engine.Line) string {
	signs := map[string]string{"": " ", "removed": "-", "added": "+", "changed": "~", "separator": "|"}
	var b strings.Builder
	for _, l := range lines {
		b.WriteString(signs[l.Sign])
		if l.Kind == engine.KindMatch {
			b.WriteString(itoa(l.Lnum) + ":" + itoa(l.Col))
		} else if l.Kind == engine.KindContext {
			b.WriteString(itoa(l.Lnum))
		}
		text := l.Text
		if l.Kind != engine.KindPath {
			for _, h := range slices.Backward(l.Highlights) {
				text = text[:h.Start] + "[" + text[h.Start:h.End] + "]" + text[h.End:]
			}
		}
		b.WriteString("|" + text + "\n")
	}
	return b.String()
}

func itoa(n int) string {
	if n == 0 {
		return "0"
	}
	s := ""
	for ; n > 0; n /= 10 {
		s = string(rune('0'+n%10)) + s
	}
	return s
}

func TestSearch(t *testing.T) {
	grug := map[string]string{
		"file1": " grug walks \n",
		"file2": "\n grug talks and grug drinks\n then grug thinks\n",
	}
	for _, tt := range []struct {
		name  string
		files map[string]string
		in    engine.Inputs
		opt   func(*engine.Request)
		want  string
	}{
		{name: "plain", files: grug, in: engine.Inputs{Search: "grug"}, want: `
 |file1
 1:2| [grug] walks 
 |
 |file2
 2:2| [grug] talks and [grug] drinks
 3:7| then [grug] thinks
`},
		{name: "flags and paths", files: grug,
			in: engine.Inputs{Search: "GRUG", Flags: "--ignore-case", Paths: []string{"./file1"}}, want: `
 |file1
 1:2| [grug] walks 
`},
		{name: "path in flags", files: grug,
			in: engine.Inputs{Search: "GRUG", Flags: "./file1 -i"}, want: `
 |file1
 1:2| [grug] walks 
`},
		{name: "filters", files: map[string]string{"a.txt": "grug", "b.md": "grug", "c.doc": "grug"},
			in: engine.Inputs{Search: "grug", FilesFilter: "*.txt\n *.md \n"}, want: `
 |a.txt
 1:1|[grug]
 |
 |b.md
 1:1|[grug]
`},
		{name: "replace", files: grug, in: engine.Inputs{Search: "grug(.*)", Replacement: "curly$1"}, want: `
 |file1
-1:2| [grug walks ]
+1:2| [curly walks ]
 |
 |file2
-2:2| [grug talks and grug drinks]
+2:2| [curly talks and grug drinks]
-3:7| then [grug thinks]
+3:7| then [curly thinks]
`},
		{name: "empty replace", files: map[string]string{"f": "a grug b\n"},
			in: engine.Inputs{Search: "grug ", Flags: "--replace="}, want: `
 |f
-1:3|a [grug ]b
+1:3|a []b
`},
		{name: "replace without diff", files: map[string]string{"f": "a grug b\n"},
			in:  engine.Inputs{Search: "grug", Replacement: "x"},
			opt: func(r *engine.Request) { r.Options.ShowReplaceDiff = false }, want: `
 |f
~1:3|a [x] b
`},
		{name: "gaps in a diff", files: map[string]string{"f": "xx\n\n\nxx\n"},
			in: engine.Inputs{Search: "xx", Replacement: "y"}, want: `
 |f
-1:1|[xx]
+1:1|[y]
|| 
-4:1|[xx]
+4:1|[y]
`},
		{name: "context", files: map[string]string{"f": "a\nxx\nb\nc\nd\ne\nxx\n"},
			in: engine.Inputs{Search: "xx", Flags: "--context 1"}, want: `
 |f
 1|a
 2:1|[xx]
 3|b
 |` + ` ` + `
 6|e
 7:1|[xx]
`},
		{name: "multiline", files: map[string]string{"f": "a one\ntwo b\n"},
			in: engine.Inputs{Search: "one\ntwo", Replacement: "1\n2\n3", Flags: "--multiline"}, want: `
 |f
-1:3|a [one]
-2:3|[two] b
+1:3|a [1]
+2:3|[2]
+3:3|[3] b
`},
		{name: "crlf", files: map[string]string{"f": "a xx\r\nb xx\r\n"},
			in: engine.Inputs{Search: "xx", Replacement: "y"}, want: `
 |f
-1:3|a [xx]
+1:3|a [y]
-2:3|b [xx]
+2:3|b [y]
`},
		{name: "lookahead", files: map[string]string{"f": "foobar foo1\n1 foobar\n"},
			in: engine.Inputs{Search: "foo(?=bar)|foo1", Replacement: "X", Flags: "--pcre2"}, want: ""},
	} {
		t.Run(tt.name, func(t *testing.T) {
			r := request(t, tt.files, tt.in)
			if tt.opt != nil {
				tt.opt(r)
			}
			res, out := search(t, r, nil)
			if tt.name == "lookahead" {
				if strings.Contains(out.Error, "PCRE2") {
					t.Skip(out.Error)
				}
				// The one that matches on its own is replaced in its place.
				if s := show(res.Lines); !strings.Contains(s, " [X]\n") {
					t.Error(s)
				}
				return
			}
			if out.Status != engine.Success || out.Error != "" {
				t.Fatalf("outcome %+v", out)
			}
			if got := show(res.Lines); got != tt.want[1:] {
				t.Errorf("got:\n%s\nwant:\n%s", got, tt.want[1:])
			}
		})
	}
}

func TestSearchOutcome(t *testing.T) {
	files := map[string]string{"f": strings.Repeat("grug\n", 50), "g": "grug\n"}
	for _, tt := range []struct {
		name string
		in   engine.Inputs
		opt  func(*engine.Request)
		want engine.Outcome // Error is a part of it
	}{
		{"no matches", engine.Inputs{Search: "george"}, nil, engine.Outcome{Status: engine.Failure, Error: "no matches"}},
		{"invalid regex", engine.Inputs{Search: "grug ([])"}, nil, engine.Outcome{Status: engine.Failure, Error: "regex parse error"}},
		{"empty", engine.Inputs{}, nil, engine.Outcome{}},
		{"short", engine.Inputs{Search: "g"}, nil, engine.Outcome{Status: engine.Success, Message: "Please enter at least 2 search chars to trigger search!"}},
		{"too many", engine.Inputs{Search: "grug"}, func(r *engine.Request) { r.Options.MaxMatches = 10 },
			engine.Outcome{Status: engine.Success, Message: "exceeded 10 matches, aborting early!"}},
		{"no rg", engine.Inputs{Search: "grug"}, func(r *engine.Request) { r.Options.Path = "/no/rg" },
			engine.Outcome{Status: engine.Failure, Error: "ripgrep not found"}},
		{"warning", engine.Inputs{Search: "grug", Paths: []string{"f", "missing"}}, nil,
			engine.Outcome{Status: engine.Success, Error: "missing"}},
		{"path in flags", engine.Inputs{Search: "grug", Replacement: "x", Flags: "-i g"}, nil,
			engine.Outcome{Status: engine.Failure, Error: "paths in the flags"}},
		{"value in flags", engine.Inputs{Search: "grug", Replacement: "x", Flags: "-C 1"}, nil,
			engine.Outcome{Status: engine.Success}},
	} {
		t.Run(tt.name, func(t *testing.T) {
			r := request(t, files, tt.in)
			if tt.opt != nil {
				tt.opt(r)
			}
			_, out := search(t, r, nil)
			if out.Status != tt.want.Status || out.Message != tt.want.Message ||
				!strings.Contains(out.Error, tt.want.Error) || (tt.want.Error == "" && out.Error != "") {
				t.Errorf("got %+v, want %+v", out, tt.want)
			}
		})
	}
}

func TestSearchHelp(t *testing.T) {
	res, out := search(t, request(t, nil, engine.Inputs{Search: "xx", Flags: "--help"}), nil)
	if out.Status != engine.Success || len(res.Lines) < 100 || res.Matches != 0 {
		t.Errorf("%+v, %d lines", out, len(res.Lines))
	}
}

func TestSearchReadOnlyLines(t *testing.T) {
	r := request(t, map[string]string{"f": "xx \xff\nxx " + strings.Repeat("é", 20) + "\nxx\n"}, engine.Inputs{Search: "xx"})
	r.Options.MaxLineLength = 10
	res, _ := search(t, r, nil)
	var got []bool
	for _, l := range res.Lines[1:] {
		got = append(got, l.ReadOnly)
	}
	if !slices.Equal(got, []bool{true, true, false}) {
		t.Errorf("read-only: %v", got)
	}
	if want := "xx ééé ... (very long line, trimmed to 10 chars)"; res.Lines[2].Text != want {
		t.Errorf("got %q", res.Lines[2].Text)
	}
}

func TestSearchRange(t *testing.T) {
	r := request(t, nil, engine.Inputs{Search: "grug", Replacement: "x"})
	r.BufRange = &engine.BufRange{File: "a b.txt", Lines: []string{"grug one", "two grug"}, EOL: "\n", StartRow: 5, StartCol: 3}
	res, out := search(t, r, nil)
	want := ` |a b.txt
-5:4|[grug] one
+5:4|[x] one
-6:5|two [grug]
+6:5|two [x]
`
	if got := show(res.Lines); got != want {
		t.Errorf("%+v\n%s", out, got)
	}
	if s := res.Lines[1].Submatches; len(s) != 1 || s[0] != (engine.Span{Col: 4, EndCol: 8}) {
		t.Errorf("submatches %v", s)
	}
}

func TestSearchScript(t *testing.T) {
	files := map[string]string{"f": "ab cd\n"}
	upper := &fakeEditor{eval: func(m string) (string, error) { return strings.ToUpper(m), nil }}
	r := request(t, files, engine.Inputs{Search: "[a-z]+", Replacement: "return toupper(match)"})
	r.Script = true
	res, _ := search(t, r, upper)
	if got := show(res.Lines); got != " |f\n-1:1|[ab] [cd]\n+1:1|[AB] [CD]\n" {
		t.Error(got)
	}
	_, out := search(t, r, &fakeEditor{eval: func(string) (string, error) { return "", errors.New("E121") }})
	if out.Status != engine.Failure || out.Error != "E121" {
		t.Errorf("%+v", out)
	}
}

func contents(t *testing.T, r *engine.Request) map[string]string {
	t.Helper()
	got := map[string]string{}
	entries, _ := os.ReadDir(r.Cwd)
	for _, e := range entries {
		b, err := os.ReadFile(filepath.Join(r.Cwd, e.Name()))
		if err != nil {
			t.Fatal(err)
		}
		got[e.Name()] = string(b)
	}
	return got
}

func TestReplace(t *testing.T) {
	const bom = "\xef\xbb\xbf"
	for _, tt := range []struct {
		name        string
		files, want map[string]string
		in          engine.Inputs
	}{
		{"simple", map[string]string{"a": "grug one\nx\n", "b": "none\n"},
			map[string]string{"a": "curly one\nx\n", "b": "none\n"},
			engine.Inputs{Search: "grug", Replacement: "curly"}},
		{"groups", map[string]string{"a": "foo(1)\n"}, map[string]string{"a": "bar[1]\n"},
			engine.Inputs{Search: `foo\((\d)\)`, Replacement: "bar[$1]"}},
		{"empty", map[string]string{"a": "a grug b\n"}, map[string]string{"a": "a  b\n"},
			engine.Inputs{Search: "grug"}},
		{"no last newline", map[string]string{"a": "x\ngrug"}, map[string]string{"a": "x\ncurly"},
			engine.Inputs{Search: "grug", Replacement: "curly"}},
		{"crlf", map[string]string{"a": "grug\r\nx\r\n"}, map[string]string{"a": "1\r\n2\r\nx\r\n"},
			engine.Inputs{Search: "grug", Replacement: "1\n2"}},
		{"byte order mark", map[string]string{"a": bom + "grug\n"}, map[string]string{"a": bom + "x\n"},
			engine.Inputs{Search: "grug", Replacement: "x"}},
		{"invalid UTF-8", map[string]string{"a": "\xff grug \xfe\n"}, map[string]string{"a": "\xff x \xfe\n"},
			engine.Inputs{Search: "grug", Replacement: "x"}},
		{"multiline", map[string]string{"a": "one\ntwo\nx\n"}, map[string]string{"a": "1\nx\n"},
			engine.Inputs{Search: "one\ntwo", Replacement: "1", Flags: "--multiline"}},
		{"names", map[string]string{"-a b": "grug\n", "c": "grug\n"}, map[string]string{"-a b": "x\n", "c": "grug\n"},
			engine.Inputs{Search: "grug", Replacement: "x", Paths: []string{"./-a b"}}},
		{"context flag", map[string]string{"a": "1\n2\ngrug\n4\n5\n6\n"}, map[string]string{"a": "1\n2\nx\n4\n5\n6\n"},
			engine.Inputs{Search: "grug", Replacement: "x", Flags: "-C 1"}},
	} {
		t.Run(tt.name, func(t *testing.T) {
			r := request(t, tt.files, tt.in)
			var c counter
			out := Engine{}.Replace(context.Background(), r, &fakeEditor{}, &c)
			if out.Status != engine.Success || out.Error != "" {
				t.Fatalf("%+v", out)
			}
			if got := contents(t, r); !maps.Equal(got, tt.want) {
				t.Errorf("got %q, want %q", got, tt.want)
			}
			if c.done != c.total || c.total == 0 {
				t.Errorf("%d of %d done", c.done, c.total)
			}
		})
	}
}

func TestReplaceRefuses(t *testing.T) {
	files := map[string]string{"a": "grug\n", "b": "grug\n"}
	for flags, want := range map[string]string{
		"-i --json --max-count=1": "replace cannot work with flags: --json, --max-count=1",
		"-i ./b":                  "paths in the flags",
	} {
		r := request(t, files, engine.Inputs{Search: "grug", Replacement: "x", Flags: flags})
		out := Engine{}.Replace(context.Background(), r, &fakeEditor{}, &counter{})
		if out.Status != engine.Failure || !strings.Contains(out.Error, want) {
			t.Errorf("%s: %+v", flags, out)
		}
		if got := contents(t, r); !maps.Equal(got, files) {
			t.Errorf("%s: files changed: %q", flags, got)
		}
	}
}

func TestReplaceUTF16IsSkipped(t *testing.T) {
	utf16 := "\xff\xfeg\x00r\x00u\x00g\x00\n\x00"
	r := request(t, map[string]string{"a": utf16, "b": "grug\n"}, engine.Inputs{Search: "grug", Replacement: "x"})
	out := Engine{}.Replace(context.Background(), r, &fakeEditor{}, &counter{})
	if out.Status != engine.Success || !strings.Contains(out.Error, "UTF-16: a") {
		t.Errorf("%+v", out)
	}
	if got := contents(t, r); got["a"] != utf16 || got["b"] != "x\n" {
		t.Errorf("%q", got)
	}
}

func TestReplaceScript(t *testing.T) {
	r := request(t, map[string]string{"a": "\xef\xbb\xbfab 12\ncd\n"}, engine.Inputs{Search: "[a-z]+", Replacement: "..."})
	r.Script = true
	ed := &fakeEditor{eval: func(m string) (string, error) { return strings.ToUpper(m), nil }}
	out := Engine{}.Replace(context.Background(), r, ed, &counter{})
	if got := contents(t, r)["a"]; got != "\xef\xbb\xbfAB 12\nCD\n" {
		t.Errorf("%+v %q", out, got)
	}
}

func TestReplaceHook(t *testing.T) {
	files := map[string]string{"a": "grug\n", "b": "grug\n"}
	r := request(t, files, engine.Inputs{Search: "grug", Replacement: "x"})
	r.HasEditHook = true
	ed := &fakeEditor{hook: func(string, bool) error { return errors.New("not checked out") }}
	out := Engine{}.Replace(context.Background(), r, ed, &counter{})
	if out.Status != engine.Failure || out.Error != "not checked out" || !maps.Equal(contents(t, r), files) {
		t.Errorf("%+v %q", out, contents(t, r))
	}
	ed = &fakeEditor{}
	Engine{}.Replace(context.Background(), r, ed, &counter{})
	slices.Sort(ed.hooked)
	if !slices.Equal(ed.hooked, []string{"a", "b"}) || contents(t, r)["b"] != "x\n" {
		t.Errorf("%v %q", ed.hooked, contents(t, r))
	}
}

func TestReplaceRange(t *testing.T) {
	r := request(t, nil, engine.Inputs{Search: "grug", Replacement: "a\nb"})
	r.BufRange = &engine.BufRange{File: "f", Lines: []string{"x grug", "y"}, EOL: "\n", StartRow: 2}
	ed := &fakeEditor{}
	out := Engine{}.Replace(context.Background(), r, ed, &counter{})
	if len(ed.ranges) != 1 || !slices.Equal(ed.ranges[0], []string{"x a", "b", "y"}) {
		t.Errorf("%+v %q", out, ed.ranges)
	}
}

func TestSync(t *testing.T) {
	files := map[string]string{"a": "1\r\n2\r\n3", "b": "1\n"}
	r := request(t, files, engine.Inputs{Search: "xx"})
	var c counter
	out := Engine{}.Sync(context.Background(), r, []engine.ChangedFile{
		{File: "a", Lines: []engine.ChangedLine{{Lnum: 1, Text: "one"}, {Lnum: 3, Text: "three"}}},
		{File: "b", Lines: []engine.ChangedLine{{Lnum: 9, Text: "nine"}}},
	}, &fakeEditor{}, &c)
	if out.Status != engine.Failure || !strings.Contains(out.Error, "line 9 in") {
		t.Errorf("%+v", out)
	}
	if got := contents(t, r); got["a"] != "one\r\n2\r\nthree" || got["b"] != "1\n" {
		t.Errorf("%q", got)
	}

	for _, in := range []engine.Inputs{{Search: "xx", Flags: "-U"}, {Search: "xx", Replacement: "a\nb"}} {
		r.Inputs = in
		if out := (Engine{}).Sync(context.Background(), r, nil, &fakeEditor{}, &c); out.Status != engine.Declined {
			t.Errorf("%+v: %+v", in, out)
		}
	}
}

func TestSyncRange(t *testing.T) {
	r := request(t, nil, engine.Inputs{Search: "xx"})
	r.BufRange = &engine.BufRange{File: "f", Lines: []string{"a", "b"}, EOL: "\n", StartRow: 4}
	ed := &fakeEditor{}
	Engine{}.Sync(context.Background(), r, []engine.ChangedFile{{File: "f", Lines: []engine.ChangedLine{{Lnum: 5, Text: "B"}}}}, ed, &counter{})
	if len(ed.ranges) != 1 || !slices.Equal(ed.ranges[0], []string{"a", "B"}) {
		t.Errorf("%q", ed.ranges)
	}
}

func TestCanceled(t *testing.T) {
	files := map[string]string{"a": "grug\n"}
	r := request(t, files, engine.Inputs{Search: "grug", Replacement: "x"})
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	Engine{}.Search(ctx, r, nil, func([]string) {}, func(engine.Results) {})
	Engine{}.Replace(ctx, r, &fakeEditor{}, &counter{})
	if got := contents(t, r); !maps.Equal(got, files) {
		t.Errorf("files changed: %q", got)
	}
}
