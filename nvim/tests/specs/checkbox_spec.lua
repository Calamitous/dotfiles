local t = require("tests.harness")
local cb = require("writing.checkbox")

t.describe("checkbox")

t.it("toggles an unchecked box", function()
  t.eq(cb.toggle_line("- [ ] task"), "- [x] task")
end)

t.it("toggles a checked box back", function()
  t.eq(cb.toggle_line("- [x] task"), "- [ ] task")
end)

t.it("treats [X] as checked", function()
  t.eq(cb.toggle_line("- [X] task"), "- [ ] task")
end)

t.it("adds a box to a bare list item", function()
  t.eq(cb.toggle_line("- bare"), "- [ ] bare")
  t.eq(cb.toggle_line("* star"), "* [ ] star")
  t.eq(cb.toggle_line("1. ordered"), "1. [ ] ordered")
end)

t.it("adds a box to plain text and blank lines", function()
  t.eq(cb.toggle_line("Just text."), "- [ ] Just text.")
  t.eq(cb.toggle_line(""), "- [ ] ")
end)

t.it("preserves indentation", function()
  t.eq(cb.toggle_line("  indented"), "  - [ ] indented")
  t.eq(cb.toggle_line("  - [ ] nested"), "  - [x] nested")
end)

t.it("leaves headings alone", function()
  t.eq(cb.toggle_line("# Heading"), nil)
  t.eq(cb.toggle_line("## Part 1"), nil)
end)

t.it("does not trip over wikilinks in the text", function()
  t.eq(cb.toggle_line("- [ ] see [[A Note]]"), "- [x] see [[A Note]]")
end)

t.it("round-trips", function()
  local a = cb.toggle_line("- [ ] task")
  t.eq(cb.toggle_line(a), "- [ ] task")
end)

t.describe("checkbox states")

t.it("<Leader>l ticks cancelled, important and forwarded as done", function()
  t.eq(cb.toggle_line("- [~] task"), "- [x] task")
  t.eq(cb.toggle_line("- [!] task"), "- [x] task")
  t.eq(cb.toggle_line("- [>] task"), "- [x] task")
end)

t.it("never stacks a second box on a styled one", function()
  t.eq(cb.toggle_line("- [~] task"):find("%] %["), nil)
  t.eq(cb.cycle_line("- [!] task"):find("%] %["), nil)
end)

t.it("cycles through every state and wraps", function()
  local line = "- [ ] task"
  local seen = {}
  for _ = 1, 5 do
    line = cb.cycle_line(line)
    table.insert(seen, line:match("%[(.)%]"))
  end
  t.eq(seen, { "~", "!", ">", "x", " " })
end)

t.it("cycles [X] on to the start", function()
  t.eq(cb.cycle_line("- [X] task"), "- [ ] task")
end)

t.it("cycle adds a box to a bare line, like toggle", function()
  t.eq(cb.cycle_line("- bare"), "- [ ] bare")
  t.eq(cb.cycle_line("# Heading"), nil)
end)

t.it("doesn't read arbitrary brackets as a checkbox", function()
  t.eq(cb.toggle_line("- [a] note"), "- [ ] [a] note")
  t.eq(cb.toggle_line("- [[A Note]] link"), "- [ ] [[A Note]] link")
end)
