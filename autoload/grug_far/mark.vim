" What is attached to the text of a buffer and moves with it: text properties
" in Vim, extmarks in Neovim. The functions of grug_far#mark#vim and
" grug_far#mark#nvim have the names and arguments of those here.
"
" Lines count from 1, and columns from 0 (as bytes). A virtual text is a list
" of [text, highlight].

let s:impl = has('nvim') ? 'grug_far#mark#nvim#' : 'grug_far#mark#vim#'

function! grug_far#mark#setup(S) abort
  call call(s:impl . 'setup', [a:S])
endfunction

function! grug_far#mark#cleanup(S) abort
  call call(s:impl . 'cleanup', [a:S])
endfunction

" Puts the start of an input (or of the results: 'header') at a line, with
" virtual lines above it.
function! grug_far#mark#input_set(S, name, lnum, above, sign) abort
  call call(s:impl . 'input_set', [a:S, a:name, a:lnum, a:above, a:sign])
endfunction

" The line where an input starts, or 0 when it was never set.
function! grug_far#mark#input_lnum(S, name) abort
  return call(s:impl . 'input_lnum', [a:S, a:name])
endfunction

" Shows text in an empty input, or none when text is ''.
function! grug_far#mark#placeholder(S, name, lnum, text) abort
  call call(s:impl . 'placeholder', [a:S, a:name, a:lnum, a:text])
endfunction

" Decorates a line of the results: the virtual text before it, a sign, and the
" virtual text after it ({'chunk': [text, highlight], 'pos': position}, or {}).
" id is that of its location, 0 without one. Again with the same id, it
" replaces what is before the line and the sign.
function! grug_far#mark#line_set(S, lnum, id, before, sign, after) abort
  call call(s:impl . 'line_set', [a:S, a:lnum, a:id, a:before, a:sign, a:after])
endfunction

" The locations in the lines first to last: a list of [lnum, id].
function! grug_far#mark#locations(S, first, last) abort
  return call(s:impl . 'locations', [a:S, a:first, a:last])
endfunction

function! grug_far#mark#clear_results(S) abort
  call call(s:impl . 'clear_results', [a:S])
endfunction

" Highlights a part of a line (end: -1 is its end) of any buffer. kind names
" those that are cleared together.
function! grug_far#mark#highlight(buf, kind, lnum, start, end, group) abort
  let len = strlen(get(getbufline(a:buf, a:lnum), 0, ''))
  let end = a:end < 0 ? len : min([a:end, len])
  if a:start < end
    call call(s:impl . 'highlight', [a:buf, a:kind, a:lnum, a:start, end, a:group])
  endif
endfunction

function! grug_far#mark#clear(buf, kind) abort
  if bufloaded(a:buf)
    call call(s:impl . 'clear', [a:buf, a:kind])
  endif
endfunction

" Conceals a part of a line of the results.
function! grug_far#mark#conceal(S, lnum, start, end, char) abort
  if has('nvim')
    call grug_far#mark#nvim#conceal(a:S, a:lnum, a:start, a:end, a:char)
  endif
endfunction

" Shows text in an empty line of any buffer.
function! grug_far#mark#line_text(buf, lnum, text, group) abort
  let kind = 'line-' . a:lnum
  call grug_far#mark#clear(a:buf, kind)
  if has('nvim')
    call nvim_buf_set_extmark(a:buf, nvim_create_namespace('grug_far:' . kind), a:lnum - 1, 0,
          \ {'virt_text': [[a:text, a:group]], 'virt_text_pos': 'overlay'})
  else
    call prop_add(a:lnum, 0, {'type': grug_far#mark#vim#type(kind, a:group), 'text': a:text,
          \ 'text_align': 'after', 'bufnr': a:buf})
  endif
endfunction
