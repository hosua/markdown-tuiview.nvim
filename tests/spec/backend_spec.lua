local backend = require "markdown-tuiview.backend"
local mdview = require "markdown-tuiview.mdview"

local both = { mdview = true, glow = true }
local only_glow = { mdview = false, mdview_why = "opentui.nvim is not installed", glow = true }
local only_mdview = { mdview = true, glow = false, glow_why = "glow is not in $PATH" }
local neither =
  { mdview = false, mdview_why = "the opentui binary is missing", glow = false, glow_why = "glow is not in $PATH" }

describe("backend.pick", function()
  it("auto prefers the opentui.nvim view, then glow", function()
    eq("mdview", (backend.pick({ backend = "auto" }, both)))
    eq("glow", (backend.pick({ backend = "auto" }, only_glow)))
    eq("mdview", (backend.pick({ backend = "auto" }, only_mdview)))
    eq("mdview", (backend.pick({}, both)), "auto is the default")
  end)

  it("auto with neither says why each is out", function()
    local which, why = backend.pick({ backend = "auto" }, neither)
    eq(nil, which)
    ok(why:find "opentui binary is missing" and why:find "glow is not in", why)
  end)

  it("an explicit backend is not swapped for the other", function()
    eq("glow", (backend.pick({ backend = "glow" }, both)))
    local which, why = backend.pick({ backend = "mdview" }, only_glow)
    eq(nil, which)
    ok(why:find 'backend = "mdview"' and why:find "opentui.nvim is not installed", why)
    which, why = backend.pick({ backend = "glow" }, only_mdview)
    eq(nil, which)
    ok(why:find "glow is not in", why)
  end)

  it("an unknown backend is named", function()
    local _, why = backend.pick({ backend = "bat" }, both)
    ok(why:find '"bat"', why)
  end)
end)

describe("backend.detect", function()
  it("explains a missing opentui.nvim or glow in words", function()
    local have = backend.detect()
    eq("boolean", type(have.mdview))
    if not have.mdview then
      ok(have.mdview_why and #have.mdview_why > 0)
    end
    if not have.glow then
      ok(have.glow_why:find "glow")
    end
  end)
end)

describe("mdview.resolve_link", function()
  local dir = tmpdir()
  vim.fn.writefile({ "# other" }, dir .. "/other.md")

  it("web links open in the browser", function()
    eq({ kind = "web", target = "https://example.com/a#b" }, mdview.resolve_link("https://example.com/a#b", dir))
  end)

  it("a relative file link resolves against the source's directory; the #anchor comes along", function()
    local to = mdview.resolve_link("other.md#top", dir)
    eq("file", to.kind)
    eq(vim.fn.fnamemodify(dir .. "/other.md", ":p"), to.target)
    eq("top", to.anchor)
    vim.fn.writefile({ "" }, dir .. "/a b.md")
    eq("file", mdview.resolve_link("a%20b.md", dir).kind)
    vim.fn.writefile({ "" }, dir .. "/shot.PNG")
    eq("media", mdview.resolve_link("shot.PNG", dir).kind)
  end)

  it("a heading anchor is named; a missing file, another scheme and nothing say why", function()
    ok(mdview.resolve_link("nope.md", dir).why:find "no such file")
    eq({ kind = "anchor", anchor = "install" }, mdview.resolve_link("#install", dir))
    ok(mdview.resolve_link("ftp://x", dir).why:find "cannot follow ftp")
    ok(mdview.resolve_link(nil, dir).why:find "no target")
    eq("none", mdview.resolve_link("", dir).kind)
  end)
end)
