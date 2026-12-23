" A session: a buffer with inputs and results, and all that belongs to it.

let s:sessions = {} " by id
let s:last_id = 0
let s:leaving = 0

augroup grug_far
  autocmd!
  autocmd VimLeavePre * let s:leaving = 1
  autocmd ColorScheme * call grug_far#util#hl_define()
augroup END

function! grug_far#session#by_id(id) abort
  return get(s:sessions, a:id, {})
endfunction

" The session a user means: the name of an instance, a buffer number (0 is the
" current one), or v:null for one in this tab page, or else any. {} is none.
function! grug_far#session#find(instance) abort
  if type(a:instance) == v:t_string
    let found = filter(values(s:sessions), 'v:val.name ==# a:instance')
  elseif type(a:instance) == v:t_number
    let buf = a:instance == 0 ? bufnr('%') : a:instance
    let found = filter(values(s:sessions), 'v:val.buf == buf')
  else
    let found = filter(values(s:sessions), 'bufwinid(v:val.buf) != -1')
    let found = empty(found) ? values(s:sessions) : found
  endif
  return get(found, 0, {})
endfunction

function! grug_far#session#ensure_open(S) abort
  if bufwinid(a:S.buf) == -1
    call grug_far#window#open(a:S)
    call grug_far#render#all(a:S)
    call grug_far#fold#update(a:S)
  endif
endfunction

" Opens a session. selection is that of grug_far#paths#selection().
function! grug_far#session#open(opts, selection) abort
  let opts = a:opts
  if &encoding !=? 'utf-8'
    throw "grug-far: 'encoding' must be utf-8"
  endif
  if opts.instanceName !=# '' && !empty(grug_far#session#find(opts.instanceName))
    throw 'grug-far: an instance with instanceName="' . opts.instanceName . '" already exists!'
  endif
  if !empty(a:selection)
    call s:use_selection(opts, a:selection)
  endif
  if mode() =~# "^[vV\<C-v>]"
    execute "normal! \<Esc>"
  endif
  call grug_far#util#hl_define()

  let s:last_id += 1
  let number = 1
  while !empty(filter(values(s:sessions), 'v:val.number == number'))
    let number += 1
  endwhile
  let S = {
        \ 'id': s:last_id, 'number': number, 'opts': opts,
        \ 'name': opts.instanceName ==# '' ? '__grug_far_instance__' . s:last_id : opts.instanceName,
        \ 'buf': bufadd(''),
        \ 'interpreter': opts.replacementInterpreter,
        \ 'normal_mode_search': opts.normalModeSearch,
        \ 'status': '', 'progress': 0, 'stats': {}, 'message': '',
        \ 'task': {}, 'last_task': 0, 'show_command': 0, 'cwd': getcwd(), 'range': {},
        \ 'locations': {}, 'last_location': 0, 'match_count': 0, 'current': 0, 'current_lnum': 0,
        \ 'starts': {}, 'above': {}, 'folds': {}, 'empty': 1, 'timer': 0,
        \ 'tick': -1, 'undone': 0, 'was_undone': 0, 'seq_last': 0, 'last_inputs': {},
        \ }
  let S.notify_status = type(opts.onStatusChange) == v:t_func
        \ ? grug_far#util#throttle(opts.onStatusChange, opts.onStatusChangeThrottleTime) : {_ -> 0}
  let s:sessions[S.id] = S

  try
    call grug_far#window#open(S)
  catch
    call remove(s:sessions, S.id)
    execute 'silent! bwipeout!' S.buf
    throw v:exception
  endtry
  setlocal noswapfile buftype=nofile
  let &l:bufhidden = opts.transient ? 'wipe' : 'hide'
  let &l:buflisted = !opts.transient
  call grug_far#mark#setup(S)
  setfiletype grug-far

  for action in grug_far#actions#list()
    call grug_far#util#map(opts.keymaps[action.keymap],
          \ printf('<Cmd>call grug_far#actions#key(%d, "%s")<CR>', S.id, action.name))
  endfor
  if opts.smartInputHandling
    call grug_far#inputs#map_keys(S)
  endif
  call s:autocommands(S)

  call grug_far#render#all(S)
  let values = {}
  for name in grug_far#inputs#names()
    let values[name] = get(opts.prefills, name, get(opts.engines.ripgrep.defaults, name, v:null))
  endfor
  call grug_far#inputs#fill(S, values, 1)
  call cursor(opts.startCursorRow, 1)
  if opts.startInInsertMode
    startinsert!
  endif
  call grug_far#render#show_top(S)
  let S.tick = b:changedtick
  call s:enter(S.id)
  call grug_far#session#inputs_changed(S)
  return S
endfunction

function! s:use_selection(opts, selection) abort
  let usage = a:opts.visualSelectionUsage
  if usage ==# 'auto-detect'
    let usage = get({'V': 'operate-within-range', 'v': 'prefill-search'}, a:selection.visual_mode, 'ignore')
  endif
  let prefills = a:opts.prefills
  if usage ==# 'prefill-search'
    let prefills.search = join(a:selection.lines, "\n")
    let flags = get(prefills, 'flags', '')
    if flags !~# '--fixed-strings'
      let flags .= ' --fixed-strings'
    endif
    if len(a:selection.lines) > 1 && flags !~# '--multiline'
      let flags .= ' --multiline'
    endif
    let prefills.flags = trim(flags)
  elseif usage ==# 'operate-within-range'
    let prefills.paths = grug_far#paths#selection_str(a:selection)
  endif
endfunction

function! s:autocommands(S) abort
  execute 'augroup grug_far_' . a:S.id
  autocmd!
  for [events, name] in [
        \ ['TextChanged,TextChangedI,TextChangedP', 'text_changed'],
        \ ['CursorMoved,CursorMovedI', 'cursor_moved'],
        \ ['InsertEnter', 'insert_enter'],
        \ ['InsertLeave', 'insert_leave'],
        \ ['BufEnter', 'enter'],
        \ ['BufLeave', 'leave'],
        \ ['BufUnload', 'unload'],
        \ ]
    execute printf('autocmd %s <buffer=%d> call s:%s(%d)', events, a:S.buf, name, a:S.id)
  endfor
  execute printf('autocmd WinResized * call s:resized(%d)', a:S.id)
  augroup END
endfunction

function! s:text_changed(id) abort
  call grug_far#session#changed(s:sessions[a:id])
endfunction

" Updates what depends on the text, when the user changed it.
function! grug_far#session#changed(S) abort
  if getbufvar(a:S.buf, 'changedtick') == a:S.tick || bufnr('%') != a:S.buf
    return
  endif
  let a:S.undone = 0
  if mode() ==# 'n'
    let tree = undotree()
    let a:S.undone = tree.seq_cur < tree.seq_last || (a:S.was_undone && tree.seq_last == a:S.seq_last)
    let a:S.was_undone = a:S.undone
    let a:S.seq_last = tree.seq_last
  endif
  let [first, last] = [line("'["), line("']")]
  call grug_far#render#all(a:S)
  let a:S.tick = b:changedtick
  if last >= a:S.starts.header
    let a:S.empty = 0
    call grug_far#results#mark_unsynced(a:S, first, last, 0)
  endif
  call grug_far#session#inputs_changed(a:S)
endfunction

" Searches when the inputs have changed.
function! grug_far#session#inputs_changed(S) abort
  let values = grug_far#inputs#values(a:S)
  if values ==# a:S.last_inputs || (a:S.normal_mode_search && mode() =~# '^[iR]')
    return
  endif
  let a:S.last_inputs = values
  call s:set_title(a:S, values.search)
  call s:highlight_range(a:S)
  call timer_stop(a:S.timer)
  if a:S.normal_mode_search || values.search ==# ''
    call grug_far#actions#search(a:S)
  else
    let id = a:S.id
    let a:S.timer = timer_start(a:S.opts.debounceMs, {-> s:search(id)})
  endif
endfunction

function! s:search(id) abort
  if has_key(s:sessions, a:id)
    call grug_far#actions#search(s:sessions[a:id])
  endif
endfunction

function! s:set_title(S, search) abort
  let title = a:S.opts.staticTitle
  if title is v:null || title ==# ''
    let search = grug_far#util#ellide(tr(a:search, "\n", ' '), a:S.opts.maxSearchCharsInTitles, ': ')
    let title = 'Grug FAR - ' . a:S.number . search
  endif
  let old = bufname(a:S.buf)
  let win = bufwinid(a:S.buf)
  if old ==# title || win == -1
    return
  endif
  let [name, n] = [title, 1]
  while bufexists(name) && bufadd(name) != a:S.buf
    let n += 1
    let name = title . ' - ' . n
  endwhile
  call win_execute(win, 'noautocmd silent! keepalt file ' . fnameescape(name))
  " The old name is left to a new buffer.
  if old !=# '' && bufexists(old) && bufadd(old) != a:S.buf
    execute 'noautocmd silent! bwipeout!' bufadd(old)
  endif
endfunction

function! s:cursor_moved(id) abort
  let S = s:sessions[a:id]
  if getbufvar(S.buf, 'changedtick') == S.tick || empty(S.task)
    call grug_far#results#update_current(S)
  endif
  call grug_far#render#show_top(S)
  call s:highlight_match(S)
endfunction

function! s:insert_enter(id) abort
  let S = s:sessions[a:id]
  if S.opts.smartInputHandling && S.opts.backspaceEol && !has_key(S, 'insert_mapped')
    let S.insert_mapped = 1
    call grug_far#inputs#map_insert_keys(S)
  endif
endfunction

function! s:insert_leave(id) abort
  let S = s:sessions[a:id]
  call grug_far#fold#insert_leave(S)
  if S.normal_mode_search
    call grug_far#session#changed(S)
    call grug_far#session#inputs_changed(S)
  endif
endfunction

function! s:enter(id) abort
  let S = s:sessions[a:id]
  if !S.opts.backspaceEol && !has_key(S, 'backspace')
    let S.backspace = &backspace
    let &backspace = &backspace ==# '2' ? 'indent,start' : &backspace ==# '1' ? 'indent' : &backspace
    set backspace-=eol
  endif
  if !empty(S.starts)
    call s:highlight_match(S)
    call s:highlight_range(S)
  endif
endfunction

function! s:leave(id) abort
  let S = s:sessions[a:id]
  if has_key(S, 'backspace')
    let &backspace = remove(S, 'backspace')
  endif
  call s:clear_marks(S)
endfunction

function! s:resized(id) abort
  let S = get(s:sessions, a:id, {})
  if !empty(S) && index(get(v:event, 'windows', []), bufwinid(S.buf)) >= 0
    call grug_far#render#all(S)
    call grug_far#render#show_top(S)
  endif
endfunction

function! s:clear_marks(S) abort
  for kind in ['match', 'range']
    if has_key(a:S, kind . '_buf')
      call grug_far#mark#clear(remove(a:S, kind . '_buf'), kind)
    endif
  endfor
endfunction

" Highlights the match under the cursor in the buffer of its file.
function! s:highlight_match(S) abort
  if !a:S.opts.highlightCurrentMatch
    return
  endif
  call grug_far#session#highlight_match(a:S, grug_far#results#at_cursor(a:S))
endfunction

function! grug_far#session#highlight_match(S, loc) abort
  if has_key(a:S, 'match_buf')
    call grug_far#mark#clear(remove(a:S, 'match_buf'), 'match')
  endif
  if empty(get(a:loc, 'submatches', []))
    return
  endif
  let buf = grug_far#util#bufnr(grug_far#window#path(a:S, a:loc))
  if buf == -1 || !bufloaded(buf) || a:loc.lnum > grug_far#util#line_count(buf)
    return
  endif
  let a:S.match_buf = buf
  for match in a:loc.submatches
    call grug_far#mark#highlight(buf, 'match', a:loc.lnum, match.col - 1, match.end_col - 1, 'GrugFarCurrentMatch')
  endfor
endfunction

" Highlights the range of a buffer in the Paths input.
function! s:highlight_range(S) abort
  if has_key(a:S, 'range_buf')
    call grug_far#mark#clear(remove(a:S, 'range_buf'), 'range')
  endif
  try
    let range = grug_far#paths#range(grug_far#inputs#value(a:S, 'paths'))
  catch /^grug-far:/
    " The search shows it.
    return
  endtry
  if empty(range) || bufnr('%') != a:S.buf
    return
  endif
  let a:S.range_buf = range.buf
  for lnum in range(range.start_row, range.end_row)
    call grug_far#mark#highlight(range.buf, 'range', lnum, lnum == range.start_row ? range.start_col : 0,
          \ lnum == range.end_row ? range.end_col : -1, 'GrugFarVisualBufrange')
  endfor
endfunction

function! s:unload(id) abort
  let S = get(s:sessions, a:id, {})
  if empty(S)
    return
  endif
  try
    let auto_save = S.opts.history.autoSave
    if auto_save.enabled && auto_save.onBufDelete
      call grug_far#history#add(S, 0)
    endif
    call timer_stop(S.timer)
    if !s:leaving
      call grug_far#actions#abort_task(S)
    endif
    if has_key(S, 'backspace')
      let &backspace = S.backspace
    endif
    call s:clear_marks(S)
    call grug_far#mark#cleanup(S)
  catch
    call grug_far#util#warn('error on cleanup! ' . v:exception . ' ' . v:throwpoint)
  finally
    call remove(s:sessions, a:id)
    execute 'autocmd! grug_far_' . a:id
    if !s:leaving
      call timer_start(0, {-> s:wipe(S.buf, a:id)})
    endif
  endtry
endfunction

" Of a deleted buffer, only the name is left.
function! s:wipe(buf, id) abort
  execute 'silent! augroup! grug_far_' . a:id
  if bufexists(a:buf) && !bufloaded(a:buf)
    execute 'silent! bwipeout!' a:buf
  endif
endfunction
