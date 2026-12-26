if vim.fn.executable "glow" ~= 1 then
  io.stdout:write "skip preview popup: glow is not installed\n"
  return
end

local preview = require "markdown-tuiview.preview"
local config = require "markdown-tuiview.config"

local function text(buf)
  return table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), "\n")
end

local function open_md(name, lines)
  local dir = tmpdir()
  local f = dir .. "/" .. name
  vim.fn.writefile(lines or { "# Hello", "", "world" }, f)
  vim.cmd("edit " .. f)
  vim.bo.filetype = "markdown"
  return vim.api.nvim_get_current_buf(), vim.api.nvim_get_current_win()
end

local function footer_text(win)
  local chunks = vim.api.nvim_win_get_config(win).footer or {}
  local out = {}
  for _, c in ipairs(chunks) do
    out[#out + 1] = type(c) == "table" and c[1] or c
  end
  return table.concat(out)
end

describe("preview popup", function()
  it("opens a float, keeps focus, re-renders on write", function()
    vim.cmd "silent! %bwipeout!"
    config.resolve { backend = "glow", debounce_ms = 10 }
    local src_buf, src_win = open_md "a.md"
    ok(preview.start(src_buf), "start")
    eq(src_win, vim.api.nvim_get_current_win(), "focus stays in source")
    local s = preview.get(src_buf)
    ok(vim.api.nvim_win_get_config(s.win).relative ~= "", "popup is a float")
    ok(footer_text(s.win):find "close", "legend has close")
    ok(footer_text(s.win):find "scroll", "legend has scroll")
    local title = vim.api.nvim_win_get_config(s.win).title
    ok(vim.inspect(title):find "glow: a.md", "title")
    eq("terminal", vim.bo[s.buf].buftype)
    local first = s.buf
    vim.wait(3000, function()
      return text(s.buf):find "Hello" ~= nil
    end)
    ok(text(s.buf):find "Hello", "glow output")
    vim.api.nvim_buf_set_lines(src_buf, 0, 1, false, { "# Changed" })
    vim.cmd "write"
    vim.wait(3000, function()
      return s.buf ~= first and text(s.buf):find "Changed" ~= nil
    end)
    ok(text(s.buf):find "Changed", "re-rendered")
    local has_q = vim.api.nvim_buf_call(s.buf, function()
      return vim.fn.maparg("q", "n", false, true).buffer == 1
    end)
    ok(has_q, "q mapped on the new buffer")
    -- focus + stop from inside the popup
    ok(preview.focus(src_buf), "focus")
    eq(s.win, vim.api.nvim_get_current_win())
    preview.toggle()
    eq(nil, preview.get(src_buf), "toggle inside popup stops its session")
    ok(not vim.api.nvim_win_is_valid(s.win), "popup closed")
  end)

  it("re-lays out the popup on VimResized and hides the exit line", function()
    vim.cmd "silent! %bwipeout!"
    config.resolve { backend = "glow", debounce_ms = 10 }
    local src_buf = open_md "a.md"
    ok(preview.start(src_buf))
    local s = preview.get(src_buf)
    vim.wait(3000, function()
      return text(s.buf):find "Hello" ~= nil
    end)
    vim.wait(500)
    ok(not text(s.buf):find "Process exited", "no exit line")
    local cfg0 = vim.api.nvim_win_get_config(s.win)
    local cols, lines = vim.o.columns, vim.o.lines
    vim.o.columns, vim.o.lines = math.max(50, cols - 30), math.max(14, lines - 6)
    vim.cmd "doautocmd VimResized"
    local cfg1 = vim.api.nvim_win_get_config(s.win)
    ok(cfg1.width ~= cfg0.width, ("width changed %d -> %d"):format(cfg0.width, cfg1.width))
    ok(cfg1.col ~= cfg0.col, "col changed")
    ok(cfg1.height ~= cfg0.height, "height changed")
    vim.o.columns, vim.o.lines = cols, lines
    preview.stop(src_buf)
  end)

  it("takes over the rendered buffer when the source is wiped", function()
    vim.cmd "silent! %bwipeout!"
    config.resolve { backend = "glow", debounce_ms = 10 }
    local src_buf = open_md "a.md"
    ok(preview.start(src_buf))
    local s = preview.get(src_buf)
    vim.wait(3000, function()
      return text(s.buf):find "Hello" ~= nil
    end)
    local win, tmp = s.win, s.tmp
    vim.cmd "enew"
    vim.cmd("bwipeout! " .. src_buf)
    vim.wait(1000, function()
      return preview.get(src_buf) == nil and not vim.api.nvim_win_is_valid(win)
    end)
    eq(nil, preview.get(src_buf))
    ok(not vim.api.nvim_win_is_valid(win), "popup closed")
    eq(0, vim.fn.filereadable(tmp), "temp file removed")
    local cur = vim.api.nvim_get_current_win()
    eq("", vim.api.nvim_win_get_config(cur).relative)
    local buf = vim.api.nvim_win_get_buf(cur)
    ok(
      vim.api.nvim_buf_get_name(buf):find("glow://a.md", 1, true),
      "named glow://a.md: " .. vim.api.nvim_buf_get_name(buf)
    )
    ok(text(buf):find "Hello", "rendered text kept")
    vim.cmd "normal q"
    ok(not vim.api.nvim_buf_is_valid(buf), "q closes the taken-over buffer")
  end)

  it("keeps the popup when the source is only switched away", function()
    vim.cmd "silent! %bwipeout!"
    config.resolve { backend = "glow", debounce_ms = 10 }
    local src_buf = open_md "a.md"
    ok(preview.start(src_buf))
    local s = preview.get(src_buf)
    local other = tmpdir() .. "/other.md"
    vim.fn.writefile({ "x" }, other)
    vim.cmd("edit " .. other)
    vim.wait(300)
    ok(preview.get(src_buf) == s, "session alive")
    ok(vim.api.nvim_win_is_valid(s.win), "popup still open")
    vim.cmd("buffer " .. src_buf)
    ok(vim.api.nvim_win_is_valid(s.win))
    preview.stop(src_buf)
  end)

  it("takeover = false closes the preview on wipe", function()
    vim.cmd "silent! %bwipeout!"
    config.resolve { backend = "glow", debounce_ms = 10, takeover = false }
    local src_buf = open_md "a.md"
    ok(preview.start(src_buf))
    local s = preview.get(src_buf)
    local win = s.win
    vim.cmd "enew"
    vim.cmd("bwipeout! " .. src_buf)
    vim.wait(1000, function()
      return preview.get(src_buf) == nil
    end)
    eq(nil, preview.get(src_buf))
    ok(not vim.api.nvim_win_is_valid(win), "popup closed")
    config.resolve { backend = "glow", debounce_ms = 10 }
  end)

  it("refuses a non-markdown buffer", function()
    local seen
    local orig = preview.error
    preview.error = function(m)
      seen = m
    end
    vim.cmd "enew"
    vim.bo.filetype = "lua"
    eq(false, preview.start(vim.api.nvim_get_current_buf()))
    preview.error = orig
    ok(seen and seen:find "not markdown", "message")
  end)
end)
