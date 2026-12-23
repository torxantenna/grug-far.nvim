" The "vimscript" replacement interpreter: the replacement is the body of a
" function, called with each match.

function! grug_far#interpreter#eval(script, matches) abort
  try
    " On the first line of the script, for the line numbers of the errors.
    execute "function! s:replace(match)\nlet match = a:match | " . a:script . "\nendfunction"
    return {'results': map(copy(a:matches), 's:string(s:replace(v:val))'), 'error': ''}
  catch
    let msg = substitute(v:exception, '^Vim\%((\a\+)\)\=:', '', '')
    return {'results': [], 'error': "Replace [vimscript]:\n" . msg}
  endtry
endfunction

function! s:string(value) abort
  return type(a:value) == v:t_string ? a:value : a:value is v:null ? '' : string(a:value)
endfunction
