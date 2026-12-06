-- Run every tests/**/*_spec.lua:
--
--   nvim --headless -u NONE -l tests/run.lua [dir]      (`-l` must be last)
--
-- `-u NONE` still leaves ~/.config/nvim on the runtimepath, and the rtp
-- loader beats package.path, so a copy of this plugin installed elsewhere
-- would be tested instead of this checkout. Prepend the repo and then PROVE
-- which file was loaded.
local this = debug.getinfo(1, "S").source:gsub("^@", "")
local root = vim.fn.fnamemodify(this, ":p:h:h")
vim.opt.runtimepath:prepend(root)
-- popup.nvim (the preview window): POPUP_NVIM overrides the dev checkout.
local popup = vim.env.POPUP_NVIM or vim.fn.expand "~/dev/hosua/nvim/submodules/popup.nvim"
if vim.uv.fs_stat(popup) then
  vim.opt.runtimepath:append(popup)
end
-- plenary.nvim (opentui.nvim's dependency): PLENARY_DIR, a sibling checkout or the lazy.nvim install.
for _, dir in ipairs {
  vim.env.PLENARY_DIR or "",
  root .. "/../plenary.nvim",
  vim.fn.expand "~/dev/hosua/nvim/submodules/plenary.nvim",
  vim.fn.expand "~/.local/share/nvim/lazy/plenary.nvim",
} do
  if vim.uv.fs_stat(dir .. "/lua/plenary/path.lua") then
    vim.opt.runtimepath:append(dir)
    break
  end
end
-- opentui.nvim (the preview app's core) is optional: its specs skip without it. OPENTUI_DIR overrides
-- the dev checkout; MTV_NO_CORE=1 hides it, to run the suite as a box without opentui.nvim sees it.
local opentui = vim.env.OPENTUI_DIR or vim.fn.expand "~/dev/hosua/nvim/submodules/opentui.nvim"
if vim.env.MTV_NO_CORE ~= "1" and vim.uv.fs_stat(opentui .. "/lua/opentui/ui.lua") then
  vim.opt.runtimepath:append(opentui)
  package.path = opentui .. "/tests/?.lua;" .. package.path
end
package.path = root .. "/tests/?.lua;" .. package.path

local src = debug.getinfo(require("markdown-tuiview").setup, "S").source:gsub("^@", "")
if vim.fn.fnamemodify(src, ":p"):sub(1, #root) ~= root then
  io.stderr:write(("FATAL: testing %s, not this checkout (%s)\n"):format(src, root))
  os.exit(2)
end

local H = require "harness"
_G.describe, _G.it, _G.eq, _G.ok, _G.tmpdir = H.describe, H.it, H.eq, H.ok, H.tmpdir

-- Assigning to a name before its `local` declaration silently creates a
-- global and leaves the local untouched. Nothing else catches that, so
-- snapshot the globals and fail the run if the plugin added any.
local known_globals = {}
for k in pairs(_G) do
  known_globals[k] = true
end

local dir = root .. "/tests/" .. (arg[1] or "spec")
local specs = vim.fn.globpath(dir, "**/*_spec.lua", false, true)
table.sort(specs)
for _, spec in ipairs(specs) do
  local ok, err = pcall(dofile, spec)
  if not ok then
    H.failed = H.failed + 1
    table.insert(H.failures, spec .. " failed to load\n    " .. tostring(err))
  end
end
H.cleanup()

for k in pairs(_G) do
  if not known_globals[k] then
    H.failed = H.failed + 1
    table.insert(
      H.failures,
      ("leaked global %q: assigned before its `local` declaration, or a missing `local`"):format(k)
    )
  end
end

for _, f in ipairs(H.failures) do
  io.stdout:write("FAIL  " .. f .. "\n")
end
io.stdout:write(("%d passed, %d failed (%d spec files)\n"):format(H.passed, H.failed, #specs))
os.exit(H.failed == 0 and 0 or 1)
