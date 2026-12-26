--- The browser preview: the page in a browser tab, updated as you type and scrolled with the cursor.
--- The server (app/, node) and its glue (autoload/mkdp) come from iamcco/markdown-preview.nvim; this is
--- the way in, which says in words why it cannot start.
local M = {}

local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h:h")

local function fail(lines)
  local ok, ui = pcall(require, "opentui.ui")
  if ok and ui.notice and pcall(ui.notice, lines, { level = "error", title = "Markdown preview", wait = true }) then
    return
  end
  vim.notify("markdown-tuiview: " .. table.concat(lines, "\n"), vim.log.levels.ERROR)
end

--- @return string|nil why the server cannot run here
function M.problem()
  if vim.fn.executable "node" ~= 1 then
    return "node is not installed: the browser preview needs it"
  end
  if not vim.uv.fs_stat(root .. "/app/node_modules/socket.io") then
    return "the server's packages are missing: run :Lazy build markdown-tuiview.nvim (cd app && yarn install)"
  end
end

--- @return boolean ready
local function ready()
  local ft = vim.bo.filetype
  if vim.g.mkdp_command_for_global ~= 1 and not vim.tbl_contains(vim.g.mkdp_filetypes or { "markdown" }, ft) then
    fail { ("Not a markdown buffer (filetype is '%s')."):format(ft), "Open a .md file and try again." }
    return false
  end
  local why = M.problem()
  if why then
    fail { why }
  end
  return why == nil
end

function M.open()
  if ready() then
    vim.fn["mkdp#util#open_preview_page"]()
  end
end

--- Close the pages and stop the server.
function M.stop()
  vim.fn["mkdp#util#stop_preview"]()
end

--- Whether a browser shows a page now.
--- @return boolean
function M.active()
  return vim.fn["mkdp#rpc#get_server_status"]() == 1 and vim.g.mkdp_clients_active == 1
end

function M.toggle()
  if M.active() then
    M.stop()
  else
    M.open()
  end
end

return M
