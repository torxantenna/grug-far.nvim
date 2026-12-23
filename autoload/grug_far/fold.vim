" Folds: the lines of the results of a file.

function! grug_far#fold#setup(S) abort
  let folding = a:S.opts.folding
  if !folding.enabled
    setlocal foldcolumn=0
    return
  endif
  let &l:foldlevel = folding.foldlevel
  let &l:foldcolumn = folding.foldcolumn
  setlocal foldmethod=expr
  let &l:foldexpr = 'grug_far#fold#expr(' . a:S.id . ')'
  let &l:foldtext = 'grug_far#fold#text(' . a:S.id . ')'
endfunction

" Computes the folds again.
function! grug_far#fold#update(S) abort
  let win = bufwinid(a:S.buf)
  if a:S.opts.folding.enabled && win != -1
    let a:S.folds = {}
    call win_execute(win, 'let b:grug_far_view = winsaveview() | execute "normal! zx" | call winrestview(b:grug_far_view) | unlet b:grug_far_view')
  endif
endfunction

function! grug_far#fold#expr(id) abort
  let S = grug_far#session#by_id(a:id)
  if empty(S)
    return 0
  endif
  let tick = getbufvar(S.buf, 'changedtick')
  if get(S.folds, 'tick', -1) != tick
    " All the lines at once, as Vim asks for one after the other.
    let S.folds = {'tick': tick, 'lines': {}, 'header': grug_far#inputs#header(S)}
    let with_path = S.opts.folding.include_file_path
    for [lnum, _, loc] in grug_far#results#locations(S, S.folds.header, grug_far#util#line_count(S.buf))
      if loc.lnum || with_path
        let S.folds.lines[lnum] = 1
      endif
    endfor
  endif
  return has_key(S.folds.lines, v:lnum) || (v:lnum > S.folds.header && getline(v:lnum) ==# ' ') ? 1 : 0
endfunction

function! grug_far#fold#text(id) abort
  let S = grug_far#session#by_id(a:id)
  let loc = empty(S) ? {} : grug_far#results#at(S, v:foldstart)
  if !empty(loc) && !loc.lnum
    return loc.filename
  endif
  return (v:foldend - v:foldstart + 1) . ' matching lines: ' . getline(v:foldstart)
endfunction
