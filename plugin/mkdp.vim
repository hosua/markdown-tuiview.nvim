" The browser preview's settings (g:mkdp_*) and commands. From iamcco/markdown-preview.nvim (MIT, see
" LICENSE-markdown-preview); lua/markdown-tuiview/browser.lua starts it.
if exists('g:loaded_mkdp') | finish | endif
let g:loaded_mkdp = 1

" set to 1, the vim will open the preview window once enter the markdown
" buffer
if !exists('g:mkdp_auto_start')
  let g:mkdp_auto_start = 0
endif

" let g:mkdp_auto_open = 0
" set to 1, the vim will auto open preview window when you edit the
" markdown file

" set to 1, the vim will auto close current preview window when change
" from markdown buffer to another buffer, default 0 keeps the page open
if !exists('g:mkdp_auto_close')
  let g:mkdp_auto_close = 0
endif

" set to 1, the vim will just refresh markdown when save the buffer or
" leave from insert mode, default 0 is auto refresh markdown as you edit or
" move the cursor
if !exists('g:mkdp_refresh_slow')
  let g:mkdp_refresh_slow = 0
endif

" set to 1, the MarkdownPreview command can be use for all files,
" by default it just can be use in markdown file
if !exists('g:mkdp_command_for_global')
  let g:mkdp_command_for_global = 0
endif

" set to 1, preview server available to others in your network
" by default, the server only listens on localhost (127.0.0.1)
if !exists('g:mkdp_open_to_the_world')
  let g:mkdp_open_to_the_world = 0
endif

" use custom ip to open preview page
" default empty
if !exists('g:mkdp_open_ip')
  let g:mkdp_open_ip = ''
endif

" set to 1, echo preview page url in command line when open preview page
" default is 0
if !exists('g:mkdp_echo_preview_url')
  let g:mkdp_echo_preview_url = 0
endif

" use custom vim function to open preview page
" this function will receive url as param
if !exists('g:mkdp_browserfunc')
  let g:mkdp_browserfunc = ''
endif

" specify browser to open preview page
if !exists('g:mkdp_browser')
  let g:mkdp_browser = ''
endif

if !exists('g:mkdp_preview_options')
  let g:mkdp_preview_options = {
      \ 'mkit': {},
      \ 'katex': {},
      \ 'uml': {},
      \ 'maid': {},
      \ 'disable_sync_scroll': 0,
      \ 'sync_scroll_type': 'middle',
      \ 'hide_yaml_meta': 1,
      \ 'sequence_diagrams': {},
      \ 'flowchart_diagrams': {},
      \ 'content_editable': v:false,
      \ 'disable_filename': 0,
      \ 'toc': {}
      \ }
elseif !has_key(g:mkdp_preview_options, 'disable_filename')
  let g:mkdp_preview_options['disable_filename'] = 0
endif

" markdown css file absolute path
if !exists('g:mkdp_markdown_css')
  let g:mkdp_markdown_css = ''
endif

" highlight css file absolute path
if !exists('g:mkdp_highlight_css')
  let g:mkdp_highlight_css = ''
endif

if !exists('g:mkdp_port')
  let g:mkdp_port = ''
endif

" preview page title
" ${name} will be replace with the file name
if !exists('g:mkdp_page_title')
  let g:mkdp_page_title = '「${name}」'
endif

" recognized filetypes
if !exists('g:mkdp_filetypes')
  let g:mkdp_filetypes = ['markdown']
endif

" markdown images custom path
if !exists('g:mkdp_images_path')
  let g:mkdp_images_path = ''
endif

" combine preview window
if !exists('g:mkdp_combine_preview')
  let g:mkdp_combine_preview = 0
endif

" auto refetch combine preview contents when change markdown buffer
" only when g:mkdp_combine_preview is 1
if !exists('g:mkdp_combine_preview_auto_refresh')
  let g:mkdp_combine_preview_auto_refresh = 1
endif

" if there are any active preview client
let g:mkdp_clients_active = 0

command! MarkdownPreview lua require("markdown-tuiview.browser").open()
command! MarkdownPreviewStop lua require("markdown-tuiview.browser").stop()
command! MarkdownPreviewToggle lua require("markdown-tuiview.browser").toggle()
nnoremap <silent> <Plug>MarkdownPreview <Cmd>MarkdownPreview<CR>
inoremap <silent> <Plug>MarkdownPreview <Cmd>MarkdownPreview<CR>
nnoremap <silent> <Plug>MarkdownPreviewStop <Cmd>MarkdownPreviewStop<CR>
inoremap <silent> <Plug>MarkdownPreviewStop <Cmd>MarkdownPreviewStop<CR>
nnoremap <silent> <Plug>MarkdownPreviewToggle <Cmd>MarkdownPreviewToggle<CR>
inoremap <silent> <Plug>MarkdownPreviewToggle <Cmd>MarkdownPreviewToggle<CR>

function! s:init() abort
  augroup mkdp_init
    autocmd!
    if g:mkdp_auto_start
      execute 'autocmd BufEnter *.{md,mkd,mdown,mkdn,mdwn,' . join(g:mkdp_filetypes, ',') . '} call mkdp#util#open_preview_page()'
    endif
    if g:mkdp_combine_preview && g:mkdp_combine_preview_auto_refresh
      execute 'autocmd BufEnter *.{md,mkd,mdown,mkdn,mdwn,' . join(g:mkdp_filetypes, ',') . '} call mkdp#util#combine_preview_refresh()'
    endif
  augroup END
endfunction

call s:init()
