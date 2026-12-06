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
    eq(150, cfg.debounce_ms)
  end)
end)
