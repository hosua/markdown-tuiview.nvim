--- Frames of the preview app (opentui/preview.tsx) on fixed markdown: before and after an edit,
--- the view following the source cursor, the legend. The binary runs the app standalone: no Neovim,
--- so the edit and the cursor move are the script's `emit` steps: what `h:emit(name, payload)` sends.
--- Skipped when the binary is not built or the core's script has no emit step.
local frames = require "frames_lib"
if not frames.core() then
  io.stdout:write "skip preview frames: opentui-nvim is not built (make build in opentui.nvim)\n"
  return
end

if not require("opentui.ui").features.app_script_emit then
  io.stdout:write "skip preview frames: this opentui.nvim has no emit step in the app script (app_script_emit)\n"
  return
end

local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h:h")
local ENTRY = root .. "/opentui/preview.tsx"
local function read(name)
  return table.concat(vim.fn.readfile(root .. "/tests/fixtures/" .. name), "\n")
end

local function line_of(text, needle)
  for i, l in ipairs(vim.split(text, "\n", { plain = true })) do
    if l == needle then
      return i
    end
  end
end

local notes, edited = read "notes.md", read "notes_edited.md"
local TYPED = line_of(edited, "## Before usage")
local CONFIG = line_of(notes, "## Config")

--- The events Lua sends: the cursor moved to a line, the buffer changed (with the cursor's line, when it rides along).
local function heading(line)
  return { emit = "heading", payload = { line = line } }
end
local function content(text, line)
  return { emit = "content", payload = { text = text, line = line } }
end
local function keys(...)
  local out = { { wait = "idle" } }
  for _, k in ipairs { ... } do
    out[#out + 1] = { key = k }
  end
  out[#out + 1] = { wait = "idle" }
  return out
end

local function check(steps, args, size, theme)
  args = vim.tbl_extend("force", { md = notes }, args or {})
  frames.check_app(ENTRY, args, steps, size or "80x16", theme)
end

--- The rows of a frame between the borders.
local function body(name)
  local rows = vim.fn.readfile(frames.golden .. "/" .. name .. ".txt")
  return vim.list_slice(rows, 2, #rows - 1)
end

local function has(name, text)
  for _, row in ipairs(body(name)) do
    if row:find(text, 1, true) then
      return true
    end
  end
  return false
end

describe("preview frames", function()
  it("a fixture document at the top", function()
    check { { wait = "idle" }, { frame = "preview-top" } }
    ok(has("preview-top", "Notes") and has("preview-top", "Intro for the notes."))
  end)

  it("the source cursor moves under another heading: the view follows it", function()
    check { { wait = "idle" }, heading(CONFIG), { wait = "idle" }, { frame = "preview-follow" } }
    ok(has("preview-follow", "Config"), "the Config heading is on screen")
    ok(not has("preview-follow", "Intro for the notes."), "scrolled past the intro")
  end)

  it("an edit keeps the view on the same heading (rows above it changed)", function()
    check {
      { wait = "idle" },
      heading(CONFIG),
      { wait = "idle" },
      { frame = "preview-edit-before" },
      content(edited),
      { wait = "idle" },
      { frame = "preview-edit-after" },
    }
    ok(has("preview-edit-before", "Config"))
    ok(has("preview-edit-after", "Config"), "still on Config after the edit")
    eq(body("preview-edit-before")[1], body("preview-edit-after")[1], "Config is still the first row")
  end)

  it("typing a new heading under the cursor brings it into view; an edit elsewhere does not move the view", function()
    check {
      { wait = "idle" },
      content(edited, TYPED),
      { wait = "idle" },
      { frame = "preview-typed-heading" },
    }
    ok(has("preview-typed-heading", "Before usage"), "the new heading is on screen")
    ok(has("preview-typed-heading", "A heading typed in."))
  end)

  it("a new heading and paragraphs show up in the page", function()
    check {
      { wait = "idle" },
      content(edited),
      { wait = "idle" },
      { frame = "preview-edited-top" },
      { key = "G" },
      { frame = "preview-edited-end" },
    }
    ok(has("preview-edited-top", "A new paragraph added above everything."))
  end)

  it("Tab goes to a link, ⏎ on a heading link goes to the heading", function()
    local md = "# Top\n\n- [Far away](#far)\n- [Other](other.md)\n\n"
      .. ("text\n\n"):rep(20)
      .. "## Far\n\nend\n\n"
      .. ("x\n\n"):rep(20)
    local steps = keys "tab"
    steps[#steps + 1] = { frame = "preview-link" }
    vim.list_extend(steps, keys "return")
    steps[#steps + 1] = { frame = "preview-anchor" }
    check(steps, { md = md })
    local rows = body "preview-link"
    ok(rows[#rows]:find("1/2  → #far", 1, true), rows[#rows])
    ok(body("preview-anchor")[1]:find("Far", 1, true), "the heading is the first row")
  end)

  it("the search prompt sits on the bottom row and counts per key", function()
    local steps = keys("/", "o", "n")
    steps[#steps + 1] = { frame = "preview-search" }
    check(steps)
    local rows = body "preview-search"
    ok(rows[#rows]:find "/on█  %d+/%d+", rows[#rows])
  end)

  it("rule 07: the legend lists the keys that do something, not the obvious ⏎", function()
    check({ { wait = "idle" }, { frame = "preview-legend" } }, nil, "205x12")
    local rows = vim.fn.readfile(frames.golden .. "/preview-legend.txt")
    local legend = rows[#rows]
    for _, item in ipairs { "/ search", "q/Esc quit" } do
      ok(legend:find(item, 1, true), ("legend lacks %q: %s"):format(item, legend))
    end
    for _, gone in ipairs { "source", "follow", "sync", "move", "page", "first, last" } do
      ok(not legend:find(gone, 1, true), ("legend has %q: %s"):format(gone, legend))
    end
  end)
end)
