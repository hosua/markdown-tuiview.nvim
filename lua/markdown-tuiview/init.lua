--- markdown-tuiview: public API.
---
--- setup() is optional: every entry point resolves the config on first use,
--- so the plugin works with `opts = {}` or with no setup call at all.
local M = {}

--- @param opts table|nil user overrides, merged over config.defaults
function M.setup(opts)
  require("markdown-tuiview.config").resolve(opts)
end

--- Open the glow preview for the current (or given) buffer.
function M.start(buf)
  return require("markdown-tuiview.preview").start(buf)
end

--- Close the preview of the current (or given) buffer.
function M.stop(buf)
  local p = require "markdown-tuiview.preview"
  return p.stop((buf and buf ~= 0) and buf or vim.api.nvim_get_current_buf())
end

function M.toggle(buf)
  return require("markdown-tuiview.preview").toggle(buf)
end

return M
