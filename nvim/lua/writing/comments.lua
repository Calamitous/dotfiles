-- Highlight Obsidian %%comments%% (and <!-- html --> ones).
--
-- Treesitter's markdown parser knows nothing about %%..%%, which is an
-- Obsidian extension, so nothing highlights it -- a note to yourself reads
-- exactly like the prose around it.
--
-- Done with extmarks rather than `matchadd` because comments can span lines
-- (this manuscript has one), and a window-local pattern match can't span them.

local M = {}

M.ns = vim.api.nvim_create_namespace("ScriptoriumComments")
M.group = "ScriptoriumComment"

--- Debounce, so a long chapter isn't rescanned on every keystroke.
M.debounce_ms = 120

local pending = {}

--- Every comment span in `lines`, as { row, from, to } with 0-based row and
--- byte columns (`to` exclusive, as extmarks and LSP ranges both want).
---
--- Separated from the marking so the spans can also be used to decide what NOT
--- to check: a note to yourself is not prose, and neither harper nor the spell
--- checker should have an opinion about its spelling.
--- @param lines string[]
--- @return { row: integer, from: integer, to: integer }[]
function M.spans(lines)
  local out = {}

  local function add(row, from, to)
    table.insert(out, { row = row - 1, from = from, to = math.min(to, #(lines[row] or "")) })
  end

  -- Walk the buffer tracking whether we're inside an unclosed %% .. %%.
  local open, delim = false, "%%"

  for i, line in ipairs(lines) do
    local col = 1
    while true do
      if open then
        local e = line:find(delim, col, true)
        if e then
          add(i, 0, e + 1)
          open, col = false, e + 2
        else
          add(i, 0, #line)
          break
        end
      else
        local s = line:find(delim, col, true)
        if not s then
          break
        end
        local e = line:find(delim, s + 2, true)
        if e then
          add(i, s - 1, e + 1)
          col = e + 2
        else
          add(i, s - 1, #line)
          open = true
          break
        end
      end
    end

    -- HTML comments, single line only (that's all this manuscript uses).
    local hs, he = line:find("<!%-%-.-%-%->")
    if hs then
      add(i, hs - 1, he)
    end
  end

  return out
end

--- Is (row, col) inside a comment? Both 0-based, as LSP positions are.
--- @param spans { row: integer, from: integer, to: integer }[]
function M.in_span(spans, row, col)
  for _, s in ipairs(spans) do
    if s.row == row and col >= s.from and col < s.to then
      return true
    end
  end
  return false
end

--- Drop the LSP diagnostics that start inside a comment.
---
--- Harper has no idea %%..%% means anything -- it skips HTML comments and code,
--- but Obsidian's own comment syntax is an extension it never sees -- so the
--- filtering has to happen on this side.
--- @param buf integer
--- @param diagnostics table[]  LSP diagnostics, filtered in place
function M.filter_diagnostics(buf, diagnostics)
  if not vim.api.nvim_buf_is_loaded(buf) or #diagnostics == 0 then
    return diagnostics
  end

  local spans = M.spans(vim.api.nvim_buf_get_lines(buf, 0, -1, false))
  if #spans == 0 then
    return diagnostics
  end

  local kept = {}
  for _, d in ipairs(diagnostics) do
    local pos = d.range and d.range.start
    if not (pos and M.in_span(spans, pos.line, pos.character)) then
      table.insert(kept, d)
    end
  end
  return kept
end

--- Find every comment span and mark it.
function M.refresh(buf)
  buf = buf or vim.api.nvim_get_current_buf()
  if not vim.api.nvim_buf_is_loaded(buf) then
    return
  end

  vim.api.nvim_buf_clear_namespace(buf, M.ns, 0, -1)

  for _, s in ipairs(M.spans(vim.api.nvim_buf_get_lines(buf, 0, -1, false))) do
    -- `spell = false` is what keeps vim's own spell checker out of a comment.
    -- Harper is handled separately, in `filter_diagnostics`.
    pcall(vim.api.nvim_buf_set_extmark, buf, M.ns, s.row, s.from, {
      end_col = s.to,
      hl_group = M.group,
      spell = false,
    })
  end
end

local function schedule(buf)
  if pending[buf] then
    return
  end
  pending[buf] = true
  vim.defer_fn(function()
    pending[buf] = nil
    M.refresh(buf)
  end, M.debounce_ms)
end

function M.setup()
  local group = vim.api.nvim_create_augroup("ScriptoriumComments", { clear = true })

  vim.api.nvim_create_autocmd({ "BufEnter", "BufWinEnter" }, {
    group = group,
    pattern = "*.md",
    callback = function(args)
      M.refresh(args.buf)
    end,
  })

  vim.api.nvim_create_autocmd({ "TextChanged", "TextChangedI", "InsertLeave" }, {
    group = group,
    pattern = "*.md",
    callback = function(args)
      schedule(args.buf)
    end,
  })
end

return M
