--- :MarkdownTuiview <sub> [args] dispatcher and its completion.
local M = {}

--- @type table<string, fun(args: string[], bang: boolean)>
M.subcommands = {
  start = function()
    require("markdown-tuiview").start()
  end,
  toggle = function()
    require("markdown-tuiview").toggle()
  end,
  stop = function()
    require("markdown-tuiview").stop()
  end,
  browser = function()
    require("markdown-tuiview.browser").toggle()
  end,
  focus = function()
    require("markdown-tuiview").focus()
  end,
}

--- @param fargs string[]
--- @param bang boolean
function M.dispatch(fargs, bang)
  local sub = fargs[1] or "start"
  local fn = sub and M.subcommands[sub]
  if not fn then
    local names = vim.tbl_keys(M.subcommands)
    table.sort(names)
    vim.notify(
      ("markdown-tuiview: unknown subcommand %q (have: %s)"):format(tostring(sub), table.concat(names, ", ")),
      vim.log.levels.ERROR
    )
    return
  end
  fn(vim.list_slice(fargs, 2), bang)
end

--- @return string[]
function M.complete(arglead, cmdline, _)
  local words = vim.split(cmdline, "%s+")
  if #words > 2 then
    return {}
  end
  local names = vim.tbl_keys(M.subcommands)
  table.sort(names)
  return vim.tbl_filter(function(n)
    return vim.startswith(n, arglead)
  end, names)
end

return M
