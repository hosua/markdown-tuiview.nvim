-- Defines :MarkdownTuiview at startup without loading the plugin's Lua modules.
-- Everything heavy is required inside the callbacks, so a lazy.nvim
-- `cmd = { "MarkdownTuiview" }` stub and this file agree on the same entry point.
if vim.g.loaded_markdown_tuiview then
  return
end
vim.g.loaded_markdown_tuiview = true

vim.api.nvim_create_user_command("MarkdownTuiview", function(args)
  require("markdown-tuiview.commands").dispatch(args.fargs, args.bang)
end, {
  nargs = "*",
  bang = true,
  desc = "markdown-tuiview",
  complete = function(arglead, cmdline, pos)
    return require("markdown-tuiview.commands").complete(arglead, cmdline, pos)
  end,
})

vim.api.nvim_create_user_command("MarkdownTuiviewToggle", function()
  require("markdown-tuiview").toggle()
end, { desc = "markdown-tuiview: toggle the glow preview" })

vim.api.nvim_create_user_command("MarkdownTuiviewStop", function()
  require("markdown-tuiview").stop()
end, { desc = "markdown-tuiview: close the glow preview" })
