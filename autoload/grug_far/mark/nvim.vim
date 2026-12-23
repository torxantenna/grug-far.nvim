" grug_far#mark with the extmarks of Neovim.

let s:inputs = nvim_create_namespace('grug_far:inputs')
let s:locations = nvim_create_namespace('grug_far:locations')
let s:results = nvim_create_namespace('grug_far:results')

function! grug_far#mark#nvim#setup(S) abort
  let a:S.extmarks = {}
endfunction

function! grug_far#mark#nvim#cleanup(S) abort
endfunction

function! grug_far#mark#nvim#input_set(S, name, lnum, above, sign) abort
  let opts = {'virt_lines': a:above, 'virt_lines_above': v:true, 'virt_lines_leftcol': v:true,
        \ 'right_gravity': v:false}
  if has_key(a:S.extmarks, a:name)
    let opts.id = a:S.extmarks[a:name]
  endif
  if !empty(a:sign)
    let opts.sign_text = a:sign[0]
    let opts.sign_hl_group = a:sign[1]
  endif
  let a:S.extmarks[a:name] = nvim_buf_set_extmark(a:S.buf, s:inputs, a:lnum - 1, 0, opts)
endfunction

function! grug_far#mark#nvim#input_lnum(S, name) abort
  if !has_key(a:S.extmarks, a:name)
    return 0
  endif
  let pos = nvim_buf_get_extmark_by_id(a:S.buf, s:inputs, a:S.extmarks[a:name], {})
  return empty(pos) ? 0 : pos[0] + 1
endfunction

function! grug_far#mark#nvim#placeholder(S, name, lnum, text) abort
  let key = a:name . ':placeholder'
  if has_key(a:S.extmarks, key)
    call nvim_buf_del_extmark(a:S.buf, s:inputs, remove(a:S.extmarks, key))
  endif
  if a:text !=# ''
    let a:S.extmarks[key] = nvim_buf_set_extmark(a:S.buf, s:inputs, a:lnum - 1, 0,
          \ {'virt_text': [[a:text, 'GrugFarInputPlaceholder']], 'virt_text_pos': 'overlay'})
  endif
endfunction

function! grug_far#mark#nvim#line_set(S, lnum, id, before, sign, after) abort
  " A mark without an end stays when the text of its line is changed with "cc",
  " and becomes invalid when the line is deleted.
  let opts = {'invalidate': v:true}
  if a:id
    let opts.id = a:id
  endif
  if !empty(a:before)
    let opts.virt_text = a:before
    let opts.virt_text_pos = 'inline'
  endif
  if !empty(a:sign)
    let opts.sign_text = a:sign[0]
    let opts.sign_hl_group = a:sign[1]
  endif
  call nvim_buf_set_extmark(a:S.buf, a:id ? s:locations : s:results, a:lnum - 1, 0, opts)
  if !empty(a:after)
    call nvim_buf_set_extmark(a:S.buf, s:results, a:lnum - 1, 0,
          \ {'invalidate': v:true, 'virt_text': [a:after.chunk], 'virt_text_pos': a:after.pos})
  endif
endfunction

function! grug_far#mark#nvim#locations(S, first, last) abort
  if a:last < a:first
    return []
  endif
  let marks = nvim_buf_get_extmarks(a:S.buf, s:locations, [a:first - 1, 0], [a:last - 1, -1], {'details': v:true})
  return map(filter(marks, '!get(v:val[3], "invalid", v:false)'), '[v:val[1] + 1, v:val[0]]')
endfunction

function! grug_far#mark#nvim#clear_results(S) abort
  call nvim_buf_clear_namespace(a:S.buf, s:locations, 0, -1)
  call nvim_buf_clear_namespace(a:S.buf, s:results, 0, -1)
endfunction

function! s:namespace(kind) abort
  return a:kind ==# 'results' ? s:results : nvim_create_namespace('grug_far:' . a:kind)
endfunction

function! grug_far#mark#nvim#highlight(buf, kind, lnum, start, end, group) abort
  call nvim_buf_set_extmark(a:buf, s:namespace(a:kind), a:lnum - 1, a:start,
        \ {'end_col': a:end, 'hl_group': a:group, 'invalidate': v:true})
endfunction

function! grug_far#mark#nvim#clear(buf, kind) abort
  call nvim_buf_clear_namespace(a:buf, s:namespace(a:kind), 0, -1)
endfunction

function! grug_far#mark#nvim#conceal(S, lnum, start, end, char) abort
  call nvim_buf_set_extmark(a:S.buf, s:results, a:lnum - 1, a:start,
        \ {'end_col': a:end, 'conceal': a:char, 'hl_group': 'GrugFarResultsPath', 'invalidate': v:true})
endfunction
