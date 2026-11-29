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
  return require("markdown-tuiview.preview").stop(require("markdown-tuiview.preview").resolve(buf))
end

function M.toggle(buf)
  return require("markdown-tuiview.preview").toggle(buf)
end

--- Jump into the preview popup of the current (or given) buffer.
function M.focus(buf)
  return require("markdown-tuiview.preview").focus(buf)
end

return M
