local mdview = require "markdown-tuiview.mdview"
local config = require "markdown-tuiview.config"

local NEW = { app_full = true, app_position = true, app_modal = true }

describe("mdview.app_fields: the window the config asks for", function()
  it("the default: the whole editor, with the keyboard", function()
    eq({ position = "full", modal = true }, mdview.app_fields(config.resolve(), NEW))
    local old = mdview.app_fields(config.resolve(), { app_position = true, app_modal = true })
    eq("center", old.position, "a core without `full`")
  end)

  it("a side window: position and size from the config, modal = false, the focus key", function()
    local cfg = config.resolve { position = "right", width = 0.4, focus = "source", focus_key = "<C-w>m" }
    eq({ position = "right", size = 0.4, modal = false, focus_key = "<C-w>m" }, mdview.app_fields(cfg, NEW))
    cfg = config.resolve { position = "left", width = 60, focus = "source", focus_key = false }
    eq({ position = "left", size = 60, modal = false }, mdview.app_fields(cfg, NEW))
  end)

  it("a centred window takes width and height, not size", function()
    local cfg = config.resolve { position = "center", width = 0.5, height = 0.9, focus = "source" }
    eq(
      { position = "center", width = 0.5, height = 0.9, modal = false, focus_key = "<C-w>m" },
      mdview.app_fields(cfg, NEW)
    )
  end)

  it('focus = "preview" keeps the window modal and has no focus key (a modal window has the keyboard)', function()
    local cfg = config.resolve { position = "right", focus = "preview" }
    local f = mdview.app_fields(cfg, NEW)
    eq(true, f.modal)
    eq(nil, f.focus_key)
  end)

  it("an older core without placement or modal gets the centred window as before", function()
    local cfg = config.resolve { position = "right", width = 0.5, height = 0.9, focus = "source" }
    eq({ width = 0.5, height = 0.9 }, mdview.app_fields(cfg, {}))
    eq({ width = 0.5, height = 0.9 }, mdview.app_fields(cfg, nil))
  end)
end)
