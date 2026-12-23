" The input fields at the top of the buffer. Each has one line at least.

let s:inputs = [
      \ {'name': 'search', 'label': 'Search', 'icon': 'searchInput', 'trim': 0},
      \ {'name': 'replacement', 'label': 'Replace', 'icon': 'replaceInput', 'trim': 0},
      \ {'name': 'filesFilter', 'label': 'Files Filter', 'icon': 'filesFilterInput', 'trim': 1},
      \ {'name': 'flags', 'label': 'Flags', 'icon': 'flagsInput', 'trim': 1},
      \ {'name': 'paths', 'label': 'Paths', 'icon': 'pathsInput', 'trim': 1},
      \ ]
let s:names = map(copy(s:inputs), 'v:val.name')

function! grug_far#inputs#all() abort
  return s:inputs
endfunction

function! grug_far#inputs#names() abort
  return s:names
endfunction

" The first line of the results.
function! grug_far#inputs#header(S) abort
  return grug_far#mark#input_lnum(a:S, 'header')
endfunction

function! grug_far#inputs#range(S, name) abort
  let i = index(s:names, a:name)
  if i < 0
    throw 'grug-far: no such input: ' . a:name
  endif
  return [grug_far#mark#input_lnum(a:S, a:name),
        \ grug_far#mark#input_lnum(a:S, get(s:names, i + 1, 'header')) - 1]
endfunction

function! grug_far#inputs#value(S, name) abort
  let [first, last] = grug_far#inputs#range(a:S, a:name)
  let value = join(getbufline(a:S.buf, first, last), "\n")
  return s:inputs[index(s:names, a:name)].trim ? trim(value) : value
endfunction

function! grug_far#inputs#values(S) abort
  let values = {}
  for name in s:names
    let values[name] = grug_far#inputs#value(a:S, name)
  endfor
  return values
endfunction

" The input at a line: its name and lines, or {}.
function! grug_far#inputs#at(S, lnum) abort
  for name in s:names
    let [first, last] = grug_far#inputs#range(a:S, name)
    if a:lnum >= first && a:lnum <= last
      return {'name': name, 'first': first, 'last': last}
    endif
  endfor
  return {}
endfunction

" Fills in the inputs with a value in values, and empties the others when clear
" is set.
function! grug_far#inputs#fill(S, values, clear) abort
  let lines = []
  let rows = {}
  for name in s:names
    let rows[name] = len(lines) + 1
    let l:Value = get(a:values, name, v:null)
    if l:Value isnot v:null
      call extend(lines, split(l:Value, "\n", 1))
    elseif a:clear
      call add(lines, '')
    else
      let [first, last] = grug_far#inputs#range(a:S, name)
      call extend(lines, getbufline(a:S.buf, first, last))
    endif
    unlet l:Value
  endfor
  let rows.header = len(lines) + 1
  let last = grug_far#inputs#header(a:S) - 1
  if getbufline(a:S.buf, 1, last) !=# lines
    call grug_far#util#set_lines(a:S.buf, 1, last, lines)
  endif
  call grug_far#render#all(a:S, rows)
endfunction

" Turns each flag on or off, and returns which are on.
function! grug_far#inputs#toggle_flags(S, flags) abort
  let value = grug_far#inputs#value(a:S, 'flags')
  let states = []
  for flag in a:flags
    let words = split(value)
    let i = index(words, flag)
    if i >= 0
      let value = trim(substitute(' ' . value . ' ', '\V ' . escape(flag, '\') . '\ze ', '', ''))
    else
      let value = trim(value . ' ' . flag)
    endif
    call add(states, i < 0)
  endfor
  if !empty(a:flags)
    call grug_far#inputs#fill(a:S, {'flags': value}, 0)
    call grug_far#session#inputs_changed(a:S)
  endif
  return states
endfunction

function! grug_far#inputs#goto(S, name) abort
  let win = bufwinid(a:S.buf)
  call grug_far#window#cursor(win, grug_far#inputs#range(a:S, a:name)[0], 0)
endfunction

" Moves the cursor to the next input (step is 1) or the previous one (-1).
function! grug_far#inputs#goto_next(S, step) abort
  let input = grug_far#inputs#at(a:S, line('.', bufwinid(a:S.buf)))
  let i = empty(input) ? (a:step > 0 ? 0 : -1) : index(s:names, input.name) + a:step
  call grug_far#inputs#goto(a:S, s:names[i % len(s:names)])
endfunction

" Keys that would take text out of an input, or merge two of them. ----------

" Maps <Plug>(grug-far-{mode}-{key}) to what the key does now: the mapping the
" user has for it, or the key itself.
function! s:keep_mapping(mode, key) abort
  let plug = '<Plug>(grug-far-' . a:mode . '-' . tr(a:key, '<>', '()') . ')'
  let map = maparg(a:key, a:mode, 0, 1)
  if empty(map) || get(map, 'rhs', '') =~# 'grug_far#'
    execute a:mode . 'noremap <buffer> <silent>' plug a:key
  elseif has('nvim')
    " The mapping may be a Lua function.
    let map.lhs = plug
    let map.lhsraw = nvim_replace_termcodes(plug, v:true, v:true, v:true)
    silent! call remove(map, 'lhsrawalt')
    let map.buffer = 1
    call mapset(a:mode, 0, map)
  else
    let args = (map.silent ? '<silent>' : '') . (map.expr ? '<expr>' : '')
    execute a:mode . (map.noremap ? 'noremap' : 'map') '<buffer>' args plug
          \ substitute(map.rhs, '<SID>', '<SNR>' . map.sid . '_', 'g')
  endif
endfunction

function! s:plug(mode, key) abort
  return "\<Plug>(grug-far-" . a:mode . '-' . tr(a:key, '<>', '()') . ')'
endfunction

function! grug_far#inputs#map_keys(S) abort
  for key in ['p', 'P', 'o']
    call s:keep_mapping('n', key)
    execute printf('nnoremap <buffer> <nowait> <silent> %s <Cmd>call grug_far#inputs#key(%d, "%s")<CR>', key, a:S.id, key)
  endfor
  for key in ['p', 'P']
    call s:keep_mapping('x', key)
    execute printf('xnoremap <buffer> <nowait> <silent> %s <Cmd>call grug_far#inputs#visual_paste(%d, "%s")<CR>', key, a:S.id, key)
  endfor
endfunction

" On the first InsertEnter: plugins may map these keys that late.
function! grug_far#inputs#map_insert_keys(S) abort
  for key in ['<BS>', '<C-w>', '<C-u>', '<Del>']
    call s:keep_mapping('i', key)
    execute printf('imap <buffer> <expr> <silent> %s grug_far#inputs#delete_key(%d, "%s")', key, a:S.id, tr(key, '<>', '()'))
  endfor
endfunction

function! grug_far#inputs#delete_key(id, key) abort
  let S = grug_far#session#by_id(a:id)
  let input = grug_far#inputs#at(S, line('.'))
  if !empty(input) && (a:key ==# '(Del)'
        \ ? line('.') == input.last && col('.') > strlen(getline('.'))
        \ : line('.') == input.first && col('.') == 1)
    return ''
  endif
  return s:plug('i', a:key)
endfunction

function! grug_far#inputs#key(id, key) abort
  let S = grug_far#session#by_id(a:id)
  call grug_far#session#changed(S)
  let input = grug_far#inputs#at(S, line('.'))
  let [register, total, before] = [v:register, v:count1, line('$')]
  if empty(input)
    call feedkeys((v:count ? v:count : '') . '"' . register . s:plug('n', a:key), 'm')
  elseif a:key ==# 'o'
    call append(line('.'), '')
    call cursor(line('.') + 1, 1)
    call s:changed_input(S, input, before)
    startinsert
  else
    " Pasting whole lines into an empty input does not leave its empty line.
    let blank = input.first == input.last && getline('.') ==# '' && getregtype(register) ==# 'V'
    execute 'normal' '"' . register . total . s:plug('n', a:key)
    if blank
      let pos = getcurpos()
      let line = a:key ==# 'p' ? input.first : input.first + line('$') - before
      if getline(line) ==# ''
        execute 'silent' line . 'delete _'
        call cursor(pos[1] - (a:key ==# 'p'), pos[2])
      endif
    endif
    call s:changed_input(S, input, before)
  endif
endfunction

function! grug_far#inputs#visual_paste(id, key) abort
  let S = grug_far#session#by_id(a:id)
  call grug_far#session#changed(S)
  let input = grug_far#inputs#at(S, line('.'))
  let inside = !empty(input) && line('v') >= input.first && line('v') <= input.last
  let [register, total, before] = [v:register, v:count1, line('$')]
  execute 'normal' '"' . register . total . s:plug('x', a:key)
  if inside
    call s:changed_input(S, input, before)
  endif
endfunction

" The lines added or removed since the buffer had total lines are of the input.
function! s:changed_input(S, input, total) abort
  let delta = line('$') - a:total
  let rows = {}
  let after = 0
  for name in s:names + ['header']
    let rows[name] = a:S.starts[name] + (after ? delta : 0)
    let after = after || name ==# a:input.name
  endfor
  call grug_far#render#all(a:S, rows)
  call grug_far#session#inputs_changed(a:S)
endfunction
