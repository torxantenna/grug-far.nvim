" grug_far#mark with the text properties of Vim. A property goes with the text
" of its line: it is gone when the line is deleted, and back after an undo.

let s:types = {} " the property types made, of each kind

" The property type of a kind that shows a highlight group.
function! grug_far#mark#vim#type(kind, group) abort
  let name = 'grug_far:' . a:kind . ':' . a:group
  let types = get(s:types, a:kind, [])
  if index(types, name) < 0
    " start_incl: text inserted at the start of a line goes after what is
    " shown before it.
    let opts = {'start_incl': a:kind =~# '^before\|^label'}
    if a:group !=# ''
      let opts.highlight = a:group
    endif
    call prop_type_add(name, opts)
    let s:types[a:kind] = add(types, name)
  endif
  return name
endfunction

" Removes the properties of a kind, from all lines or the lines given.
function! s:remove(buf, kind, ...) abort
  if !has_key(s:types, a:kind)
    return
  endif
  let args = [{'types': s:types[a:kind], 'bufnr': a:buf, 'all': v:true}]
  call call('prop_remove', args + a:000)
endfunction

" The last line that what was shown for the inputs may have moved to, with the
" lines added since. (Looking for it in all of the results takes long.)
function! s:last(S) abort
  let total = grug_far#util#line_count(a:S.buf)
  let last = get(a:S, 'marks_last', total)
  return min([total, last + max([0, total - get(a:S, 'marks_total', total)])])
endfunction

function! s:join(chunks) abort
  return join(map(copy(a:chunks), 'v:val[0]'), '')
endfunction

" The start of an input stays where it is when text is inserted there: its line
" is tracked with the changes of the buffer (S.tracked). An undo may change many
" lines at once: then it is that of a property, which undo brings back.
function! grug_far#mark#vim#setup(S) abort
  let a:S.tracked = {}
  let a:S.input_ids = {}
  let a:S.listener = listener_add(function('s:track', [a:S.tracked]), a:S.buf)
endfunction

function! grug_far#mark#vim#cleanup(S) abort
  call listener_remove(a:S.listener)
endfunction

function! s:track(tracked, buf, start, end, added, changes) abort
  for change in a:changes
    if change.added == 0
      continue
    endif
    for [name, lnum] in items(a:tracked)
      if lnum <= change.lnum
        continue
      elseif lnum >= change.end
        let a:tracked[name] = lnum + change.added
      elseif change.added < 0
        let a:tracked[name] = max([change.lnum, min([lnum, change.end + change.added])])
      endif
    endfor
  endfor
endfunction

function! grug_far#mark#vim#input_set(S, name, lnum, above, sign) abort
  if !has_key(a:S.input_ids, a:name)
    let a:S.input_ids[a:name] = len(a:S.input_ids) + 1
  endif
  call listener_flush(a:S.buf)
  let a:S.tracked[a:name] = a:lnum
  let kind = 'input-' . a:name
  let label = 'label-' . a:name
  call s:remove(a:S.buf, kind, 1, s:last(a:S))
  call s:remove(a:S.buf, label, 1, s:last(a:S))
  call prop_add(a:lnum, 1, {'type': grug_far#mark#vim#type(kind, ''), 'id': a:S.input_ids[a:name], 'bufnr': a:S.buf})
  " A line above has a single highlight: that of its first text.
  for chunks in a:above
    let text = s:join(chunks)
    call prop_add(a:lnum, 0, {'type': grug_far#mark#vim#type(label, empty(chunks) ? '' : get(chunks[0], 1, '')),
          \ 'text': text ==# '' ? ' ' : text, 'text_align': 'above', 'bufnr': a:S.buf})
  endfor
  if !empty(a:sign)
    call prop_add(a:lnum, 1, {'type': grug_far#mark#vim#type(label, a:sign[1]), 'text': a:sign[0], 'bufnr': a:S.buf})
  endif
  if a:name ==# 'header'
    let a:S.marks_last = a:lnum
    let a:S.marks_total = grug_far#util#line_count(a:S.buf)
  endif
endfunction

function! grug_far#mark#vim#input_lnum(S, name) abort
  if !has_key(a:S.input_ids, a:name)
    return 0
  endif
  if a:S.undone
    let props = prop_list(1, {'end_lnum': -1, 'types': s:types['input-' . a:name], 'bufnr': a:S.buf})
    if !empty(props)
      return props[0].lnum
    endif
  endif
  call listener_flush(a:S.buf)
  return a:S.tracked[a:name]
endfunction

function! grug_far#mark#vim#placeholder(S, name, lnum, text) abort
  let kind = 'placeholder-' . a:name
  call s:remove(a:S.buf, kind, 1, s:last(a:S))
  if a:text !=# ''
    call prop_add(a:lnum, 0, {'type': grug_far#mark#vim#type(kind, 'GrugFarInputPlaceholder'),
          \ 'text': a:text, 'text_align': 'after', 'bufnr': a:S.buf})
  endif
endfunction

function! grug_far#mark#vim#line_set(S, lnum, id, before, sign, after) abort
  call s:remove(a:S.buf, 'before', a:lnum, a:lnum)
  if a:id
    call s:remove(a:S.buf, 'location', a:lnum, a:lnum)
    call prop_add(a:lnum, 1, {'type': grug_far#mark#vim#type('location', ''), 'id': a:id, 'bufnr': a:S.buf})
  endif
  " Vim keeps the sign of a deleted line, on the next one: show the sign in the
  " text instead.
  let sign = a:sign is v:null ? [] : [empty(a:sign) ? ['  ', ''] : [a:sign[0] . ' ', a:sign[1]]]
  for [text, group] in sign + a:before
    call prop_add(a:lnum, 1, {'type': grug_far#mark#vim#type('before', group), 'text': text, 'bufnr': a:S.buf})
  endfor
  if !empty(a:after)
    let align = a:after.pos ==# 'right_align' ? 'right' : 'after'
    call prop_add(a:lnum, 0, {'type': grug_far#mark#vim#type('after', a:after.chunk[1]),
          \ 'text': a:after.chunk[0], 'text_align': align, 'bufnr': a:S.buf})
  endif
endfunction

function! grug_far#mark#vim#locations(S, first, last) abort
  if !has_key(s:types, 'location') || a:last < a:first
    return []
  endif
  let props = prop_list(a:first, {'end_lnum': a:last, 'types': s:types.location, 'bufnr': a:S.buf})
  let single = a:first == a:last
  return map(props, '[single ? a:first : v:val.lnum, v:val.id]')
endfunction

function! grug_far#mark#vim#clear_results(S) abort
  for kind in ['location', 'before', 'after', 'results']
    call s:remove(a:S.buf, kind)
  endfor
endfunction

function! grug_far#mark#vim#highlight(buf, kind, lnum, start, end, group) abort
  call prop_add(a:lnum, a:start + 1, {'type': grug_far#mark#vim#type(a:kind, a:group), 'length': a:end - a:start, 'bufnr': a:buf})
endfunction

function! grug_far#mark#vim#clear(buf, kind) abort
  call s:remove(a:buf, a:kind)
endfunction
