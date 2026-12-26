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
  -- Which copy is loaded matters when a dev checkout and a lazy clone coexist.
  local src = debug.getinfo(require("markdown-tuiview").setup, "S").source:gsub("^@", "")
  h.info("loaded from " .. vim.fn.fnamemodify(src, ":~"))

  local backend = require "markdown-tuiview.backend"
  local have = backend.detect()
  local cfg = require("markdown-tuiview.config").get()
  local which, why = backend.pick(cfg, have)

  h.start "markdown-tuiview: backend"
  if which then
    h.ok(
      ("using %s (backend = %q)"):format(
        which == "mdview" and "the opentui.nvim markdown reader" or "glow",
        cfg.backend
      )
    )
  else
    h.error(why, { "install opentui.nvim and run :OpenTUI build, or install glow" })
  end

  h.start "markdown-tuiview: opentui.nvim markdown reader"
  if have.mdview then
    h.ok "opentui.nvim with MdReader, and its binary"
    local features = require("opentui.ui").features
    local missing = vim.tbl_filter(function(name)
      return not features[name]
    end, { "app_full", "app_position", "app_modal", "app_script_emit" })
    if #missing == 0 then
      h.ok "opentui.nvim has the full and the side window and the script emit step"
    else
      h.warn(
        "this opentui.nvim lacks " .. table.concat(missing, ", ") .. ": the preview is a centred float",
        { "update opentui.nvim" }
      )
    end
  else
    local report = which == "glow" and h.warn or h.error
    report(
      have.mdview_why,
      { "add { 'hosua/opentui.nvim', dev = true } to the lazy `dependencies`", "run :OpenTUI build" }
    )
  end

  h.start "markdown-tuiview: glow (fallback)"
  if have.glow then
    h.ok("glow found: " .. vim.trim(vim.fn.system { "glow", "--version" }))
  else
    -- glow is optional while the opentui.nvim view works
    local report = which == "mdview" and h.info or h.error
    report(have.glow_why .. (which == "mdview" and " (optional: only the fallback)" or ""))
  end
  h.start "markdown-tuiview: browser preview"
  local why = require("markdown-tuiview.browser").problem()
  if why then
    h.warn(why)
  else
    h.ok "node and the server's packages are installed"
  end

  h.start "markdown-tuiview: popup.nvim"
  if pcall(require, "popup.float") then
    h.ok "popup.nvim found (the glow popup and the opentui.nvim float)"
  else
    h.error("popup.nvim not found", { "Add hosua/popup.nvim as a dependency" })
  end
end

return M
