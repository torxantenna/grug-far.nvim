" grug-far: find and replace with ripgrep, in a buffer.

if exists('g:loaded_grug_far')
  finish
endif
let g:loaded_grug_far = 1

if has('nvim') ? !has('nvim-0.11')
      \ : !(has('patch-9.1.0000') && has('job') && has('channel') && has('timers') && has('textprop') && has('popupwin'))
  echohl WarningMsg
  echomsg 'grug-far needs Neovim 0.11 or later, or Vim 9.1 or later with +job, +channel, +timers, +textprop and +popupwin'
  echohl None
  finish
endif

command! -nargs=? -range -bar -complete=customlist,grug_far#complete GrugFar
      \ call grug_far#command(0, <q-args>, <q-mods>, <range>, <line1>, <line2>)
command! -nargs=? -range -bar -complete=customlist,grug_far#complete GrugFarWithin
      \ call grug_far#command(1, <q-args>, <q-mods>, <range>, <line1>, <line2>)
