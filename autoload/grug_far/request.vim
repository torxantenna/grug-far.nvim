" What is sent to the binary (engine.Request in Go).

function! s:flags(S, values) abort
  return split(a:S.opts.engines.ripgrep.extraArgs) + split(a:values.flags)
endfunction

" Whether the results show what is to be replaced.
function! grug_far#request#is_replacing(S, values) abort
  return a:values.replacement !=# ''
        \ || match(s:flags(a:S, a:values), '^\%(--replace\%(=.*\)\?\|-r\)$') >= 0
endfunction

" Whether a replace would remove the matches.
function! grug_far#request#is_empty_replace(S, values) abort
  let flags = s:flags(a:S, a:values)
  let i = match(flags, '^\%(--replace\%(=.*\)\?\|-r\)$')
  return a:S.interpreter ==# 'default' && a:values.replacement ==# ''
        \ && (i < 0 || flags[i] ==# '--replace=')
endfunction

function! grug_far#request#new(S, values) abort
  let win = bufwinid(a:S.buf)
  let cwd = win == -1 ? getcwd() : getcwd(win)
  let a:S.cwd = cwd
  let opts = a:S.opts
  let engine = opts.engines.ripgrep
  let range = grug_far#paths#range(a:values.paths)
  let a:S.range = range
  return {
        \ 'cwd': cwd,
        \ 'inputs': extend(copy(a:values), {
        \   'paths': empty(range) ? grug_far#paths#expand(a:S, a:values.paths, cwd) : []}),
        \ 'options': {
        \   'path': engine.path,
        \   'extraArgs': engine.extraArgs,
        \   'showReplaceDiff': engine.showReplaceDiff ? v:true : v:false,
        \   'minSearchChars': opts.minSearchChars,
        \   'maxSearchMatches': opts.maxSearchMatches is v:null ? 0 : opts.maxSearchMatches,
        \   'maxLineLength': opts.maxLineLength,
        \   'maxWorkers': opts.maxWorkers,
        \ },
        \ 'bufrange': empty(range) ? v:null : filter(copy(range), 'v:key !~# "^end\\|^buf"'),
        \ 'script': a:S.interpreter ==# 'default' ? v:false : v:true,
        \ 'has_edit_hook': type(opts.hooks.on_before_edit_file) == v:t_func ? v:true : v:false,
        \ }
endfunction
