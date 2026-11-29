--- Config: defaults, validation, and the resolved table the rest of the
--- plugin reads. The defaults table below IS the README's config section;
--- keep the two identical.
local M = {}

--- @class MarkdownTuiviewConfig
M.defaults = {
  -- glow style name or path to a style JSON ("auto" follows the terminal).
  style = "auto",
  -- Popup width, border included: a fraction of the editor (0 < w <= 1) or a column count (> 1).
  width = 0.5,
  -- Popup height, border included: a fraction of the usable editor rows or a row count (> 1).
  height = 0.9,
  -- Where the popup sits.
  position = "right", -- "right" | "left" | "center"
  -- Quiet time after the last TextChanged before the preview re-renders.
  debounce_ms = 300,
  -- When the source buffer is deleted or its last window closes, keep the
  -- rendered preview as a normal `glow://<name>` buffer instead of closing it.
  takeover = true,
  -- Move the preview to the cursor's relative position in the source.
  sync_scroll = true,
}

local resolved

--- Collect "a.b.c" paths present in `user` but absent from `defaults`, so a
--- typo in the user's opts is reported instead of silently ignored.
local function unknown_keys(user, defaults, prefix, out)
  for k, v in pairs(user) do
    local path = prefix .. tostring(k)
    if defaults[k] == nil then
      out[#out + 1] = path
    elseif type(v) == "table" and type(defaults[k]) == "table" and not vim.islist(defaults[k]) then
      unknown_keys(v, defaults[k], path .. ".", out)
    end
  end
  return out
end

--- @param opts table|nil
--- @return MarkdownTuiviewConfig cfg, string[] unknown
function M.resolve(opts)
  opts = opts or {}
  local unknown = unknown_keys(opts, M.defaults, "", {})
  resolved = vim.tbl_deep_extend("force", vim.deepcopy(M.defaults), opts)
  if #unknown > 0 then
    vim.notify("markdown-tuiview: unknown config key(s): " .. table.concat(unknown, ", "), vim.log.levels.WARN)
  end
  return resolved, unknown
end

--- @return MarkdownTuiviewConfig
function M.get()
  return resolved or M.resolve()
end

return M
