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

--- Outer rows (border included) for the popup.
--- @param height number fraction (0 < h <= 1) or rows (> 1)
--- @param editor_rows integer usable editor rows
--- @return integer
function M.popup_height(height, editor_rows)
  local h = height
  if type(h) ~= "number" or h <= 0 then
    h = 0.9
  end
  if h <= 1 then
    h = math.floor(editor_rows * h)
  end
  return math.max(5, math.min(math.floor(h), editor_rows))
end

--- Popup rectangle (content size, border excluded) inside the usable editor
--- area. `min_width` keeps the footer legend from being clipped.
--- @param cfg table resolved config
--- @param editor { width: integer, height: integer }
--- @param min_width integer|nil
--- @return { row: integer, col: integer, width: integer, height: integer }
function M.layout(cfg, editor, min_width)
  if cfg.position == "full" then
    return { row = 1, col = 1, width = math.max(1, editor.width - 4), height = math.max(3, editor.height - 4) }
  end
  local max_w = math.max(1, editor.width - 2)
  local width = math.min(math.max(M.split_width(cfg.width, editor.width) - 2, min_width or 0), max_w)
  local height = math.max(3, math.min(M.popup_height(cfg.height, editor.height) - 2, editor.height - 2))
  local col
  if cfg.position == "left" then
    col = 0
  elseif cfg.position == "center" then
    col = math.floor((editor.width - width - 2) / 2)
  else
    col = editor.width - width - 2
  end
  return {
    row = math.max(0, math.floor((editor.height - height - 2) / 2)),
    col = math.max(0, col),
    width = width,
    height = height,
  }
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
