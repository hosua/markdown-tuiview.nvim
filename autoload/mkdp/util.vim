" echo message
function! mkdp#util#echo_messages(hl, msgs)
  if empty(a:msgs) | return | endif
  execute 'echohl '.a:hl
  if type(a:msgs) ==# 1
    echomsg a:msgs
  else
    for msg in a:msgs
      echom msg
    endfor
  endif
  echohl None
endfunction

" echo url
function! mkdp#util#echo_url(url)
  let l:url = 'Preview page: ' . a:url
  call mkdp#util#echo_messages('Type', l:url)
endfunction

" try open preview page
function! s:try_open_preview_page(timer_id) abort
  let l:server_status = mkdp#rpc#get_server_status()
  if l:server_status !=# 1
    let s:try_id = ''
    call mkdp#rpc#stop_server()
    call mkdp#rpc#start_server()
  endif
endfunction

" open preview page
function! mkdp#util#open_preview_page() abort
  if get(s:, 'try_id', '') !=# ''
    return
  endif
  let l:server_status = mkdp#rpc#get_server_status()
  if l:server_status ==# -1
    call mkdp#rpc#start_server()
  elseif l:server_status ==# 0
    let s:try_id = timer_start(1000, function('s:try_open_preview_page'))
  else
    call mkdp#util#open_browser()
  endif
endfunction

" auto refetch combine preview
function! mkdp#util#combine_preview_refresh() abort
  if g:mkdp_clients_active && !g:mkdp_auto_start
    call mkdp#util#open_browser()
  endif
endfunction

" open browser
function! mkdp#util#open_browser() abort
  call mkdp#rpc#open_browser()
  call mkdp#autocmd#init()
endfunction

function! mkdp#util#stop_preview() abort
  let g:mkdp_clients_active = 0
  " TODO: delete autocmd
  call mkdp#rpc#stop_server()
endfunction

" stop when a browser shows a page, open otherwise
function! mkdp#util#toggle_preview() abort
  if mkdp#rpc#get_server_status() ==# 1 && g:mkdp_clients_active
    call mkdp#util#stop_preview()
  else
    call mkdp#util#open_preview_page()
  endif
endfunction
