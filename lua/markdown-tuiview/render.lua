--- Pure helpers: glow command line, split width, scroll position.
local M = {}

--- Columns for the preview split.
--- @param width number fraction (0 < w <= 1) or columns (> 1)
--- @param editor_cols integer
--- @return integer
function M.split_width(width, editor_cols)
  local w = width
  if type(w) ~= "number" or w <= 0 then
    w = 0.5
  end
  if w <= 1 then
    w = math.floor(editor_cols * w)
  end
  return math.max(20, math.min(math.floor(w), editor_cols - 10))
end

--- @param cfg table resolved config
--- @param file string markdown file to render
--- @param cols integer word-wrap width (the split width)
--- @return string[]
function M.command(cfg, file, cols)
  local cmd = { "glow" }
  if cfg.style and cfg.style ~= "" and cfg.style ~= "auto" then
    vim.list_extend(cmd, { "-s", cfg.style })
  end
  vim.list_extend(cmd, { "-w", tostring(cols), file })
  return cmd
end

--- Target line in the rendered output for a cursor in the source.
--- @param cursor integer 1-based source line
--- @param src_total integer source line count
--- @param out_total integer rendered line count
--- @return integer
function M.scroll_line(cursor, src_total, out_total)
  if out_total <= 1 or src_total <= 1 then
    return 1
  end
  local ratio = (math.min(math.max(cursor, 1), src_total) - 1) / (src_total - 1)
  return math.max(1, math.min(out_total, math.floor(ratio * (out_total - 1) + 0.5) + 1))
end

--- @param ft string
--- @return boolean
function M.is_markdown(ft)
  return ft == "markdown" or ft == "markdown.mdx" or ft == "rmd" or ft == "quarto"
end

return M
