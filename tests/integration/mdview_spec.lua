--- The opentui.nvim preview on the core's fake host (a scripted peer for the binary, no process):
--- start opens the app with the buffer's text, a text change sends one debounced `content` event,
--- the cursor sends `heading`, the handlers move the source window, and the source going away
--- closes the preview. Skipped without opentui.nvim's tests on the path.
local ok_fake, fake = pcall(require, "fake_host")
if not ok_fake then
  io.stdout:write "skip mdview (fake host): opentui.nvim is not on the path (set OPENTUI_DIR)\n"
  return
end

local config = require "markdown-tuiview.config"
local mdview = require "markdown-tuiview.mdview"
local preview = require "markdown-tuiview.preview"

local function open_md(lines)
  local f = tmpdir() .. "/notes.md"
  vim.fn.writefile(lines or { "# One", "", "text", "", "## Two", "", "more" }, f)
  vim.cmd("edit " .. f)
  vim.bo.filetype = "markdown"
  return vim.api.nvim_get_current_buf(), vim.api.nvim_get_current_win(), f
end

--- hello + ready for the window the fake host launched.
local function ready(rec)
  local id = rec.opts.env.OPENTUI_NVIM_SESSION
  eq({ ok = true }, rec.peer(id, "hello", { protocol = 1, binary_version = "0.1.0", kind = "host", chan = 5 }))
  eq({ ok = true }, rec.peer(id, "event", { action = "ready" }))
  return id
end

local function with_rig(fn, opts)
  vim.cmd "silent! %bwipeout!"
  config.resolve(vim.tbl_extend("force", { backend = "mdview", debounce_ms = 10 }, opts or {}))
  local rec = fake.rig()
  local success, err = pcall(fn, rec)
  mdview.stop_all()
  rec.done()
  assert(success, err)
end

--- The `emit` messages the host was sent, as { name, payload }.
local function emits(rec)
  local out = {}
  for _, m in ipairs(rec.sent) do
    if m.env.name == "emit" then
      out[#out + 1] = { name = m.env.payload.name, payload = m.env.payload.payload }
    end
  end
  return out
end

local function wait(cond, what)
  ok(vim.wait(3000, cond, 10), "timed out waiting for " .. what)
end

describe("mdview (fake host)", function()
  it("start opens the app with the buffer's text and the three handlers", function()
    with_rig(function(rec)
      local buf = open_md()
      ok(preview.start(buf), "start")
      eq(1, rec.launched)
      ready(rec)
      local mount = rec.last "mount"
      eq("app", mount.payload.spec.kind)
      eq(mdview.ENTRY, mount.payload.spec.entry)
      eq("# One\n\ntext\n\n## Two\n\nmore", mount.payload.spec.args.md)
      eq(true, mount.payload.spec.args.sync)
      local names = vim.deepcopy(mount.payload.spec.handlers)
      table.sort(names)
      eq({ "focus_source", "goto_line", "link" }, names)
      eq("notes.md", mount.payload.spec.title)
      eq(1, preview.count())
      ok(preview.get(buf))
      eq(true, preview.start(buf), "a second start keeps the first")
      eq(1, rec.launched)
    end)
  end)

  it(
    "opens as a side window that leaves the cursor in the source, with the focus key (a core with placement)",
    function()
      local features = require("opentui.ui").features
      if not (features.app_position and features.app_modal) then
        io.stdout:write "skip side window: this opentui.nvim has no app_position / app_modal\n"
        return
      end
      with_rig(function(rec)
        local buf, win = open_md()
        ok(preview.start(buf), "start")
        ready(rec)
        local norm = preview.get(buf).handle.norm
        eq("right", norm.position)
        eq(0.5, norm.size)
        eq(false, norm.modal)
        eq("<C-w>m", norm.focus_key)
        eq("<C-w>m", norm.args.focus_key, "the app lists the key that brings the keyboard to it")
        eq(nil, norm.width, "an edge window is sized by `size`")
        eq(win, vim.api.nvim_get_current_win(), "the cursor stayed in the source")
      end, { position = "right", width = 0.5, focus = "source" })
      with_rig(function(rec)
        local buf = open_md()
        ok(preview.start(buf), "start")
        ready(rec)
        local norm = preview.get(buf).handle.norm
        eq("left", norm.position)
        eq(60, norm.size)
        eq(nil, norm.focus_key, "focus_key = false maps nothing")
        eq(nil, norm.args.focus_key)
      end, { position = "left", width = 60, focus_key = false })
      with_rig(function(rec)
        local buf = open_md()
        ok(preview.start(buf), "start")
        ready(rec)
        local norm = preview.get(buf).handle.norm
        eq(true, norm.modal, 'focus = "preview" takes the cursor')
        eq(nil, norm.focus_key)
      end, { focus = "preview" })
    end
  )

  it("a burst of edits sends one content event with the final text", function()
    with_rig(function(rec)
      local buf = open_md()
      preview.start(buf)
      ready(rec)
      for i = 1, 5 do
        vim.api.nvim_buf_set_lines(buf, 0, 1, false, { "# Title " .. i })
        vim.api.nvim_exec_autocmds("TextChanged", { buffer = buf })
      end
      wait(function()
        return #vim.tbl_filter(function(e)
          return e.name == "content"
        end, emits(rec)) > 0
      end, "the content event")
      vim.wait(80)
      local sent = vim.tbl_filter(function(e)
        return e.name == "content"
      end, emits(rec))
      eq(1, #sent)
      eq("# Title 5\n\ntext\n\n## Two\n\nmore", sent[1].payload.text)
      eq(1, sent[1].payload.line, "the source cursor's line rides along")
    end)
  end)

  it("the cursor sends its line once per line; sync_scroll = false sends none", function()
    with_rig(function(rec)
      local buf, win = open_md()
      preview.start(buf)
      ready(rec)
      local function lines()
        return vim.tbl_map(
          function(e)
            return e.payload.line
          end,
          vim.tbl_filter(function(e)
            return e.name == "heading"
          end, emits(rec))
        )
      end
      eq({ 1 }, lines(), "the first view starts at the cursor")
      -- the keyboard is in the preview; the source window moves on its own (a split, a mouse click)
      vim.api.nvim_win_set_cursor(win, { 5, 0 })
      vim.api.nvim_exec_autocmds("CursorMoved", { buffer = buf })
      vim.api.nvim_exec_autocmds("CursorMoved", { buffer = buf })
      eq({ 1, 5 }, lines())
    end)
    with_rig(function(rec)
      local buf, win = open_md()
      preview.start(buf)
      ready(rec)
      vim.api.nvim_win_set_cursor(win, { 3, 0 })
      vim.api.nvim_exec_autocmds("CursorMoved", { buffer = buf })
      eq(0, #vim.tbl_filter(function(e)
        return e.name == "heading"
      end, emits(rec)))
    end, { sync_scroll = false })
  end)

  it("goto_line puts the cursor on the line in the source window; e (focus_source) just returns there", function()
    with_rig(function(rec)
      local buf, win = open_md()
      preview.start(buf)
      local id = ready(rec)
      vim.cmd "vsplit"
      local other = vim.api.nvim_get_current_win()
      ok(other ~= win)
      local r = rec.peer(id, "call", { handler = "goto_line", payload = { line = 5 } })
      eq({ ok = true, result = { ok = true } }, r)
      eq(win, vim.api.nvim_get_current_win())
      eq(5, vim.api.nvim_win_get_cursor(win)[1])
      vim.api.nvim_set_current_win(other)
      eq({ ok = true, result = { ok = true } }, rec.peer(id, "call", { handler = "focus_source", payload = {} }))
      eq(win, vim.api.nvim_get_current_win())
      r = rec.peer(id, "call", { handler = "goto_line", payload = { line = 999 } })
      eq(7, vim.api.nvim_win_get_cursor(win)[1], "clamped to the last line")
      r = rec.peer(id, "call", { handler = "goto_line", payload = {} })
      eq("goto_line needs { line }", r.result.error)
    end)
  end)

  it("link: a web link goes to the browser, a file opens in the source window, a bad one says why", function()
    with_rig(function(rec)
      local buf, win, file = open_md()
      local other = vim.fn.fnamemodify(file, ":h") .. "/other.md"
      vim.fn.writefile({ "# other" }, other)
      preview.start(buf)
      local id = ready(rec)
      local opened = {}
      local real = vim.ui.open
      vim.ui.open = function(u)
        opened[#opened + 1] = u
        return {}, nil
      end
      local r = rec.peer(id, "call", { handler = "link", payload = { href = "https://example.com/x" } })
      vim.ui.open = real
      eq({ "https://example.com/x" }, opened)
      eq({ ok = true }, r.result)
      r = rec.peer(id, "call", { handler = "link", payload = { href = "other.md" } })
      eq({ ok = true }, r.result)
      eq(
        vim.fn.fnamemodify(other, ":p"),
        vim.fn.fnamemodify(vim.api.nvim_buf_get_name(vim.api.nvim_win_get_buf(win)), ":p")
      )
      r = rec.peer(id, "call", { handler = "link", payload = { href = "gone.md" } })
      ok(r.result.error:find "no such file", vim.inspect(r))
      r = rec.peer(id, "call", { handler = "link", payload = { href = "#two" } })
      ok(r.result.error:find "heading", vim.inspect(r))
    end)
  end)

  it("deleting the source closes the preview; no timer or autocmd is left", function()
    with_rig(function(rec)
      local buf, win = open_md()
      eq(false, pcall(vim.api.nvim_get_autocmds, { group = "markdown_tuiview_mdview_" .. buf }))
      preview.start(buf)
      ready(rec)
      ok(#vim.api.nvim_get_autocmds { group = "markdown_tuiview_mdview_" .. buf } > 0)
      vim.api.nvim_set_current_win(win)
      vim.cmd "enew"
      vim.cmd("bwipeout! " .. buf)
      wait(function()
        return preview.get(buf) == nil
      end, "the session to end")
      eq(0, preview.count())
      eq(false, pcall(vim.api.nvim_get_autocmds, { group = "markdown_tuiview_mdview_" .. buf }))
    end)
  end)

  it("toggle and stop close it; focus says so when there is none", function()
    with_rig(function(rec)
      local buf = open_md()
      preview.toggle()
      eq(1, preview.count())
      ready(rec)
      -- the cursor is in the preview's float: toggle there closes that preview, not "the buffer here"
      eq("opentui", vim.bo.filetype)
      preview.toggle()
      eq(0, preview.count())
      local seen
      local orig = preview.error
      preview.error = function(m)
        seen = m
      end
      eq(false, preview.focus(buf))
      preview.error = orig
      ok(seen == nil or seen:find "no preview")
    end, { focus = "preview" })
  end)

  it('focus = "source" leaves the cursor in the source window', function()
    with_rig(function(rec)
      local buf, win = open_md()
      preview.start(buf)
      ready(rec)
      wait(function()
        return vim.api.nvim_get_current_win() == win
      end, "focus to stay in the source")
      eq(false, rec.opts.env == nil)
    end, { focus = "source" })
  end)

  it("a missing opentui backend with backend = mdview says why and starts nothing", function()
    with_rig(function(rec)
      local buf = open_md()
      local real = require("markdown-tuiview.backend").detect
      require("markdown-tuiview.backend").detect = function()
        return { mdview = false, mdview_why = "the opentui binary is missing", glow = true }
      end
      local seen
      local orig = preview.error
      preview.error = function(m)
        seen = m
      end
      eq(false, preview.start(buf))
      preview.error = orig
      require("markdown-tuiview.backend").detect = real
      ok(seen:find "opentui binary is missing", seen)
      eq(0, rec.launched)
    end)
  end)
end)
