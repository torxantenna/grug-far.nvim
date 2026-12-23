" The list of results.

let s:signs = {
      \ 'removed': ['resultsRemovedIndicator', 'GrugFarResultsRemoveIndicator'],
      \ 'added': ['resultsAddedIndicator', 'GrugFarResultsAddIndicator'],
      \ 'changed': ['resultsChangeIndicator', 'GrugFarResultsChangeIndicator'],
      \ 'separator': ['resultsDiffSeparatorIndicator', 'GrugFarResultsDiffSeparatorIndicator'],
      \ }

" [text, highlight] of a sign, [] for none, v:null when there are no icons.
function! s:sign(S, name) abort
  if !a:S.opts.icons.enabled
    return v:null
  elseif !has_key(s:signs, a:name)
    return []
  endif
  return [grug_far#opts#icon(a:S, s:signs[a:name][0]), s:signs[a:name][1]]
endfunction

function! s:number_label(S, loc, current) abort
  let params = {
        \ 'max_line_number_length': get(a:loc, 'lnum_width', 0),
        \ 'max_column_number_length': get(a:loc, 'col_width', 0),
        \ 'is_context': get(a:loc, 'kind', '') ==# 'context',
        \ 'is_current_line': a:current,
        \ }
  if get(a:loc, 'lnum', 0)
    let params.line_number = a:loc.lnum
  endif
  if get(a:loc, 'col', 0)
    let params.column_number = a:loc.col
  endif
  if type(a:S.opts.lineNumberLabel) == v:t_func
    return a:S.opts.lineNumberLabel(params, a:S.opts)
  endif
  let width = max([params.max_line_number_length, 3])
  if has_key(params, 'line_number')
    let text = printf('%*d ', width, params.line_number)
  else
    let dots = grug_far#opts#icon(a:S, 'lineNumbersEllipsis')
    let dots = dots ==# '' ? ' ' : dots
    let text = repeat(' ', width - strwidth(dots)) . dots . ' '
  endif
  return [[text, a:current ? 'GrugFarResultsCursorLineNo' : 'GrugFarResultsLineNr']]
endfunction

" Shows the line of a location: its number, and its sign.
function! s:show_line(S, lnum, id, loc, after) abort
  let before = a:loc.lnum ? s:number_label(a:S, a:loc, a:id == a:S.current) : []
  call grug_far#mark#line_set(a:S, a:lnum, a:id, before,
        \ a:loc.lnum ? s:sign(a:S, a:loc.sign) : v:null, a:after)
endfunction

function! grug_far#results#clear(S) abort
  let a:S.locations = {}
  let a:S.match_count = 0
  let a:S.current = 0
  call grug_far#mark#clear_results(a:S)
  call grug_far#mark#clear(a:S.buf, 'results')
  let a:S.folds = v:null
  call grug_far#util#set_lines(a:S.buf, grug_far#inputs#header(a:S), grug_far#util#line_count(a:S.buf), [''])
  let a:S.empty = 1
  call grug_far#render#header(a:S)
endfunction

" Adds lines of text at the end, and returns the number of the first one.
function! s:append(S, lines) abort
  if a:S.empty
    let first = grug_far#inputs#header(a:S)
    let last = first
  else
    let last = grug_far#util#line_count(a:S.buf)
    let first = last + 1
  endif
  " No folds until all results are there: Vim asks for them at every change.
  let a:S.folds = v:null
  call grug_far#util#set_lines(a:S.buf, first, last, a:lines)
  let a:S.empty = 0
  return first
endfunction

function! s:append_text(S, text, group) abort
  let lines = split(a:text, "\n", 1)
  let first = s:append(a:S, lines)
  for i in range(len(lines))
    call grug_far#mark#highlight(a:S.buf, 'results', first + i, 0, -1, a:group)
  endfor
endfunction

function! grug_far#results#set_error(S, text) abort
  call grug_far#results#clear(a:S)
  call s:append_text(a:S, a:text ==# '' ? 'Unexpected error!' : a:text, 'GrugFarResultsError')
endfunction

function! grug_far#results#append_warning(S, text) abort
  if a:text !=# ''
    call s:append_text(a:S, a:text, 'GrugFarResultsWarning')
  endif
endfunction

function! grug_far#results#append_command(S, args) abort
  let lines = map(copy(a:args), 'shellescape(substitute(v:val, "\n", "\\\\n", "g"))')
  let lines = split(a:S.opts.engines.ripgrep.path . ' ' . join(lines, " \\\n"), "\n")
  let first = s:append(a:S, ['Search Command:'] + lines + ['', ''])
  call grug_far#mark#highlight(a:S.buf, 'results', first, 0, -1, 'GrugFarResultsCmdHeader')
endfunction

" Adds lines of the results of the engine (engine.Line in Go).
function! grug_far#results#append(S, lines) abort
  let first = s:append(a:S, map(copy(a:lines), 'v:val.text'))
  let label = a:S.opts.resultLocation
  let conceal = !a:S.opts.wrap && type(a:S.opts.filePathConceal) == v:t_func
  let lnum = first - 1
  for line in a:lines
    let lnum += 1
    for hl in get(line, 'highlights', [])
      call grug_far#mark#highlight(a:S.buf, 'results', lnum, hl.start, hl.end, hl.group)
    endfor
    if line.kind ==# ''
      continue
    elseif line.kind ==# 'separator'
      call grug_far#mark#line_set(a:S, lnum, 0, s:number_label(a:S, line, 0), s:sign(a:S, 'separator'), {})
      continue
    endif

    let loc = extend({'lnum': 0, 'col': 0, 'sign': '', 'count': 0}, line)
    let after = {}
    if get(line, 'counted', v:false)
      let a:S.match_count += 1
      let loc.count = a:S.match_count
      if label.showNumberLabel
        let after = {'chunk': [printf(label.numberLabelFormat, loc.count), 'GrugFarResultsNumberLabel'],
              \ 'pos': label.numberLabelPosition}
      endif
    endif
    let a:S.last_location += 1
    let a:S.locations[a:S.last_location] = loc
    call s:show_line(a:S, lnum, a:S.last_location, loc, after)
    if conceal && !loc.lnum
      let range = a:S.opts.filePathConceal({'file_path': loc.text, 'window_width': winwidth(bufwinid(a:S.buf))})
      if !empty(range)
        call grug_far#mark#conceal(a:S, lnum, range[0], range[1], a:S.opts.filePathConcealChar)
      endif
    endif
  endfor
endfunction

" The locations in the lines first to last: a list of [lnum, id, location].
function! grug_far#results#locations(S, first, last) abort
  let found = []
  for [lnum, id] in grug_far#mark#locations(a:S, a:first, a:last)
    if has_key(a:S.locations, id)
      call add(found, [lnum, id, a:S.locations[id]])
    endif
  endfor
  return found
endfunction

" The location of a line, or {}.
function! grug_far#results#at(S, lnum) abort
  let found = grug_far#results#locations(a:S, a:lnum, a:lnum)
  return empty(found) ? {} : found[0][2]
endfunction

function! grug_far#results#at_cursor(S) abort
  return grug_far#results#at(a:S, line('.', bufwinid(a:S.buf)))
endfunction

" Whether a line can be written to the file of its location.
function! grug_far#results#is_editable(loc) abort
  return a:loc.lnum && a:loc.sign !=# 'removed' && !get(a:loc, 'readonly', v:false)
endfunction

" The lines to write into the files: engine.ChangedFile in Go.
function! grug_far#results#changed_files(S, first, last) abort
  let replacing = grug_far#request#is_replacing(a:S, grug_far#inputs#values(a:S))
  let files = {}
  let order = []
  for [lnum, _, loc] in grug_far#results#locations(a:S, a:first, a:last)
    let text = getbufline(a:S.buf, lnum)[0]
    if !grug_far#results#is_editable(loc) || (text ==# loc.text && !replacing)
      continue
    endif
    if !has_key(files, loc.filename)
      let files[loc.filename] = {'filename': loc.filename, 'lines': []}
      call add(order, files[loc.filename])
    endif
    call add(files[loc.filename].lines, {'lnum': loc.lnum, 'text': text})
  endfor
  return order
endfunction

" Updates the signs of lines that differ from those in the files. With synced,
" they were just written there.
function! grug_far#results#mark_unsynced(S, first, last, synced) abort
  let first = max([a:first, grug_far#inputs#header(a:S)])
  let replacing = grug_far#request#is_replacing(a:S, grug_far#inputs#values(a:S))
  if replacing && a:S.opts.engines.ripgrep.showReplaceDiff
    return
  endif
  for [lnum, id, loc] in grug_far#results#locations(a:S, first, min([a:last, grug_far#util#line_count(a:S.buf)]))
    if !grug_far#results#is_editable(loc)
      continue
    endif
    let text = getbufline(a:S.buf, lnum)[0]
    if a:synced
      let loc.text = text
    endif
    let sign = !a:synced && (replacing || text !=# loc.text) ? 'changed' : ''
    if sign !=# loc.sign
      let loc.sign = sign
      call s:show_line(a:S, lnum, id, loc, {})
    endif
  endfor
endfunction

" Highlights the line number under the cursor.
function! grug_far#results#update_current(S) abort
  let win = bufwinid(a:S.buf)
  let last = line('$', win)
  let found = grug_far#results#locations(a:S, line('.', win), line('.', win))
  let id = empty(found) || !found[0][2].lnum ? 0 : found[0][1]
  if id == a:S.current
    return
  endif
  let [old, a:S.current] = [a:S.current, id]
  if old
    " Most likely where it was: all lines are searched only when it moved.
    for range in [[a:S.current_lnum, a:S.current_lnum], [grug_far#inputs#header(a:S), last]]
      let moved = filter(grug_far#results#locations(a:S, range[0], min([range[1], last])), 'v:val[1] == old')
      if !empty(moved)
        call s:show_line(a:S, moved[0][0], old, moved[0][2], {})
        break
      endif
    endfor
  endif
  if id
    let a:S.current_lnum = found[0][0]
    call s:show_line(a:S, found[0][0], id, found[0][2], {})
  endif
endfunction
