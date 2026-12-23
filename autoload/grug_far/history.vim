" The history of searches, in a file the user may edit.

let s:labels = map(copy(grug_far#inputs#all()), 'v:val.label')

function! s:file(S) abort
  let dir = a:S.opts.history.historyDir
  if !isdirectory(dir)
    call mkdir(dir, 'p')
  endif
  let file = dir . '/history'
  if !filereadable(file)
    call writefile([''], file)
  endif
  return file
endfunction

function! grug_far#history#add(S, notify) abort
  let values = grug_far#inputs#values(a:S)
  if join(values(values), '') ==# ''
    return
  endif
  let interpreter = a:S.interpreter ==# 'default' ? '' : '|' . a:S.interpreter
  let entry = ['', '', 'Engine: ripgrep' . interpreter]
  for input in grug_far#inputs#all()
    let lines = split(values[input.name], "\n", 1)
    call add(entry, input.label . ': ' . lines[0])
    call extend(entry, map(lines[1:], '"| " . v:val'))
  endfor

  try
    let file = s:file(a:S)
    let lines = readfile(file)
    if lines[: len(entry) - 1] !=# entry
      let lines = entry + lines
      let max = a:S.opts.history.maxHistoryLines
      if len(lines) > max
        " Not a part of an entry.
        let lines = lines[: max - 1]
        while !empty(lines) && lines[-1] !=# ''
          call remove(lines, -1)
        endwhile
      endif
      if writefile(lines, file) != 0
        throw 'cannot write ' . file
      endif
    endif
  catch
    call grug_far#util#warn('could not add to history: ' . v:exception)
    return
  endtry
  if a:notify
    call grug_far#util#info('added current search to history!')
  endif
endfunction

" The inputs in the lines of an entry, its engine and interpreter.
function! s:parse(lines) abort
  let fields = {}
  let label = ''
  for line in a:lines
    if label !=# '' && line[:1] ==# '| '
      let fields[label] .= "\n" . line[2:]
      continue
    endif
    let label = matchstr(line, '^\%(Engine\|' . join(s:labels, '\|') . '\)\ze:')
    if label !=# '' && !has_key(fields, label)
      let fields[label] = substitute(line[strlen(label) + 1 :], '^ ', '', '')
    else
      let label = ''
    endif
  endfor
  let engine = split(get(fields, 'Engine', ''), '|')
  let entry = {'engine': trim(get(engine, 0, '')), 'interpreter': trim(get(engine, 1, 'default')), 'inputs': {}}
  for input in grug_far#inputs#all()
    let entry.inputs[input.name] = get(fields, input.label, '')
  endfor
  return entry
endfunction

" The last entry, or v:null.
function! grug_far#history#last(...) abort
  let file = a:0 ? a:1 : ''
  if file ==# ''
    let file = grug_far#opts#resolve({}).history.historyDir . '/history'
  endif
  let lines = filereadable(file) ? readfile(file) : []
  let first = match(lines, '\S')
  if first < 0
    return v:null
  endif
  let end = index(lines, '', first)
  return s:parse(lines[first : end < 0 ? -1 : end - 1])
endfunction

function! grug_far#history#open(S) abort
  let title = grug_far#opts#icon(a:S, 'historyTitle')
  let title = (title ==# '' ? ' ' : title) . 'History (press <:q> or <:bd> to close) '
  call grug_far#window#file(s:file(a:S), title, a:S.opts.historyWindow)
  setlocal bufhidden=wipe nobuflisted noswapfile autoread
  setfiletype grug-far-history
  execute printf('syntax match GrugFarInputLabel /^\%%(Engine\|%s\)\ze:/', join(s:labels, '\|'))
  let b:grug_far_session = a:S.id
  call grug_far#util#map(a:S.opts.keymaps.pickHistoryEntry, '<Cmd>call grug_far#history#pick()<CR>')
  augroup grug_far_history
    autocmd! * <buffer>
    autocmd TextChanged,TextChangedI <buffer> call s:render()
  augroup END
  let b:grug_far_pick = grug_far#util#lhs(a:S.opts.keymaps.pickHistoryEntry)
  let b:grug_far_bullet = grug_far#opts#icon(a:S, 'actionEntryBullet')
  call s:render()
  call cursor(3, 1)
  stopinsert
endfunction

" The help is shown in the two empty lines at the top.
function! s:render() abort
  let missing = 2 - (getline(1) ==# '' ? 1 + (getline(2) ==# '' && line('$') > 1) : 0)
  if missing > 0
    let modified = &modified
    call append(0, repeat([''], missing))
    let &modified = modified
  endif
  let help = '(edit and save as usual if you need to, make sure to preserve format)'
  let pick = (b:grug_far_bullet ==# '' ? '| ' : b:grug_far_bullet) . 'Pick Entry ' . b:grug_far_pick
  call grug_far#mark#line_text(bufnr(), 1, help, 'GrugFarHelpHeader')
  call grug_far#mark#line_text(bufnr(), 2, pick, 'GrugFarHelpHeader')
endfunction

function! grug_far#history#pick() abort
  let S = grug_far#session#by_id(b:grug_far_session)
  let lnum = line('.')
  if empty(S) || getline(lnum) ==# ''
    return
  endif
  let first = search('^$', 'bnW') + 1
  let last = search('^$', 'nW')
  let entry = s:parse(getline(first, last ? last - 1 : '$'))
  if entry.engine !=# 'ripgrep'
    call grug_far#util#warn('engine "' . entry.engine . '" is not supported yet')
    return
  endif
  if &modified
    call grug_far#util#warn('the history has changes that are not saved')
    return
  endif
  close
  call grug_far#history#use(S, entry)
endfunction

function! grug_far#history#use(S, entry) abort
  call grug_far#session#ensure_open(a:S)
  if index(['default', 'vimscript'], a:entry.interpreter) < 0
    call grug_far#util#warn('replacement interpreter "' . a:entry.interpreter . '" is not supported')
  else
    call grug_far#actions#set_interpreter(a:S, a:entry.interpreter)
  endif
  call grug_far#inputs#fill(a:S, a:entry.inputs, 1)
  let win = bufwinid(a:S.buf)
  call win_gotoid(win)
  call grug_far#window#cursor(win, a:S.opts.startCursorRow, 0)
  call grug_far#actions#search(a:S)
endfunction
