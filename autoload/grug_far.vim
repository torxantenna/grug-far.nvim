" The functions for the user: see doc/grug-far.txt.

function! grug_far#setup(options) abort
  call grug_far#opts#set_global(a:options)
endfunction

" Opens a new instance, and returns its name.
function! grug_far#open(...) abort
  let opts = grug_far#opts#resolve(a:0 ? a:1 : {})
  let visual = opts.visualSelectionUsage !=# 'ignore' && mode() =~# "^[vV\<C-v>]"
  return grug_far#session#open(opts, visual ? grug_far#paths#selection() : {}).name
endfunction

" The same with the visual selection, or the last one.
function! grug_far#with_visual_selection(...) abort
  return grug_far#session#open(grug_far#opts#resolve(a:0 ? a:1 : {}), grug_far#paths#selection()).name
endfunction

" :GrugFar and :GrugFarWithin
function! grug_far#command(within, engine, mods, range, line1, line2) abort
  try
    let options = {}
    if a:engine !=# ''
      let options.engine = a:engine
    endif
    if a:mods !=# ''
      let options.windowCreationCommand = a:mods . ' split'
    endif
    if a:within
      let options.visualSelectionUsage = 'operate-within-range'
    endif
    let selection = {}
    if a:range > 0
      let selection = a:line1 == line("'<") && a:line2 == line("'>")
            \ ? grug_far#paths#selection() : grug_far#paths#line_selection(a:line1, a:line2)
    endif
    call grug_far#session#open(grug_far#opts#resolve(options), selection)
  catch /^grug-far:/
    call grug_far#util#warn(substitute(v:exception, '^grug-far: ', '', ''))
  endtry
endfunction

function! grug_far#complete(lead, line, pos) abort
  return filter(['ripgrep'], 'stridx(v:val, a:lead) == 0')
endfunction

" Does an action in an instance: see |grug_far#do()|.
function! grug_far#do(instance, action, ...) abort
  let S = grug_far#session#find(a:instance)
  if empty(S)
    throw 'grug-far: no such instance: ' . string(a:instance)
  endif
  return grug_far#actions#run(S, a:action, a:0 ? a:1 : {})
endfunction

function! grug_far#toggle_instance(options) abort
  let name = get(a:options, 'instanceName', '')
  let S = grug_far#session#find(name ==# '' ? 0 : name)
  if empty(S)
    call grug_far#open(a:options)
  elseif bufwinid(S.buf) == -1
    call grug_far#session#ensure_open(S)
  else
    call grug_far#actions#run(S, 'hide', {})
  endif
endfunction

function! grug_far#has_instance(instance) abort
  return !empty(grug_far#session#find(a:instance))
endfunction

function! grug_far#is_instance_open(...) abort
  let S = grug_far#session#find(a:0 ? a:1 : v:null)
  return !empty(S) && bufwinid(S.buf) != -1
endfunction

function! grug_far#hide_instance(...) abort
  let S = grug_far#session#find(a:0 ? a:1 : v:null)
  if !empty(S)
    call grug_far#actions#run(S, 'hide', {})
  endif
endfunction

function! grug_far#kill_instance(...) abort
  let S = grug_far#session#find(a:0 ? a:1 : v:null)
  if !empty(S)
    call grug_far#actions#run(S, 'close', {})
  endif
endfunction

function! grug_far#get_status_info(...) abort
  return grug_far#do(a:0 ? a:1 : 0, 'get_status_info')
endfunction

" The visual selection (or the last one) as text, and as a range for the Paths
" input.
function! grug_far#get_visual_selection() abort
  return join(get(grug_far#paths#selection(), 'lines', []), "\n")
endfunction

function! grug_far#get_visual_selection_as_range() abort
  let selection = grug_far#paths#selection()
  return empty(selection) ? '' : grug_far#paths#selection_str(selection)
endfunction

function! grug_far#get_last_history_entry(...) abort
  return call('grug_far#history#last', a:000)
endfunction

" Runs a command, for hooks: on_finish is called with 'success', or 'error'
" and what the command wrote to stderr. Returns a function that stops it.
function! grug_far#spawn_cmd_async(cmd, on_finish) abort
  let state = {'err': [], 'done': 0}
  function! state.exit(code) abort closure
    if !state.done
      let state.done = 1
      let err = join(state.err, "\n")
      if a:code == 0
        call a:on_finish('success')
      else
        call a:on_finish('error', err ==# '' ? a:cmd[0] . ' exited with code ' . a:code : err)
      endif
    endif
  endfunction
  if has('nvim')
    let id = jobstart(a:cmd, {'stderr_buffered': v:true,
          \ 'on_stderr': {_, data, __ -> extend(state.err, data)}, 'on_exit': {_, code, __ -> state.exit(code)}})
    return {-> jobstop(id)}
  endif
  " exit_cb may be called before the last output is read: close_cb is after it.
  let job = job_start(a:cmd, {'in_io': 'null', 'out_io': 'null',
        \ 'err_cb': {_, line -> add(state.err, line)},
        \ 'close_cb': {ch -> timer_start(0, {-> state.exit(job_info(ch_getjob(ch)).exitval)})}})
  if job_status(job) ==# 'fail'
    call timer_start(0, {-> state.exit(127)})
  endif
  return {-> job_stop(job)}
endfunction

" Says what is missing.
function! grug_far#health() abort
  let checks = []
  call add(checks, [has('nvim-0.11') || (!has('nvim') && has('patch-9.1.0000')), 'Neovim 0.11 or Vim 9.1'])
  for feature in has('nvim') ? [] : ['job', 'channel', 'timers', 'textprop', 'popupwin']
    call add(checks, [has(feature), 'Vim +' . feature])
  endfor
  call add(checks, [&encoding ==? 'utf-8', "'encoding' is utf-8"])
  call add(checks, [!empty(globpath(&runtimepath, 'autoload/goda.vim', 1, 1)), 'goda.vim'])
  call add(checks, [executable('go'), 'Go, to build the binary'])
  try
    let rg = grug_far#opts#resolve({}).engines.ripgrep.path
    call add(checks, [executable(rg), 'ripgrep (' . rg . '): ' . (executable(rg) ? systemlist(shellescape(rg) . ' --version')[0] : 'not found')])
  catch /^grug-far:/
    call add(checks, [0, 'options: ' . v:exception])
  endtry
  for [ok, text] in checks
    execute 'echohl' ok ? 'None' : 'WarningMsg'
    echo (ok ? 'OK       ' : 'MISSING  ') . text
  endfor
  echohl None
endfunction
