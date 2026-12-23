" The Paths input: what it means, and the path providers.

let s:invalid_range = 'Invalid buffer range provided! '
      \ . 'Format is "buffer-range=<file_path>:<start_row>:<start_col>-<end_row>:<end_col>"'

" The paths separated by spaces or line breaks: "\ " is a space of a path.
function! grug_far#paths#split(str) abort
  let parts = split(trim(tr(a:str, "\n", ' ')), '\\\@<! \+')
  return map(parts, 'substitute(v:val, ''\\ '', " ", "g")')
endfunction

" The paths to search in, relative to cwd where they can be.
function! grug_far#paths#expand(S, str, cwd) abort
  let paths = []
  for path in grug_far#paths#split(a:str)
    let name = matchstr(path, '^<\zs.*\ze>$')
    if name !=# '' && has_key(a:S.opts.pathProviders, name)
      call extend(paths, a:S.opts.pathProviders[name]({'prevWin': a:S.prev_win}))
    else
      call add(paths, path)
    endif
  endfor
  return uniq(sort(map(paths, 's:normalize(v:val, a:cwd)')))
endfunction

function! s:normalize(path, cwd) abort
  if a:path[0] ==# '.'
    return a:path
  endif
  let path = substitute(a:path, '^\~\ze\%(/\|$\)', '\=$HOME', '')
  let path = substitute(path, '\$\(\w\+\)', '\=exists("$" . submatch(1)) ? eval("$" . submatch(1)) : submatch(0)', 'g')
  let cwd = a:cwd
  if has('win32')
    let path = tr(path, '\', '/')
    let cwd = tr(cwd, '\', '/')
  endif
  let path = substitute(path, '.\zs/\+$', '', '')
  if path ==# cwd
    return '.'
  endif
  return stridx(path, cwd . '/') == 0 ? path[strlen(cwd) + 1 :] : path
endfunction

function! grug_far#paths#buflist(_) abort
  let bufs = filter(getbufinfo({'buflisted': 1}), 'getbufvar(v:val.bufnr, "&buftype") ==# "" && v:val.name !=# ""')
  return map(bufs, 'v:val.name')
endfunction

function! grug_far#paths#buflist_cwd(params) abort
  let cwd = getcwd() . '/'
  return filter(grug_far#paths#buflist(a:params), 'stridx(tr(v:val, "\\", "/"), tr(cwd, "\\", "/")) == 0')
endfunction

function! s:files(items) abort
  let bufs = filter(map(a:items, 'v:val.bufnr'), 'v:val > 0')
  return map(uniq(sort(bufs, 'n')), 'fnamemodify(bufname(v:val), ":p")')
endfunction

function! grug_far#paths#qflist(_) abort
  return s:files(getqflist())
endfunction

function! grug_far#paths#loclist(params) abort
  return s:files(getloclist(a:params.prevWin))
endfunction

" The buffer range the Paths input is for: {} when it is not, an error is
" thrown when it is not a valid one. (engine.BufRange in Go, and where it ends.)
function! grug_far#paths#range(str) abort
  let path = get(grug_far#paths#split(a:str), 0, '')
  if stridx(path, 'buffer-range=') != 0
    return {}
  endif
  let m = matchlist(path, '^buffer-range=\(.\+\):\(\d\+\):\(\d\+\)-\(\d\+\):\(-\?\d\+\)$')
  if empty(m)
    throw 'grug-far: ' . s:invalid_range
  endif
  let buf = grug_far#util#bufnr(m[1])
  if buf == -1
    throw 'grug-far: Invalid buffer range provided! No buffer exists for the given file name.'
  endif
  call bufload(buf)

  let total = grug_far#util#line_count(buf)
  let start_row = max([1, min([str2nr(m[2]), total])])
  let end_row = max([start_row, min([str2nr(m[4]), total])])
  let lines = getbufline(buf, start_row, end_row)
  let start_col = min([str2nr(m[3]), strlen(lines[0])])
  let end_col = str2nr(m[5])
  if end_col < 0 || end_col > strlen(lines[-1])
    let end_col = strlen(lines[-1])
  endif
  let lines[-1] = strpart(lines[-1], 0, end_col)
  let lines[0] = strpart(lines[0], start_col)
  return {'file': m[1], 'buf': buf, 'lines': lines,
        \ 'eol': getbufvar(buf, '&fileformat') ==# 'dos' ? "\r\n" : "\n",
        \ 'start_row': start_row, 'start_col': start_col, 'end_row': end_row, 'end_col': end_col}
endfunction

" Replaces the text of a range.
function! grug_far#paths#write_range(range, lines) abort
  let old = getbufline(a:range.buf, a:range.start_row, a:range.end_row)
  let lines = copy(a:lines)
  if len(old) != len(a:range.lines) || (len(old) == 1
        \ ? strpart(old[0], a:range.start_col, a:range.end_col - a:range.start_col)
        \ : strpart(old[0], a:range.start_col)) !=# a:range.lines[0]
    throw 'grug-far: the buffer was changed: ' . a:range.file
  endif
  let lines[-1] .= strpart(old[-1], a:range.end_col)
  let lines[0] = strpart(old[0], 0, a:range.start_col) . lines[0]
  call grug_far#util#set_lines(a:range.buf, a:range.start_row, a:range.end_row, lines)
endfunction

" The visual selection: that of now, or the last one. {} without any.
function! grug_far#paths#selection() abort
  let visual = mode() =~# "^[vV\<C-v>]"
  if !visual && line("'<") == 0
    return {}
  endif
  let saved = getreginfo('z')
  try
    execute 'noautocmd silent normal!' (visual ? '' : 'gv') . '"zy'
    let lines = getreg('z', 1, 1)
  finally
    call setreg('z', saved)
  endtry
  let [_, start_row, start_col, _] = getpos("'<")
  let [_, end_row, end_col, _] = getpos("'>")
  let info = grug_far#paths#line_selection(start_row, end_row)
  let info.lines = lines
  let info.visual_mode = visualmode()
  if visualmode() !=# 'V'
    let info.start_col = start_col - 1
    let text = getline(end_row)
    let end_col = end_col - 1 + (&selection ==# 'exclusive' ? 0 : strlen(matchstr(text, '.', end_col - 1)))
    let info.end_col = end_col >= strlen(text) ? -1 : end_col
  endif
  return info
endfunction

function! grug_far#paths#line_selection(first, last) abort
  return {'file_name': expand('%:p:.'), 'lines': getline(a:first, a:last), 'visual_mode': 'V',
        \ 'start_row': a:first, 'start_col': 0, 'end_row': a:last, 'end_col': -1}
endfunction

function! grug_far#paths#selection_str(info) abort
  return printf('buffer-range=%s:%d:%d-%d:%d', escape(a:info.file_name, ' '),
        \ a:info.start_row, a:info.start_col, a:info.end_row, a:info.end_col)
endfunction
