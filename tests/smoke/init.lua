-- Real nvim for the tmux smoke: this plugin, opentui.nvim, popup.nvim, plenary; no user config.
local root = vim.env.MTV_ROOT
vim.opt.runtimepath:prepend(root)
local core = vim.env.OPENTUI_DIR or vim.fn.expand "~/dev/hosua/nvim/submodules/opentui.nvim"
local popup = vim.env.POPUP_DIR or vim.fn.expand "~/dev/hosua/nvim/submodules/popup.nvim"
local plenary = vim.env.PLENARY_DIR or vim.fn.expand "~/.local/share/nvim/lazy/plenary.nvim"
for _, dir in ipairs { core, popup, plenary } do
  vim.opt.runtimepath:append(dir)
end
vim.o.termguicolors = true
vim.cmd "runtime plugin/markdown-tuiview.lua"
vim.cmd "runtime plugin/opentui.lua"
require("opentui").setup { auto_build = false }
require("markdown-tuiview").setup { backend = vim.env.MTV_BACKEND or "auto" }
