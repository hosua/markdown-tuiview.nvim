-- Hermetic init for the opentui.nvim preview captures: this plugin, opentui.nvim (built), popup.nvim, plenary.
-- OPENTUI_DIR / POPUP_DIR / PLENARY_DIR override the default places.
local function dir(env, default)
  return vim.fn.expand(vim.env[env] or default)
end
vim.opt.rtp:prepend(vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h:h"))
vim.opt.rtp:prepend(dir("POPUP_DIR", "~/dev/hosua/nvim/submodules/popup.nvim"))
vim.opt.rtp:prepend(dir("PLENARY_DIR", "~/.local/share/nvim/lazy/plenary.nvim"))
vim.opt.rtp:prepend(dir("OPENTUI_DIR", "~/dev/hosua/nvim/submodules/opentui.nvim"))
vim.g.mapleader = " "
vim.opt.termguicolors = true
vim.opt.number = true
vim.cmd "runtime plugin/opentui.lua"
require("opentui").setup { auto_build = false }
vim.cmd "runtime plugin/markdown-tuiview.lua"
vim.keymap.set("n", "<leader>gm", "<cmd>MarkdownTuiviewToggle<CR>")
