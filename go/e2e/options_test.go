package e2e

import (
	"os/exec"
	"strings"
	"testing"
	"time"
)

// open opens an instance named "x" with the options, in Normal mode.
func open(e *editor, options string) {
	e.t.Helper()
	e.keys(":call grug_far#open({'instanceName': 'x', 'startInInsertMode': 0, " + options + "})\n")
	e.see("───")
	e.idle()
}

// kill closes that instance.
func kill(e *editor) {
	e.t.Helper()
	e.keys(":silent! only\n", ":call grug_far#kill_instance('x')\n")
	e.notSee("───")
}

// Pasting whole lines and parts of lines anywhere in an input.
func TestPaste(t *testing.T) {
	both(t, config{files: sample, open: "-"}, func(t *testing.T, e *editor) {
		for _, c := range []struct{ name, before, keys, after string }{
			{"p, empty input", "", "p", "N"},
			{"P, empty input", "", "P", "N"},
			{"p, last line", "a", "p", "a\nN"},
			{"P, last line", "a", "P", "N\na"},
			{"p, first of two lines", "a\nb", "p", "a\nN\nb"},
			{"P, first of two lines", "a\nb", "P", "N\na\nb"},
			{"p, second of two lines", "a\nb", "jp", "a\nb\nN"},
			{"p, middle", "a\nb\nc", "jp", "a\nb\nN\nc"},
			{"P, middle", "a\nb\nc", "jP", "a\nN\nb\nc"},
			{"2p", "a", "2p", "a\nN\nN"},
			{"p, two lines", "", ":let @\" = \"N\\nM\\n\"\n3Gp", "N\nM"},
			{"Vp, empty input", "", "Vp", "N"},
			{"VP, empty input", "", "VP", "N"},
			{"Vp, one line", "a", "Vp", "N"},
			{"Vp, last line", "a\nb", "jVp", "a\nN"},
			{"VP, last line", "a\nb", "jVP", "a\nN"},
			{"p, part of a line", "a", ":let @\" = 'N'\n3Gp", "aN"},
			{"o, empty input", "", "oN" + esc, "\nN"},
			{"o, last line", "a", "oN" + esc, "a\nN"},
			{"A and a line break", "a", "A\nN" + esc, "a\nN"},
		} {
			fill := "{'search': '', 'replacement': 'r', 'filesFilter': \"" + strings.ReplaceAll(c.before, "\n", "\\n") + "\", 'flags': 'f'}"
			open(e, "'prefills': "+fill)
			e.keys(":let @\" = \"N\\n\"\n", "3G", c.keys)
			if e.eval("grug_far#inputs#value(grug_far#session#find('x'), 'filesFilter')") != "\""+strings.ReplaceAll(strings.TrimSpace(c.after), "\n", "\\n")+"\"" {
				t.Errorf("%s:", c.name)
			}
			e.inputs("", "r", strings.TrimSpace(c.after), "f", "")
			kill(e)
		}
	})
}

func TestPathProviders(t *testing.T) {
	files := map[string]string{"a.txt": "foo\n", "b.txt": "foo\n", "c.txt": "foo\n", "d.txt": "foo\n"}
	both(t, config{files: files, open: ":edit a.txt\n"}, func(t *testing.T, e *editor) {
		e.keys(":edit c.txt\n",
			":call setqflist([{'filename': 'b.txt', 'lnum': 1}, {'filename': 'd.txt', 'lnum': 1}])\n",
			":call setloclist(0, [{'filename': 'b.txt', 'lnum': 1}])\n")
		for _, c := range []struct{ provider, want string }{
			{"<buflist>", "a.txt c.txt"},
			{"<buflist-cwd>", "a.txt c.txt"},
			{"<qflist>", "b.txt d.txt"},
			{"<loclist>", "b.txt"},
			{"<loclist> a.txt", "a.txt b.txt"},
			{"<mine>", "d.txt"},
		} {
			open(e, "'pathProviders': {'mine': {_ -> ['d.txt']}}, 'prefills': {'search': 'foo', 'flags': '--sort=path', 'paths': '"+c.provider+"'}")
			e.is("join(filter(getline(6, '$'), {_, v -> v =~# 'txt'}))", c.want)
			kill(e)
		}
	})
}

func TestPreferredLocation(t *testing.T) {
	both(t, config{files: map[string]string{"a.txt": "foo\n"}, open: "-"}, func(t *testing.T, e *editor) {
		for _, where := range []string{"left", "right", "above", "below", "prev"} {
			// With no other window: "prev" is that of before.
			command := "tabnew"
			layout := map[string]string{
				"left": `["row",["a.txt","G"]]`, "right": `["row",["G","a.txt"]]`,
				"above": `["col",["a.txt","G"]]`, "below": `["col",["G","a.txt"]]`,
				"prev": `["row",["a.txt","G"]]`,
			}[where]
			if where == "prev" {
				command = "rightbelow vsplit"
			}
			open(e, "'windowCreationCommand': '"+command+"', 'openTargetWindow': {'preferredLocation': '"+where+"'}, 'prefills': {'search': 'foo'}")
			e.keys("7G,o")
			show := `substitute(json_encode([winlayout()[0], map(copy(winlayout()[1]), 'bufname(winbufnr(v:val[1]))')]), 'Grug FAR[^"]*', 'G', '')`
			e.is("substitute("+show+", ' ', '', 'g')", layout)
			// The same window again, and the cursor stays.
			e.keys(",o")
			e.is("[winnr('$'), &filetype]", []any{2, "grug-far"})
			e.keys("\n")
			e.is("[winnr('$'), bufname(), &buftype]", []any{2, "a.txt", ""})
			e.keys(":silent! tabonly | only\n", ":call grug_far#kill_instance('x')\n", ":enew | silent! bwipeout! a.txt\n")
		}
	})
}

func TestExcludedTarget(t *testing.T) {
	both(t, config{files: map[string]string{"a.txt": "foo\n"}, open: ":setfiletype tree\n"}, func(t *testing.T, e *editor) {
		for _, exclude := range []string{"['tree']", "[{win -> getbufvar(winbufnr(win), '&filetype') ==# 'tree'}]"} {
			open(e, "'windowCreationCommand': 'rightbelow vsplit', 'openTargetWindow': {'exclude': "+exclude+"}, 'prefills': {'search': 'foo'}")
			e.keys("7G,o")
			e.is("[winnr('$'), getbufvar(winbufnr(1), '&filetype'), bufname(winbufnr(2))]", []any{3, "tree", "a.txt"})
			e.keys(":3wincmd w | only | silent! bwipeout a.txt\n", ":call grug_far#kill_instance('x')\n", ":setlocal filetype=tree\n")
		}
	})
}

func TestVisualSelectionUsage(t *testing.T) {
	c := config{
		files: map[string]string{"a.txt": "ab cd\nef gh\n"},
		vimrc: "xnoremap <C-g> <Cmd>call grug_far#open({'visualSelectionUsage': g:usage, 'instanceName': 'x', 'startInInsertMode': 0})<CR>",
		open:  ":edit a.txt\n",
	}
	both(t, c, func(t *testing.T, e *editor) {
		for _, c := range []struct {
			usage, keys string
			want        []string
		}{
			{"auto-detect", "gg0Vj", []string{"", "", "", "", "buffer-range=a.txt:1:0-2:-1"}},
			{"auto-detect", "gg0wvl", []string{"cd", "", "", "--fixed-strings", ""}},
			{"auto-detect", "gg0\x16j", []string{"", "", "", "", ""}},
			{"prefill-search", "gg0l\x16jl", []string{"b \nf ", "", "", "--fixed-strings --multiline", ""}},
			{"ignore", "ggV", []string{"", "", "", "", ""}},
			{"operate-within-range", "gg0wvj", []string{"", "", "", "", "buffer-range=a.txt:1:3-2:4"}},
		} {
			e.keys(":let usage = '"+c.usage+"'\n", c.keys+"\x07")
			e.see("───")
			e.inputs(c.want...)
			kill(e)
		}
	})
}

func TestBadRange(t *testing.T) {
	both(t, config{files: sample, open: "-"}, func(t *testing.T, e *editor) {
		open(e, "'prefills': {'search': 'foo', 'paths': 'buffer-range=a.txt'}")
		e.see("Invalid buffer range provided! Format is")
		kill(e)
		open(e, "'prefills': {'search': 'foo', 'paths': 'buffer-range=none.txt:1:0-2:0'}")
		e.see("No buffer exists for the given file name.")
	})
}

func TestDisplayOptions(t *testing.T) {
	both(t, config{files: sample, open: "-"}, func(t *testing.T, e *editor) {
		for _, c := range []struct{ options, see, notSee string }{
			{"'helpLine': {'enabled': 0}", "Search:", "Sync All"},
			{"'showStatusInfo': 0", "hello foo", "4 matches"},
			{"'showEngineInfo': 0", "4 matches", "ripgrep"},
			{"'staticTitle': 'My search'", "My search", "Grug FAR"},
			{"'keymaps': {'replace': {'n': ''}, 'syncLocations': '<C-s>'}", "Sync All <C-s>", "| Replace"},
			{"'resultLocation': {'showNumberLabel': 0}", "1 hello foo", "[1]"},
			{"'resultLocation': {'numberLabelFormat': '#%d', 'numberLabelPosition': 'eol'}", "#3", "[1]"},
			{"'lineNumberLabel': {p, _ -> [['L' . get(p, 'line_number', '?') . ':', 'Title']]}", "L1:hello foo", "  1 hello"},
			{"'engines': {'ripgrep': {'placeholders': {'enabled': 0}}}", "Paths:", "e.g."},
			{"'engines': {'ripgrep': {'defaults': {'flags': '--max-count=1'}}}", "--max-count=1", "end"},
			{"'maxLineLength': 7", "hello f ... (very long line, trimmed to 7 chars)", "end"},
			{"'folding': {'foldlevel': 0}", "2 matching lines: hello foo", "foo foo end"},
			{"'icons': {'enabled': 1}", "󰗡", "| Help"},
		} {
			open(e, c.options+", 'prefills': {'search': 'foo'}")
			e.see(c.see)
			if c.notSee != "" && strings.Contains(e.screen(), c.notSee) {
				t.Errorf("%s: %s is shown", c.options, c.notSee)
			}
			kill(e)
		}
	})
}

// A line that is not shown as it is in the file is not written back.
func TestSyncTrimmedLine(t *testing.T) {
	both(t, config{files: map[string]string{"a.txt": "foo 123456\nfoo\n"}, open: "-"}, func(t *testing.T, e *editor) {
		open(e, "'maxLineLength': 6, 'prefills': {'search': 'foo'}")
		e.see("trimmed to 6 chars")
		e.keys(":7,8s/foo/bar/\n", ",s")
		e.file("a.txt", "foo 123456\nbar\n")
	})
}

func TestNormalModeSearch(t *testing.T) {
	both(t, config{files: sample, vimrc: "let g:grug_far.normalModeSearch = 1"}, func(t *testing.T, e *editor) {
		e.see("normal mode search")
		e.keys("foo")
		if strings.Contains(e.screen(), "matches in") {
			t.Error("it searches in Insert mode")
		}
		e.keys(esc)
		e.see("4 matches")
		e.keys("ccend", esc)
		e.see("1 matches")
	})
}

func TestReplaceDiffOff(t *testing.T) {
	both(t, config{files: map[string]string{"a.txt": oneFile}, open: "-"}, func(t *testing.T, e *editor) {
		open(e, "'engines': {'ripgrep': {'showReplaceDiff': 0}}, 'prefills': {'search': 'foo', 'replacement': 'bar'}")
		e.is("getline(6, '$')", []string{"a.txt", "one bar", "three bar", "five bar"})
		e.keys("8GA!", esc, "7Gdd", ",s")
		e.file("a.txt", "one foo\ntwo\nthree bar!\nfour\nfive bar\n")
	})
}

func TestReplaceRefusesFlags(t *testing.T) {
	both(t, config{files: sample, open: "-"}, func(t *testing.T, e *editor) {
		open(e, "'prefills': {'search': 'foo', 'replacement': 'bar', 'flags': '--files'}")
		e.keys(",r")
		e.see("replace failed!")
		if got := e.read("a.txt"); got != sample["a.txt"] {
			t.Errorf("a.txt was changed: %q", got)
		}
	})
}

func TestSyncRefusesMultiline(t *testing.T) {
	both(t, config{files: sample, open: "-"}, func(t *testing.T, e *editor) {
		open(e, "'prefills': {'search': 'foo', 'flags': '--multiline'}")
		e.keys(":7s/foo/bar/\n", ",s")
		e.see("sync disabled for multiline search/replace!")
		e.is("&modifiable", 1)
	})
}

// A sync that the hook refuses, and one that never ends.
func TestAbortEdit(t *testing.T) {
	c := config{files: map[string]string{"a.txt": oneFile}, vimrc: strings.Join([]string{
		"let g:done = 0",
		"function! Before(done, file)",
		"  let g:Done = a:done",
		"  return {-> execute('let g:stopped = 1')}",
		"endfunction",
		"let g:grug_far.hooks = {'on_before_edit_file': function('Before')}",
	}, "\n")}
	both(t, c, func(t *testing.T, e *editor) {
		e.keys("foo", esc, "jibar", esc)
		e.see("five bar")
		e.keys(",r")
		e.see("running on before edit file hook")
		e.is("&modifiable", 0)
		e.keys(",s")
		e.see("replace in progress")
		e.keys(",b")
		e.see("replace aborted!")
		e.is("[&modifiable, g:stopped]", []int{1, 1})
		// It is too late for the hook.
		e.keys(":call g:Done('success')\n")
		e.keys(",s")
		e.see("running on before edit file hook")
		e.keys(":call g:Done('error', 'no way')\n")
		e.see("no way")
		e.see("sync failed!")
		e.keys(",f")
		e.see("five bar")
		e.keys(",r")
		e.see("running on before edit file hook")
		e.keys(",c")
		e.see("replace task will be aborted")
		e.keys("c")
		e.see("Search:")
		e.keys(",c")
		e.see("replace task will be aborted")
		e.keys("y")
		e.notSee("Search:")
		if got := e.read("a.txt"); got != oneFile {
			t.Errorf("a.txt was changed: %q", got)
		}
	})
}

func TestInterpreterInRange(t *testing.T) {
	c := config{files: map[string]string{"a.txt": oneFile}, open: ":edit a.txt\n:2,3GrugFarWithin\n"}
	both(t, c, func(t *testing.T, e *editor) {
		e.keys("t(..)", esc, ",x", "jireturn '<' .. match .. '>'", esc)
		e.see("<two>")
		e.see("<thr>ee foo")
		e.keys(",r")
		e.is("getbufline('a.txt', 1, '$')", []string{"one foo", "<two>", "<thr>ee foo", "four", "five foo"})
	})
}

func TestHistoryAuto(t *testing.T) {
	both(t, config{files: sample, open: "-"}, func(t *testing.T, e *editor) {
		e.is("grug_far#get_last_history_entry()", nil)
		open(e, "'replacementInterpreter': 'vimscript', 'prefills': {'search': 'foo', 'replacement': 'return 1'}")
		e.keys(",s")
		e.file("a.txt", "hello 1\nbar\n1 1 end\n")
		kill(e)
		open(e, "'prefills': {'search': 'hello'}")
		e.keys(",t")
		e.see("Pick Entry")
		// What was last is not added twice, though it was synced and closed.
		e.is("len(filter(getline(1, '$'), {_, v -> v =~# '^Engine'}))", 1)
		e.is("grug_far#get_last_history_entry()", map[string]any{
			"engine": "ripgrep", "interpreter": "vimscript",
			"inputs": map[string]string{"search": "foo", "replacement": "return 1", "filesFilter": "", "flags": "", "paths": ""},
		})
		e.keys(":q\n")
		e.is("&filetype", "grug-far")
		e.keys(",t", "\n")
		e.inputs("foo", "return 1", "", "", "")
		e.see("Replace [vimscript]:")
	})
}

func TestSpecialFileNames(t *testing.T) {
	name := "x[1] {a,b} %#$HOME'.txt"
	both(t, config{files: map[string]string{name: "\nfoo\n", "x1.txt": "\n"}, open: ":edit x1.txt\n:GrugFar\n"}, func(t *testing.T, e *editor) {
		e.keys("foo", esc)
		e.see("1 matches")
		e.keys("7G,o")
		e.is("[bufname(winbufnr(1)), line('.', win_getid(1))]", []any{name, 2})
		e.keys("\n")
		e.is("[bufname(), line('.')]", []any{name, 2})
		e.keys(":bwipeout!\n", ":call win_gotoid(bufwinid(grug_far#session#find(v:null).buf))\n", "7G\n")
		e.is("[bufname(), line('.')]", []any{name, 2})
	})
}

func TestGotoInputs(t *testing.T) {
	both(t, config{files: sample}, func(t *testing.T, e *editor) {
		e.keys(esc)
		e.keys(":call grug_far#do(0, 'goto_input', {'name': 'flags'})\n")
		e.is("line('.')", 4)
		e.keys(":call grug_far#do(0, 'goto_first_input')\n")
		e.is("line('.')", 1)
		e.keys(":call grug_far#do(0, 'nothing')\n")
		e.see("unknown action: nothing")
	})
}

func TestHealth(t *testing.T) {
	both(t, config{open: "-"}, func(t *testing.T, e *editor) {
		e.keys(":call grug_far#health()\n")
		e.see("ripgrep (rg): ripgrep")
		if strings.Contains(e.screen(), "MISSING") {
			t.Error("something is missing")
		}
	})
}

// With 'backspace' as the user likes it outside of the buffer.
func TestBackspaceEol(t *testing.T) {
	both(t, config{files: sample, vimrc: "let g:grug_far.backspaceEol = 0"}, func(t *testing.T, e *editor) {
		e.keys("a\nb", bs, bs, bs, esc)
		e.inputs("a\n", "", "", "", "")
		e.is("&backspace", "indent,start")
		e.keys(":wincmd p\n")
		e.is("&backspace", "indent,eol,start")
	})
}

// Without a binary, goda.vim builds it when the plugin is opened. The first key
// after that is not lost, as it was when the folds were updated with ":normal".
func TestBuild(t *testing.T) {
	cache, err := exec.Command("go", "env", "GOCACHE").Output()
	if err != nil {
		t.Fatal(err)
	}
	c := config{files: sample, vimrc: strings.Join([]string{
		"unlet g:grug_far#binary",
		"let $GOCACHE = '" + strings.TrimSpace(string(cache)) + "'",
		"let $XDG_CACHE_HOME = tempname()",
	}, "\n")}
	both(t, c, func(t *testing.T, e *editor) {
		// Shown when the build is done.
		for end := time.Now().Add(time.Minute); !strings.Contains(e.screen(), "e.g. foo"); time.Sleep(50 * time.Millisecond) {
			if time.Now().After(end) {
				t.Fatal("it was not built")
			}
		}
		time.Sleep(300 * time.Millisecond)
		e.keys("foo")
		e.see("4 matches")
		e.keys(esc)
		e.inputs("foo", "", "", "", "")
		e.is("len(glob($XDG_CACHE_HOME .. '/**/grug-far', 1, 1)) > 0", 1)
	})
}

// The editors compute no folds in Insert mode.
func TestFoldAfterInsert(t *testing.T) {
	both(t, config{files: map[string]string{"a.txt": oneFile}}, func(t *testing.T, e *editor) {
		e.keys("foo")
		e.see("3 matches")
		e.keys(esc)
		e.is("map(range(6, 9), 'foldlevel(v:val)')", []int{0, 1, 1, 1})
	})
}
