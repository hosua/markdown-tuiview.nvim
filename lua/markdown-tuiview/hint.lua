--- A toast, once per markdown file, saying how to preview it. The keys are read from the mappings that
--- exist, so it never names one that does something else.
local M = {}

--- The normal-mode key mapped to one of `commands`, as you would write it (`<leader>md`).
--- @param commands string[]
--- @return string|nil
function M.key_for(commands)
  local leader = vim.g.mapleader or "\\"
  for _, map in ipairs(vim.api.nvim_get_keymap "n") do
    for _, cmd in ipairs(commands) do
      if
        (map.rhs or ""):lower() == ("<cmd>%s<cr>"):format(cmd):lower()
        or (map.rhs or ""):lower() == (":%s<cr>"):format(cmd):lower()
      then
        local lhs = map.lhsraw or map.lhs
        if leader ~= "" and vim.startswith(lhs, leader) then
          return "<leader>" .. vim.fn.keytrans(lhs:sub(#leader + 1))
        end
        return vim.fn.keytrans(lhs)
      end
    end
  end
end

--- @return string[]
function M.lines()
  local rows = {
    { M.key_for { "MarkdownTuiviewToggle", "MarkdownTuiview toggle" } or ":MarkdownTuiviewToggle", "preview here" },
    {
      M.key_for { "MarkdownPreviewToggle", "MarkdownPreview", "MarkdownTuiview browser" } or ":MarkdownPreviewToggle",
      "preview in the browser",
    },
  }
  local width = 0
  for _, r in ipairs(rows) do
    width = math.max(width, #r[1])
  end
  local out = { "Markdown preview" }
  for _, r in ipairs(rows) do
    out[#out + 1] = ("• %-" .. width .. "s  %s"):format(r[1], r[2])
  end
  return out
end

--- Files only: LSP hovers, picker previews and chats are markdown too.
--- @param buf integer
function M.show(buf)
  if not vim.api.nvim_buf_is_valid(buf) or vim.b[buf].markdown_tuiview_hint then
    return
  end
  if vim.bo[buf].buftype ~= "" or vim.api.nvim_buf_get_name(buf) == "" or vim.bo[buf].filetype ~= "markdown" then
    return
  end
  vim.b[buf].markdown_tuiview_hint = true
  local ok, ui = pcall(require, "opentui.ui")
  if ok and pcall(ui.toast, M.lines(), { level = "info", timeout_ms = 5000 }) then
    return
  end
  vim.notify(table.concat(M.lines(), "\n"))
end

--- @param on boolean
function M.setup(on)
  local group = vim.api.nvim_create_augroup("markdown_tuiview_hint", { clear = true })
  if not on then
    return
  end
  local function soon(buf)
    -- after the windows and the mappings of the config are there
    vim.schedule(function()
      M.show(buf)
    end)
  end
  vim.api.nvim_create_autocmd("FileType", {
    group = group,
    pattern = "markdown",
    callback = function(ev)
      soon(ev.buf)
    end,
  })
  -- the file that made lazy.nvim load the plugin
  soon(vim.api.nvim_get_current_buf())
end

return M
