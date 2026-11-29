-- Hermetic init for README captures: this plugin only, plus plenary/popup from the local lazy dir.
vim.opt.rtp:prepend(vim.fn.getcwd())
vim.opt.rtp:prepend(vim.fn.expand "~/dev/hosua/nvim/submodules/popup.nvim")
vim.opt.rtp:prepend(vim.fn.expand "~/.local/share/nvim/lazy/plenary.nvim")
vim.g.mapleader = " "
vim.opt.termguicolors = true
vim.cmd "runtime plugin/markdown-tuiview.lua"
vim.keymap.set("n", "<leader>gm", "<cmd>MarkdownTuiviewToggle<CR>")
