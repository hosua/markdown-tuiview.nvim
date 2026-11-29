--- :checkhealth markdown-tuiview
local M = {}

function M.check()
  local h = vim.health
  h.start "markdown-tuiview"
  if vim.fn.has "nvim-0.11" == 1 then
    h.ok("Neovim " .. tostring(vim.version()))
  else
    h.error "Neovim >= 0.11 is required"
  end
  if vim.fn.executable "glow" == 1 then
    local v = vim.trim(vim.fn.system { "glow", "--version" })
    h.ok("glow found: " .. v)
  else
    h.error("glow not found in $PATH", { "Install glow v3: https://github.com/charmbracelet/glow" })
  end
  if pcall(require, "popup.float") then
    h.ok "popup.nvim found (preview window)"
  else
    h.error("popup.nvim not found (required for the preview popup)", { "Add hosua/popup.nvim as a dependency" })
  end
  -- Which copy is loaded matters when a dev checkout and a lazy clone coexist.
  local src = debug.getinfo(require("markdown-tuiview").setup, "S").source:gsub("^@", "")
  h.info("loaded from " .. vim.fn.fnamemodify(src, ":~"))
end

return M
