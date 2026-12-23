" Options: the defaults, and those of the user merged into them.
" They are documented in doc/grug-far.txt.

scriptencoding utf-8

let s:defaults = {
      \ 'debounceMs': 500,
      \ 'minSearchChars': 2,
      \ 'maxSearchMatches': 2000,
      \ 'maxLineLength': 1000,
      \ 'breakindentopt': 'shift:6',
      \ 'normalModeSearch': v:false,
      \ 'maxWorkers': 4,
      \ 'enabledEngines': ['ripgrep'],
      \ 'engines': {
      \   'ripgrep': {
      \     'path': 'rg',
      \     'extraArgs': '',
      \     'showReplaceDiff': v:true,
      \     'placeholders': {
      \       'enabled': v:true,
      \       'search': 'e.g. foo   foo([a-z0-9]*)   fun\(',
      \       'replacement': 'e.g. bar   ${1}_foo   $$MY_ENV_VAR ',
      \       'replacement_vimscript': 'e.g. return "bob_" .. match',
      \       'filesFilter': 'e.g. *.lua   *.{css,js}   **/docs/*.md   (specify one per line)',
      \       'flags': 'e.g. --help --ignore-case (-i) --replace= (empty replace) --multiline (-U)',
      \       'paths': 'e.g. /foo/bar   ../   ./hello\ world/   ./src/foo.lua   ~/.config',
      \     },
      \     'defaults': {},
      \   },
      \ },
      \ 'engine': 'ripgrep',
      \ 'enabledReplacementInterpreters': ['default', 'vimscript'],
      \ 'replacementInterpreter': 'default',
      \ 'windowCreationCommand': 'vsplit',
      \ 'disableBufferLineNumbers': v:true,
      \ 'helpLine': {'enabled': v:true},
      \ 'maxSearchCharsInTitles': 30,
      \ 'staticTitle': '',
      \ 'startInInsertMode': v:true,
      \ 'startCursorRow': 1,
      \ 'wrap': v:true,
      \ 'centerOnNavigation': v:true,
      \ 'showCompactInputs': v:false,
      \ 'showInputsTopPadding': v:true,
      \ 'showInputsBottomPadding': v:true,
      \ 'showStatusIcon': v:true,
      \ 'showEngineInfo': v:true,
      \ 'showStatusInfo': v:true,
      \ 'onStatusChange': function('grug_far#opts#redraw_status'),
      \ 'onStatusChangeThrottleTime': 500,
      \ 'transient': v:false,
      \ 'backspaceEol': v:true,
      \ 'visualSelectionUsage': 'prefill-search',
      \ 'keymaps': {
      \   'replace': {'n': '<localleader>r'},
      \   'qflist': {'n': '<localleader>q'},
      \   'syncLocations': {'n': '<localleader>s'},
      \   'syncLine': {'n': '<localleader>l'},
      \   'close': {'n': '<localleader>c'},
      \   'historyOpen': {'n': '<localleader>t'},
      \   'historyAdd': {'n': '<localleader>a'},
      \   'refresh': {'n': '<localleader>f'},
      \   'openLocation': {'n': '<localleader>o'},
      \   'openNextLocation': {'n': '<down>'},
      \   'openPrevLocation': {'n': '<up>'},
      \   'gotoLocation': {'n': '<enter>'},
      \   'pickHistoryEntry': {'n': '<enter>'},
      \   'abort': {'n': '<localleader>b'},
      \   'help': {'n': 'g?'},
      \   'toggleShowCommand': {'n': '<localleader>w'},
      \   'previewLocation': {'n': '<localleader>i'},
      \   'swapReplacementInterpreter': {'n': '<localleader>x'},
      \   'applyNext': {'n': '<localleader>j'},
      \   'applyPrev': {'n': '<localleader>k'},
      \   'syncNext': {'n': '<localleader>n'},
      \   'syncPrev': {'n': '<localleader>p'},
      \   'syncFile': {'n': '<localleader>v'},
      \   'nextInput': {'n': '<tab>'},
      \   'prevInput': {'n': '<s-tab>'},
      \ },
      \ 'resultsSeparatorLineChar': '─',
      \ 'highlightCurrentMatch': v:true,
      \ 'lineNumberLabel': v:null,
      \ 'filePathConceal': function('grug_far#opts#conceal_path'),
      \ 'filePathConcealChar': '…',
      \ 'spinnerStates': ['󱑋 ', '󱑌 ', '󱑍 ', '󱑎 ', '󱑏 ', '󱑐 ', '󱑑 ', '󱑒 ', '󱑓 ', '󱑔 ', '󱑕 ', '󱑖 '],
      \ 'reportDuration': v:true,
      \ 'icons': {
      \   'enabled': v:true,
      \   'actionEntryBullet': ' ',
      \   'searchInput': ' ',
      \   'replaceInput': ' ',
      \   'filesFilterInput': ' ',
      \   'flagsInput': '󰮚 ',
      \   'pathsInput': ' ',
      \   'resultsStatusReady': '󱩾 ',
      \   'resultsStatusError': ' ',
      \   'resultsStatusSuccess': '󰗡 ',
      \   'resultsActionMessage': '  ',
      \   'resultsEngineLeft': '⟪',
      \   'resultsEngineRight': '⟫',
      \   'resultsChangeIndicator': '┃',
      \   'resultsAddedIndicator': '▒',
      \   'resultsRemovedIndicator': '▒',
      \   'resultsDiffSeparatorIndicator': '┊',
      \   'historyTitle': '   ',
      \   'helpTitle': ' 󰘥  ',
      \   'lineNumbersEllipsis': ' ',
      \   'newline': ' ',
      \ },
      \ 'prefills': {},
      \ 'history': {
      \   'maxHistoryLines': 10000,
      \   'historyDir': '',
      \   'autoSave': {'enabled': v:true, 'onReplace': v:true, 'onSyncAll': v:true, 'onBufDelete': v:true},
      \ },
      \ 'pathProviders': {
      \   'buflist': function('grug_far#paths#buflist'),
      \   'buflist-cwd': function('grug_far#paths#buflist_cwd'),
      \   'qflist': function('grug_far#paths#qflist'),
      \   'loclist': function('grug_far#paths#loclist'),
      \ },
      \ 'instanceName': '',
      \ 'folding': {'enabled': v:true, 'foldlevel': 1, 'foldcolumn': '1', 'include_file_path': v:false},
      \ 'resultLocation': {
      \   'showNumberLabel': v:true,
      \   'numberLabelPosition': 'right_align',
      \   'numberLabelFormat': ' [%d]',
      \ },
      \ 'openTargetWindow': {'exclude': [], 'preferredLocation': 'left', 'useScratchBuffer': v:true},
      \ 'helpWindow': {},
      \ 'historyWindow': {},
      \ 'previewWindow': {},
      \ 'smartInputHandling': v:true,
      \ 'hooks': {'on_before_edit_file': v:null, 'on_after_replace_all': v:null},
      \ }

" Options of the Lua version, and what became of them.
let s:removed = {
      \ 'resultsHighlight': 'it needs tree-sitter',
      \ 'inputsHighlight': 'it needs tree-sitter',
      \ 'rgPath': 'use engines.ripgrep.path',
      \ 'extraRgArgs': 'use engines.ripgrep.extraArgs',
      \ 'searchOnInsertLeave': 'use normalModeSearch',
      \ 'ignoreVisualSelection': 'use visualSelectionUsage',
      \ 'placeholders': 'use engines.ripgrep.placeholders',
      \ }

let s:global = v:null
let s:warned = {}

function! grug_far#opts#set_global(options) abort
  let s:global = a:options
endfunction

function! grug_far#opts#global() abort
  return s:merge(deepcopy(s:defaults), s:global is v:null ? get(g:, 'grug_far', {}) : s:global)
endfunction

" The global options with those given.
function! grug_far#opts#resolve(options) abort
  let opts = s:merge(grug_far#opts#global(), a:options)

  for [name, why] in items(s:removed)
    if has_key(opts, name)
      if !has_key(s:warned, name)
        let s:warned[name] = 1
        call grug_far#util#warn('option ' . name . ' is not supported: ' . why)
      endif
      call remove(opts, name)
    endif
  endfor

  " Only ripgrep for now: an engine asked for is an error, one merely listed
  " is not.
  if opts.engine !=# 'ripgrep'
    throw printf('grug-far: engine "%s" is not supported yet, only "ripgrep" is', opts.engine)
  endif
  if opts.replacementInterpreter ==# 'lua'
    throw 'grug-far: replacement interpreter "lua" is not supported, use "vimscript"'
  endif
  call filter(opts.enabledReplacementInterpreters, 'v:val ==# "default" || v:val ==# "vimscript"')
  if index(opts.enabledReplacementInterpreters, opts.replacementInterpreter) < 0
    throw 'grug-far: options.enabledReplacementInterpreters must contain options.replacementInterpreter'
  endif

  call filter(opts.keymaps, 'has_key(s:defaults.keymaps, v:key)')
  for [name, keys] in items(opts.keymaps)
    if type(keys) == v:t_string && keys !=# ''
      let opts.keymaps[name] = {'n': keys, 'i': keys}
    elseif type(keys) != v:t_dict
      let opts.keymaps[name] = {}
    endif
  endfor
  if opts.history.historyDir ==# ''
    let opts.history.historyDir = s:state_dir() . '/grug-far'
  endif
  " In Vim, text above a line that does not wrap scrolls the window sideways.
  if !has('nvim')
    let opts.wrap = v:true
  endif
  return opts
endfunction

" Merges src into dst: the dictionaries in them too, and nothing else.
function! s:merge(dst, src) abort
  for [key, l:Value] in items(a:src)
    if type(l:Value) == v:t_dict && type(get(a:dst, key)) == v:t_dict
      call s:merge(a:dst[key], l:Value)
    else
      let a:dst[key] = type(l:Value) == v:t_dict || type(l:Value) == v:t_list ? deepcopy(l:Value) : l:Value
    endif
    unlet l:Value
  endfor
  return a:dst
endfunction

function! s:state_dir() abort
  if has('nvim')
    return stdpath('state')
  endif
  let dir = $XDG_STATE_HOME
  if dir ==# ''
    let dir = has('win32') && $LOCALAPPDATA !=# '' ? $LOCALAPPDATA : expand('~/.local/state')
  endif
  return dir . '/vim'
endfunction

function! grug_far#opts#icon(S, name) abort
  let icons = a:S.opts.icons
  return icons.enabled ? get(icons, a:name, '') : ''
endfunction

function! grug_far#opts#redraw_status(buf) abort
  if bufwinid(a:buf) != -1
    redrawstatus!
  endif
endfunction

" The part of a file path to conceal, when it is wider than the window.
function! grug_far#opts#conceal_path(params) abort
  let len = strlen(a:params.file_path)
  let width = a:params.window_width - 8
  if len < a:params.window_width
    return []
  endif
  let first = width / 3
  return [first, first + len - width]
endfunction
