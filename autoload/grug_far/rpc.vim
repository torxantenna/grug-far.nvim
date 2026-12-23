" Between the editor and the binary. Every call from the binary names the
" session and task it is for: those of an older task are dropped.

" Must be scriptVersion in go/internal/app/app.go.
let s:version = 1

let s:root = expand('<sfile>:p:h:h:h')
let s:plugin = v:null
let s:started = 0

function! grug_far#rpc#register() abort
  if s:plugin is v:null
    let s:plugin = goda#configured#new('grug_far', {
          \ 'prefix': 'grug_far',
          \ 'version': s:version,
          \ 'module': 'github.com/torxantenna/grug-far.nvim/go',
          \ 'status': v:false,
          \ 'dir': s:root . '/go',
          \ })
    call s:plugin.register()
  endif
  return s:plugin
endfunction

function! grug_far#rpc#notify(method, ...) abort
  call grug_far#rpc#register()
  let args = ['grug_far', a:method] + a:000
  if s:started
    call call('goda#notify', args)
    return
  endif
  " The binary may be built now, which takes a while. The messages about it are
  " in :messages only, or they may ask for Enter.
  redraw
  echo 'grug-far: starting, and building the binary if needed...'
  silent call call('goda#notify', args)
  let s:started = 1
  redraw
  echo ''
endfunction

" Starts a task of a session: an error here ends it.
function! grug_far#rpc#start(S, method, values, files) abort
  try
    call grug_far#rpc#notify(a:method, {
          \ 'session': a:S.id,
          \ 'task': a:S.task.id,
          \ 'engine': 'ripgrep',
          \ 'request': grug_far#request#new(a:S, a:values),
          \ 'files': a:files,
          \ })
  catch
    call a:S.task.finish('error', substitute(v:exception, '^grug-far: ', '', ''), '')
  endtry
endfunction

" Calls a function of the task, if that is still the one running.
function! s:task(session, task, name, args) abort
  let S = grug_far#session#by_id(a:session)
  if empty(S) || get(S.task, 'id', 0) != a:task || !has_key(S.task, a:name)
    return
  endif
  try
    call call(S.task[a:name], a:args)
  catch
    call grug_far#util#warn(v:exception . ' (' . v:throwpoint . ')')
    throw v:exception
  endtry
endfunction

function! grug_far#rpc#args(session, task, args) abort
  call s:task(a:session, a:task, 'args', [a:args])
endfunction

function! grug_far#rpc#results(session, task, lines, files, matches) abort
  call s:task(a:session, a:task, 'results', [a:lines, a:files, a:matches])
endfunction

function! grug_far#rpc#progress(session, task, done, total, message) abort
  call s:task(a:session, a:task, 'progress', [a:done, a:total, a:message])
endfunction

function! grug_far#rpc#finish(session, task, status, error, message) abort
  call s:task(a:session, a:task, 'finish', [a:status, a:error, a:message])
endfunction

function! grug_far#rpc#write_range(session, task, lines) abort
  let S = grug_far#session#by_id(a:session)
  if empty(S) || get(S.task, 'id', 0) != a:task
    throw 'grug-far: aborted'
  endif
  call grug_far#paths#write_range(S.range, a:lines)
endfunction

" Runs the hook of the user, which calls its first argument when it is done:
" with 'error' and a message to not edit the file.
function! grug_far#rpc#before_edit(session, task, id, file, is_range) abort
  let S = grug_far#session#by_id(a:session)
  if empty(S) || get(S.task, 'id', 0) != a:task
    return
  endif
  let l:Done = function('s:hook_done', [a:id])
  try
    let l:Abort = S.opts.hooks.on_before_edit_file(l:Done, {'path': a:file, 'isBufferRange': a:is_range})
    if type(l:Abort) == v:t_func
      call add(S.task.aborts, l:Abort)
    endif
  catch
    call l:Done('error', v:exception)
  endtry
endfunction

function! s:hook_done(id, ...) abort
  let msg = ''
  if get(a:000, 0, '') ==# 'error'
    let msg = get(a:000, 1, '')
    let msg = type(msg) != v:t_string || msg ==# '' ? 'on_before_edit_file failed' : msg
  endif
  call grug_far#rpc#notify('hook_done', a:id, msg)
endfunction
