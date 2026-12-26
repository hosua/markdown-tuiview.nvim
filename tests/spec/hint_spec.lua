local hint = require "markdown-tuiview.hint"

describe("hint", function()
  it("names the keys that are mapped, the commands when none is", function()
    vim.g.mapleader = " "
    eq(":MarkdownTuiviewToggle", hint.lines()[2]:match "^• (%S+)")
    vim.keymap.set("n", "<leader>md", "<cmd>MarkdownTuiviewToggle<CR>")
    vim.keymap.set("n", "<leader>mD", "<cmd>MarkdownPreview<CR>")
    eq({ "Markdown preview", "• <leader>md  preview here", "• <leader>mD  preview in the browser" }, hint.lines())
    vim.keymap.del("n", "<leader>md")
    vim.keymap.del("n", "<leader>mD")
  end)

  it("shows once, for files only", function()
    local shown = 0
    local real = vim.notify
    local ok_ui, ui = pcall(require, "opentui.ui")
    local toast = ok_ui and ui.toast
    local function count()
      shown = shown + 1
    end
    vim.notify = count
    if ok_ui then
      ui.toast = count
    end
    local scratch = vim.api.nvim_create_buf(false, true)
    vim.bo[scratch].filetype = "markdown"
    hint.show(scratch)
    eq(0, shown)
    local buf = vim.api.nvim_create_buf(true, false)
    vim.api.nvim_buf_set_name(buf, tmpdir() .. "/a.md")
    vim.bo[buf].filetype = "markdown"
    hint.show(buf)
    hint.show(buf)
    vim.notify = real
    if ok_ui then
      ui.toast = toast
    end
    eq(1, shown)
  end)
end)
