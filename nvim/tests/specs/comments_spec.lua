local t = require("tests.harness")
local V = require("tests.vault")
local comments = require("writing.comments")

V.filetypes()

t.describe("comment highlighting")

V.create({
  ["one.md"] = table.concat({
    "Prose here.",
    "%% a note to self %%",
    "More prose %% inline %% and on.",
    "%% a comment that",
    "spans two lines %%",
    "Done.",
  }, "\n"),
  ["spell.md"] = table.concat({
    "He walked acrosss the room.",
    "%% a mispelled wrod in here %%",
    "Another zzzqqx word.",
  }, "\n"),
})

local function marks()
  V.reset()
  vim.cmd("edit " .. V.root .. "/one.md")
  comments.refresh(0)
  return vim.api.nvim_buf_get_extmarks(0, comments.ns, 0, -1, { details = true })
end

t.it("marks whole-line comments", function()
  local m = marks()
  t.ok(#m >= 3, "found at least three spans, got " .. #m)
end)

t.it("marks a comment spanning two lines", function()
  local rows = {}
  for _, m in ipairs(marks()) do
    rows[m[2]] = true
  end
  t.ok(rows[3] and rows[4], "both rows of the multi-line comment are marked")
end)

t.it("leaves prose alone", function()
  local rows = {}
  for _, m in ipairs(marks()) do
    rows[m[2]] = true
  end
  t.ok(not rows[0], "line 1 is prose and unmarked")
  t.ok(not rows[5], "last line is prose and unmarked")
end)

t.describe("comments are not prose")

-- A note to yourself shouldn't be spell-checked. Two checkers have to be told:
-- vim's own, via `spell = false` on the extmark, and harper, which has never
-- heard of %%..%% and so needs its diagnostics filtered on arrival.
t.it("turns vim's spell checker off inside a comment", function()
  for _, m in ipairs(marks()) do
    t.eq(m[4].spell, false, "span at row " .. m[2] .. " is marked nospell")
  end
end)

t.it("skips bad words inside a comment when navigating with ]s", function()
  V.reset()
  vim.cmd("edit " .. V.root .. "/spell.md")
  comments.refresh(0)
  vim.wo.spell = true
  vim.cmd("redraw")

  local found, seen = {}, {}
  vim.api.nvim_win_set_cursor(0, { 1, 0 })
  for _ = 1, 6 do
    vim.cmd("silent! normal! ]s")
    local w = vim.fn.expand("<cword>")
    if w == "" or seen[w] then
      break
    end
    seen[w] = true
    table.insert(found, w)
  end

  t.eq(found, { "acrosss", "zzzqqx" }, "only the two in prose; the comment's are skipped")
end)

t.it("drops harper diagnostics that start inside a comment", function()
  V.reset()
  vim.cmd("edit " .. V.root .. "/spell.md")
  local buf = vim.api.nvim_get_current_buf()

  -- Shaped like harper's: 0-based LSP ranges.
  local function at(line, char)
    return { range = { start = { line = line, character = char }, ["end"] = { line = line, character = char + 4 } } }
  end

  local kept = comments.filter_diagnostics(buf, {
    at(0, 11), -- "acrosss", prose
    at(1, 5), -- inside the %% comment
    at(2, 8), -- "zzzqqx", prose
  })

  t.eq(#kept, 2, "the comment's diagnostic was dropped")
  t.eq(kept[1].range.start.line, 0)
  t.eq(kept[2].range.start.line, 2)
end)

V.destroy()
