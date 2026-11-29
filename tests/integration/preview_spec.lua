local preview = require "markdown-tuiview.preview"
local config = require "markdown-tuiview.config"

describe("preview", function()
  it("opens a glow split, keeps focus, re-renders on write, closes on wipe", function()
    config.resolve { debounce_ms = 10 }
    local dir = tmpdir()
    local f = dir .. "/a.md"
    vim.fn.writefile({ "# Hello", "", "world" }, f)
    vim.cmd("edit " .. f)
    vim.bo.filetype = "markdown"
    local src_buf, src_win = vim.api.nvim_get_current_buf(), vim.api.nvim_get_current_win()
    ok(preview.start(src_buf), "start")
    eq(src_win, vim.api.nvim_get_current_win(), "focus stays in source")
    local s = preview.get(src_buf)
    ok(s and vim.api.nvim_win_is_valid(s.win), "preview window")
    eq("terminal", vim.bo[s.buf].buftype)
    local first = s.buf
    vim.wait(2000, function()
      return table.concat(vim.api.nvim_buf_get_lines(s.buf, 0, -1, false), "\n"):find "Hello" ~= nil
    end)
    ok(table.concat(vim.api.nvim_buf_get_lines(s.buf, 0, -1, false), "\n"):find "Hello", "glow output")
    vim.api.nvim_buf_set_lines(src_buf, 0, 1, false, { "# Changed" })
    vim.cmd "write"
    vim.wait(2000, function()
      return s.buf ~= first
        and table.concat(vim.api.nvim_buf_get_lines(s.buf, 0, -1, false), "\n"):find "Changed" ~= nil
    end)
    ok(table.concat(vim.api.nvim_buf_get_lines(s.buf, 0, -1, false), "\n"):find "Changed", "re-rendered")
    local win = s.win
    vim.cmd "enew"
    vim.cmd("bwipeout! " .. src_buf)
    vim.wait(500, function()
      return preview.get(src_buf) == nil
    end)
    eq(nil, preview.get(src_buf))
    ok(not vim.api.nvim_win_is_valid(win), "preview window closed")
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
