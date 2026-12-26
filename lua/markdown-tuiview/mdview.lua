--- The preview on opentui.nvim's markdown reader: a `ui.app` (opentui/preview.tsx) that shows the buffer's
--- text. This is the one module of this backend that touches windows and autocmds.
---
---   * by default the window covers the editor and has the keyboard until it is closed (modal);
---     `focus = "source"` makes it a window beside the source that follows the cursor.
---   * TextChanged(I) sends the buffer text as a `content` event, debounced (`debounce_ms`).
---   * unchanged text is not sent again (`changedtick`), and the cursor line only when it moved.
---   * the reader reports its place; the next preview of the same file in this session opens there.
---   * another markdown file in the window that showed the source (a followed link, `:edit`) moves the
---     preview to it (one app process, not one per file); `s.src_buf` is therefore not fixed.
---
--- One preview per source buffer, kept in `sessions[src_buf]`.
local config = require "markdown-tuiview.config"
local render = require "markdown-tuiview.render"

local M = {}

--- @class MarkdownTuiviewMdSession
--- @field src_buf integer
--- @field src_win integer the window that last showed the source
--- @field handle table the ui.app handle
--- @field timer uv.uv_timer_t content debounce
--- @field group integer autocmd group
--- @field name string
--- @field seq integer order of opening
--- @field line integer|nil the last cursor line sent
--- @field tick integer|nil `changedtick` of the text the app has
--- @field modal boolean the preview has the keyboard until it is closed
--- @field history integer[] buffers that links led away from, for C-o
--- @field anchor string|nil the heading a followed link names in the file it opens
local sessions = {}
--- Where the reader was in each document, until Neovim exits.
--- @type table<string, table>
local places = {}
local opened = 0

local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h:h")
--- The app's entry file.
M.ENTRY = root .. "/opentui/preview.tsx"

local function notify(msg, level)
  vim.notify("markdown-tuiview: " .. msg, level or vim.log.levels.INFO)
end

local function valid_win(w)
  return w ~= nil and vim.api.nvim_win_is_valid(w)
end

--- What this machine shows better than an editor does.
local MEDIA = {}
for _, ext in ipairs { "png", "jpg", "jpeg", "gif", "webp", "svg", "bmp", "ico", "pdf", "mp4", "webm", "mov", "mp3" } do
  MEDIA[ext] = true
end

--- Where a link in the preview goes. Pure apart from reading the file system.
--- @param href string the link as written
--- @param dir string the directory of the source file
--- @return { kind: "web"|"media"|"file"|"anchor"|"none", target: string|nil, anchor: string|nil, why: string|nil }
function M.resolve_link(href, dir)
  if type(href) ~= "string" or href == "" then
    return { kind = "none", why = "the link has no target" }
  end
  if href:match "^https?://" or href:match "^mailto:" then
    return { kind = "web", target = href }
  end
  if href:sub(1, 1) == "#" then
    return { kind = "anchor", anchor = href:sub(2) }
  end
  if href:match "^%a[%w+.-]*:" then
    return { kind = "none", why = ("cannot follow %s"):format(href) }
  end
  local file, anchor = href:match "^([^#]*)#?(.*)$"
  local function at(path)
    return vim.fn.fnamemodify(path:sub(1, 1) == "/" and path or (dir .. "/" .. path), ":p")
  end
  -- `my%20file.md` is `my file.md`, unless a file is really called that
  for _, path in ipairs { at(file), at(vim.uri_decode(file)) } do
    if vim.uv.fs_stat(path) then
      local media = MEDIA[vim.fn.fnamemodify(path, ":e"):lower()]
      return { kind = media and "media" or "file", target = path, anchor = anchor ~= "" and anchor or nil }
    end
  end
  return { kind = "none", why = ("no such file: %s"):format(vim.fn.fnamemodify(at(file), ":~")) }
end

--- The name a document's place is kept under.
--- @param buf integer
local function doc_of(buf)
  local name = vim.api.nvim_buf_get_name(buf)
  return name ~= "" and name or ("buffer " .. buf)
end

--- How the app opens this document: an anchor, else the place it was left at, else the source cursor's heading.
--- @param s MarkdownTuiviewMdSession
--- @param line integer|nil
local function page_of(s, line)
  local doc = doc_of(s.src_buf)
  local page = { doc = doc, anchor = s.anchor, place = places[doc], line = line, back = #s.history > 0 }
  s.anchor = nil
  return page
end

--- The window to put the cursor in: where the source was last shown, else any window showing it.
--- @param s MarkdownTuiviewMdSession
--- @return integer|nil
local function source_win(s)
  if valid_win(s.src_win) and vim.api.nvim_win_get_buf(s.src_win) == s.src_buf then
    return s.src_win
  end
  local w = vim.fn.bufwinid(s.src_buf)
  if w ~= -1 then
    s.src_win = w
    return w
  end
end

--- Send the cursor to the source window (out of the preview's terminal mode).
--- @param s MarkdownTuiviewMdSession
--- @return boolean
local function to_source(s)
  local win = source_win(s)
  if not win then
    return false
  end
  vim.api.nvim_set_current_win(win)
  vim.cmd.stopinsert()
  return true
end

--- The window fields for `ui.app`, from the config and what the core can do (`ui.features`). A core
--- with `app_full` covers the editor, one with `app_position` pins the window to a side, one with `app_modal` lets it open without taking
--- the cursor and maps the focus key. An older core gets the centred window it always had.
--- @param cfg MarkdownTuiviewConfig
--- @param features table|nil
--- @return table
function M.app_fields(cfg, features)
  features = features or {}
  local out = {}
  if cfg.position == "full" and features.app_full then
    out.position = "full"
  elseif features.app_position and cfg.position ~= "center" and cfg.position ~= "full" then
    out.position = cfg.position
    out.size = cfg.width
  elseif features.app_position then
    out.position, out.width, out.height = "center", cfg.width, cfg.height
  else
    out.width, out.height = cfg.width, cfg.height
  end
  if features.app_modal then
    out.modal = cfg.focus ~= "source"
    if not out.modal and cfg.focus_key then
      out.focus_key = cfg.focus_key
    end
  end
  return out
end

--- Show a buffer or file in the source window. The cursor goes there too unless the preview is modal.
--- @param s MarkdownTuiviewMdSession
--- @param cmd fun()
--- @return string|nil problem
local function in_source(s, cmd)
  local win = source_win(s)
  if not win then
    return "the source is not shown in any window"
  end
  local went, err
  if s.modal then
    went, err = pcall(vim.api.nvim_win_call, win, cmd)
  else
    to_source(s)
    went, err = pcall(cmd)
  end
  if not went then
    return (tostring(err):gsub("^.-(E%d+:)", "%1"):gsub("\n.*", ""))
  end
end

--- Open the file a link names.
--- @param s MarkdownTuiviewMdSession
--- @param to { target: string, anchor: string|nil }
local function open_file(s, to)
  local from = s.src_buf
  if vim.fn.bufnr(to.target) == from then
    return { ok = true, anchor = to.anchor }
  end
  local function edit()
    vim.cmd.edit(vim.fn.fnameescape(to.target))
  end
  local ft = vim.filetype.match { filename = to.target }
  if s.modal and not (ft and render.is_markdown(ft)) then
    -- nothing the preview can show: make room for the editor
    local win = source_win(s)
    M.stop(from)
    if win then
      vim.api.nvim_set_current_win(win)
    end
    edit()
    return { ok = true }
  end
  s.anchor = to.anchor
  s.history[#s.history + 1] = from
  local err = in_source(s, edit)
  if err or s.src_buf == from then
    table.remove(s.history)
    s.anchor = nil
  end
  return err and { error = err } or { ok = true }
end

--- The handlers the app may call (the only Lua it can reach).
--- @param s MarkdownTuiviewMdSession
local function handlers(s)
  return {
    place = function(p)
      if type(p) == "table" and type(p.doc) == "string" and type(p.place) == "table" then
        places[p.doc] = p.place
      end
      return { ok = true }
    end,
    focus_source = function()
      if not to_source(s) then
        return { error = "the source is not shown in any window" }
      end
      return { ok = true }
    end,
    back = function()
      local buf = table.remove(s.history)
      if not buf or not vim.api.nvim_buf_is_valid(buf) then
        return { error = "nothing to go back to" }
      end
      local err = in_source(s, function()
        vim.cmd.buffer(buf)
      end)
      return err and { error = err } or { ok = true }
    end,
    link = function(p)
      local dir = vim.fn.fnamemodify(vim.api.nvim_buf_get_name(s.src_buf), ":p:h")
      local to = M.resolve_link(type(p) == "table" and p.href or nil, dir)
      if to.kind == "web" or to.kind == "media" then
        local cmd, err = vim.ui.open(to.target)
        if not cmd then
          return { error = err or ("could not open " .. to.target) }
        end
        return { ok = true }
      elseif to.kind == "file" then
        return open_file(s, to)
      elseif to.kind == "anchor" then
        return { ok = true, anchor = to.anchor }
      end
      return { error = to.why }
    end,
  }
end

--- The buffer's text, as the app shows it.
--- @param buf integer
--- @return string
function M.text(buf)
  return table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), "\n")
end

--- Send the buffer's text unless the app already has this version of it.
--- @param s MarkdownTuiviewMdSession
--- @param other boolean|nil a different document: send it even if the tick matches, with where to open it
local function send_content(s, other)
  if not s.handle:is_open() or not vim.api.nvim_buf_is_valid(s.src_buf) then
    return
  end
  local tick = vim.b[s.src_buf].changedtick
  if tick == s.tick and not other then
    return
  end
  s.tick = tick
  local win = source_win(s)
  local line = win and vim.api.nvim_win_get_cursor(win)[1] or nil
  s.handle:emit("content", {
    text = M.text(s.src_buf),
    line = config.get().sync_scroll and line or nil,
    page = other and page_of(s, config.get().sync_scroll and line or nil) or nil,
  })
end

--- @param s MarkdownTuiviewMdSession
--- @param force boolean|nil send even when the line did not change
local function send_cursor(s, force)
  -- a modal preview is what the user moves, not the source behind it
  if s.modal or not config.get().sync_scroll or not s.handle:is_open() then
    return
  end
  local win = source_win(s)
  if not win then
    return
  end
  local line = vim.api.nvim_win_get_cursor(win)[1]
  if line == s.line and not force then
    return
  end
  s.line = line
  s.handle:emit("heading", { line = line })
end

--- Timer, autocmds and the registry entry.
--- @param s MarkdownTuiviewMdSession
local function cleanup(s)
  if sessions[s.src_buf] == s then
    sessions[s.src_buf] = nil
  end
  s.timer:stop()
  if not s.timer:is_closing() then
    s.timer:close()
  end
  pcall(vim.api.nvim_del_augroup_by_id, s.group)
end

--- Whether `buf` is a markdown buffer a preview can be moved to.
--- @param buf integer
local function can_follow(buf)
  return vim.api.nvim_buf_is_valid(buf) and sessions[buf] == nil and render.is_markdown(vim.bo[buf].filetype)
end

local attach

--- The preview's source is now `buf`: the same app shows its text. Used when the window that showed
--- the old source was given another markdown file (`:edit other.md`, a followed link), so one app
--- process serves the window instead of one per file.
--- @param s MarkdownTuiviewMdSession
--- @param buf integer
local function follow(s, buf)
  s.timer:stop()
  if sessions[s.src_buf] == s then
    sessions[s.src_buf] = nil
  end
  s.src_buf = buf
  s.src_win = vim.api.nvim_get_current_win()
  s.name = vim.fn.fnamemodify(vim.api.nvim_buf_get_name(buf), ":t")
  s.line = nil
  sessions[buf] = s
  attach(s)
  s.handle:set_title(s.name ~= "" and s.name or "[No Name]")
  send_content(s, true)
  send_cursor(s, true)
end

--- Timer-free autocmds of one preview, bound to its current source buffer (rebuilt by `follow`).
--- @param s MarkdownTuiviewMdSession
function attach(s)
  local src_buf = s.src_buf
  local function au(events, opts)
    opts.group = s.group
    vim.api.nvim_create_autocmd(events, opts)
  end
  vim.api.nvim_clear_autocmds { group = s.group }
  au({ "TextChanged", "TextChangedI" }, {
    buffer = src_buf,
    callback = function()
      s.timer:stop()
      s.timer:start(
        config.get().debounce_ms,
        0,
        vim.schedule_wrap(function()
          if sessions[src_buf] == s then
            send_content(s)
          end
        end)
      )
    end,
  })
  au("BufWritePost", {
    buffer = src_buf,
    callback = function()
      send_content(s)
    end,
  })
  au({ "CursorMoved", "CursorMovedI" }, {
    buffer = src_buf,
    callback = function()
      send_cursor(s)
    end,
  })
  -- Shown again (after `:e other` and back): remember the window, catch up.
  au("BufWinEnter", {
    buffer = src_buf,
    callback = function()
      s.src_win = vim.api.nvim_get_current_win()
      send_content(s)
      send_cursor(s, true)
    end,
  })
  -- Another markdown file in the window that showed the source, and the source shown nowhere else:
  -- the preview moves to it.
  au("BufWinEnter", {
    callback = function(ev)
      if ev.buf == src_buf or vim.api.nvim_get_current_win() ~= s.src_win or sessions[src_buf] ~= s then
        return
      end
      if vim.fn.bufwinid(src_buf) == -1 and can_follow(ev.buf) then
        follow(s, ev.buf)
      end
    end,
  })
  -- The source is gone: nothing left to preview.
  au({ "BufWipeout", "BufDelete" }, {
    buffer = src_buf,
    callback = function()
      vim.schedule(function()
        M.stop(src_buf)
      end)
    end,
  })
  au("WinClosed", {
    callback = function(ev)
      if tonumber(ev.match) ~= s.src_win then
        return
      end
      vim.schedule(function()
        if sessions[src_buf] == s and vim.fn.bufwinid(src_buf) == -1 then
          M.stop(src_buf)
        end
      end)
    end,
  })
end

--- @param src_buf integer
--- @return boolean stopped
function M.stop(src_buf)
  local s = sessions[src_buf]
  if not s then
    return false
  end
  cleanup(s)
  if s.handle:is_open() then
    s.handle:close()
  end
  return true
end

function M.stop_all()
  for _, b in ipairs(vim.tbl_keys(sessions)) do
    M.stop(b)
  end
end

--- @param src_buf integer
--- @return boolean started
function M.start(src_buf)
  if sessions[src_buf] then
    return true
  end
  local cfg = config.get()
  local ui = require "opentui.ui"
  local name = vim.fn.fnamemodify(vim.api.nvim_buf_get_name(src_buf), ":t")
  local s = {
    src_buf = src_buf,
    src_win = vim.api.nvim_get_current_win(),
    timer = assert(vim.uv.new_timer()),
    group = vim.api.nvim_create_augroup("markdown_tuiview_mdview_" .. (opened + 1), { clear = true }),
    name = name,
    seq = opened + 1,
    history = {},
  }
  opened = opened + 1
  sessions[src_buf] = s
  local spec = {
    id = "markdown-tuiview." .. s.seq,
    title = name ~= "" and name or "[No Name]",
    entry = M.ENTRY,
    args = {
      md = M.text(src_buf),
      sync = cfg.sync_scroll,
      page = page_of(s, cfg.sync_scroll and vim.api.nvim_win_get_cursor(0)[1] or nil),
    },
    handlers = handlers(s),
    on_close = function()
      cleanup(s)
    end,
  }
  local features = ui.features or {}
  for k, v in pairs(M.app_fields(cfg, features)) do
    spec[k] = v
  end
  s.modal = cfg.focus ~= "source"
  spec.args.side = not s.modal or nil
  -- an unfocused window ignores its keys, so the app lists only this one
  spec.args.focus_key = spec.focus_key
  local called, handle = pcall(ui.app, spec)
  if not called then
    cleanup(s)
    notify("could not start the preview: " .. tostring(handle), vim.log.levels.ERROR)
    return false
  end
  s.handle = handle

  s.tick = vim.b[src_buf].changedtick
  attach(s)
  -- the first view starts at the cursor's heading (waits for the app's first frame)
  send_cursor(s, true)
  if cfg.focus == "source" and not features.app_modal then
    -- a core that cannot open without the cursor: take it back right away
    vim.schedule(function()
      if sessions[src_buf] == s then
        to_source(s)
      end
    end)
  end
  return true
end

--- Jump into the preview of this source buffer.
--- @param src_buf integer
--- @return boolean
function M.focus(src_buf)
  local s = sessions[src_buf]
  if not s or not s.handle:is_open() then
    notify("no preview is open for this buffer", vim.log.levels.ERROR)
    return false
  end
  s.handle:focus()
  return true
end

--- The source buffer of the preview the cursor is in, when it is in one: the app's float has the
--- filetype `opentui`; with several previews open, the newest one is meant.
--- @return integer|nil
function M.here()
  if vim.bo.filetype ~= "opentui" then
    return nil
  end
  local newest
  for _, s in pairs(sessions) do
    if not newest or s.seq > newest.seq then
      newest = s
    end
  end
  return newest and newest.src_buf
end

--- @return integer
function M.count()
  return vim.tbl_count(sessions)
end

--- @param src_buf integer
--- @return MarkdownTuiviewMdSession|nil
function M.get(src_buf)
  return sessions[src_buf]
end

return M
