local t = require("tests.harness")
local V = require("tests.vault")
local abbrev = require("writing.abbrev")

V.filetypes()

t.describe("abbreviations")

local function installed()
  local out = {}
  for line in vim.api.nvim_exec2("iabbrev", { output = true }).output:gmatch("[^\n]+") do
    local lhs = line:match("^i%s+(%S+)")
    if lhs then
      out[#out + 1] = lhs
    end
  end
  table.sort(out)
  return out
end

V.create({
  ["note.md"] = "text",
  [".scriptorium/abbreviations.vim"] = table.concat({
    '" a comment, ignored',
    "iabbrev bsh Bayze Shab",
    "iabbrev nmr Namarûn",
    "iab dk D'khara",
    "",
  }, "\n"),
})

t.it("reads plain vim commands", function()
  V.reset()
  vim.cmd("edit " .. V.root .. "/note.md")
  t.eq(installed(), { "bsh", "dk", "nmr" })
end)

t.it("scopes them to the buffer, so vaults can't collide", function()
  V.reset()
  vim.cmd("edit " .. V.root .. "/note.md")
  local out = vim.api.nvim_exec2("iabbrev", { output = true }).output
  t.matches(out, "@", "listed as buffer-local (vim marks these with @)")
end)

-- Asserted by expanding rather than by reading `:iabbrev`, because the listing
-- now shows the guarded <expr> form, in which the replacement is a vimscript
-- string literal -- an apostrophe appears there correctly escaped, as
-- D''khara. What matters is the text that lands in the buffer.
t.it("handles multi-word expansions and unicode", function()
  V.reset()
  vim.cmd("edit " .. V.root .. "/note.md")

  local function expand(keys)
    vim.api.nvim_buf_set_lines(0, 0, -1, false, { "" })
    vim.api.nvim_win_set_cursor(0, { 1, 0 })
    vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes("i" .. keys .. "<Esc>", true, false, true), "x", false)
    return vim.api.nvim_get_current_line()
  end

  t.eq(expand("bsh "), "Bayze Shab ", "spaces survive")
  t.eq(expand("nmr "), "Namarûn ", "unicode survives")
  t.eq(expand("dk "), "D'khara ", "apostrophes survive")
end)

-- Vim scans back only as far as where insert mode STARTED when deciding whether
-- a full-id abbreviation may fire, so appending to an existing word expands the
-- tail: "the" + "n" + space became "theNessa", and retyping hit it again. The
-- one-letter abbreviations made it constant. `abbrev.expand` re-checks the text
-- actually in the buffer instead.
t.it("does not expand into the middle of a longer word", function()
  V.reset()
  vim.cmd("edit " .. V.root .. "/note.md")

  local function append_to(word, keys)
    vim.api.nvim_buf_set_lines(0, 0, -1, false, { word })
    vim.api.nvim_win_set_cursor(0, { 1, #word })
    vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes("a" .. keys .. "<Esc>", true, false, true), "x", false)
    return vim.api.nvim_get_current_line()
  end

  t.eq(append_to("ba", "dk "), "badk ", "not after a keyword character")
  t.eq(append_to("ba", "dk."), "badk.", "nor before punctuation")
  t.eq(append_to("", "dk "), "D'khara ", "but still expands starting a word")
  t.eq(append_to("a ", "dk "), "a D'khara ", "and after a space")
  t.eq(append_to("half-", "dk "), "half-D'khara ", "and after a hyphen")
end)

t.it("ignores comments and blank lines", function()
  V.reset()
  vim.cmd("edit " .. V.root .. "/note.md")
  t.eq(#installed(), 3, "only the three real ones")
end)

t.it("still reads a legacy markdown table when there's no .vim file", function()
  local root = V.root
  vim.fn.delete(root .. "/.scriptorium/abbreviations.vim")
  vim.fn.writefile({
    "| Abbr | Expands to |",
    "| ---- | ---------- |",
    "| f | Fortney |",
  }, root .. "/.scriptorium/Abbreviations.md")

  V.reset()
  vim.cmd("edit " .. root .. "/note.md")
  t.eq(installed(), { "f" }, "legacy table still works")
end)

t.it("converts a legacy table to vim commands on :AbbrevEdit", function()
  V.reset()
  vim.cmd("edit " .. V.root .. "/note.md")
  abbrev.edit()
  local written = table.concat(vim.fn.readfile(V.root .. "/.scriptorium/abbreviations.vim"), "\n")
  t.matches(written, "iabbrev f Fortney", "table row became a vim command")
end)

t.describe("what triggers an expansion")

-- Typing through feedkeys so this exercises the real insert-mode path,
-- including prose mode's undo-breakpoint mappings.
local function typed(keys)
  V.reset()
  vim.cmd("edit " .. V.root .. "/note.md")
  vim.api.nvim_buf_set_lines(0, 0, -1, false, { "" })
  vim.api.nvim_win_set_cursor(0, { 1, 0 })
  vim.api.nvim_feedkeys(
    vim.api.nvim_replace_termcodes("i" .. keys .. "<Esc>", true, false, true), "x", false)
  return vim.api.nvim_get_current_line()
end

vim.fn.writefile({ "iabbrev f Fortney" }, V.root .. "/.scriptorium/abbreviations.vim")

t.it("expands on a space", function()
  t.eq(typed("f "), "Fortney ")
end)

t.it("expands on sentence punctuation", function()
  -- These are mapped by prose mode for undo breakpoints; without an explicit
  -- <C-]> in that mapping the abbreviation is swallowed.
  for _, ch in ipairs({ ".", ",", "!", "?", ":" }) do
    t.eq(typed("f" .. ch), "Fortney" .. ch, "expanded before " .. ch)
  end
end)

t.it("expands on unmapped punctuation too", function()
  t.eq(typed('f"'), 'Fortney"')
  t.eq(typed("f;"), "Fortney;")
end)

t.it("expands mid-sentence", function()
  t.eq(typed("I saw f, then f."), "I saw Fortney, then Fortney.")
end)

t.it("leaves a longer word starting with the same letters alone", function()
  t.eq(typed("fox "), "fox ")
end)

V.destroy()
