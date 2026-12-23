" What is shown around the inputs: labels, placeholders, and the header of the
" results.

" Renders all of it. rows are the lines where the inputs and the header start,
" when they are known; otherwise they are where their marks are. An input that
" lost its line gets a blank one.
function! grug_far#render#all(S, ...) abort
  let names = grug_far#inputs#names() + ['header']
  let rows = {}
  for name in names
    let rows[name] = a:0 ? a:1[name] : grug_far#mark#input_lnum(a:S, name)
  endfor

  let [prev, shift] = [0, 0]
  for name in names
    let lnum = prev == 0 ? 1 : rows[name] + shift
    if lnum <= prev
      let stay = bufnr('%') == a:S.buf && line('.') == prev
      call grug_far#util#set_lines(a:S.buf, prev, prev - 1, [''])
      if stay
        call cursor(prev, 1)
      endif
      let shift += 1
      let lnum = prev + 1
    endif
    let total = grug_far#util#line_count(a:S.buf)
    if lnum > total
      call grug_far#util#set_lines(a:S.buf, total + 1, total, [''])
      let lnum = total + 1
    endif
    let rows[name] = lnum
    let prev = lnum
  endfor
  let a:S.starts = rows
  let a:S.undone = 0

  let opts = a:S.opts
  for input in grug_far#inputs#all()
    let label = input.label
    let hint = input.name
    if input.name ==# 'replacement' && a:S.interpreter !=# 'default'
      let label .= ' [' . a:S.interpreter . ']'
      let hint .= '_' . a:S.interpreter
    endif
    let label .= ':'
    let icon = grug_far#opts#icon(a:S, input.icon)

    let above = []
    if input.name ==# 'search'
      if opts.helpLine.enabled
        call add(above, s:help_line(a:S))
      endif
      if opts.showInputsTopPadding
        call add(above, [['', 'Normal']])
      endif
    endif
    if !opts.showCompactInputs
      call add(above, [[' ' . icon . label, 'GrugFarInputLabel']])
    endif
    let a:S.above[input.name] = len(above)
    call grug_far#mark#input_set(a:S, input.name, rows[input.name], above,
          \ opts.showCompactInputs && icon !=# '' ? [icon, 'GrugFarInputLabel'] : [])

    let text = ''
    if getbufline(a:S.buf, rows[input.name], grug_far#inputs#range(a:S, input.name)[1]) ==# ['']
      let placeholders = opts.engines.ripgrep.placeholders
      if placeholders.enabled
        let text = get(placeholders, hint, '')
      endif
      if opts.showCompactInputs
        let text = label . ' ' . text
      endif
      let newline = grug_far#opts#icon(a:S, 'newline')
      if newline !=# ''
        let text = substitute(text, '\\n', newline, 'g')
      endif
      let width = s:width(a:S) - 6
      if strdisplaywidth(text) > width
        let text = strcharpart(text, 0, width) . ' ...'
      endif
    endif
    call grug_far#mark#placeholder(a:S, input.name, rows[input.name], text)
  endfor
  call grug_far#render#header(a:S, rows.header)
endfunction

function! s:width(S) abort
  let win = bufwinid(a:S.buf)
  return win == -1 ? &columns : winwidth(win)
endfunction

function! s:help_line(S) abort
  let bullet = grug_far#opts#icon(a:S, 'actionEntryBullet')
  let bullet = bullet ==# '' ? '| ' : bullet
  let left = s:width(a:S) - 6
  let line = []
  for action in grug_far#actions#list()
    let lhs = grug_far#util#lhs(a:S.opts.keymaps[action.keymap])
    if lhs ==# ''
      continue
    endif
    let left -= strlen(action.text) + strlen(lhs) + 4 + (empty(line) ? 0 : 3)
    if !empty(line)
      if left < 0
        call add(line, [' ...', 'GrugFarHelpHeader'])
        break
      endif
      call add(line, ['   ', 'GrugFarHelpHeader'])
    endif
    call add(line, [bullet . action.text . ' ', 'GrugFarHelpHeader'])
    call add(line, [lhs, 'GrugFarHelpHeaderKey'])
  endfor
  return line
endfunction

function! s:status(S) abort
  let status = a:S.status
  if status ==# 'progress'
    let spinner = a:S.opts.spinnerStates
    return empty(spinner) ? '' : spinner[a:S.progress % len(spinner)]
  endif
  let name = get({'error': 'resultsStatusError', 'success': 'resultsStatusSuccess'}, status, 'resultsStatusReady')
  return grug_far#opts#icon(a:S, name)
endfunction

" Renders the lines above the results.
function! grug_far#render#header(S, ...) abort
  let opts = a:S.opts
  let separator = ''
  if opts.showEngineInfo
    let separator = grug_far#opts#icon(a:S, 'resultsEngineLeft') . ' ripgrep '
          \ . (a:S.interpreter ==# 'default' ? '' : '| ' . a:S.interpreter . ' ')
          \ . (a:S.normal_mode_search ? '- normal mode search ' : '')
          \ . grug_far#opts#icon(a:S, 'resultsEngineRight')
  endif
  if opts.showStatusIcon
    let separator = ' ' . s:status(a:S) . ' ' . separator
  endif

  let win = bufwinid(a:S.buf)
  let left = win == -1 ? 0 : winwidth(win) - getwininfo(win)[0].textoff * !has('nvim') - strdisplaywidth(separator)
  let separator .= repeat(opts.resultsSeparatorLineChar, max([left, 0]))

  let above = opts.showInputsBottomPadding ? [[['', 'Normal']]] : []
  call add(above, [[separator, 'GrugFarResultsHeader']])
  let info = []
  if opts.showStatusInfo
    if get(a:S.stats, 'matches', 0) > 0
      call add(info, [printf(' %d matches in %d files ', a:S.stats.matches, a:S.stats.files), 'GrugFarResultsStats'])
    endif
    if a:S.message !=# ''
      let icon = grug_far#opts#icon(a:S, 'resultsActionMessage')
      call add(info, [(icon ==# '' ? ' ' : icon) . a:S.message, 'GrugFarResultsActionMessage'])
    endif
  endif
  if !empty(info)
    call add(above, info)
  endif
  call add(above, [['', 'Normal']])
  call grug_far#mark#input_set(a:S, 'header', a:0 ? a:1 : grug_far#inputs#header(a:S), above, [])
  call a:S.notify_status(a:S.buf)
endfunction

" Neovim does not show the lines above the first one by itself.
" (https://github.com/neovim/neovim/issues/16166)
function! grug_far#render#show_top(S) abort
  let win = bufwinid(a:S.buf)
  if has('nvim') && win != -1 && line('w0', win) == 1
    call win_execute(win, 'if winsaveview().topfill < ' . a:S.above.search
          \ . ' | call winrestview({"topfill": ' . a:S.above.search . '}) | endif')
  endif
endfunction
