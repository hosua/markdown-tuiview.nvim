--- The one module that touches windows, terminals and autocmds.
--- One preview per source buffer, kept in `sessions[src_buf]`.
local config = require "markdown-tuiview.config"
local render = require "markdown-tuiview.render"

local M = {}

--- @class MarkdownTuiviewSession
--- @field src_buf integer
--- @field win integer preview window
--- @field buf integer current terminal buffer
--- @field tmp string temp markdown file
--- @field timer uv.uv_timer_t
--- @field group integer
--- @field gen integer render generation, drops stale on_exit callbacks
local sessions = {}

--- Error popup through popup.nvim (falls back to vim.notify).
--- @param msg string
function M.error(msg)
  local ok, float = pcall(require, "popup.float")
  if ok then
    local shown = pcall(float.toast, { "markdown-tuiview: " .. msg }, {
      timeout_ms = 4000,
      position = "center",
      winhl = "FloatBorder:DiagnosticError,NormalFloat:DiagnosticError",
    })
    if shown then
      return
    end
  end
  vim.notify("markdown-tuiview: " .. msg, vim.log.levels.ERROR)
end

--- @return string|nil problem
function M.preflight(buf)
  if vim.fn.executable "glow" ~= 1 then
    return "glow is not installed (https://github.com/charmbracelet/glow)"
  end
  if not render.is_markdown(vim.bo[buf].filetype) then
    return "current buffer is not markdown (filetype=" .. vim.bo[buf].filetype .. ")"
  end
end

local function valid_win(w)
  return w and vim.api.nvim_win_is_valid(w)
end

--- @param s MarkdownTuiviewSession
local function do_render(s)
  if not valid_win(s.win) or not vim.api.nvim_buf_is_valid(s.src_buf) then
    return
  end
  local cfg = config.get()
  local lines = vim.api.nvim_buf_get_lines(s.src_buf, 0, -1, false)
  vim.fn.writefile(lines, s.tmp)
  local cols = vim.api.nvim_win_get_width(s.win)
  s.gen = s.gen + 1
  local gen = s.gen
  local src_win = vim.fn.bufwinid(s.src_buf)
  local cursor = (src_win ~= -1) and vim.api.nvim_win_get_cursor(src_win)[1] or 1
  local total = #lines

  local old = s.buf
  local newbuf = vim.api.nvim_create_buf(false, true)
  vim.api.nvim_win_set_buf(s.win, newbuf)
  s.buf = newbuf
  vim.bo[newbuf].bufhidden = "wipe"
  vim.wo[s.win].number = false
  vim.wo[s.win].relativenumber = false
  vim.wo[s.win].signcolumn = "no"
  vim.api.nvim_win_call(s.win, function()
    vim.fn.jobstart(render.command(cfg, s.tmp, cols), {
      term = true,
      on_exit = function()
        vim.schedule(function()
          if gen ~= s.gen or not valid_win(s.win) or s.buf ~= newbuf then
            return
          end
          if cfg.sync_scroll then
            local out = vim.api.nvim_buf_line_count(newbuf)
            pcall(vim.api.nvim_win_set_cursor, s.win, { render.scroll_line(cursor, total, out), 0 })
          end
        end)
      end,
    })
  end)
  if old and old ~= newbuf and vim.api.nvim_buf_is_valid(old) then
    pcall(vim.api.nvim_buf_delete, old, { force = true })
  end
end

--- @param s MarkdownTuiviewSession
local function schedule(s, delay)
  s.timer:stop()
  s.timer:start(
    delay,
    0,
    vim.schedule_wrap(function()
      do_render(s)
    end)
  )
end

--- Cursor-only sync (no re-render).
local function sync(s)
  if not valid_win(s.win) or not config.get().sync_scroll then
    return
  end
  local src_win = vim.fn.bufwinid(s.src_buf)
  if src_win == -1 then
    return
  end
  local cursor = vim.api.nvim_win_get_cursor(src_win)[1]
  local total = vim.api.nvim_buf_line_count(s.src_buf)
  local out = vim.api.nvim_buf_line_count(s.buf)
  pcall(vim.api.nvim_win_set_cursor, s.win, { render.scroll_line(cursor, total, out), 0 })
end

--- @param src_buf integer
function M.stop(src_buf)
  local s = sessions[src_buf]
  if not s then
    return false
  end
  sessions[src_buf] = nil
  s.gen = s.gen + 1
  s.timer:stop()
  if not s.timer:is_closing() then
    s.timer:close()
  end
  pcall(vim.api.nvim_del_augroup_by_id, s.group)
  if valid_win(s.win) and #vim.api.nvim_list_wins() > 1 then
    pcall(vim.api.nvim_win_close, s.win, true)
  end
  if s.buf and vim.api.nvim_buf_is_valid(s.buf) then
    pcall(vim.api.nvim_buf_delete, s.buf, { force = true })
  end
  vim.fn.delete(s.tmp)
  return true
end

function M.stop_all()
  for b in pairs(vim.deepcopy(sessions)) do
    M.stop(b)
  end
end

--- @param src_buf integer|nil defaults to the current buffer
--- @return boolean started
function M.start(src_buf)
  src_buf = (src_buf and src_buf ~= 0) and src_buf or vim.api.nvim_get_current_buf()
  if sessions[src_buf] then
    return true
  end
  local problem = M.preflight(src_buf)
  if problem then
    M.error(problem)
    return false
  end
  local cfg = config.get()
  local origin = vim.api.nvim_get_current_win()
  local cols = render.split_width(cfg.width, vim.o.columns)
  vim.cmd(("noautocmd %s %dvnew"):format(cfg.position == "left" and "leftabove" or "rightbelow", cols))
  local win = vim.api.nvim_get_current_win()
  vim.wo[win].winfixwidth = true
  local group = vim.api.nvim_create_augroup("markdown_tuiview_" .. src_buf, { clear = true })
  local s = {
    src_buf = src_buf,
    win = win,
    buf = vim.api.nvim_win_get_buf(win),
    tmp = vim.fn.tempname() .. ".md",
    timer = assert(vim.uv.new_timer()),
    group = group,
    gen = 0,
  }
  sessions[src_buf] = s
  if valid_win(origin) then
    vim.api.nvim_set_current_win(origin)
  end

  local function au(events, opts)
    opts.group = group
    vim.api.nvim_create_autocmd(events, opts)
  end
  au("BufWritePost", {
    buffer = src_buf,
    callback = function()
      schedule(s, 0)
    end,
  })
  au({ "TextChanged", "TextChangedI" }, {
    buffer = src_buf,
    callback = function()
      schedule(s, cfg.debounce_ms)
    end,
  })
  au("CursorMoved", {
    buffer = src_buf,
    callback = function()
      sync(s)
    end,
  })
  au("WinResized", {
    callback = function()
      if valid_win(s.win) and vim.tbl_contains(vim.v.event.windows or {}, s.win) then
        schedule(s, 50)
      end
    end,
  })
  au({ "BufWipeout", "BufDelete" }, {
    buffer = src_buf,
    callback = function()
      M.stop(src_buf)
    end,
  })
  au("BufHidden", {
    buffer = src_buf,
    callback = function()
      if cfg.auto_close then
        vim.schedule(function()
          if vim.fn.bufwinid(src_buf) == -1 then
            M.stop(src_buf)
          end
        end)
      end
    end,
  })
  au("WinClosed", {
    pattern = tostring(win),
    callback = function()
      vim.schedule(function()
        M.stop(src_buf)
      end)
    end,
  })
  do_render(s)
  return true
end

--- @param src_buf integer|nil
function M.toggle(src_buf)
  src_buf = (src_buf and src_buf ~= 0) and src_buf or vim.api.nvim_get_current_buf()
  if sessions[src_buf] then
    M.stop(src_buf)
  else
    M.start(src_buf)
  end
end

--- @return integer
function M.count()
  return vim.tbl_count(sessions)
end

--- @param src_buf integer
--- @return MarkdownTuiviewSession|nil
function M.get(src_buf)
  return sessions[src_buf]
end

return M
