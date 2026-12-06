--- The glow preview (the fallback backend) and the entry points of both. The glow half is the one
--- module that touches its windows, terminals and autocmds; the opentui.nvim markdown view lives in
--- mdview.lua and `start` hands over to it when `backend` picks it.
--- One glow preview per source buffer, kept in `sessions[src_buf]`.
local backend = require "markdown-tuiview.backend"
local config = require "markdown-tuiview.config"
local mdview = require "markdown-tuiview.mdview"
local render = require "markdown-tuiview.render"

local M = {}

--- @class MarkdownTuiviewSession
--- @field src_buf integer
--- @field float table popup.nvim float handle
--- @field win integer popup window
--- @field name string source file basename, kept for after the buffer is gone
--- @field src_win integer last window that showed the source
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
  if not pcall(require, "popup.float") then
    return "popup.nvim is required for the preview popup (add hosua/popup.nvim as a dependency)"
  end
  if not render.is_markdown(vim.bo[buf].filetype) then
    return "current buffer is not markdown (filetype=" .. vim.bo[buf].filetype .. ")"
  end
end

local LEGEND = { { "j/k", "scroll" }, { "q", "close" } }

local function valid_win(w)
  return w and vim.api.nvim_win_is_valid(w)
end

local function is_float(w)
  return vim.api.nvim_win_get_config(w).relative ~= ""
end

--- @param s MarkdownTuiviewSession
local function title(s)
  local name = vim.fn.fnamemodify(vim.api.nvim_buf_get_name(s.src_buf), ":t")
  return " glow: " .. (name ~= "" and name or "[No Name]") .. " "
end

--- @param s MarkdownTuiviewSession
local function rect(s)
  local geometry = require "popup.geometry"
  local _, legend_w = require("popup.legend").footer(LEGEND)
  return render.layout(config.get(), geometry.editor(geometry.env()), legend_w)
end

--- Session whose popup window or terminal buffer is the current one.
local function session_here()
  local win, buf = vim.api.nvim_get_current_win(), vim.api.nvim_get_current_buf()
  for _, s in pairs(sessions) do
    if s.win == win or s.buf == buf then
      return s
    end
  end
end

--- Source buffer for a command: explicit, else the one whose popup is current,
--- else the current buffer.
--- @param buf integer|nil
--- @return integer
function M.resolve(buf)
  if buf and buf ~= 0 then
    return buf
  end
  local s = session_here()
  return s and s.src_buf or mdview.here() or vim.api.nvim_get_current_buf()
end

--- @param s MarkdownTuiviewSession
--- @param buf integer
local function set_keys(s, buf)
  vim.keymap.set("n", "q", function()
    M.stop(s.src_buf)
  end, { buffer = buf, nowait = true, silent = true, desc = "close markdown preview" })
end

--- Drop the "[Process exited N]" line (and the blank rows around it) glow's
--- terminal prints after exit, so the rendered text ends where glow's does.
--- @param buf integer
local function trim_exit_line(buf)
  if not vim.api.nvim_buf_is_valid(buf) then
    return
  end
  local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
  local last = #lines
  while last > 0 and (lines[last]:match "^%s*$" or lines[last]:match "^%[Process exited") do
    last = last - 1
  end
  if last == #lines then
    return
  end
  local was = vim.bo[buf].modifiable
  vim.bo[buf].modifiable = true
  pcall(vim.api.nvim_buf_set_lines, buf, last, -1, false, {})
  vim.bo[buf].modifiable = was
  vim.bo[buf].modified = false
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
  s.float.buf = newbuf -- popup.nvim's is_open() checks this; the scratch buffer is gone
  vim.bo[newbuf].bufhidden = "wipe"
  vim.api.nvim_create_autocmd("TermClose", {
    buffer = newbuf,
    once = true,
    callback = function()
      vim.schedule(function()
        trim_exit_line(newbuf)
      end)
    end,
  })
  set_keys(s, newbuf)
  vim.api.nvim_win_call(s.win, function()
    vim.fn.jobstart(render.command(cfg, s.tmp, cols), {
      term = true,
      on_exit = function()
        vim.schedule(function()
          trim_exit_line(newbuf)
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

--- Timer, autocmds, temp file and the registry entry. Leaves window and buffer.
--- @param s MarkdownTuiviewSession
local function cleanup(s)
  sessions[s.src_buf] = nil
  s.gen = s.gen + 1
  s.timer:stop()
  if not s.timer:is_closing() then
    s.timer:close()
  end
  pcall(vim.api.nvim_del_augroup_by_id, s.group)
  vim.fn.delete(s.tmp)
end

--- @param src_buf integer
function M.stop(src_buf)
  if mdview.stop(src_buf) then
    return true
  end
  local s = sessions[src_buf]
  if not s then
    return false
  end
  cleanup(s)
  require("popup.float").close(s.float)
  if s.buf and vim.api.nvim_buf_is_valid(s.buf) then
    pcall(vim.api.nvim_buf_delete, s.buf, { force = true })
  end
  return true
end

--- Close a taken-over `glow://` buffer: leave its windows first so closing
--- the buffer never closes the last window.
--- @param buf integer
local function close_taken(buf)
  if not vim.api.nvim_buf_is_valid(buf) then
    return
  end
  local other
  for _, b in ipairs(vim.api.nvim_list_bufs()) do
    if b ~= buf and vim.bo[b].buflisted and vim.api.nvim_buf_is_valid(b) then
      other = b
      break
    end
  end
  for _, w in ipairs(vim.fn.win_findbuf(buf)) do
    if vim.api.nvim_win_is_valid(w) then
      vim.api.nvim_win_call(w, function()
        if other then
          vim.api.nvim_win_set_buf(w, other)
        else
          vim.cmd "enew"
        end
      end)
    end
  end
  pcall(vim.api.nvim_buf_delete, buf, { force = true })
end

--- The source is gone: move the last rendered buffer into a normal window,
--- close the popup and end the session.
--- @param s MarkdownTuiviewSession
local function takeover(s)
  if sessions[s.src_buf] ~= s then
    return
  end
  local buf = s.buf
  if not buf or not vim.api.nvim_buf_is_valid(buf) then
    M.stop(s.src_buf)
    return
  end
  local target = s.src_win
  if not (valid_win(target) and not is_float(target)) then
    target = vim.api.nvim_get_current_win()
    if is_float(target) then
      for _, w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
        if not is_float(w) then
          target = w
          break
        end
      end
    end
  end
  local name = s.name or ""
  cleanup(s)
  -- Show it in the target before the popup closes so it is never wiped.
  vim.api.nvim_win_set_buf(target, buf)
  vim.wo[target].number = false
  vim.wo[target].relativenumber = false
  vim.wo[target].signcolumn = "no"
  local label = "glow://" .. (name ~= "" and name or "[No Name]")
  if not pcall(vim.api.nvim_buf_set_name, buf, label) then
    pcall(vim.api.nvim_buf_set_name, buf, label .. "#" .. buf)
  end
  vim.bo[buf].bufhidden = "wipe"
  vim.keymap.set("n", "q", function()
    close_taken(buf)
  end, { buffer = buf, nowait = true, silent = true, desc = "close markdown preview" })
  s.buf = nil
  require("popup.float").close(s.float)
end

function M.stop_all()
  mdview.stop_all()
  for b in pairs(vim.deepcopy(sessions)) do
    M.stop(b)
  end
end

--- The backend `start` would use now, or nil and why none can run.
--- @return "mdview"|"glow"|nil, string|nil
function M.backend()
  return backend.pick(config.get(), backend.detect())
end

--- @param src_buf integer|nil defaults to the current buffer
--- @return boolean started
function M.start(src_buf)
  src_buf = (src_buf and src_buf ~= 0) and src_buf or vim.api.nvim_get_current_buf()
  if sessions[src_buf] or mdview.get(src_buf) then
    return true
  end
  local which, why = M.backend()
  if not which then
    M.error(why)
    return false
  end
  if which == "mdview" then
    if not render.is_markdown(vim.bo[src_buf].filetype) then
      M.error("current buffer is not markdown (filetype=" .. vim.bo[src_buf].filetype .. ")")
      return false
    end
    return mdview.start(src_buf)
  end
  local problem = M.preflight(src_buf)
  if problem then
    M.error(problem)
    return false
  end
  local cfg = config.get()
  local float = require "popup.float"
  local origin = vim.api.nvim_get_current_win()
  local footer = require("popup.legend").footer(LEGEND)
  local s = {
    src_buf = src_buf,
    src_win = origin,
    tmp = vim.fn.tempname() .. ".md",
    timer = assert(vim.uv.new_timer()),
    group = vim.api.nvim_create_augroup("markdown_tuiview_" .. src_buf, { clear = true }),
    gen = 0,
    name = vim.fn.fnamemodify(vim.api.nvim_buf_get_name(src_buf), ":t"),
  }
  local f = float.open {
    rect = rect(s),
    title = title(s),
    footer = footer,
    footer_pos = "center",
    enter = false,
    focusable = true,
    wo = { number = false, relativenumber = false, signcolumn = "no", wrap = false },
    on_close = function()
      vim.schedule(function()
        M.stop(src_buf)
      end)
    end,
  }
  s.float, s.win, s.buf = f, f.win, f.buf
  sessions[src_buf] = s
  set_keys(s, f.buf)

  local function au(events, opts)
    opts.group = s.group
    vim.api.nvim_create_autocmd(events, opts)
  end
  -- Own VimResized handler: float.on_resize guards on f.buf, which we keep
  -- in step with the terminal buffer, but this does not depend on that.
  au("VimResized", {
    callback = function()
      if valid_win(s.win) then
        float.configure(f, rect(s), title(s), footer, { footer_pos = "center" })
        schedule(s, 50)
      end
    end,
  })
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
  -- Shown again (after `:e other` and back): remember the window, catch up.
  au("BufWinEnter", {
    buffer = src_buf,
    callback = function()
      s.src_win = vim.api.nvim_get_current_win()
      schedule(s, 0)
    end,
  })
  au({ "BufWipeout", "BufDelete" }, {
    buffer = src_buf,
    callback = function()
      s.name = vim.fn.fnamemodify(vim.api.nvim_buf_get_name(src_buf), ":t")
      vim.schedule(function()
        if config.get().takeover then
          takeover(s)
        else
          M.stop(src_buf)
        end
      end)
    end,
  })
  -- Last window showing the source closed (the buffer is only hidden).
  au("WinClosed", {
    callback = function(ev)
      if tonumber(ev.match) ~= s.src_win then
        return
      end
      vim.schedule(function()
        if sessions[src_buf] ~= s or vim.fn.bufwinid(src_buf) ~= -1 then
          return
        end
        if config.get().takeover then
          takeover(s)
        else
          M.stop(src_buf)
        end
      end)
    end,
  })
  -- takeover = false keeps the old rule: closed when hidden everywhere.
  au("BufHidden", {
    buffer = src_buf,
    callback = function()
      if not config.get().takeover then
        vim.schedule(function()
          if vim.fn.bufwinid(src_buf) == -1 then
            M.stop(src_buf)
          end
        end)
      end
    end,
  })
  do_render(s)
  return true
end

--- @param src_buf integer|nil
function M.toggle(src_buf)
  src_buf = M.resolve(src_buf)
  if sessions[src_buf] or mdview.get(src_buf) then
    M.stop(src_buf)
  else
    M.start(src_buf)
  end
end

--- Jump into the popup of the current (or given) buffer.
--- @param src_buf integer|nil
--- @return boolean
function M.focus(src_buf)
  src_buf = M.resolve(src_buf)
  if mdview.get(src_buf) then
    return mdview.focus(src_buf)
  end
  local s = sessions[src_buf]
  if not s or not valid_win(s.win) then
    M.error "no preview is open for this buffer"
    return false
  end
  vim.api.nvim_set_current_win(s.win)
  return true
end

--- @return integer
function M.count()
  return vim.tbl_count(sessions) + mdview.count()
end

--- @param src_buf integer
--- @return MarkdownTuiviewSession|nil
function M.get(src_buf)
  return sessions[src_buf] or mdview.get(src_buf)
end

return M
