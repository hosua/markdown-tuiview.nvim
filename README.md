# markdown-tuiview.nvim

Live glow markdown preview in a nvim terminal split

## Install

Private repo: lazy.nvim loads the local checkout, and only clones from
GitHub (which needs `gh auth setup-git`) when the checkout is missing.

```lua
-- lua/configs/lazy.lua
dev = { path = "~/dev", fallback = true },

-- lua/plugins/markdown-tuiview.lua
return { { "hosua/markdown-tuiview.nvim", dev = true, cmd = { "MarkdownTuiview", "MarkdownTuiviewToggle" }, opts = {} } }
```

## Commands

- `:MarkdownTuiview` opens the glow preview split for the current markdown buffer
- `:MarkdownTuiviewToggle` opens it, or closes it when already open
- `:MarkdownTuiviewStop` closes it

## Default keymaps

None. Map the commands yourself, for example `<leader>gm` -> `:MarkdownTuiviewToggle<CR>`.

## Configuration

Every option, with its default:

```lua
require("markdown-tuiview").setup {
  style = "auto",      -- glow style name or JSON path
  width = 0.5,         -- fraction of the editor (<= 1) or columns (> 1)
  position = "right",  -- "right" | "left"
  debounce_ms = 300,   -- wait after the last TextChanged before re-rendering
  auto_close = true,   -- close when the source buffer is hidden everywhere
  sync_scroll = true,  -- follow the cursor's relative position
}
```

## Behaviour

- renders the buffer through `glow -w <split width>` in a terminal split, writing it to a temp file
- re-renders on save, debounced on text change, and when the split is resized
- focus stays in the source window
- closes when the source buffer is wiped
- errors (not markdown, glow missing) show as a popup.nvim toast

## Health

`:checkhealth markdown-tuiview`

## Development

```bash
make test         # headless unit tests, no dependencies
make integration  # against a throwaway XDG tree
make check        # stylua --check
```
