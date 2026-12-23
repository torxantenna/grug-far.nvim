" Helpers without any state.

function! grug_far#util#info(msg) abort
  redraw
  echomsg 'grug-far: ' . a:msg
endfunction

function! grug_far#util#warn(msg) abort
  echohl WarningMsg
  echomsg 'grug-far: ' . a:msg
  echohl None
endfunction

function! grug_far#util#line_count(buf) abort
  return getbufinfo(a:buf)[0].linecount
endfunction

function! grug_far#util#lines(buf, first, last) abort
  return getbufline(a:buf, a:first, a:last)
endfunction

" Replaces the lines first to last (last < first: inserts before first), as a
" part of the last change of the user where there is one.
function! grug_far#util#set_lines(buf, first, last, lines) abort
  let modifiable = getbufvar(a:buf, '&modifiable')
  call setbufvar(a:buf, '&modifiable', 1)
  if a:buf == bufnr('%')
    try
      undojoin
    catch /^Vim\%((\a\+)\)\=:E790/ " after an undo
    endtry
  endif
  let total = a:last - a:first + 1
  let same = min([total, len(a:lines)])
  if same > 0
    call setbufline(a:buf, a:first, a:lines[: same - 1])
  endif
  if len(a:lines) > same
    call appendbufline(a:buf, a:first + same - 1, a:lines[same :])
  elseif total > same
    silent call deletebufline(a:buf, a:first + same, a:last)
  endif
  call setbufvar(a:buf, '&modifiable', modifiable)
endfunction

function! grug_far#util#ellide(str, n, prefix) abort
  if a:n == 0 || a:str ==# ''
    return ''
  endif
  return a:prefix . (strchars(a:str) > a:n ? strcharpart(a:str, 0, a:n) . '...' : a:str)
endfunction

" What the user types for a mapping, or '' when it has none in Normal mode.
function! grug_far#util#lhs(keymap) abort
  let lhs = get(a:keymap, 'n', '')
  for [name, var] in [['<localleader>', 'maplocalleader'], ['<leader>', 'mapleader']]
    let leader = get(g:, var, '\')
    let lhs = substitute(lhs, '\c' . name, escape(leader ==# ' ' ? '<SPC>' : leader, '\&~'), 'g')
  endfor
  return lhs
endfunction

function! grug_far#util#map(keymap, rhs) abort
  for mode in ['n', 'i']
    let lhs = get(a:keymap, mode, '')
    if type(lhs) == v:t_string && lhs !=# ''
      execute mode . 'noremap <buffer> <silent> <nowait>' lhs a:rhs
    endif
  endfor
endfunction

function! grug_far#util#hl_define() abort
  for [name, link] in items({
        \ 'GrugFarHelpHeader': 'ModeMsg',
        \ 'GrugFarHelpHeaderKey': 'Identifier',
        \ 'GrugFarHelpWinHeader': 'Title',
        \ 'GrugFarHelpWinActionPrefix': 'Title',
        \ 'GrugFarHelpWinActionText': 'ModeMsg',
        \ 'GrugFarHelpWinActionKey': 'Identifier',
        \ 'GrugFarHelpWinActionDescription': has('nvim') ? 'NormalFloat' : 'Normal',
        \ 'GrugFarInputLabel': 'Title',
        \ 'GrugFarInputPlaceholder': 'Comment',
        \ 'GrugFarResultsHeader': 'Comment',
        \ 'GrugFarResultsStats': 'Comment',
        \ 'GrugFarResultsActionMessage': 'ModeMsg',
        \ 'GrugFarResultsMatch': 'DiffText',
        \ 'GrugFarResultsMatchAdded': 'DiffAdd',
        \ 'GrugFarResultsMatchRemoved': 'DiffDelete',
        \ 'GrugFarResultsPath': 'Underlined',
        \ 'GrugFarResultsLineNr': 'LineNr',
        \ 'GrugFarResultsCursorLineNo': 'CursorLineNr',
        \ 'GrugFarResultsColumnNr': 'GrugFarResultsLineNr',
        \ 'GrugFarResultsNumbersSeparator': 'GrugFarResultsLineNr',
        \ 'GrugFarResultsDiffSeparatorIndicator': 'Normal',
        \ 'GrugFarResultsCmdHeader': 'Underlined',
        \ 'GrugFarResultsNumberLabel': 'Identifier',
        \ 'GrugFarResultsLongLineStr': 'Comment',
        \ 'GrugFarResultsError': has('nvim') ? 'DiagnosticError' : 'ErrorMsg',
        \ 'GrugFarResultsWarning': has('nvim') ? 'DiagnosticWarn' : 'WarningMsg',
        \ 'GrugFarVisualBufrange': 'Visual',
        \ 'GrugFarCurrentMatch': 'DiffText',
        \ })
    execute 'highlight default link' name link
  endfor
  highlight default GrugFarResultsChangeIndicator ctermfg=Red guifg=#d1242f
  highlight default GrugFarResultsRemoveIndicator ctermfg=Red guifg=#d1242f
  highlight default GrugFarResultsAddIndicator ctermfg=DarkGreen guifg=#055d20
endfunction

" The buffer of a file, or -1. (bufnr() takes a pattern.)
function! grug_far#util#bufnr(file) abort
  return bufexists(a:file) ? bufadd(a:file) : -1
endfunction

" A function that calls Fn with its arguments at most every ms: at once, and
" once more after that with those of the last call.
function! grug_far#util#throttle(Fn, ms) abort
  let state = {'timer': 0, 'pending': v:null}
  function! state.call(args) abort closure
    if state.timer
      let state.pending = a:args
      return
    endif
    call call(a:Fn, a:args)
    let state.timer = timer_start(a:ms, {-> state.done()})
  endfunction
  function! state.done() abort closure
    let state.timer = 0
    if state.pending isnot v:null
      let args = state.pending
      let state.pending = v:null
      call state.call(args)
    endif
  endfunction
  return {... -> state.call(a:000)}
endfunction
