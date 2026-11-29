local render = require "markdown-tuiview.render"

describe("render", function()
  it("split_width handles fractions and columns", function()
    eq(60, render.split_width(0.5, 120))
    eq(80, render.split_width(80, 200))
    eq(20, render.split_width(0.05, 100))
    eq(90, render.split_width(500, 100))
    eq(60, render.split_width(nil, 120))
  end)

  it("command passes width and optional style", function()
    local cfg = { style = "auto" }
    eq({ "glow", "-w", "60", "f.md" }, render.command(cfg, "f.md", 60))
    eq({ "glow", "-s", "dark", "-w", "60", "f.md" }, render.command({ style = "dark" }, "f.md", 60))
  end)

  it("scroll_line maps relative position", function()
    eq(1, render.scroll_line(1, 100, 200))
    eq(200, render.scroll_line(100, 100, 200))
    eq(101, render.scroll_line(50, 99, 201))
    eq(1, render.scroll_line(5, 1, 50))
  end)

  it("is_markdown", function()
    eq(true, render.is_markdown "markdown")
    eq(false, render.is_markdown "lua")
  end)
end)
