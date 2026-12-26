--- Which preview runs: the opentui.nvim markdown reader ("mdview") or glow. Pure given what the
--- machine has (`M.detect`), so the choice and the words that explain it are tested without either.
local M = {}

--- What this machine has.
--- @class MarkdownTuiviewHave
--- @field mdview boolean the core's app view works: ui.features.app_mdreader and the binary
--- @field mdview_why string|nil why not
--- @field glow boolean
--- @field glow_why string|nil

--- @return MarkdownTuiviewHave
function M.detect()
  local have = { mdview = false, glow = vim.fn.executable "glow" == 1 }
  if not have.glow then
    have.glow_why = "glow is not in $PATH (https://github.com/charmbracelet/glow)"
  end
  local got, ui = pcall(require, "opentui.ui")
  if not got then
    have.mdview_why = "opentui.nvim is not installed"
  elseif not (ui.features and ui.features.app_mdreader) then
    have.mdview_why = "opentui.nvim is too old (no app_mdreader)"
  else
    local ok_bin, bin = pcall(function()
      return require("opentui").bin()
    end)
    if not ok_bin then
      have.mdview_why = "opentui.nvim cannot load (is plenary.nvim installed?): " .. tostring(bin):gsub("\n.*", "")
    elseif type(bin) ~= "string" or vim.fn.executable(bin) ~= 1 then
      have.mdview_why = ("the opentui binary is missing (run :OpenTUI build: %s)"):format(
        type(bin) == "string" and vim.fn.fnamemodify(bin, ":~") or "no path"
      )
    else
      have.mdview = true
    end
  end
  return have
end

--- The backend to use for `cfg.backend`, or nil and why none can run.
--- @param cfg { backend: string }
--- @param have MarkdownTuiviewHave
--- @return "mdview"|"glow"|nil backend, string|nil why
function M.pick(cfg, have)
  local want = cfg.backend or "auto"
  if want == "mdview" then
    if have.mdview then
      return "mdview"
    end
    return nil, 'backend = "mdview" but ' .. have.mdview_why
  elseif want == "glow" then
    if have.glow then
      return "glow"
    end
    return nil, 'backend = "glow" but ' .. have.glow_why
  elseif want ~= "auto" then
    return nil, ('unknown backend %q (use "auto", "mdview" or "glow")'):format(tostring(want))
  end
  if have.mdview then
    return "mdview"
  end
  if have.glow then
    return "glow"
  end
  return nil, ("no preview can run: %s; and %s"):format(have.mdview_why, have.glow_why)
end

return M
