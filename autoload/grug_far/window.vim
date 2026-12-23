" Windows and the buffers in them: that of the results, and those where the
" locations are opened.

" Opens the window for the buffer of a session.
function! grug_far#window#open(S) abort
  let a:S.prev_win = win_getid()
  execute a:S.opts.windowCreationCommand
  let a:S.initial_win = win_getid()
  execute 'silent keepalt hide buffer' a:S.buf
  if a:S.opts.disableBufferLineNumbers
    setlocal nonumber norelativenumber
  endif
  setlocal breakindent
  let &l:wrap = a:S.opts.wrap
  let &l:breakindentopt = a:S.opts.breakindentopt
  if !a:S.opts.wrap
    setlocal conceallevel=1
  endif
  call grug_far#fold#setup(a:S)
endfunction

" Moves the cursor of a window: the line counts from 1, the column from 0.
function! grug_far#window#cursor(win, lnum, col, ...) abort
  call win_execute(a:win, printf('call cursor(%d, %d) | %s', a:lnum, a:col + 1, a:0 ? a:1 : ''))
endfunction

" The window to open a location in, and whether it is a new one.
function! grug_far#window#target(S) abort
  let where = a:S.opts.openTargetWindow.preferredLocation
  if where ==# 'prev' && win_id2win(a:S.prev_win) && a:S.prev_win != bufwinid(a:S.buf)
    return [a:S.prev_win, 0]
  endif
  let commands = {'left': 'leftabove vsplit', 'right': 'rightbelow vsplit',
        \ 'above': 'leftabove split', 'below': 'rightbelow split'}
  if !has_key(commands, where)
    let where = 'left'
  endif

  let own = getwininfo(bufwinid(a:S.buf))[0]
  let [best, best_dist] = [0, 0]
  for info in getwininfo()
    if info.tabnr != own.tabnr || info.bufnr == a:S.buf || !s:is_target(a:S, info)
      continue
    endif
    let dist = where ==# 'left' ? own.wincol - info.wincol
          \ : where ==# 'right' ? info.wincol - own.wincol
          \ : where ==# 'above' ? own.winrow - info.winrow
          \ : info.winrow - own.winrow
    let aligned = where ==# 'left' || where ==# 'right'
          \ ? info.winrow == own.winrow : info.wincol == own.wincol
    if aligned && dist > 0 && (!best || dist < best_dist)
      let [best, best_dist] = [info.winid, dist]
    endif
  endfor
  if best
    return [best, 0]
  endif

  let current = win_getid()
  noautocmd call win_gotoid(own.winid)
  execute 'noautocmd' commands[where]
  let win = win_getid()
  noautocmd call win_gotoid(own.winid)
  noautocmd call win_gotoid(current)
  return [win, 1]
endfunction

function! s:is_target(S, info) abort
  if getbufvar(a:info.bufnr, '&buftype') !=# '' && !getbufvar(a:info.bufnr, 'grug_far_scratch', 0)
    return 0
  endif
  if win_gettype(a:info.winid) !=# ''
    return 0
  endif
  for l:Filter in a:S.opts.openTargetWindow.exclude
    if type(l:Filter) == v:t_func ? l:Filter(a:info.winid) : getbufvar(a:info.bufnr, '&filetype') ==# l:Filter
      return 0
    endif
  endfor
  return 1
endfunction

" The path of the file of a location, from the current directory where it can.
function! grug_far#window#path(S, loc) abort
  let file = a:loc.filename =~# '^\%([/\\]\|\a:\)' ? a:loc.filename : a:S.cwd . '/' . a:loc.filename
  return fnamemodify(simplify(file), ':.')
endfunction

" Shows a location in the target window, and returns [window, buffer]. With
" scratch, a file not open yet is only read and highlighted, for no plugin to
" start working on it, until its window is entered.
function! grug_far#window#show(S, loc, scratch) abort
  let [win, _] = grug_far#window#target(a:S)
  let path = grug_far#window#path(a:S, a:loc)
  let buf = grug_far#util#bufnr(path)
  let new = buf == -1
  if new
    let buf = bufadd(path)
    call setbufvar(buf, '&buflisted', 1)
    if a:scratch
      call s:load_scratch(buf, path)
    endif
  endif
  call win_execute(win, 'silent keepjumps hide buffer ' . buf)
  if new && a:scratch
    call win_execute(win, 'call grug_far#window#highlight_scratch()')
  endif
  if new
    augroup grug_far_scratch
      execute printf('autocmd! * <buffer=%d>', buf)
      execute printf('autocmd BufHidden <buffer=%d> call timer_start(0, {-> grug_far#window#drop(%d)})', buf, buf)
      execute printf('autocmd WinEnter <buffer=%d> call timer_start(0, {-> grug_far#window#keep(%d)})', buf, buf)
    augroup END
  endif
  call grug_far#window#cursor(win, max([a:loc.lnum, 1]), max([a:loc.col - 1, 0]), 'silent! normal! zv')
  return [win, buf]
endfunction

function! s:load_scratch(buf, path) abort
  call setbufvar(a:buf, 'grug_far_scratch', 1)
  call setbufvar(a:buf, '&swapfile', 0)
  call setbufvar(a:buf, '&buftype', 'nofile')
  noautocmd call bufload(a:buf)
  let lines = filereadable(a:path) ? readfile(a:path) : []
  if !empty(lines) && lines[0][-1:] ==# "\r"
    call map(lines, 'substitute(v:val, "\r$", "", "")')
  endif
  call grug_far#util#set_lines(a:buf, 1, grug_far#util#line_count(a:buf), empty(lines) ? [''] : lines)
  call setbufvar(a:buf, '&modified', 0)
endfunction

function! grug_far#window#highlight_scratch() abort
  let ignore = &eventignore
  set eventignore+=FileType
  try
    silent! doautocmd <nomodeline> filetypedetect BufRead
  finally
    let &eventignore = ignore
  endtry
  if exists('g:syntax_on') && &filetype !=# ''
    let &l:syntax = &filetype
  endif
endfunction

" A buffer nobody entered goes away once it is hidden.
function! grug_far#window#drop(buf) abort
  if bufexists(a:buf) && empty(win_findbuf(a:buf)) && !getbufvar(a:buf, '&modified')
    silent! execute 'bwipeout!' a:buf
  endif
endfunction

" Makes a scratch buffer that of its file.
function! grug_far#window#keep(buf) abort
  if !bufexists(a:buf)
    return
  endif
  execute printf('autocmd! grug_far_scratch * <buffer=%d>', a:buf)
  let win = get(win_findbuf(a:buf), 0, 0)
  if getbufvar(a:buf, 'grug_far_scratch', 0) && win
    call setbufvar(a:buf, 'grug_far_scratch', 0)
    call setbufvar(a:buf, '&buftype', '')
    call setbufvar(a:buf, '&swapfile', &g:swapfile)
    call win_execute(win, 'let w:grug_far_view = winsaveview() | keepjumps silent! edit! | call winrestview(w:grug_far_view) | unlet w:grug_far_view')
  endif
endfunction

function! grug_far#window#keep_all() abort
  for info in getbufinfo({'bufloaded': 1})
    if getbufvar(info.bufnr, 'grug_far_scratch', 0)
      call grug_far#window#keep(info.bufnr)
    endif
  endfor
endfunction

" Shows lines of [text, highlight] over the window of a session.
function! grug_far#window#float(S, lines, title, config) abort
  let texts = map(copy(a:lines), 'join(map(copy(v:val), "v:val[0]"), "")')
  if !has('nvim')
    let content = []
    for i in range(len(a:lines))
      let [props, col] = [[], 1]
      for [text, group] in a:lines[i]
        if text !=# ''
          call add(props, {'col': col, 'length': strlen(text), 'type': grug_far#mark#vim#type('help', group)})
        endif
        let col += strlen(text)
      endfor
      call add(content, {'text': texts[i], 'props': props})
    endfor
    let [row, col] = win_screenpos(0)
    let win = popup_create(content, extend({
          \ 'line': row, 'col': col + 2,
          \ 'minwidth': winwidth(0) - 6, 'maxwidth': winwidth(0) - 6,
          \ 'minheight': winheight(0) / 2, 'maxheight': winheight(0) / 2,
          \ 'title': a:title, 'border': [], 'padding': [0, 0, 0, 0], 'highlight': 'Normal',
          \ 'mapping': 0, 'filter': function('s:popup_filter'), 'filtermode': 'n'}, a:config))
    call setbufvar(winbufnr(win), '&filetype', 'grug-far-help')
    return win
  endif
  let buf = nvim_create_buf(v:false, v:true)
  call nvim_buf_set_lines(buf, 0, -1, v:false, texts)
  for i in range(len(a:lines))
    let col = 0
    for [text, group] in a:lines[i]
      call grug_far#mark#highlight(buf, 'help', i + 1, col, col + strlen(text), group)
      let col += strlen(text)
    endfor
  endfor
  call setbufvar(buf, '&bufhidden', 'wipe')
  let win = s:open_float(buf, a:title, winheight(0) / 2, a:config)
  setlocal wrap nomodifiable filetype=grug-far-help
  nnoremap <buffer> <nowait> <silent> q <Cmd>close<CR>
  nnoremap <buffer> <nowait> <silent> <Esc> <Cmd>close<CR>
  return win
endfunction

function! s:open_float(buf, title, height, config) abort
  return nvim_open_win(a:buf, v:true, extend({
        \ 'relative': 'win', 'row': 0, 'col': 2, 'width': winwidth(0) - 4, 'height': max([a:height, 1]),
        \ 'footer': a:title, 'footer_pos': 'center', 'border': 'rounded', 'style': 'minimal'}, a:config))
endfunction

" For Normal mode only: the command line that ":" opens gets its keys.
function! s:popup_filter(win, key) abort
  let keys = {'j': "\<C-e>", "\<Down>": "\<C-e>", 'k': "\<C-y>", "\<Up>": "\<C-y>"}
  if a:key ==# 'q' || a:key ==# "\<Esc>"
    call popup_close(a:win)
  elseif has_key(keys, a:key) || index(["\<C-d>", "\<C-u>", "\<C-f>", "\<C-b>", 'G'], a:key) >= 0
    call win_execute(a:win, 'normal! ' . get(keys, a:key, a:key))
  elseif a:key ==# 'g'
    call win_execute(a:win, 'normal! gg')
  elseif a:key ==# ':'
    return 0
  endif
  return 1
endfunction

" Opens a file in a window over that of the session (Neovim), or in a split.
function! grug_far#window#file(path, title, config) abort
  if has('nvim')
    call s:open_float(bufadd(a:path), a:title, winheight(0) * 2 / 3, a:config)
    if &buftype ==# '' && !&modified
      silent edit
    endif
  else
    execute 'silent topleft' (&lines * 2 / 5) . 'split' fnameescape(a:path)
    let &l:statusline = '%<' . substitute(a:title, '%', '%%', 'g') . '%m'
    setlocal winfixheight nonumber norelativenumber signcolumn=no foldcolumn=0 nofoldenable
  endif
endfunction

" Shows a location in a window over that of the session.
function! grug_far#window#preview(S, loc) abort
  let path = grug_far#window#path(a:S, a:loc)
  let new = !bufexists(path)
  let buf = bufadd(path)
  let height = max([winheight(0) / 3, 1])
  let lnum = max([a:loc.lnum, 1])
  if has('nvim')
    if new
      call setbufvar(buf, '&bufhidden', 'wipe')
    endif
    call nvim_open_win(buf, v:true, extend({
          \ 'relative': 'win', 'bufpos': [line('.') - 1, col('.')], 'width': winwidth(0), 'height': height,
          \ 'focusable': v:true, 'border': 'rounded', 'style': 'minimal'}, a:S.opts.previewWindow))
    call cursor(lnum, max([a:loc.col, 1]))
    normal! zvzz
    return
  endif
  call bufload(buf)
  let win = popup_atcursor(buf, extend({
        \ 'minwidth': winwidth(0) - 4, 'maxwidth': winwidth(0) - 4, 'minheight': height, 'maxheight': height,
        \ 'firstline': max([1, lnum - height / 2]), 'border': [], 'padding': [0, 1, 0, 1],
        \ 'highlight': 'Normal', 'title': ' ' . a:loc.filename . ' ', 'mapping': 0,
        \ 'moved': 'any', 'filter': function('s:popup_filter'), 'filtermode': 'n'}, a:S.opts.previewWindow))
  if a:loc.lnum
    for match in get(a:loc, 'submatches', [])
      call matchaddpos('GrugFarCurrentMatch', [[lnum, match.col, max([1, match.end_col - match.col])]], 10, -1, {'window': win})
    endfor
  endif
endfunction
