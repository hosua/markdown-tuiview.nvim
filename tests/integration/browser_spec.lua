--- The browser preview with its real server and a socket client in place of the browser.
local browser = require "markdown-tuiview.browser"
local why = browser.problem()
if why then
  io.stdout:write("skip browser: " .. why .. "\n")
  return
end

local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h:h")
vim.env.NVIM_MKDP_LOG_FILE = tmpdir() .. "/mkdp.log"
vim.cmd("source " .. root .. "/plugin/mkdp.vim")
vim.cmd [[
  function! MtvUrl(url) abort
    let g:mtv_url = a:url
  endfunction
]]

local CLIENT = [[
const io = require('socket.io-client')
const url = new URL(process.argv[2])
const s = io(url.origin, { query: { bufnr: url.pathname.split('/').pop() } })
s.on('refresh_content', (d) => console.log('content ' + JSON.stringify(d.content)))
s.on('close_page', () => { console.log('closed'); process.exit(0) })
]]

describe("browser preview", function()
  it("serves the page, sends edits, and stops", function()
    local file = tmpdir() .. "/page.md"
    vim.fn.writefile({ "# Hello" }, file)
    vim.cmd("edit " .. file)
    vim.bo.filetype = "markdown"
    vim.g.mkdp_browserfunc = "MtvUrl"
    vim.cmd "MarkdownPreview"
    ok(
      vim.wait(10000, function()
        return vim.g.mtv_url ~= nil
      end, 20),
      "the server opened no page"
    )
    local url = vim.g.mtv_url
    -- async: the server asks this Neovim for its settings before it answers
    local function get(path)
      local res
      vim.system({ "curl", "-s", (url:gsub("/page/.*", path)) }, {}, function(r)
        res = r.stdout
      end)
      vim.wait(5000, function()
        return res ~= nil
      end, 10)
      return res or ""
    end
    ok(get(url:match "/page/.*"):find("<html", 1, true), "the page")
    ok(get("/_static/markdown.css"):find("width: 1280px", 1, true), "the wide stylesheet")
    ok(#get "/_static/mermaid.min.js" > 1e6, "mermaid")

    local out = ""
    local client = vim.system({ "node", "-", url }, {
      cwd = root .. "/app",
      stdin = CLIENT,
      stdout = function(_, d)
        out = out .. (d or "")
      end,
    })
    local function wait_out(text)
      ok(
        vim.wait(8000, function()
          return out:find(text, 1, true) ~= nil
        end, 20),
        "no " .. text .. " in: " .. out
      )
    end
    wait_out 'content ["# Hello"]'
    ok(
      vim.wait(3000, function()
        return browser.active()
      end, 20),
      "a page is open"
    )
    vim.api.nvim_buf_set_lines(0, 0, -1, false, { "# Changed" })
    vim.api.nvim_exec_autocmds("CursorMoved", { buffer = 0 })
    wait_out 'content ["# Changed"]'
    vim.cmd "MarkdownPreviewToggle"
    wait_out "closed"
    client:wait(3000)
    eq(-1, vim.fn["mkdp#rpc#get_server_status"]())
    eq(false, browser.active())
  end)
end)
