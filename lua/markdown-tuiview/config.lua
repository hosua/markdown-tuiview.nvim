--- Config: defaults, validation, and the resolved table the rest of the
--- plugin reads. The defaults table below IS the README's config section;
--- keep the two identical.
local M = {}

--- @class MarkdownTuiviewConfig
M.defaults = {
  -- Which preview to use. "auto": the opentui.nvim markdown view when it and its binary are
  -- there, else glow. "mdview" or "glow" insist on one (and say so when it is missing).
  backend = "auto", -- "auto" | "mdview" | "glow"
  -- Where the keyboard is after the preview opens (mdview only): in the source ("source": the preview
  -- is a side window that stays open while you edit) or in the preview ("preview": `e` goes back to the source).
  focus = "source", -- "source" | "preview"
  -- A normal-mode key in the source that moves the cursor into the preview; false for none. Used when
  -- focus = "source" (the window then does not take the cursor); `:MarkdownTuiview focus` and <C-w>w do the same.
  focus_key = "<C-w>m", -- string | false
  -- glow style name or path to a style JSON ("auto" follows the terminal). glow only.
  style = "auto",
  -- Width, border included: a fraction of the editor (0 < w <= 1) or a column count (> 1). For a window on
  -- the right or left this is its size; a centred window also takes `height`.
  width = 0.5,
  -- Height of a centred window, border included: a fraction of the usable editor rows or a row count (> 1).
  -- A window on the right or left fills the editor's height.
  height = 0.9,
  -- Where the preview sits.
  position = "right", -- "right" | "left" | "center"
  -- Quiet time after the last TextChanged before the preview updates.
  debounce_ms = 150,
  -- When the source buffer is deleted or its last window closes, keep the
  -- rendered preview as a normal `glow://<name>` buffer instead of closing it. glow only.
  takeover = true,
  -- Move the preview to the cursor's place in the source: its heading (mdview), or the relative position (glow).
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
