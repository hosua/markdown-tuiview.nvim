# markdown-tuiview.nvim

Live markdown preview in a floating window. It uses the markdown view of [opentui.nvim](https://github.com/hosua/opentui.nvim) (drawn with your colour scheme, updated as you type) and falls back to `glow` in a popup when opentui.nvim or its binary is missing. Needs [popup.nvim](https://github.com/hosua/popup.nvim).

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
    cmd = { "MarkdownTuiview", "MarkdownTuiviewToggle", "MarkdownTuiviewStop" },
    opts = {},
  },
}
```

## Commands

- `:MarkdownTuiview` opens the preview for the current markdown buffer (same as `:MarkdownTuiview start`)
- `:MarkdownTuiview focus` jumps into the preview (the same as the `focus_key`)
- `:MarkdownTuiviewToggle` (or `:MarkdownTuiview toggle`) opens it, or closes it when already open
- `:MarkdownTuiviewStop` (or `:MarkdownTuiview stop`) closes it
- `toggle` and `stop` run from inside the popup close that popup's session

## Default keymaps

None. Map the commands yourself, for example `<leader>gm` -> `:MarkdownTuiviewToggle<CR>`.

## Configuration

Every option, with its default:

```lua
require("markdown-tuiview").setup {
  backend = "auto",       -- "auto" (opentui.nvim view, else glow) | "mdview" | "glow"
  focus = "source",       -- mdview: the keyboard stays in the "source" (the preview is a side window) or goes to the "preview" (`e` goes back)
  focus_key = "<C-w>m",   -- mdview: a normal-mode key in the source that moves the cursor into the preview; false for none
  style = "auto",         -- glow only: style name or JSON path
  width = 0.5,            -- width incl. border: fraction (<= 1) or columns (> 1); the size of a window on the right or left
  height = 0.9,           -- height of a centred window: fraction (<= 1) or rows (> 1); a side window fills the editor
  position = "right",     -- "right" | "left" | "center"
  debounce_ms = 150,      -- wait after the last TextChanged before the preview updates
  takeover = true,        -- glow only: keep the rendered buffer when the source is closed (false: close the preview)
  sync_scroll = true,     -- follow the source cursor: its heading (mdview) or its relative position (glow)
}
```

## The opentui.nvim preview

- a `ui.app` (`opentui/preview.tsx`) on opentui.nvim's `MdView`: headings, code, tables and links in the editor's theme tokens
- the buffer text goes to the window as an event on `TextChanged` (after `debounce_ms`) and on save; the window keeps its view on the same heading, so typing above it does not move what you read
- the source cursor's line goes on `CursorMoved`; the window scrolls to the heading it is under (through MdView's `headings()` and `scrollToHeading()`). A heading you type brings itself into view
- keys in the preview (the legend in the border lists them):
  - `⏎` jump the source to the heading at the top of the view (on a chosen link: follow it, see below)
  - `s` turn scroll sync off and on
  - `e` put the cursor back in the source; the preview stays open and keeps updating
  - `j` `k` `gg` `G` `<C-d>` `<C-u>` move, `/` `n` `N` search, `Tab` `S-Tab` choose a link, `q` or `Esc` close
- links: a web link opens in the browser, a relative file opens in the source window, a `#heading` link says to use `⏎`
- the preview is a real side window (`position`, `width`): it sits on the right (or left) edge, the same height as the editor, and does not take the cursor (`modal = false`), so typing goes on in the source and the preview follows. `position = "center"` gives a centred float
- while the preview does not have the keyboard it ignores keys, so its legend lists only the one that brings the keyboard there (`C-w m focus`). `focus_key` (default `<C-w>m`, mapped in the source while the preview is open), `:MarkdownTuiview focus` and `<C-w>w` move into it; `e` comes back
- `focus = "preview"` makes it a modal float that takes the cursor on open (no `focus_key`: it already has the keyboard)
- one preview per source buffer
- needs opentui.nvim with `ui.features.app_position`, `app_modal`, `mdview_headings` and `app_script_emit` (wave F) for all of the above. Older cores still work: a centred float, headings found through the renderer tree, `focus = "source"` takes the cursor back right after opening
- closes when the source buffer is deleted or its last window closes (there is no take-over: that is the glow popup's)
- `:checkhealth markdown-tuiview` says which backend is in use and why

## The glow popup (fallback)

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
make test         # headless unit tests (and bun test on opentui/)
make integration  # against a throwaway XDG tree
make check        # stylua --check
```
