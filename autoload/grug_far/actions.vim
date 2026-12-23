" What the keys of the buffer do, and grug_far#do().

" name is the function s:do_{name}, keymap that of the option.
let s:actions = [
      \ {'name': 'help', 'keymap': 'help', 'text': 'Help',
      \  'description': 'Open up help window.'},
      \ {'name': 'replace', 'keymap': 'replace', 'text': 'Replace',
      \  'description': "Perform replace. Note that compared to 'Sync All', replace can also handle multiline replacements."},
      \ {'name': 'sync_all', 'keymap': 'syncLocations', 'text': 'Sync All',
      \  'description': 'Sync all result lines text (potentially manually modified) back to their originating files. You can refine the effect by manually deleting lines to exclude them.'},
      \ {'name': 'sync_line', 'keymap': 'syncLine', 'text': 'Sync Line',
      \  'description': 'Sync current result line text (potentially manually modified) back to its originating file.'},
      \ {'name': 'sync_next', 'keymap': 'syncNext', 'text': 'Sync Next',
      \  'description': 'Sync change at current line and move cursor to next match.'},
      \ {'name': 'sync_prev', 'keymap': 'syncPrev', 'text': 'Sync Prev',
      \  'description': 'Sync change at current line and move cursor to prev match.'},
      \ {'name': 'sync_file', 'keymap': 'syncFile', 'text': 'Sync File',
      \  'description': 'Sync changes within current file.'},
      \ {'name': 'history_open', 'keymap': 'historyOpen', 'text': 'History Open',
      \  'description': 'Open history window. The history window allows you to select and edit historical searches/replacements.'},
      \ {'name': 'history_add', 'keymap': 'historyAdd', 'text': 'History Add',
      \  'description': 'Add current search/replace as a history entry.'},
      \ {'name': 'search', 'keymap': 'refresh', 'text': 'Refresh',
      \  'description': 'Re-trigger search. This can be useful in situations where files have been changed externally for example.'},
      \ {'name': 'goto', 'keymap': 'gotoLocation', 'text': 'Goto',
      \  'description': 'When cursor is placed on a result file path, go to that file. When it''s placed over a result line, go to the file/line/column of the match. If a <count> is entered beforehand, go to the location corresponding to <count> result line.'},
      \ {'name': 'open_match', 'keymap': 'openLocation', 'text': 'Open',
      \  'description': 'Same as ''Goto'', but cursor stays in grug-far buffer. This can allow a quicker thumb-through result locations. Alternatively, you can use the ''--context <num>'' flag to see match contexts. If a <count> is entered beforehand, open the location corresponding to <count> result line.'},
      \ {'name': 'open_next', 'keymap': 'openNextLocation', 'text': 'Open Next',
      \  'description': "Move cursor to next result line relative to current line and trigger 'Open' action."},
      \ {'name': 'open_prev', 'keymap': 'openPrevLocation', 'text': 'Open Prev',
      \  'description': "Move cursor to previous result line relative to current line and trigger 'Open' action."},
      \ {'name': 'apply_next_change', 'keymap': 'applyNext', 'text': 'Apply Next',
      \  'description': 'Apply change at current line, remove it from buffer and move cursor to / open next change.'},
      \ {'name': 'apply_prev_change', 'keymap': 'applyPrev', 'text': 'Apply Prev',
      \  'description': 'Apply change at current line, remove it from buffer and move cursor to / open prev change.'},
      \ {'name': 'open_quickfix', 'keymap': 'qflist', 'text': 'Quickfix',
      \  'description': 'Send result lines to the quickfix list. Deleting result lines will cause them not to be included.'},
      \ {'name': 'abort', 'keymap': 'abort', 'text': 'Abort',
      \  'description': 'Abort current operation. Can be useful if you''ve ended up doing too large of a search or if you''ve changed your mind about a replacement midway.'},
      \ {'name': 'close', 'keymap': 'close', 'text': 'Close',
      \  'description': 'Close grug-far buffer/window. This is the same as `:bd` except that it will also ask you to confirm if there is a replace/sync in progress, as those would be aborted.'},
      \ {'name': 'toggle_show_search_command', 'keymap': 'toggleShowCommand', 'text': 'Toggle Show Search Command',
      \  'description': 'Toggle showing search command. Can be useful for debugging purposes.'},
      \ {'name': 'preview_location', 'keymap': 'previewLocation', 'text': 'Preview',
      \  'description': 'Preview location in a window over the results.'},
      \ {'name': 'swap_replacement_interpreter', 'keymap': 'swapReplacementInterpreter', 'text': 'Swap Replacement Interpreter',
      \  'description': 'Swap replacement interpreter with the next one: with "vimscript", the replacement is the body of a function that returns the text for each match.'},
      \ {'name': 'goto_next_input', 'keymap': 'nextInput', 'text': 'Next Input',
      \  'description': 'Goto next input. Cycles back.'},
      \ {'name': 'goto_prev_input', 'keymap': 'prevInput', 'text': 'Prev Input',
      \  'description': 'Goto prev input. Cycles back.'},
      \ ]

function! grug_far#actions#list() abort
  return s:actions
endfunction

function! grug_far#actions#key(id, name) abort
  let total = v:count
  try
    call grug_far#actions#run(grug_far#session#by_id(a:id), a:name, {'count': total})
  catch /^\%(grug-far:\|goda:\)/
    call grug_far#util#warn(substitute(v:exception, '^grug-far: ', '', ''))
  endtry
endfunction

function! grug_far#actions#run(S, name, params) abort
  if a:name !~# '^\l[a-z_]*$' || !exists('*s:do_' . a:name)
    throw 'grug-far: unknown action: ' . a:name
  endif
  if index(['abort', 'close', 'hide', 'open_quickfix'], a:name) < 0
    call grug_far#session#ensure_open(a:S)
  endif
  call grug_far#session#changed(a:S)
  return s:do_{a:name}(a:S, a:params)
endfunction

function! s:lnum(S) abort
  return line('.', bufwinid(a:S.buf))
endfunction

" Tasks --------------------------------------------------------------------

" Whether a task of one of the types runs: then the user is told.
function! s:is_busy(S, types) abort
  let type = get(a:S.task, 'type', '')
  if index(a:types, type) < 0
    return 0
  endif
  call grug_far#util#info(type . ' in progress')
  return 1
endfunction

" A new task: the functions to add to it are those of grug_far#rpc.
function! s:start_task(S, type) abort
  let a:S.last_task += 1
  let a:S.task = {'id': a:S.last_task, 'type': a:type, 'aborts': [], 'started': reltime()}
  let a:S.status = 'progress'
  let a:S.progress = 0
  return a:S.task
endfunction

" Stops the task that runs, and returns its type, or ''.
function! grug_far#actions#abort_task(S) abort
  if empty(a:S.task)
    return ''
  endif
  let task = a:S.task
  let a:S.task = {}
  call timer_stop(get(task, 'timer', 0))
  try
    call grug_far#rpc#notify('abort', a:S.id)
  catch
    " Without the binary, nothing runs.
  endtry
  for l:Abort in task.aborts
    call l:Abort()
  endfor
  if task.type !=# 'search'
    call setbufvar(a:S.buf, '&modifiable', 1)
  endif
  return task.type
endfunction

function! s:do_abort(S, _) abort
  let type = grug_far#actions#abort_task(a:S)
  if type ==# ''
    return
  endif
  let a:S.status = ''
  let a:S.message = type . ' aborted!'
  call grug_far#render#header(a:S)
  call grug_far#fold#update(a:S)
  if type !=# 'search'
    call s:checktime()
  endif
  call grug_far#util#info('task aborted!')
endfunction

" Reloads the files that were changed, as Neovim does.
function! s:checktime() abort
  let autoread = &g:autoread
  set autoread
  try
    silent! checktime
  finally
    let &g:autoread = autoread
  endtry
endfunction

function! s:do_search(S, _) abort
  call grug_far#actions#search(a:S)
endfunction

function! grug_far#actions#search(S) abort
  if s:is_busy(a:S, ['sync', 'replace'])
    return
  endif
  call timer_stop(a:S.timer)
  call grug_far#actions#abort_task(a:S)
  let S = a:S
  let task = s:start_task(S, 'search')
  let S.stats = {'matches': 0, 'files': 0}
  let S.message = ''
  let values = grug_far#inputs#values(S)
  let S.last_inputs = values
  let state = {'cleared': 0, 'args': []}

  " The old results stay until there are new ones, for less flicker.
  function! task.clear() abort closure
    if !state.cleared
      let state.cleared = 1
      call timer_stop(task.timer)
      call grug_far#results#clear(S)
      call task.show_command()
    endif
  endfunction
  function! task.show_command() abort closure
    if S.show_command && !empty(state.args)
      call grug_far#results#append_command(S, state.args)
    endif
  endfunction
  function! task.args(args) abort closure
    let state.args = a:args
    if state.cleared
      call task.show_command()
    endif
  endfunction
  function! task.results(lines, files, matches) abort closure
    call task.clear()
    call grug_far#results#append(S, a:lines)
    let S.progress += 1
    let S.stats.files += a:files
    let S.stats.matches += a:matches
    call grug_far#render#header(S)
    call s:own_change(S)
  endfunction
  function! task.finish(status, error, message) abort closure
    call task.clear()
    let S.task = {}
    let S.status = a:status
    let S.message = a:message
    if a:status ==# 'error'
      let S.stats = {}
      call grug_far#results#set_error(S, a:error)
      call task.show_command()
    elseif a:error !=# ''
      call grug_far#results#append_warning(S, a:error)
      let win = bufwinid(S.buf)
      let S.message = win != -1 && grug_far#util#line_count(S.buf) < winheight(win)
            \ ? ' warnings!' : ' warnings, see end of buffer!'
    endif
    call grug_far#render#header(S)
    call grug_far#fold#update(S)
    call s:own_change(S)
  endfunction
  let task.timer = timer_start(100, {-> S.task is task && !state.cleared ? [task.clear(), s:own_change(S)] : 0})
  call grug_far#rpc#start(S, 'search', values, [])
endfunction

" The text was changed, but not by the user.
function! s:own_change(S) abort
  let a:S.tick = getbufvar(a:S.buf, 'changedtick')
endfunction

function! s:progress_message(name, done, total) abort
  return printf('%s %d / %d (buffer temporarily not modifiable)', a:name, a:done, a:total)
endfunction

" A task that writes files: the buffer cannot be changed until it is done.
" l:Done is called when it succeeded.
function! s:edit(S, name, values, files, total, Done) abort
  let S = a:S
  let name = a:name
  let l:Done = a:Done
  let task = s:start_task(S, name)
  let state = {'done': 0, 'total': a:total}
  call setbufvar(S.buf, '&modifiable', 0)
  let S.message = s:progress_message(name, 0, a:total)
  call grug_far#render#header(S)

  function! task.progress(done, total, message) abort closure
    let S.progress += 1
    let state.done = a:done
    let state.total = max([a:total, state.total])
    let S.message = a:message !=# '' ? a:message : s:progress_message(name, state.done, state.total)
    call grug_far#render#header(S)
  endfunction
  function! task.finish(status, error, message) abort closure
    let S.task = {}
    let S.status = a:status
    call setbufvar(S.buf, '&modifiable', 1)
    call s:checktime()
    if a:status ==# 'error'
      let S.message = name . ' failed!'
      call grug_far#results#set_error(S, a:error)
    else
      call grug_far#results#append_warning(S, a:error)
      let time = float2nr(reltimefloat(reltime(task.started)) * 1000)
      let S.message = a:message !=# '' ? a:message
            \ : name . ' completed' . (S.opts.reportDuration ? ' in ' . time . 'ms!' : '!')
    endif
    call grug_far#render#header(S)
    if a:status ==# 'success'
      call l:Done()
    else
      call grug_far#util#info(S.message)
    endif
    call s:own_change(S)
  endfunction
  call grug_far#rpc#start(S, name, a:values, a:files)
endfunction

function! s:do_replace(S, _) abort
  if s:is_busy(a:S, ['replace', 'sync'])
    return
  endif
  let values = grug_far#inputs#values(a:S)
  if grug_far#request#is_empty_replace(a:S, values)
        \ && confirm('Replace matches with empty string?', "&yes\n&cancel") != 1
    let a:S.message = 'replace with empty string canceled!'
    call grug_far#render#header(a:S)
    return
  endif
  call grug_far#actions#abort_task(a:S)
  call s:edit(a:S, 'replace', values, [], 0, function('s:replaced', [a:S]))
endfunction

function! s:replaced(S) abort
  call grug_far#util#info(a:S.message)
  let auto_save = a:S.opts.history.autoSave
  if auto_save.enabled && auto_save.onReplace
    call grug_far#history#add(a:S, 0)
  endif
  if type(a:S.opts.hooks.on_after_replace_all) == v:t_func
    call a:S.opts.hooks.on_after_replace_all(a:S.name)
  endif
endfunction

" Writes the changed lines first to last into their files.
function! s:sync(S, first, last, Done) abort
  if s:is_busy(a:S, ['sync', 'replace', 'search'])
    return
  endif
  let files = grug_far#results#changed_files(a:S, a:first, a:last)
  if empty(files)
    let a:S.message = 'no changes to sync!'
    call grug_far#render#header(a:S)
    call grug_far#util#info(a:S.message)
    return
  endif
  call s:edit(a:S, 'sync', grug_far#inputs#values(a:S), files, len(files),
        \ function('s:synced', [a:S, a:first, a:last, a:Done]))
endfunction

function! s:synced(S, first, last, Done) abort
  call grug_far#results#mark_unsynced(a:S, a:first, a:last, 1)
  call a:Done()
endfunction

function! s:notify_synced() abort
  call grug_far#util#info('synced changes!')
endfunction

function! s:do_sync_all(S, _) abort
  call s:sync(a:S, grug_far#inputs#header(a:S), grug_far#util#line_count(a:S.buf),
        \ function('s:synced_all', [a:S]))
endfunction

function! s:synced_all(S) abort
  call s:notify_synced()
  let auto_save = a:S.opts.history.autoSave
  if auto_save.enabled && auto_save.onSyncAll
    call grug_far#history#add(a:S, 0)
  endif
endfunction

function! s:do_sync_line(S, _) abort
  let lnum = s:lnum(a:S)
  if lnum > grug_far#inputs#header(a:S)
    call s:sync(a:S, lnum, lnum, function('s:notify_synced'))
  endif
endfunction

function! s:do_sync_file(S, _) abort
  let loc = grug_far#results#at_cursor(a:S)
  if empty(loc)
    return
  endif
  let lnums = map(filter(s:all(a:S), 'v:val[2].filename ==# loc.filename'), 'v:val[0]')
  call s:sync(a:S, lnums[0], lnums[-1], function('s:notify_synced'))
endfunction

" All locations, in the order of their lines.
function! s:all(S) abort
  return grug_far#results#locations(a:S, grug_far#inputs#header(a:S), grug_far#util#line_count(a:S.buf))
endfunction

" Changes ------------------------------------------------------------------

function! s:apply_change(S, step, params) abort
  let S = a:S
  let win = bufwinid(S.buf)
  let lnum = s:lnum(S)
  let loc = grug_far#results#at(S, lnum)
  if empty(loc) || !loc.lnum || s:is_busy(S, ['sync', 'replace', 'search'])
    return
  endif
  call grug_far#window#keep_all()

  " Those of a line of the file are the old and the new text.
  let all = s:all(S)
  let own = filter(copy(all), 'v:val[2].filename ==# loc.filename && v:val[2].lnum == loc.lnum')
  let [first, last] = [own[0][0], own[-1][0]]
  call s:goto_match(S, {'step': a:step, 'uncounted': 1})
  if get(a:params, 'open_location', 1)
    call s:open_location(S, 0)
  endif

  call s:sync(S, first, last, function('s:applied', [S, loc, first, last, a:params]))
endfunction

function! s:applied(S, loc, first, last, params) abort
  if get(a:params, 'notify', 0)
    call s:notify_synced()
  endif
  if get(a:params, 'remove_synced', 1)
    call s:remove_lines(a:S, a:loc, a:first, a:last)
  endif
endfunction

" Removes lines of the results, and what they leave without a use: the
" separator next to them, or all of the file with the empty line before it.
function! s:remove_lines(S, loc, first, last) abort
  let [first, last] = [a:first, a:last]
  let rest = filter(s:all(a:S), 'v:val[2].filename ==# a:loc.filename')
  let path = filter(copy(rest), '!v:val[2].lnum')
  let above = filter(copy(rest), 'v:val[2].lnum && v:val[0] < first')
  let below = filter(copy(rest), 'v:val[0] > last')
  if empty(above) && empty(below) && !empty(path)
    let first = path[0][0]
    let header = grug_far#inputs#header(a:S)
    let total = grug_far#util#line_count(a:S.buf)
    if first > header && getbufline(a:S.buf, first - 1) ==# ['']
      let first -= 1
    elseif last < total && getbufline(a:S.buf, last + 1) ==# ['']
      let last += 1
    endif
    if first <= header && last >= total
      call grug_far#util#set_lines(a:S.buf, first, last, [''])
      let a:S.empty = 1
      call grug_far#render#header(a:S)
      return
    endif
  elseif !empty(above) && above[-1][0] < first - 1
    let first = above[-1][0] + 1
  elseif !empty(below) && below[0][0] > last + 1
    let last = below[0][0] - 1
  endif
  let header = grug_far#inputs#header(a:S)
  call grug_far#util#set_lines(a:S.buf, first, last, [])
  if first <= header
    call grug_far#render#all(a:S, extend({'header': header}, a:S.starts, 'keep'))
  endif
endfunction

function! s:do_apply_next_change(S, params) abort
  call s:apply_change(a:S, 1, a:params)
endfunction

function! s:do_apply_prev_change(S, params) abort
  call s:apply_change(a:S, -1, a:params)
endfunction

function! s:do_sync_next(S, _) abort
  call s:apply_change(a:S, 1, {'open_location': 0, 'remove_synced': 0, 'notify': 1})
endfunction

function! s:do_sync_prev(S, _) abort
  call s:apply_change(a:S, -1, {'open_location': 0, 'remove_synced': 0, 'notify': 1})
endfunction

" Navigation ---------------------------------------------------------------

" Moves the cursor to the match with the number params.count, or to the next
" one (step: 1) or the previous one (-1). Returns whether there is one.
function! s:goto_match(S, params) abort
  let step = get(a:params, 'step', 0)
  let lnum = s:lnum(a:S)
  let all = filter(s:all(a:S), 'v:val[2].lnum')
  if step
    let start = grug_far#results#at(a:S, lnum)
    if !get(a:params, 'uncounted', 0)
      call filter(all, 'v:val[2].count')
    endif
    if step < 0
      call reverse(all)
    endif
    let next = filter(copy(all), '(v:val[0] - lnum) * step > 0 && '
          \ . '(empty(start) || v:val[2].filename !=# start.filename || v:val[2].lnum != start.lnum)')
    if empty(next) && get(a:params, 'wrap', 0)
      let next = all
    endif
  else
    let number = get(a:params, 'count', 0)
    if !number
      return !empty(grug_far#results#at(a:S, lnum))
    endif
    let next = filter(all, 'v:val[2].count == number')
  endif
  if empty(next)
    return 0
  endif
  call grug_far#window#cursor(bufwinid(a:S.buf), next[0][0], 0,
        \ 'execute "normal! m`"' . (a:S.opts.centerOnNavigation ? ' | normal! zz' : ''))
  call grug_far#results#update_current(a:S)
  return 1
endfunction

function! s:do_goto_match(S, params) abort
  return s:goto_match(a:S, {'count': get(a:params, 'count', 0)})
endfunction

function! s:do_goto_next_match(S, params) abort
  return s:goto_match(a:S, {'step': 1, 'wrap': get(a:params, 'wrap', 0), 'uncounted': get(a:params, 'includeUncounted', 0)})
endfunction

function! s:do_goto_prev_match(S, params) abort
  return s:goto_match(a:S, {'step': -1, 'wrap': get(a:params, 'wrap', 0), 'uncounted': get(a:params, 'includeUncounted', 0)})
endfunction

function! s:do_goto_location(S, _) abort
  let loc = grug_far#results#at_cursor(a:S)
  if empty(loc)
    return
  endif
  let [win, _] = grug_far#window#target(a:S)
  stopinsert
  call win_gotoid(win)
  normal! m'
  let path = grug_far#window#path(a:S, loc)
  let buf = grug_far#util#bufnr(path)
  if buf == -1
    execute 'silent! hide edit' fnameescape(path)
  else
    execute 'silent hide buffer' buf
    call grug_far#window#keep(buf)
  endif
  call cursor(max([loc.lnum, 1]), max([loc.col, 1]))
  silent! normal! zv
endfunction

function! s:do_goto(S, params) abort
  call s:goto_match(a:S, a:params)
  call s:do_goto_location(a:S, {})
endfunction

function! s:open_location(S, scratch) abort
  let loc = grug_far#results#at_cursor(a:S)
  if !empty(loc)
    call grug_far#window#show(a:S, loc, a:scratch)
    if a:S.opts.highlightCurrentMatch
      call grug_far#session#highlight_match(a:S, loc)
    endif
  endif
endfunction

function! s:do_open_location(S, _) abort
  call s:open_location(a:S, a:S.opts.openTargetWindow.useScratchBuffer)
endfunction

function! s:do_open_match(S, params) abort
  call s:goto_match(a:S, a:params)
  call s:do_open_location(a:S, {})
endfunction

function! s:open_next(S, step) abort
  if s:goto_match(a:S, {'step': a:step})
    call s:do_open_location(a:S, {})
  else
    call s:do_goto_first_input(a:S, {})
  endif
endfunction

function! s:do_open_next(S, _) abort
  call s:open_next(a:S, 1)
endfunction

function! s:do_open_prev(S, _) abort
  call s:open_next(a:S, -1)
endfunction

function! s:do_preview_location(S, _) abort
  let loc = grug_far#results#at_cursor(a:S)
  if !empty(loc)
    call win_gotoid(bufwinid(a:S.buf))
    call grug_far#window#preview(a:S, loc)
  endif
endfunction

function! s:do_open_quickfix(S, _) abort
  let items = []
  for [lnum, _, loc] in s:all(a:S)
    if loc.lnum && loc.col && loc.sign !=# 'removed'
      call add(items, {'filename': grug_far#window#path(a:S, loc), 'lnum': loc.lnum, 'col': loc.col,
            \ 'text': getbufline(a:S.buf, lnum)[0]})
    endif
  endfor
  if empty(items)
    return
  endif
  let title = 'Grug FAR results' . grug_far#util#ellide(
        \ tr(grug_far#inputs#value(a:S, 'search'), "\n", ' '), a:S.opts.maxSearchCharsInTitles, ' for: ')
  call setqflist([], ' ', {'items': items, 'title': title})
  call grug_far#session#ensure_open(a:S)
  let [win, is_new] = grug_far#window#target(a:S)
  stopinsert
  call win_gotoid(win)
  botright copen
  if is_new
    call win_gotoid(win)
    silent! cfirst
  endif
endfunction

" The rest -----------------------------------------------------------------

function! s:do_help(S, _) abort
  let lines = [[['  ', ''], ['Actions:', 'GrugFarHelpWinHeader']]]
  let width = 0
  for action in s:actions
    let lhs = grug_far#util#lhs(a:S.opts.keymaps[action.keymap])
    let lhs = lhs ==# '' ? '(unbound)' : lhs
    let width = max([width, strlen(action.text) + strlen(lhs)])
  endfor
  for action in s:actions
    let lhs = grug_far#util#lhs(a:S.opts.keymaps[action.keymap])
    let lhs = lhs ==# '' ? '(unbound)' : lhs
    call add(lines, [
          \ ['   - ', 'GrugFarHelpWinActionPrefix'], [action.text, 'GrugFarHelpWinActionText'],
          \ [' ', ''], [lhs, 'GrugFarHelpWinActionKey'],
          \ [repeat(' ', width - strlen(action.text) - strlen(lhs) + 3), ''],
          \ [action.description, 'GrugFarHelpWinActionDescription']])
  endfor
  let title = grug_far#opts#icon(a:S, 'helpTitle')
  call win_gotoid(bufwinid(a:S.buf))
  stopinsert
  call grug_far#window#float(a:S, lines,
        \ (title ==# '' ? ' ' : title) . 'Help (press <q> or <esc> to close) ', a:S.opts.helpWindow)
endfunction

function! s:do_history_open(S, _) abort
  if !s:is_busy(a:S, ['sync', 'replace'])
    call win_gotoid(bufwinid(a:S.buf))
    call grug_far#history#open(a:S)
  endif
endfunction

function! s:do_history_add(S, _) abort
  call grug_far#history#add(a:S, 1)
endfunction

function! s:do_close(S, _) abort
  let type = get(a:S.task, 'type', 'search')
  if type !=# 'search' && confirm(type . ' task will be aborted. '
        \ . 'Are you sure you want to close grug-far buffer?', "&yes\n&cancel") != 1
    return
  endif
  let win = bufwinid(a:S.buf)
  let close = win != -1 && win == a:S.initial_win && win != a:S.prev_win && winnr('$') > 1
  if mode() =~# '^[iR]'
    stopinsert
  endif
  if close
    call win_execute(win, 'setlocal bufhidden=hide | close!')
  endif
  if bufexists(a:S.buf)
    execute 'bwipeout!' a:S.buf
  endif
  if close && win_id2win(a:S.prev_win)
    call win_gotoid(a:S.prev_win)
  endif
endfunction

function! s:do_hide(S, _) abort
  let win = bufwinid(a:S.buf)
  if win != -1
    call win_execute(win, 'close!')
  endif
endfunction

function! s:do_open(S, _) abort
  call win_gotoid(bufwinid(a:S.buf))
endfunction

function! s:do_toggle_show_search_command(S, _) abort
  let a:S.show_command = !a:S.show_command
  call grug_far#util#info('show command toggled ' . (a:S.show_command ? 'on' : 'off') . '!')
  call grug_far#actions#search(a:S)
endfunction

function! grug_far#actions#set_interpreter(S, name) abort
  if a:S.interpreter !=# a:name
    let a:S.interpreter = a:name
    " A script is not complete at every key.
    let a:S.normal_mode_search = a:name ==# 'default' ? a:S.opts.normalModeSearch : v:true
  endif
endfunction

function! s:do_swap_replacement_interpreter(S, _) abort
  if s:is_busy(a:S, ['sync', 'replace'])
    return
  endif
  let names = a:S.opts.enabledReplacementInterpreters
  let name = names[(index(names, a:S.interpreter) + 1) % len(names)]
  call grug_far#actions#set_interpreter(a:S, name)
  call grug_far#render#all(a:S)
  call grug_far#util#info('swapped to replacement interpreter: ' . name . '!')
  call grug_far#actions#search(a:S)
endfunction

function! s:do_goto_input(S, params) abort
  call grug_far#inputs#goto(a:S, a:params.name)
endfunction

function! s:do_goto_first_input(S, _) abort
  call grug_far#inputs#goto(a:S, grug_far#inputs#names()[0])
endfunction

function! s:do_goto_next_input(S, _) abort
  call grug_far#inputs#goto_next(a:S, 1)
endfunction

function! s:do_goto_prev_input(S, _) abort
  call grug_far#inputs#goto_next(a:S, -1)
endfunction

function! s:do_update_input_values(S, params) abort
  if s:is_busy(a:S, ['sync', 'replace'])
    return
  endif
  call grug_far#inputs#fill(a:S, a:params.values, get(a:params, 'clear', 0))
  call s:own_change(a:S)
  call grug_far#session#inputs_changed(a:S)
endfunction

function! s:do_toggle_flags(S, params) abort
  return grug_far#inputs#toggle_flags(a:S, a:params.flags)
endfunction

function! s:do_get_status_info(S, _) abort
  return {'status': a:S.status, 'stats': copy(a:S.stats), 'actionMessage': a:S.message,
        \ 'engineType': 'ripgrep', 'interpreterType': a:S.interpreter,
        \ 'normalModeSearch': a:S.normal_mode_search, 'inputs': copy(a:S.last_inputs)}
endfunction
