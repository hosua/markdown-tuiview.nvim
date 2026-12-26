local config = require "markdown-tuiview.config"

describe("config", function()
  it("resolves defaults with no opts", function()
    local cfg, unknown = config.resolve()
    eq(config.defaults, cfg)
    eq({}, unknown)
  end)

  it("reports unknown keys instead of ignoring them", function()
    local notify = vim.notify
    vim.notify = function() end
    local _, unknown = config.resolve { notfy = false }
    vim.notify = notify
    eq({ "notfy" }, unknown)
  end)

  it("does not mutate the defaults table", function()
    local before = vim.deepcopy(config.defaults)
    config.resolve { debounce_ms = 1 }
    eq(before, config.defaults)
  end)

  it("has the documented defaults for the opentui.nvim view", function()
    local cfg = config.resolve()
    eq("auto", cfg.backend)
    eq("preview", cfg.focus)
    eq("full", cfg.position)
    eq(150, cfg.debounce_ms)
  end)
end)

describe("README", function()
  it("lists every option with its default in the config block", function()
    local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h:h")
    local readme = table.concat(vim.fn.readfile(root .. "/README.md"), "\n")
    local block = readme:match 'require%("markdown%-tuiview"%)%.setup {(.-)\n}' or ""
    for key, value in pairs(config.defaults) do
      local shown = type(value) == "string" and ('"%s"'):format(value) or tostring(value)
      ok(block:find(key .. " *= *" .. vim.pesc(shown)), ("README config block lacks %s = %s"):format(key, shown))
    end
  end)
end)
