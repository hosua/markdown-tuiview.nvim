# markdown-tuiview.nvim

Two previews of a markdown file, from one plugin:

- **In the editor**: a full-screen reader drawn by [opentui.nvim](https://github.com/hosua/opentui.nvim) in your colour scheme, with Vim motions, search and links. It falls back to `glow` in a popup when opentui.nvim or its binary is missing.
- **In the browser**: a page with images, KaTeX and mermaid that updates as you type and scrolls with the cursor. It needs `node` and `yarn`.

Needs [popup.nvim](https://github.com/hosua/popup.nvim).

## Install

Private repo: lazy.nvim loads the local checkout, and only clones from
GitHub (which needs `gh auth setup-git`) when the checkout is missing.

```lua
-- lua/configs/lazy.lua
dev = { path = "~/dev", fallback = true },

-- lua/plugins/markdown-tuiview.lua
return {
  {
    "hosua/markdown-tuiview.nvim",
    dev = true,
    dependencies = { "hosua/opentui.nvim", "hosua/popup.nvim", "nvim-lua/plenary.nvim" },
    ft = "markdown", -- for the hint; the commands load it too
    cmd = { "MarkdownTuiview", "MarkdownTuiviewToggle", "MarkdownTuiviewStop", "MarkdownPreview", "MarkdownPreviewStop", "MarkdownPreviewToggle" },
    build = "cd app && yarn install --frozen-lockfile", -- the browser preview's server
    opts = {},
  },
}
```

## The preview in the editor

`:MarkdownTuiview` covers the editor except one cell on every side. The preview
has the keyboard until you close it; nothing behind it can be focused. The page
is read-only and has a cursor.

- **Move**
  - `h` `j` `k` `l`, `w` `b` `e`, `0` `^` `$`, `gg` `G` and the arrow keys, with counts
  - `C-d` `C-u` half a page, `C-f` `C-b` a page, `C-e` `C-y` scroll
- **Links**
  - `Tab` goes to the link nearest to the cursor, then to the next one; `Shift+Tab` goes back
  - `⏎` on a link follows it:
    - `#heading` (a table of contents) goes to that heading
    - a markdown file opens in the preview, at its `#heading` if it names one
    - another text file closes the preview and opens in the editor
    - a web link, an image or a PDF opens in the system's app
  - `C-o` goes back to where you were, also to the page before
- **Search**
  - `/` opens a small prompt at the bottom left. Matches show as you type, starting from the one nearest to the cursor, with a `2/14` count
  - `⏎` keeps the search and gives the keys back; `n` `N` or `Tab` `Shift+Tab` go through the matches
  - `Esc` ends the search
  - it does not touch Neovim's own search, its `/` register or its highlights
- **Close** with `q` or `Esc`
- the file opens where you left it, until Neovim exits. A file you did not preview yet opens at the heading the source cursor is under
- a long file is laid out in small slices, so you can move and type a search while it loads. The bottom row shows how far it is

### A window beside the source

With `focus = "source"` the preview does not take the keyboard. You go on typing
in the markdown file and the preview follows the cursor's heading.

```lua
opts = { focus = "source", position = "right" }
```

- `C-w m` (`focus_key`), `C-w w` or `:MarkdownTuiview focus` moves into the preview
- `s` goes back to the source; the preview stays open

## The preview in the browser

`:MarkdownPreview` starts a local server and opens the page. The page stays open
when you switch buffers.

- the server listens on `127.0.0.1` only, unless you set `g:mkdp_open_to_the_world`
- all `g:mkdp_*` settings of markdown-preview.nvim work. Two defaults differ:
  - `g:mkdp_auto_close` is `0`
  - the page is 1280px wide, as in Gitea. `g:mkdp_markdown_css` names a stylesheet of your own
- do not install markdown-preview.nvim next to this plugin: both define the same commands
- the code in `app/`, `autoload/mkdp/` and `plugin/mkdp.vim` comes from [iamcco/markdown-preview.nvim](https://github.com/iamcco/markdown-preview.nvim) (MIT, `LICENSE-markdown-preview`)

## Commands

- `:MarkdownTuiview` opens the preview of this buffer in the editor (same as `:MarkdownTuiview start`)
- `:MarkdownTuiviewToggle` (or `:MarkdownTuiview toggle`) opens or closes it
- `:MarkdownTuiviewStop` (or `:MarkdownTuiview stop`) closes it
- `:MarkdownTuiview focus` moves into a preview beside the source
- `:MarkdownPreview` opens the preview in the browser
- `:MarkdownPreviewToggle` (or `:MarkdownTuiview browser`) opens or closes it
- `:MarkdownPreviewStop` closes the page and stops the server

## Default keymaps

None. For example:

```lua
vim.keymap.set("n", "<leader>md", "<cmd>MarkdownTuiviewToggle<CR>", { desc = "markdown preview" })
vim.keymap.set("n", "<leader>mD", "<cmd>MarkdownPreviewToggle<CR>", { desc = "markdown preview in browser" })
```

The first time you open a markdown file, a toast names the keys you mapped to
these commands (`hint = false` turns it off).

## Configuration

Every option, with its default:

```lua
require("markdown-tuiview").setup {
  backend = "auto",       -- "auto" (opentui.nvim reader, else glow) | "mdview" | "glow"
  position = "full",      -- "full" | "right" | "left" | "center"
  focus = "preview",      -- who has the keyboard: the "preview" until it is closed, or the "source" (a window beside it)
  focus_key = "<C-w>m",   -- with focus = "source": a key in the source that moves into the preview; false for none
  style = "auto",         -- glow only: style name or JSON path
  width = 0.5,            -- width of a window that is not "full", border included: fraction (<= 1) or columns (> 1)
  height = 0.9,           -- height of a centred window: fraction (<= 1) or rows (> 1)
  debounce_ms = 150,      -- wait after the last TextChanged before the preview updates
  takeover = true,        -- glow only: keep the rendered buffer when the source is closed (false: close the preview)
  sync_scroll = true,     -- open at the source cursor's heading and, with focus = "source", follow it
  hint = true,            -- say once per markdown file which keys open the previews
}
```

## The glow popup (fallback)

Used when `backend = "glow"`, or when `backend = "auto"` and opentui.nvim or its
binary is missing. `glow` must be on your `PATH`.

![The glow popup over notes.md: the rendered text in a centred popup titled glow: notes.md, with the legend j/k scroll and q close](docs/media/popup.png)

The captures show a `[Process exited 0]` line under the rendered text. That line
comes from glow's terminal buffer. It is not an error.

![The source buffer was wiped, so the rendered output stays in a normal window named glow://notes.md](docs/media/takeover.png)


- renders the buffer through `glow -w <popup width>` in a terminal buffer shown in a floating popup, writing it to a temp file
- the popup has the file name centered in the top border and a key legend in the bottom border:
  - `j/k` scroll
  - `q` close
- re-renders on save, debounced on text change, and when the editor is resized (the popup is laid out again)
- focus stays in the source window whatever `focus` says; `:MarkdownTuiview focus` enters the popup
- source buffer deleted or wiped (`:bd`, `:bw`), or its last window closed, with `takeover = true`:
  - the rendered buffer moves into a normal window, named `glow://<file>`, and the popup closes
  - live updates stop; `q` in that buffer closes it
- source only hidden by `:e other` or `:b n`: the popup stays and resumes updating when the source is shown again
- `takeover = false`: the preview closes when the source is closed
- errors (not markdown, glow missing, popup.nvim missing) show as a popup.nvim toast

## Health

`:checkhealth markdown-tuiview`

## Development

```bash
make test         # headless unit tests (and bun test on opentui/)
make integration  # against a throwaway XDG tree
make check        # stylua --check
```
