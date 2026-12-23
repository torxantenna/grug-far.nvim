# grug-far.nvim

**F**ind **A**nd **R**eplace plugin for Vim and Neovim, on [goda.vim][goda]

<img width="500" alt="image" src="https://github.com/MagicDuck/grug-far.nvim/assets/95201/770900e2-36c6-488c-9117-5fcb514454cb">

Grug find! Grug replace! Grug happy!

## ✨ Features

- Search using the **full power** of `rg`
- Replace using almost the **full power** of `rg`. Some flags such as `--binary` and `--json`, etc. are [blacklisted][blacklistedReplaceFlags] in order to prevent unexpected output. The UI will warn you and prevent replace when using such flags.
- Automatic debounced search or manual search on leaving insert mode (and normal mode changes)
- Open search results in quickfix list
- Goto file/line/column of match when pressing `<Enter>` in normal mode on lines in the results output (keybind configurable).
- Inline edit result lines and sync them back to their originating file locations using a configurable keybinding.
- Manual/auto-save search history and reload
- Search results folding
- Multiline search & replace
- Search/Replace within buffer range denoted by visual selection
- "Preview" result source while "scrolling" through results 
- Replace each match with the result of a piece of Vim script

_The screenshots are of the original Neovim version: the colors and some details differ._

#### Searching:
<img width="1261" alt="image" src="https://github.com/user-attachments/assets/4d0dae67-1d2e-438a-b295-b4ae8081fa03" />

#### Replacing:
<img width="1260" alt="image" src="https://github.com/user-attachments/assets/f033fab7-b12d-4227-8d6e-44dd1ce177b5" />

<details>
<summary>More screenshots:</summary>

#### Rg teaching you its ways
<img width="1258" alt="image" src="https://github.com/user-attachments/assets/c59da414-2836-4e1c-93cd-9ac4568c819c">

#### Help:
<img width="1252" alt="image" src="https://github.com/user-attachments/assets/5da63e72-f768-46e7-a807-b26c6f44c42c">

#### Searching within buffer range
<img width="2508" alt="image" src="https://github.com/user-attachments/assets/203128a4-a0b7-424b-94c8-38ac8753c2f7" />

#### History:
<img width="1252" alt="image" src="https://github.com/user-attachments/assets/ee96bea6-62bc-4c39-b924-e5d42e70196a">

</details>

### Video

*linkarzu* has kindly made a video which shows off some of the features in action (don't forget to thank him for his hard work by liking if you found it helpful):

[![linkarzu youtube video](https://img.youtube.com/vi/AK1TSwJrB3k/0.jpg)](https://www.youtube.com/watch?v=AK1TSwJrB3k)

## 🤔 Philosophy

1. *strives for reduced mental overhead.* All actions you can take and as much help as possible is in your face (some configurable). Grug often forget how to do capture groups or which flag does what.
2. *transparency.* Does not try to hide away the underlying tool. For instance, error messages from `rg` are shown as they are actually quite friendly when you mess up your regex. You can gradually learn `rg` flags or use existing knowledge from running it in the CLI. You can even input the `--help` flag to see the full `rg` help. Grug like!
3. *reuse muscle memory.* Does not try to block any type of buffer edits, such as deleting lines, etc. It's very easy to get such things wrong and when you do, Grug becomes unable to modify text in the middle of writing a large regex. Grug mad!! Only ensures graceful recovery in order to preserve basic UI integrity (possible due to the magic of extmarks). Recovery should be simple undo away. 
4. *uniformity.* only uses one tool for both search and applying replace to keep things consistent. For example, does not combine `rg` with other tools like `sed`, even though `rg` does not support replacement directly. One should not have to worry about compatibility differences when writing regexes. Additionally it opens the door to use many fancy `rg` flags such as different regex engine that would not be possible in a mixed environment.

## ⚡️ Requirements

- Vim >= **9.1** with `+job`, `+channel`, `+timers`, `+textprop` and `+popupwin`, or Neovim >= **0.11**
- 'encoding' set to `utf-8`
- [goda.vim][goda] 0.23
- [Go](https://go.dev) >= **1.26**, to build the binary
- [BurntSushi/ripgrep](https://github.com/BurntSushi/ripgrep) >= 14 supported, >= 15 recommended
- a [Nerd Font](https://www.nerdfonts.com/) **_(optional)_**: without one, set `icons.enabled` to `v:false`

Run `:call grug_far#health()` if you see unexpected issues.

## 📦 Installation & Configuration

Install this plugin and goda.vim with your plugin manager. For example, with [vim-plug](https://github.com/junegunn/vim-plug):
```vim
Plug 'Shougo/goda.vim', { 'tag': 'v0.23.0' }
Plug 'torxantenna/grug-far.nvim'
```

The binary is built the first time it is needed, which takes a few seconds, and again after an update.

Options are set with `g:grug_far` (or a call of `grug_far#setup()`). None are required:
```vim
let g:grug_far = {
      \ 'startInInsertMode': v:false,
      \ 'keymaps': {'replace': {'n': '<localleader>R'}},
      \ }
```

For all of them, see [:h grug-far-options][docs].

**Important Note:** Make sure you have `<localleader>` configured. By default, grug-far, will use `<localleader>` for its buffer local keymaps.

### Coming from the Lua version

This is a rewrite of [MagicDuck/grug-far.nvim](https://github.com/MagicDuck/grug-far.nvim) that also works in Vim. There is no Lua module any more:

| Lua version | Now |
| --- | --- |
| `require('grug-far').setup({ ... })` | `let g:grug_far = { ... }` or `call grug_far#setup({ ... })` |
| `require('grug-far').open({ ... })` | `call grug_far#open({ ... })` |
| `.with_visual_selection({ ... })` | `grug_far#with_visual_selection({ ... })` |
| `.toggle_instance({ ... })` | `grug_far#toggle_instance({ ... })` |
| `.has_instance(x)`, `.is_instance_open(x)` | `grug_far#has_instance(x)`, `grug_far#is_instance_open(x)` |
| `.hide_instance(x)`, `.kill_instance(x)` | `grug_far#hide_instance(x)`, `grug_far#kill_instance(x)` |
| `.get_instance(x):open_location()` | `grug_far#do(x, 'open_location')` |
| `.get_instance(x):goto_input('flags')` | `grug_far#do(x, 'goto_input', {'name': 'flags'})` |
| `.get_instance(x):update_input_values(v, clear)` | `grug_far#do(x, 'update_input_values', {'values': v, 'clear': clear})` |
| `.get_instance(x):toggle_flags(flags)` | `grug_far#do(x, 'toggle_flags', {'flags': flags})` |
| `inst:when_ready(fn)` | not needed: an instance is ready when `grug_far#open()` returns |
| `:checkhealth grug-far` | `:call grug_far#health()` |

The options have the same names, with functions as Vim script Funcrefs. The history file is the same in Neovim.

Not supported:
- the `astgrep` and `astgrep-rules` engines
- the `lua` replacement interpreter: use `vimscript`
- tree-sitter highlighting of the results and inputs (`resultsHighlight`, `inputsHighlight`)
- file icons (`icons.fileIconsProvider`)

And in Vim only:
- lines always wrap: `wrap` and `filePathConceal` have no effect
- the help and stats lines have one color each
- change indicators are shown before the line numbers, not in the sign column
- the history opens in a split, and the preview is a popup that the cursor can't enter

## 🚀 Usage

### Opening and editing
You can open a new *grug-far* vertical split buffer with the `:GrugFar` command.
Note that command supports the typical `command-modifiers` like `botright`, `aboveleft`, etc. and visual ranges.
In visual mode, the command will pre-fill the search string with the current visual selection.
Note that if you would like to search and replace *within* the visual selection range, you should use `:GrugFarWithin` instead.

Possibly best to map a keybind to it for easy triggering.
Since it's *just a buffer*, you can edit in it as you see fit. The UI will try to guide
you along and recover gracefully if you do things like `ggVGd` (delete all lines).
Ultimately it leaves the power in your hands, and in any case recovery is just a few `u` taps away.

You can create multiple such buffers with potentially different searches, which will reflect in each buffer's title (configurable). 
The buffers should be visible in the buffers list if you need to toggle to them.

### Searching and replacing
Searching is done by filling in the appropriate inputs and will happen in a debounced manner as you type. If you provide a replacement,
a diff will be shown. To trigger the actual replacement, you need to invoke the `Replace` action (`<localleader>r` by default).

_Note:_ When replacing matches with the empty string, you will be prompted to confirm, as the change is not
visible in the results area due to UI considering it just a search. If you
would like to see the actual replacement in the results area, add `--replace=` to the flags.

In the options, you can also specify a minimum number of characters that one has to enter before search is triggered. By default it is 2.

When searching, you can specify a files filter to narrow down your search and more flags to refine it further. Paths input can be used to
target particular directories and files.

_Note:_ Paths input supports relative and absolute paths, `~`, environment variables and "path providers". The latter are special strings that expand
to a list of paths. Currently available `path providers` are:
- `<buflist>`: expands to list of files corresponding to opened buffers
- `<buflist-cwd>`: like `<buflist>`, but filtered down to files in cwd
- `<qflist>`: expands to list of files corresponding to quickfix list
- ... for a full list, see `:h grug-far-path-providers` ...

Error messages from ripgrep when entering invalid flags and so on are displayed to guide you along. 

### Replacing each match with the result of an interpreted script

Some situations require the power of arbitrary code executed for each search match to determine the proper replacements.
In those cases, you can use the `Swap Replacement Interpreter` action to switch to the `vimscript` interpreter.
The `Replace:` input is then the body of a Vim script function, which can have several lines.

You can use `match` to refer to each match and need to `return` the value you want to be the replacement:
```vim
return toupper(match) .. '_' .. strlen(match)
```

### Syncing results lines back to originating files

It is possible to sync the text of the lines in the results area back to their originating files. This allows for free-form
editing of results within the grug-far buffer, or even the old `%s/foo/bar`.
There are 3 types of actions that can accomplish this operation:
1. `Sync Line` - syncs current line
2. `Sync All` - syncs all lines
3. `Apply Next`/`Apply Prev` - syncs current line/diff and smartly deletes it from the result buffer

A sync will happen only if a line has changed in some way compared to the source file, so if there's 
either a replacement taking place or you have manually edited it.

Deleting result lines will cause them to be excluded from being synced by `Sync All` action.
This can be a nice way to refine a replacement in some situations if you want to exclude a particular file
or some particular matches.

_Note:_ sync is disabled when doing multiline replacement (`--multiline` flag)

_Note:_ lines that are not shown as they are in the file (trimmed to `maxLineLength`, or not valid UTF-8) are never synced

_Note:_ if you would like sync to work when doing a replacement with empty string, please add `--replace=`
to the flags.

If you don't edit the results list, `Sync All` and `Replace` have equivalent outcomes, except for one case. 
When you do multi-line replace with `--multiline` and `--multiline-dot-all` flags, sync won't work so you 
have to use replace. Essentially the difference is that `Replace` runs `rg --replace=... --passthrough` on 
each file and does not depend at all on what's in the results area. `Sync All` does a line by line
sync based on what's in the results area.

### Going to / Opening / Previewing Result Location
When the cursor is placed on a result file path, you can go to that file by pressing `<enter>` in normal mode (`Goto` action default keybind).
When it's placed over a result match line, you will be taken to the file/line/column of the match. By default, the file buffer
is opened in the last window you were in before opening grug-far, which is typically the other vertical split.

If you would like to do the same thing, but have the cursor stay in place, you can use the `Open` action instead.

_Note:_ for both `Goto` and `Open` actions, if a `<count>` is entered beforehand, the location corresponding to `<count>` result line
is used instead of the current cursor line. You can set the option `resultLocation.showNumberLabel = true` if you would like to
have a visual indication of the `<count>`.

In order to smoothly `Open` each result location in sequence, you can use the `Open Next`(`<down> by default`) and `Open Prev`(`<up>` by default) actions.

If you would like to keep the buffers layout, you can use the `Preview` action instead, which will open location in a floating window.

### Opening result lines in quickfix list

Result lines can be opened in the quickfix list. Deleting result lines will cause them not to be included. 

_Note:_ quickfix list action is disabled when doing multiline replacement (`--multiline` flag)

### History

**grug-far** can keep track of your search history. This is done either by manually adding a history entry with
`History Add` action or automatically on certain successful actions like `Replace` and `Sync All`.

When you would like to pick one of your history entries to reuse, you can use the `History Open` action to
open the search history as a buffer. From there you can pick an entry that will be auto-filled in.

Note that you can edit the history buffer and save just like any other buffer if you need to do some cleanup.
The format of a history entry looks like:
```
<optional comment, e.g. My special search>
Engine: ripgrep(|vimscript)?
Search: <text>
Replace: <text>
Files Filter: <text>
Flags: <text>
Paths: <text>
```
where `<text>` can span multiple line with the aid of a "continuation prefix" (`| `). e.g.
```
Replace: something
| additional replace text
| more replace text
```
History entries are separated by one or more empty lines.

_Note_: **grug-far** will ignore lines that do not start with the prefixes above

### Seeing the full search command
Sometimes, mostly for debug purposes, it's useful to see the full CLI command that gets executed on search. You
can toggle that on with the `Toggle Show Command` action, and the command will appear as the first thing in the
search results area.

The command is shell-escaped, so you can copy and execute it in a shell manually if you need to.

### Aborting
If you inadvertently launched a wrong search/sync/replace or it's taking too long, you can abort early using the `Abort` action.

### Closing
When you are done, it is recommended to close the buffer with the configured keybinding (`<localleader>c` by default) 
or just `:bd` in order to save on resources as some search results can be quite beefy in size. 
The advantage of using the `Close` action as opposed to just `:bd` is that it will ask you to confirm if there is a replace/sync in progress, as those would be aborted.

_Note_: If you open *grug-far* with the `transient` option, the buffer will be unlisted and fully deletes itself when not in use (i.e. when window is closed)

### 🥪 Cookbook

#### Launch with the current word under the cursor as the search string
```vim
:call grug_far#open({'prefills': {'search': expand('<cword>')}})
```

#### Launch as a transient buffer which is both unlisted and fully deletes itself when not in use
```vim
:call grug_far#open({'transient': v:true})
```

#### Launch, limiting search/replace to current file
```vim
:call grug_far#open({'prefills': {'paths': fnameescape(expand('%'))}})
```

#### Launch with the current visual selection, searching only current file
```vim
xnoremap <leader>sf <Cmd>call grug_far#open({'prefills': {'paths': fnameescape(expand('%'))}})<CR>
```

#### Launch, limiting search to the current buffer visual selection range
```vim
:'<,'>GrugFarWithin
```
or as a mapping:
```vim
xnoremap <leader>si <Cmd>call grug_far#open({'visualSelectionUsage': 'operate-within-range'})<CR>
```
or auto-detect to only limit the range if the visual selection is linewise, otherwise use the selection to pre-fill the search input:
```vim
xnoremap <leader>si <Cmd>call grug_far#open({'visualSelectionUsage': 'auto-detect'})<CR>
```

#### Launch, with @/ register value as the search query
Note that `@/` register holds your last `/` or `*`, etc search query.
```vim
function! s:search_last() abort
  let search = @/
  if search =~# '^\\<.*\\>$'
    " a "word" search, such as when pressing `*`
    let search = '\b' . search[2:-3] . '\b'
  elseif search =~# '^\\V'
    let search = search[2:]
  endif
  let name = grug_far#open({'prefills': {'search': search}})
  call grug_far#do(name, 'goto_input', {'name': 'replacement'})
endfunction
nnoremap <leader>ss <Cmd>call <SID>search_last()<CR>
```

#### Launch, pre-filling with last history entry
```vim
function! s:search_again() abort
  let entry = grug_far#get_last_history_entry()
  call grug_far#open(entry is v:null ? {} : {
        \ 'prefills': entry.inputs,
        \ 'replacementInterpreter': entry.interpreter,
        \ })
endfunction
nnoremap <leader>sl <Cmd>call <SID>search_again()<CR>
```

#### Toggle visibility of a particular instance and set title to a fixed string
```vim
:call grug_far#toggle_instance({'instanceName': 'far', 'staticTitle': 'Find and Replace'})
```

#### Create buffer local mappings
To toggle the `--fixed-strings` flag, to open a result location and immediately close grug-far, and to jump back to the first input:
```vim
function! s:toggle_fixed_strings() abort
  let [on] = grug_far#do(0, 'toggle_flags', {'flags': ['--fixed-strings']})
  echo 'grug-far: toggled --fixed-strings' on ? 'ON' : 'OFF'
endfunction

function! s:open_and_close() abort
  let buf = bufnr('%')
  call grug_far#do(buf, 'open_location')
  call grug_far#do(buf, 'close')
endfunction

function! s:grug_far_mappings() abort
  nnoremap <buffer> <localleader>z <Cmd>call <SID>toggle_fixed_strings()<CR>
  nnoremap <buffer> <C-g> <Cmd>call <SID>open_and_close()<CR>
  nnoremap <buffer> <left> <Cmd>call grug_far#do(0, 'goto_first_input')<CR>
endfunction

augroup my_grug_far
  autocmd!
  autocmd FileType grug-far call s:grug_far_mappings()
augroup END
```

#### Run a command (p4 edit <file>) before each file is modified on replace/sync
```vim
let g:grug_far = {'hooks': {
      \ 'on_before_edit_file': {done, file -> grug_far#spawn_cmd_async(['p4', 'edit', file.path], done)},
      \ }}
```

*NOTE:* `grug_far#spawn_cmd_async()` is provided as a convenience that also handles abort (it returns abort function),
but you can implement your own logic of course.

#### Search in the directory of a file explorer
This opens one instance, named "explorer". When it is used again, the paths of that instance are updated, leaving other fields intact.
Call it with the directory that your file explorer shows, for example `b:netrw_curdir` in netrw:
```vim
function! s:search_in(dir) abort
  if !grug_far#has_instance('explorer')
    call grug_far#open({'instanceName': 'explorer', 'staticTitle': 'Find and Replace from Explorer'})
  endif
  call grug_far#do('explorer', 'open')
  call grug_far#do('explorer', 'update_input_values', {'values': {'paths': fnameescape(a:dir)}})
endfunction
autocmd FileType netrw nnoremap <buffer> gs <Cmd>call <SID>search_in(b:netrw_curdir)<CR>
```

## ❓ Q&A

#### 1. Getting RPC[Error] ... Document for URI could not be found: file:///.../Grug%20FAR%20-%20...
Chances are that you are using copilot.nvim and the fix is to exclude the file types `grug-far`, `grug-far-history` and
`grug-far-help` in its `filetypes` option.

## 📦 Similar Plugins / Inspiration

- [nvim-spectre][spectre]: the OG find and replace in a buffer plugin, great inspiration!
- [telescope.nvim][telescope]: lifted `rg` healthcheck from there :P
- [lazy.nvim][lazy]: used their beautiful `README.md` as a template
- [plugin-template.nvim][neovim-plugin-template]: super handy template, this plugin is based on it! 

[docs]: doc/grug-far.txt
[goda]: https://github.com/Shougo/goda.vim
[lazy]: https://github.com/folke/lazy.nvim
[spectre]: https://github.com/nvim-pack/nvim-spectre
[telescope]: https://github.com/nvim-telescope/telescope.nvim
[blacklistedReplaceFlags]: go/internal/rg/args.go
[neovim-plugin-template]: https://github.com/m00qek/plugin-template.nvim/tree/main
