package e2e

import (
	"fmt"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"
)

const (
	esc = "\x1b"
	bs  = "\x7f"
)

var sample = map[string]string{
	"a.txt":   "hello foo\nbar\nfoo foo end\n",
	"b c.txt": "x\nfoo\n",
}

const oneFile = "one foo\ntwo\nthree foo\nfour\nfive foo\n"

func TestSearch(t *testing.T) {
	both(t, config{files: sample}, func(t *testing.T, e *editor) {
		e.keys("fo")
		e.see("4 matches in 2 files")
		e.keys("o en")
		e.see("1 matches in 1 files")
		e.see("  3 foo foo end")
		e.see("[1]")
		e.keys(bs, bs, bs, "x")
		e.see("no matches")
		e.keys("(")
		e.see("unclosed group")
	})
}

func TestSearchMultipleLines(t *testing.T) {
	both(t, config{files: map[string]string{"a.txt": oneFile}}, func(t *testing.T, e *editor) {
		e.keys("foo\ntwo", esc, "jjj", "i--multiline", esc)
		e.inputs("foo\ntwo", "", "", "--multiline", "")
		e.see("1 matches in 1 files")
		e.see("  1 one foo")
		e.see("  2 two")
	})
}

func TestReplace(t *testing.T) {
	both(t, config{files: sample, open: ":edit a.txt\n:GrugFar\n"}, func(t *testing.T, e *editor) {
		e.keys("foo", esc, "jibar$0", esc)
		e.see("hello barfoo")
		e.keys(",r")
		e.file("a.txt", "hello barfoo\nbar\nbarfoo barfoo end\n")
		e.file("b c.txt", "x\nbarfoo\n")
		e.see("replace completed")
		// The buffer of the file has the new text too.
		e.is("getbufline('a.txt', 1)", []string{"hello barfoo"})
		e.is("&modifiable", 1)
		e.is("readfile(g:grug_far.history.historyDir . '/history')[2:4]",
			[]string{"Engine: ripgrep", "Search: foo", "Replace: bar$0"})
	})
}

func TestReplaceWithNothing(t *testing.T) {
	both(t, config{files: sample}, func(t *testing.T, e *editor) {
		e.keys("foo", esc)
		e.see("4 matches")
		e.keys(",r")
		e.see("Replace matches with empty string?")
		e.keys("c")
		e.see("canceled!")
		if got := e.read("a.txt"); got != sample["a.txt"] {
			t.Fatalf("a.txt was changed: %q", got)
		}
		e.keys(",r")
		e.see("Replace matches with empty string?")
		e.keys("y")
		e.file("a.txt", "hello \nbar\n  end\n")
	})
}

func TestSyncAll(t *testing.T) {
	both(t, config{files: map[string]string{"a.txt": oneFile}}, func(t *testing.T, e *editor) {
		e.keys("foo", esc)
		e.see("3 matches")
		// Lines 6 to 9 are the file and its matches.
		e.keys("7GA more", esc)
		e.keys("8Gccnew", esc)
		e.keys("9GA not this", esc, "dd")
		e.keys(",s")
		e.file("a.txt", "one foo more\ntwo\nnew\nfour\nfive foo\n")
		e.see("synced changes!")
		// There is nothing left to do.
		e.keys(",s")
		e.see("no changes to sync!")
	})
}

func TestSyncAfterUndo(t *testing.T) {
	both(t, config{files: map[string]string{"a.txt": oneFile}}, func(t *testing.T, e *editor) {
		e.keys("foo", esc)
		e.see("3 matches")
		e.keys("8GA more", esc, "dd", "u")
		e.see("  3 three foo more")
		e.keys(",s")
		e.file("a.txt", "one foo\ntwo\nthree foo more\nfour\nfive foo\n")
	})
}

func TestSyncReplacement(t *testing.T) {
	both(t, config{files: map[string]string{"a.txt": oneFile}}, func(t *testing.T, e *editor) {
		e.keys("foo", esc, "jibar", esc)
		e.see("five bar")
		// Without the change of line 3.
		e.keys(":g/three/delete\n", ",s")
		e.file("a.txt", "one bar\ntwo\nthree foo\nfour\nfive bar\n")
	})
}

func TestSyncLineAndFile(t *testing.T) {
	both(t, config{files: sample}, func(t *testing.T, e *editor) {
		e.keys("foo", esc, "jibar", esc)
		e.see("hello bar")
		e.keys(":call search('hello bar')\n", ",l")
		e.file("a.txt", "hello bar\nbar\nfoo foo end\n")
		e.keys(":call search('^b c')\n", ",v")
		e.file("b c.txt", "x\nbar\n")
		e.file("a.txt", "hello bar\nbar\nfoo foo end\n")
	})
}

func TestApply(t *testing.T) {
	both(t, config{files: map[string]string{"a.txt": oneFile}}, func(t *testing.T, e *editor) {
		e.keys("foo", esc, "jibar", esc)
		e.see("five bar")
		e.keys(":call search('one bar')\n", ",j")
		e.file("a.txt", "one bar\ntwo\nthree foo\nfour\nfive foo\n")
		e.is("getline(6, '$')", []string{"a.txt", "three foo", "three bar", " ", "five foo", "five bar"})
		// The cursor is on the next change, and its file is open.
		e.is("getline('.')", "three foo")
		e.is("bufwinnr('a.txt') > 0", 1)
		e.keys(",j")
		e.file("a.txt", "one bar\ntwo\nthree bar\nfour\nfive foo\n")
		e.is("getline(6, '$')", []string{"a.txt", "five foo", "five bar"})
		e.keys(",j")
		e.file("a.txt", "one bar\ntwo\nthree bar\nfour\nfive bar\n")
		e.is("getline(6, '$')", []string{""})
		e.see("Paths:")
	})
}

func TestSyncNext(t *testing.T) {
	both(t, config{files: map[string]string{"a.txt": oneFile}}, func(t *testing.T, e *editor) {
		e.keys("foo", esc, "jibar", esc)
		e.see("five bar")
		e.keys(":call search('five bar')\n", ",p")
		e.file("a.txt", "one foo\ntwo\nthree foo\nfour\nfive bar\n")
		e.is("getline('.')", "three bar")
	})
}

// The inputs keep apart whatever is done to their text.
func TestInputs(t *testing.T) {
	both(t, config{files: sample}, func(t *testing.T, e *editor) {
		e.keys("foo", esc, "yy", "jp")
		e.inputs("foo", "foo", "", "", "")
		e.keys("p")
		e.inputs("foo", "foo\nfoo", "", "", "")
		e.keys("dd", "kdd")
		e.inputs("foo", "", "", "", "")
		e.keys("jP")
		e.inputs("foo", "", "foo", "", "")
		e.keys("u")
		e.inputs("foo", "", "", "", "")
		e.keys("ggdd")
		e.inputs("", "", "", "", "")
		e.keys("u")
		e.inputs("foo", "", "", "", "")
		e.keys("ggobar", esc)
		e.inputs("foo\nbar", "", "", "", "")
		e.keys("ggOtop", esc)
		e.inputs("top\nfoo\nbar", "", "", "", "")
		e.keys("ggdGu")
		e.inputs("top\nfoo\nbar", "", "", "", "")
		e.keys("ggdG")
		e.inputs("", "", "", "", "")
		e.see("Paths:")
		e.is("line('$')", 6)
	})
}

func TestInputsInsert(t *testing.T) {
	both(t, config{files: sample}, func(t *testing.T, e *editor) {
		e.keys("foo", esc, "jia", esc, "0i", bs, bs, "\x17", "\x15", "b\nc", esc)
		e.inputs("foo", "b\nca", "", "", "")
		// A line break at the start of an input.
		e.keys("jIx", esc, "0i\n", esc)
		e.inputs("foo", "b\nca", "x", "", "")
		e.keys("k0i\n", esc)
		e.inputs("foo", "b\nca", "x", "", "")
		e.keys("ggA\x1b[3~", esc)
		e.inputs("foo", "b\nca", "x", "", "")
	})
}

func TestInputsVisualPaste(t *testing.T) {
	both(t, config{files: sample}, func(t *testing.T, e *editor) {
		e.keys("foo\nbar", esc, "ggyyjVp")
		e.inputs("foo\nfoo", "", "", "", "")
		e.keys(":let @a = \"x\\ny\\n\"\n", "ggVj\"ap")
		e.inputs("x\ny", "", "", "", "")
	})
}

// A mapping of the user for a key the plugin maps is used.
func TestInputsUserMapping(t *testing.T) {
	c := config{files: sample, vimrc: strings.Join([]string{
		"nnoremap p p:let g:pasted = get(g:, 'pasted', 0) + 1<CR>",
		"inoremap <expr> <BS> Bs()",
		"function! Bs()",
		"  let g:erased = get(g:, 'erased', 0) + 1",
		"  return \"\\<BS>\"",
		"endfunction",
	}, "\n")}
	both(t, c, func(t *testing.T, e *editor) {
		e.keys("foox", bs, esc, "yyjp")
		e.inputs("foo", "foo", "", "", "")
		e.is("[g:pasted, g:erased]", []int{1, 1})
	})
}

func TestNextInput(t *testing.T) {
	both(t, config{files: sample}, func(t *testing.T, e *editor) {
		e.keys(esc, "\t\tifilter", esc, "\t\t\tisearch", esc, "\x1b[Zipath", esc)
		e.inputs("search", "", "filter", "", "path")
	})
}

func TestPathsAndFlags(t *testing.T) {
	both(t, config{files: map[string]string{"a.txt": "foo\n", "d e/b.txt": "foo\n", "d e/c.md": "foo\nFOO\n"}}, func(t *testing.T, e *editor) {
		e.keys("foo", esc, "3jA-i", esc)
		e.see("4 matches in 3 files")
		e.keys("jAd\\ e", esc)
		e.see("3 matches in 2 files")
		e.keys("2kA*.md", esc)
		e.see("2 matches in 1 files")
		e.see("d e/c.md")
	})
}

func TestGoto(t *testing.T) {
	both(t, config{files: sample}, func(t *testing.T, e *editor) {
		e.keys("foo", esc, "3jA--sort=path", esc)
		e.idle()
		e.keys("3\n")
		e.is("[bufname(), line('.'), col('.'), &buftype]", []any{"b c.txt", 2, 1, ""})
		e.keys(":wincmd p\n", ":call search('hello')\n", "\n")
		e.is("[bufname(), line('.'), col('.')]", []any{"a.txt", 1, 7})
	})
}

func TestOpen(t *testing.T) {
	both(t, config{files: map[string]string{"a.vim": "let a = 1\n", "b.vim": "\nlet a = 2\n"}}, func(t *testing.T, e *editor) {
		e.keys("let", esc, "3jA--sort=path", esc)
		e.idle()
		e.keys("6G", "\x1b[B")
		e.is("[bufname(winbufnr(1)), getbufvar('a.vim', '&buftype'), getbufvar('a.vim', '&syntax'), line('.')]",
			[]any{"a.vim", "nofile", "vim", 7})
		// The one before goes away, as nobody went there.
		e.keys("\x1b[B")
		e.is("[bufname(winbufnr(1)), line('.', win_getid(1)), bufexists('a.vim'), &filetype]", []any{"b.vim", 2, 0, "grug-far"})
		// It becomes that of the file when its window is entered.
		e.keys(":1wincmd w\n")
		e.is("[bufname(), &buftype, &filetype, line('.'), &modified]", []any{"b.vim", "", "vim", 2, 0})
	})
}

func TestQuickfix(t *testing.T) {
	both(t, config{files: map[string]string{"a.txt": oneFile}}, func(t *testing.T, e *editor) {
		e.keys("foo", esc)
		e.see("3 matches")
		e.keys("8Gdd", ",q")
		e.is("map(getqflist(), {_, v -> [bufname(v.bufnr), v.lnum, v.col, v.text]})",
			[]any{[]any{"a.txt", 1, 5, "one foo"}, []any{"a.txt", 5, 6, "five foo"}})
		e.is("getqflist({'title': 1}).title", "Grug FAR results for: foo")
	})
}

func TestPreview(t *testing.T) {
	both(t, config{files: map[string]string{"a.txt": strings.Repeat("line\n", 50) + "needle\nafter\n"}}, func(t *testing.T, e *editor) {
		e.keys("needle", esc)
		e.see("1 matches")
		e.keys("7G", ",i")
		e.see("after")
		if e.nvim {
			e.keys(":q\n")
		} else {
			e.keys("q")
		}
		e.notSee("after")
	})
}

func TestHelp(t *testing.T) {
	both(t, config{files: sample}, func(t *testing.T, e *editor) {
		e.keys(esc, "g?")
		e.see("Actions:")
		e.see("Sync current result line text")
		e.is("getbufvar(has('nvim') ? bufnr() : winbufnr(popup_list()[0]), '&filetype')", "grug-far-help")
		e.keys("q")
		e.notSee("Actions:")
		e.is("&filetype", "grug-far")
	})
}

func TestHistory(t *testing.T) {
	both(t, config{files: sample}, func(t *testing.T, e *editor) {
		e.keys("foo\nbar", esc, "jjA*.txt", esc, ",a")
		e.see("added current search to history!")
		e.keys(":call grug_far#do(0, 'update_input_values', {'values': {'search': 'end'}, 'clear': 1})\n", ",a")
		e.see("1 matches")
		e.keys(",t")
		e.see("Pick Entry")
		e.is("getline(1, '$')", []string{
			"", "", "Engine: ripgrep", "Search: end", "Replace: ", "Files Filter: ", "Flags: ", "Paths: ",
			"", "", "Engine: ripgrep", "Search: foo", "| bar", "Replace: ", "Files Filter: *.txt", "Flags: ", "Paths: ", "",
		})
		e.keys(":call search('| bar')\n", "\n")
		e.notSee("Pick Entry")
		e.inputs("foo\nbar", "", "*.txt", "", "")
	})
}

// The search is in the history when the editor quits, and it quits at once.
func TestHistoryOnQuit(t *testing.T) {
	both(t, config{files: sample}, func(t *testing.T, e *editor) {
		e.keys("foo", esc)
		e.see("4 matches")
		e.keys(":qall!\n")
		e.wait("the history", func() bool {
			b, _ := os.ReadFile(filepath.Join(e.aux, "history", "history"))
			return strings.Contains(string(b), "\nSearch: foo\n")
		})
		e.wait("the end of the editor", func() bool { return !strings.Contains(e.tmux("list-sessions"), "windows") })
	})
}

func TestVisualSelection(t *testing.T) {
	both(t, config{files: map[string]string{"a.txt": "a.b (x)\na-b (x)\n"}, open: ":edit a.txt\nWvE:GrugFar\n"}, func(t *testing.T, e *editor) {
		e.keys(esc)
		e.inputs("(x)", "", "", "--fixed-strings", "")
		e.see("2 matches")
	})
}

func TestVisualMapping(t *testing.T) {
	c := config{
		files: map[string]string{"a.txt": "ab\ncd\nab\n"},
		vimrc: "xnoremap <C-g> <Cmd>call grug_far#open()<CR>",
		open:  ":edit a.txt\nVj\x07",
	}
	both(t, c, func(t *testing.T, e *editor) {
		e.keys(esc)
		e.inputs("ab\ncd", "", "", "--fixed-strings --multiline", "")
		e.see("1 matches")
		e.is("getreg('z')", "")
	})
}

func TestWithin(t *testing.T) {
	c := config{files: map[string]string{"a.txt": oneFile}, open: ":edit a.txt\njVj:GrugFarWithin\n"}
	both(t, c, func(t *testing.T, e *editor) {
		e.keys("wo|oo", esc)
		e.inputs("wo|oo", "", "", "", "buffer-range=a.txt:2:0-3:-1")
		e.see("2 matches in 1 files")
		e.keys("jiX", esc)
		e.see("three fX")
		e.keys(",r")
		e.is("getbufline('a.txt', 1, '$')", []string{"one foo", "tX", "three fX", "four", "five foo"})
		// The buffer is not written.
		if got := e.read("a.txt"); got != oneFile {
			t.Errorf("a.txt is %q", got)
		}
	})
}

func TestWithinChars(t *testing.T) {
	c := config{files: map[string]string{"a.txt": "foo foo foo\n"}, open: ":edit a.txt\nwve:GrugFarWithin\n"}
	both(t, c, func(t *testing.T, e *editor) {
		e.keys("foo", esc, "jibar", esc)
		e.inputs("foo", "bar", "", "", "buffer-range=a.txt:1:4-1:7")
		e.see("1 matches")
		e.keys(":call search('^bar$')\n", "Abie", esc, ",l")
		e.is("getbufline('a.txt', 1, '$')", []string{"foo barbie foo"})
	})
}

func TestInterpreter(t *testing.T) {
	both(t, config{files: sample}, func(t *testing.T, e *editor) {
		e.keys("foo", esc, ",x")
		e.see("Replace [vimscript]:")
		e.keys("jireturn toupper(match) .. len(match)", esc)
		e.see("hello FOO3")
		e.keys("Areturn (", esc)
		e.see("Replace [vimscript]:")
		e.see("E488")
		e.keys("ccif match ==# 'foo'\nreturn 'x'\nendif", esc)
		e.see("hello x")
		e.keys(",r")
		e.file("a.txt", "hello x\nbar\nx x end\n")
	})
}

func TestHooks(t *testing.T) {
	c := config{files: sample, vimrc: strings.Join([]string{
		"let g:grug_far.instanceName = 'mine'",
		"function! Before(done, file)",
		"  let g:edited = add(get(g:, 'edited', []), a:file.path)",
		"  if get(g:, 'refuse', 0)",
		"    call a:done('error', 'not this one')",
		"    return",
		"  endif",
		"  return grug_far#spawn_cmd_async(['cp', a:file.path, a:file.path . '.orig'], a:done)",
		"endfunction",
		"let g:grug_far.hooks = {'on_before_edit_file': function('Before'), 'on_after_replace_all': {name -> execute('let g:after = name')}}",
	}, "\n")}
	both(t, c, func(t *testing.T, e *editor) {
		e.keys("foo", esc, "jibar", esc, "jiba*.txt", esc, "ccb*.txt", esc)
		e.see("1 matches in 1 files")
		e.keys(":let refuse = 1\n", ",r")
		e.see("not this one")
		if got := e.read("b c.txt"); got != sample["b c.txt"] {
			t.Fatalf("the file was changed: %q", got)
		}
		e.keys(":let refuse = 0\n", ",r")
		e.file("b c.txt", "x\nbar\n")
		e.file("b c.txt.orig", "x\nfoo\n")
		e.is("g:after", "mine")
	})
}

func TestInstances(t *testing.T) {
	both(t, config{files: sample, open: "-"}, func(t *testing.T, e *editor) {
		opts := "{'instanceName': 'one', 'startInInsertMode': 0, 'prefills': {'search': 'foo'}}"
		e.is("grug_far#has_instance('one')", 0)
		e.keys(":call grug_far#toggle_instance(" + opts + ")\n")
		e.see("4 matches")
		e.is("[grug_far#has_instance('one'), grug_far#is_instance_open('one')]", []int{1, 1})
		e.keys(":call grug_far#toggle_instance(" + opts + ")\n")
		e.notSee("4 matches")
		e.is("[grug_far#has_instance('one'), grug_far#is_instance_open('one')]", []int{1, 0})
		e.keys(":call grug_far#toggle_instance(" + opts + ")\n")
		e.see("4 matches")
		e.is("grug_far#get_status_info('one').stats", map[string]int{"matches": 4, "files": 2})
		e.is("grug_far#do('one', 'toggle_flags', {'flags': ['--hidden', '-i']})", []int{1, 1})
		e.inputs("foo", "", "", "--hidden -i", "")
		e.is("grug_far#do('one', 'toggle_flags', {'flags': ['--hidden']})", []int{0})
		e.inputs("foo", "", "", "-i", "")
		e.keys(":call grug_far#kill_instance('one')\n")
		e.notSee("Search:")
		e.is("[grug_far#has_instance('one'), winnr('$'), len(getbufinfo())]", []int{0, 1, 1})
	})
}

func TestClose(t *testing.T) {
	both(t, config{files: sample}, func(t *testing.T, e *editor) {
		e.keys("foo", esc)
		e.see("4 matches")
		e.keys(",c")
		e.notSee("Search:")
		e.is("winnr('$')", 1)
		// The number is free again.
		e.keys(":GrugFar\n")
		e.see("Grug FAR - 1")
		e.keys(esc, ":bdelete\n")
		e.notSee("Search:")
		e.keys(":GrugFar\n", "foo")
		e.see("4 matches")
	})
}

func many(t *testing.T, files, lines int) map[string]string {
	t.Helper()
	m := map[string]string{}
	for i := range files {
		m[fmt.Sprintf("d/%03d.txt", i)] = strings.Repeat("some text to find here\n", lines)
	}
	return m
}

func TestTooManyMatches(t *testing.T) {
	both(t, config{files: many(t, 100, 100)}, func(t *testing.T, e *editor) {
		e.keys("find")
		e.see("exceeded 2000 matches, aborting early!")
		// A new search replaces all of them.
		e.keys("er")
		e.see("no matches")
	})
}

// A search is stopped by a new one, by an abort and by closing the buffer.
func TestStopSearch(t *testing.T) {
	c := config{files: many(t, 400, 500), vimrc: "let g:grug_far.maxSearchMatches = 0"}
	both(t, c, func(t *testing.T, e *editor) {
		e.keys("text", esc)
		e.see("matches in")
		e.keys(",b")
		e.see("search aborted!")
		time.Sleep(200 * time.Millisecond)
		n := e.eval("line('$')")
		time.Sleep(300 * time.Millisecond)
		if again := e.eval("line('$')"); again != n {
			t.Errorf("results are still added: %s lines, then %s", n, again)
		}
		e.keys(",f")
		e.see("matches in")
		e.keys(",c")
		e.notSee("Search:")
		e.is("winnr('$')", 1)
	})
}

func TestFold(t *testing.T) {
	both(t, config{files: map[string]string{"a.txt": oneFile}}, func(t *testing.T, e *editor) {
		e.keys("foo", esc)
		e.see("3 matches")
		e.is("map(range(1, 9), 'foldlevel(v:val)')", []int{0, 0, 0, 0, 0, 0, 1, 1, 1})
		e.keys("7Gzc")
		e.see("3 matching lines: one foo")
	})
}

func TestShowCommand(t *testing.T) {
	both(t, config{files: sample}, func(t *testing.T, e *editor) {
		e.keys("foo", esc, ",w")
		e.see("Search Command:")
		e.see("--regexp=foo")
		e.see("hello foo")
	})
}

func TestUnsupported(t *testing.T) {
	both(t, config{files: sample, open: "-"}, func(t *testing.T, e *editor) {
		e.keys(":GrugFar astgrep\n")
		e.see(`engine "astgrep" is not supported yet`)
	})
}

func TestCompactInputs(t *testing.T) {
	both(t, config{files: sample, vimrc: "let g:grug_far.showCompactInputs = v:true"}, func(t *testing.T, e *editor) {
		e.see("Replace: e.g. bar")
		e.keys("foo", esc)
		e.see("4 matches")
		e.notSee("Search:")
	})
}
