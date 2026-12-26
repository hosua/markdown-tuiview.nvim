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
  it("start opens the app with the buffer's text and the handlers", function()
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
      eq({ "back", "focus_source", "link", "place" }, names)
      eq("notes.md", mount.payload.spec.title)
      local norm = preview.get(buf).handle.norm
      eq("full", norm.position)
      eq(true, norm.modal)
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
    end, { focus = "source", position = "right" })
    with_rig(function(rec)
      local buf, win = open_md()
      preview.start(buf)
      ready(rec)
      vim.api.nvim_win_set_cursor(win, { 5, 0 })
      vim.api.nvim_exec_autocmds("CursorMoved", { buffer = buf })
      eq({}, emits(rec), "a modal preview is moved by the reader only")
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
    end, { sync_scroll = false, focus = "source", position = "right" })
  end)

  --- `-u NONE` detects no filetype, and the preview moves to markdown files only.
  local function detecting(fn)
    local id = vim.api.nvim_create_autocmd("BufReadPost", {
      pattern = "*.md",
      callback = function(ev)
        vim.bo[ev.buf].filetype = "markdown"
      end,
    })
    local done, err = pcall(fn)
    vim.api.nvim_del_autocmd(id)
    assert(done, err)
  end

  it("focus_source goes back to the source window", function()
    with_rig(function(rec)
      local buf, win = open_md()
      preview.start(buf)
      local id = ready(rec)
      vim.cmd "vsplit"
      ok(vim.api.nvim_get_current_win() ~= win)
      eq({ ok = true, result = { ok = true } }, rec.peer(id, "call", { handler = "focus_source", payload = {} }))
      eq(win, vim.api.nvim_get_current_win())
      eq(true, preview.get(buf).handle.norm.args.side)
    end, { focus = "source", position = "right" })
  end)

  it("link: the web goes to the browser, a heading back to the app, a bad one says why", function()
    with_rig(function(rec)
      local buf = open_md()
      preview.start(buf)
      local id = ready(rec)
      local opened = {}
      local real = vim.ui.open
      vim.ui.open = function(u)
        opened[#opened + 1] = u
        return {}, nil
      end
      local function link(href)
        return rec.peer(id, "call", { handler = "link", payload = { href = href } }).result
      end
      local r = link "https://example.com/x"
      vim.ui.open = real
      eq({ "https://example.com/x" }, opened)
      eq({ ok = true }, r)
      eq({ ok = true, anchor = "two" }, link "#two")
      eq({ ok = true, anchor = "two" }, link "notes.md#two")
      ok(link("gone.md").error:find "no such file")
    end)
  end)

  it("a followed markdown link opens in the preview, which keeps the cursor; back returns", function()
    detecting(function()
      with_rig(function(rec)
        local buf, win, file = open_md()
        local other = vim.fn.fnamemodify(file, ":h") .. "/other.md"
        vim.fn.writefile({ "# other", "", "## Far" }, other)
        preview.start(buf)
        local id = ready(rec)
        local float = vim.api.nvim_get_current_win()
        local place = { chunk = 0, run = 1, at = 2, above = 3 }
        rec.peer(id, "call", { handler = "place", payload = { doc = vim.api.nvim_buf_get_name(buf), place = place } })
        eq({ ok = true }, rec.peer(id, "call", { handler = "link", payload = { href = "other.md#far" } }).result)
        eq(float, vim.api.nvim_get_current_win(), "the preview still has the keyboard")
        eq(vim.uv.fs_realpath(other), vim.uv.fs_realpath(vim.api.nvim_buf_get_name(vim.api.nvim_win_get_buf(win))))
        eq(1, rec.launched)
        local sent = emits(rec)
        eq("far", sent[#sent].payload.page.anchor)
        eq(true, sent[#sent].payload.page.back)
        eq({ ok = true }, rec.peer(id, "call", { handler = "back", payload = {} }).result)
        sent = emits(rec)
        eq(place, sent[#sent].payload.page.place, "back where the reader was")
        eq(false, sent[#sent].payload.page.back)
        eq(buf, vim.api.nvim_win_get_buf(win))
        eq("nothing to go back to", rec.peer(id, "call", { handler = "back", payload = {} }).result.error)
      end)
    end)
  end)

  it("a link to a file that is not markdown closes the preview and opens it", function()
    with_rig(function(rec)
      local buf, win, file = open_md()
      vim.fn.writefile({ "x = 1" }, vim.fn.fnamemodify(file, ":h") .. "/x.lua")
      preview.start(buf)
      local id = ready(rec)
      eq({ ok = true }, rec.peer(id, "call", { handler = "link", payload = { href = "x.lua" } }).result)
      eq(0, preview.count())
      eq(win, vim.api.nvim_get_current_win())
      ok(vim.api.nvim_buf_get_name(0):find "x.lua$")
    end)
  end)

  it("the place a file was left at is where its next preview opens", function()
    with_rig(function(rec)
      local buf = open_md()
      preview.start(buf)
      local id = ready(rec)
      local page = rec.last("mount").payload.spec.args.page
      eq({ doc = vim.api.nvim_buf_get_name(buf), line = 1, back = false }, page)
      local place = { chunk = 0, run = 2, at = 1, above = 4 }
      rec.peer(id, "call", { handler = "place", payload = { doc = page.doc, place = place } })
      preview.stop(buf)
      preview.start(buf)
      ready(rec)
      eq(place, rec.last("mount").payload.spec.args.page.place)
    end)
  end)

  it("deleting the source closes the preview; no timer or autocmd is left", function()
    with_rig(function(rec)
      local buf, win = open_md()
      preview.start(buf)
      ready(rec)
      local group = "markdown_tuiview_mdview_" .. preview.get(buf).seq
      ok(#vim.api.nvim_get_autocmds { group = group } > 0)
      vim.api.nvim_set_current_win(win)
      vim.cmd "enew"
      vim.cmd("bwipeout! " .. buf)
      wait(function()
        return preview.get(buf) == nil
      end, "the session to end")
      eq(0, preview.count())
      eq(false, pcall(vim.api.nvim_get_autocmds, { group = group }))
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

  local function contents(rec)
    return vim.tbl_filter(function(e)
      return e.name == "content"
    end, emits(rec))
  end

  it("another markdown file in the source window moves the preview: one app process, not one per file", function()
    -- `-u NONE` detects no filetype, and the move is for markdown files
    local detect = vim.api.nvim_create_autocmd("BufReadPost", {
      pattern = "*.md",
      callback = function(ev)
        vim.bo[ev.buf].filetype = "markdown"
      end,
    })
    with_rig(function(rec)
      local buf, win, file = open_md { "# One", "", "first" }
      local second = vim.fn.fnamemodify(file, ":h") .. "/second.md"
      vim.fn.writefile({ "# Second", "", "## Part", "", "text" }, second)
      preview.start(buf)
      ready(rec)
      eq(1, rec.launched)
      local group = "markdown_tuiview_mdview_" .. preview.get(buf).seq
      vim.cmd("edit " .. vim.fn.fnameescape(second))
      local buf2 = vim.api.nvim_get_current_buf()
      eq(win, vim.api.nvim_get_current_win())
      eq(1, rec.launched, "no second app process")
      eq(1, preview.count())
      eq(nil, preview.get(buf), "the old source has no preview of its own")
      ok(preview.get(buf2), "the new source has it")
      eq(buf2, preview.get(buf2).src_buf)
      local sent = contents(rec)
      eq(1, #sent)
      eq("# Second\n\n## Part\n\ntext", sent[1].payload.text)
      eq(second, sent[1].payload.page.doc, "the app opens another document")
      eq("second.md", preview.get(buf2).handle.norm.title)
      -- starting it again for the new source is a no-op
      eq(true, preview.start(buf2))
      eq(1, rec.launched)
      -- the old source's autocmds are gone: it is the only group, and now bound to the new buffer
      for _, a in ipairs(vim.api.nvim_get_autocmds { group = group }) do
        ok(a.buflocal == false or a.buffer == buf2, "an autocmd is still bound to the old source")
      end
      -- and back again
      vim.cmd("buffer " .. buf)
      eq(1, rec.launched)
      eq(buf, preview.get(buf).src_buf)
      eq(1, preview.count())
      -- an edit of the first file after the move reaches the app
      vim.api.nvim_buf_set_lines(buf, 0, 1, false, { "# Changed" })
      vim.api.nvim_exec_autocmds("TextChanged", { buffer = buf })
      wait(function()
        return #contents(rec) == 3
      end, "the edit after the move")
      eq("# Changed\n\nfirst", contents(rec)[3].payload.text)
    end, { focus = "source", position = "right" })
    vim.api.nvim_del_autocmd(detect)
  end)

  it("a file open in another window keeps its preview; a non-markdown file does not take it", function()
    with_rig(function(rec)
      local buf, win, file = open_md()
      local other = vim.fn.fnamemodify(file, ":h") .. "/plain.txt"
      vim.fn.writefile({ "x" }, other)
      preview.start(buf)
      ready(rec)
      vim.cmd "vsplit"
      vim.cmd("edit " .. vim.fn.fnameescape(other)) -- the new split shows another file; buf is still shown in `win`
      ok(preview.get(buf), "still shown in the first window")
      eq(buf, preview.get(buf).src_buf)
      vim.api.nvim_set_current_win(win)
      vim.cmd("edit " .. vim.fn.fnameescape(other)) -- now buf is shown nowhere, but this is not markdown
      eq(buf, preview.get(buf).src_buf)
      eq(1, preview.count())
      eq(0, #contents(rec))
    end)
  end)

  it("text the app already has is not sent again; the cursor sends only its line", function()
    with_rig(function(rec)
      local lines = { "# Big" }
      for i = 1, 3000 do
        lines[#lines + 1] = ("line %d of a long document, with enough words in it to weigh something"):format(i)
      end
      local buf, win = open_md(lines)
      preview.start(buf)
      ready(rec)
      local size = 0
      -- a save, a re-entered window and an autocmd with no change in between: nothing to send
      vim.api.nvim_exec_autocmds("BufWritePost", { buffer = buf })
      vim.api.nvim_exec_autocmds("BufWinEnter", { buffer = buf })
      vim.api.nvim_exec_autocmds("TextChanged", { buffer = buf })
      vim.wait(60)
      eq(0, #contents(rec), "the app has this text already")
      -- one real edit goes once, even when the save follows
      vim.api.nvim_buf_set_lines(buf, 1, 2, false, { "edited" })
      vim.api.nvim_exec_autocmds("TextChanged", { buffer = buf })
      wait(function()
        return #contents(rec) == 1
      end, "the edit")
      vim.api.nvim_exec_autocmds("BufWritePost", { buffer = buf })
      vim.wait(60)
      eq(1, #contents(rec), "a save of text the app has sends nothing")
      -- moving the cursor over the whole document sends small events only
      for l = 2, 3000, 7 do
        vim.api.nvim_win_set_cursor(win, { l, 0 })
        vim.api.nvim_exec_autocmds("CursorMoved", { buffer = buf })
      end
      local moves = vim.tbl_filter(function(e)
        return e.name == "heading"
      end, emits(rec))
      ok(#moves > 100, "the cursor events arrived")
      for _, e in ipairs(moves) do
        size = math.max(size, #vim.json.encode(e.payload))
      end
      ok(size < 40, "a cursor event is { line } only, saw " .. size .. " bytes")
    end, { focus = "source", position = "right" })
  end)

  it("stopping leaves no autocmd group, no buffer-local autocmd and no session", function()
    with_rig(function(rec)
      local buf = open_md()
      preview.start(buf)
      ready(rec)
      local group = "markdown_tuiview_mdview_" .. preview.get(buf).seq
      preview.stop(buf)
      eq(0, preview.count())
      eq(false, pcall(vim.api.nvim_get_autocmds, { group = group }))
      eq({}, vim.api.nvim_get_autocmds { buffer = buf })
    end)
  end)
end)
