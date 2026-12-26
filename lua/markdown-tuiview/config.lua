--- Config: defaults, validation, and the resolved table the rest of the
--- plugin reads. The defaults table below IS the README's config section;
--- keep the two identical.
local M = {}

--- @class MarkdownTuiviewConfig
M.defaults = {
  -- Which preview to use. "auto": the opentui.nvim markdown reader when it and its binary are
  -- there, else glow. "mdview" or "glow" insist on one (and say so when it is missing).
  backend = "auto", -- "auto" | "mdview" | "glow"
  -- Where the preview sits. "full" covers the editor except one cell on every side.
  position = "full", -- "full" | "right" | "left" | "center"
  -- Where the keyboard is (mdview only). "preview": in the preview until it is closed, nothing else can be
  -- focused. "source": the preview is a window beside the text you go on editing, and follows the cursor.
  focus = "preview", -- "preview" | "source"
  -- With focus = "source": a normal-mode key that moves the cursor into the preview; false for none.
  focus_key = "<C-w>m", -- string | false
  -- glow style name or path to a style JSON ("auto" follows the terminal). glow only.
  style = "auto",
  -- Width of a window that is not "full", border included: a fraction of the editor (0 < w <= 1) or columns (> 1).
  width = 0.5,
  -- Height of a centred window, border included: a fraction of the usable editor rows or a row count (> 1).
  height = 0.9,
  -- Quiet time after the last TextChanged before the preview updates.
  debounce_ms = 150,
  -- When the source buffer is deleted or its last window closes, keep the
  -- rendered preview as a normal `glow://<name>` buffer instead of closing it. glow only.
  takeover = true,
  -- Open at the heading the source cursor is under (a file previewed before opens where you left it), and
  -- with focus = "source" keep following it. glow: the relative position.
  sync_scroll = true,
  -- Say once per markdown file which keys open the previews (it reads your mappings).
  hint = true,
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
