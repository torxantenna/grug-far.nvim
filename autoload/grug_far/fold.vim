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

" Computes the folds again. Not with "normal! zx": when a search ends while the
" user types, ":normal" takes the place of a key. In Neovim, an option that is
" set to the value it has does nothing.
function! grug_far#fold#update(S) abort
  let win = bufwinid(a:S.buf)
  if a:S.opts.folding.enabled && win != -1
    let a:S.folds = {}
    " In Insert mode the editor computes none: again when it ends.
    let a:S.folds_late = mode() =~# '^[iR]'
    call win_execute(win, 'let b:grug_far_view = winsaveview() | setlocal foldmethod=manual foldmethod=expr | let &l:foldlevel += 1 | let &l:foldlevel -= 1 | call winrestview(b:grug_far_view) | unlet b:grug_far_view')
  endif
endfunction

function! grug_far#fold#insert_leave(S) abort
  if get(a:S, 'folds_late', 0)
    call grug_far#fold#update(a:S)
    let a:S.folds_late = 0
  endif
endfunction

function! grug_far#fold#expr(id) abort
  let S = grug_far#session#by_id(a:id)
  if empty(S) || S.folds is v:null || v:lnum < get(S.starts, 'header', 1)
    return 0
  endif
  let total = line('$')
  if get(S.folds, 'total', -1) != total
    " All the lines at once, as Vim asks for one after the other.
    let S.folds = {'total': total, 'lines': {}}
    for [lnum, _, loc] in grug_far#results#locations(S, S.starts.header, total)
      if loc.lnum || S.opts.folding.include_file_path
        let S.folds.lines[lnum] = 1
      endif
    endfor
  endif
  return has_key(S.folds.lines, v:lnum) || getline(v:lnum) ==# ' ' ? 1 : 0
endfunction

function! grug_far#fold#text(id) abort
  let S = grug_far#session#by_id(a:id)
  let loc = empty(S) ? {} : grug_far#results#at(S, v:foldstart)
  if !empty(loc) && !loc.lnum
    return loc.filename
  endif
  return (v:foldend - v:foldstart + 1) . ' matching lines: ' . getline(v:foldstart)
endfunction
