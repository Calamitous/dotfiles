-- Markdown checkbox toggling.
--
--   - [ ] task   ->  - [x] task      toggle
--   - [x] task   ->  - [ ] task      toggle back
--   - task       ->  - [ ] task      add a checkbox to a bare list item
--   plain text   ->  - [ ] plain text
--   (blank)      ->  - [ ]           start a list in place
--   # heading    ->  (left alone)
--
-- Beyond [ ] and [x], the vaults use the bullet-journal states obsidian.nvim
-- ships with: [~] cancelled, [!] important, [>] forwarded. <Leader>l is the
-- quick one -- it ticks anything open as done and unticks a done box -- and
-- <Leader>L cycles through every state in M.order.
--
-- Works on the current line, or over a visual selection.

local M = {}

--- The states <Leader>L cycles through, in order. [X] is read as done too.
M.order = { " ", "~", "!", ">", "x" }

-- Unordered (-, *, +) and ordered (1. / 1)) list markers, indentation included.
local BULLET = "^(%s*[-*+]%s+)"
local ORDERED = "^(%s*%d+[.)]%s+)"

local function marker(line)
  return line:match(BULLET) or line:match(ORDERED)
end

--- Split a list item into prefix, checkbox state and text. Only the states in
--- M.order (and X) count, so `- [a] note` or a leading [[wikilink]] isn't
--- mistaken for a checkbox.
local function checkbox(rest)
  local state, after = rest:match("^%[(.)%]%s?(.*)$")
  if state and (state == "X" or vim.tbl_contains(M.order, state)) then
    return state, after
  end
  return nil
end

--- Apply `next_state` to one line. Returns the new text, or nil if it should be
--- left alone.
local function change_line(line, next_state)
  local prefix = marker(line)

  if not prefix then
    -- Not a list item. Headings are left alone -- turning "# Chapter 5" into a
    -- checkbox is never what was meant -- but anything else, blank lines
    -- included, becomes a new unchecked item so a list can be started in place.
    if line:match("^%s*#") then
      return nil
    end
    local indent, text = line:match("^(%s*)(.*)$")
    return indent .. "- [ ] " .. text
  end

  local rest = line:sub(#prefix + 1)
  local state, after = checkbox(rest)

  if state then
    return prefix .. "[" .. next_state(state) .. "] " .. after
  end

  -- A list item with no checkbox yet: give it one.
  return prefix .. "[ ] " .. rest
end

--- Done <-> open. Anything not done (open, cancelled, important, forwarded)
--- becomes done; done becomes open.
function M.toggle_line(line)
  return change_line(line, function(state)
    return (state == "x" or state == "X") and " " or "x"
  end)
end

--- The next state in M.order, wrapping round. An unknown state restarts at [ ].
function M.cycle_line(line)
  return change_line(line, function(state)
    if state == "X" then
      state = "x"
    end
    for i, s in ipairs(M.order) do
      if s == state then
        return M.order[i % #M.order + 1]
      end
    end
    return M.order[1]
  end)
end

--- Apply `fn` to an inclusive line range (defaults to the cursor line).
local function apply(fn, first, last)
  local cursor = vim.api.nvim_win_get_cursor(0)
  first = first or cursor[1]
  last = last or first

  local lines = vim.api.nvim_buf_get_lines(0, first - 1, last, false)
  local changed, delta = 0, 0

  for i, line in ipairs(lines) do
    local new = fn(line)
    if new then
      if first + i - 1 == cursor[1] then
        delta = #new - #line
      end
      lines[i] = new
      changed = changed + 1
    end
  end

  if changed == 0 then
    vim.notify("Nothing to toggle here", vim.log.levels.WARN)
    return
  end

  vim.api.nvim_buf_set_lines(0, first - 1, last, false, lines)

  -- Keep the cursor on the same word when a checkbox was inserted.
  if delta ~= 0 then
    pcall(vim.api.nvim_win_set_cursor, 0, { cursor[1], math.max(0, cursor[2] + delta) })
  end
end

function M.toggle(first, last)
  apply(M.toggle_line, first, last)
end

function M.cycle(first, last)
  apply(M.cycle_line, first, last)
end

function M.setup()
  vim.api.nvim_create_user_command("CheckboxToggle", function(opts)
    if opts.range > 0 then
      M.toggle(opts.line1, opts.line2)
    else
      M.toggle()
    end
  end, { range = true, desc = "Toggle a markdown checkbox (or add one to a list item)" })

  vim.api.nvim_create_user_command("CheckboxCycle", function(opts)
    if opts.range > 0 then
      M.cycle(opts.line1, opts.line2)
    else
      M.cycle()
    end
  end, { range = true, desc = "Cycle a checkbox: [ ] [~] [!] [>] [x]" })
end

return M
