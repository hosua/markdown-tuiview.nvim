# markdown-tuiview.nvim

Live glow markdown preview in a floating popup. Needs [popup.nvim](https://github.com/hosua/popup.nvim).

## Install

Private repo: lazy.nvim loads the local checkout, and only clones from
GitHub (which needs `gh auth setup-git`) when the checkout is missing.

```lua
-- lua/configs/lazy.lua
dev = { path = "~/dev", fallback = true },

-- lua/plugins/markdown-tuiview.lua
return { { "hosua/markdown-tuiview.nvim", dev = true, dependencies = { "hosua/popup.nvim" }, cmd = { "MarkdownTuiview", "MarkdownTuiviewToggle" }, opts = {} } }
```

## Commands

- `:MarkdownTuiview` opens the glow preview popup for the current markdown buffer (same as `:MarkdownTuiview start`)
- `:MarkdownTuiview focus` jumps into the popup
- `:MarkdownTuiviewToggle` (or `:MarkdownTuiview toggle`) opens it, or closes it when already open
- `:MarkdownTuiviewStop` (or `:MarkdownTuiview stop`) closes it
- `toggle` and `stop` run from inside the popup close that popup's session

## Default keymaps

None. Map the commands yourself, for example `<leader>gm` -> `:MarkdownTuiviewToggle<CR>`.

## Configuration

Every option, with its default:

```lua
require("markdown-tuiview").setup {
  style = "auto",      -- glow style name or JSON path
  width = 0.5,         -- popup width incl. border: fraction (<= 1) or columns (> 1)
  height = 0.9,        -- popup height incl. border: fraction (<= 1) or rows (> 1)
  position = "right",  -- "right" | "left" | "center"
  debounce_ms = 300,   -- wait after the last TextChanged before re-rendering
  takeover = true,     -- keep the rendered buffer when the source is closed (false: close the preview)
  sync_scroll = true,  -- follow the cursor's relative position
}
```

## Behaviour

- renders the buffer through `glow -w <popup width>` in a terminal buffer shown in a floating popup, writing it to a temp file
- the popup has the file name centered in the top border and a key legend in the bottom border:
  - `j/k` scroll
  - `q` close
- re-renders on save, debounced on text change, and when the editor is resized (the popup is laid out again)
- focus stays in the source window; `:MarkdownTuiview focus` enters the popup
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
make test         # headless unit tests, no dependencies
make integration  # against a throwaway XDG tree
make check        # stylua --check
```
