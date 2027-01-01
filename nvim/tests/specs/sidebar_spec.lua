local t = require("tests.harness")
local V = require("tests.vault")

t.describe("sidebar")

V.create({ ["N/a.md"] = "one", ["N/b.md"] = "two" })

local sidebar = require("writing.sidebar")

local function hooks()
  local ok, list = pcall(vim.api.nvim_get_autocmds, { group = "WritingSidebarClose" })
  return ok and #list or 0
end

--- Open a.md, then the sidebar beside it. Under `nvim -l` there's no netrw,
--- so the sidebar holds a plain directory buffer -- which is all `is_explorer`
--- needs to recognise it.
local function setup()
  vim.cmd("silent! only")
  vim.cmd.edit(vim.fn.fnameescape(V.root .. "/N/a.md"))
  sidebar.open(V.root .. "/N")
  return vim.api.nvim_get_current_win(), vim.api.nvim_get_current_buf()
end

t.it("closes once a file opens", function()
  setup()
  t.eq(#vim.api.nvim_tabpage_list_wins(0), 2)
  vim.cmd("wincmd p")
  vim.cmd.edit(vim.fn.fnameescape(V.root .. "/N/b.md"))
  t.eq(#vim.api.nvim_tabpage_list_wins(0), 1, "sidebar closed")
  t.eq(hooks(), 0, "hook retired")
end)

t.it("survives netrw's unnamed redraw buffer, then still closes", function()
  local win, dirbuf = setup()

  -- Expanding a folder in tree view briefly shows an unnamed buffer in the
  -- sidebar window. That used to use up the one-shot.
  vim.cmd("enew")
  t.eq(hooks(), 1, "hook still armed after the unnamed buffer")
  vim.api.nvim_win_set_buf(win, dirbuf)

  vim.cmd("wincmd p")
  vim.cmd.edit(vim.fn.fnameescape(V.root .. "/N/b.md"))
  t.eq(#vim.api.nvim_tabpage_list_wins(0), 1, "sidebar closed on the real pick")
end)

V.destroy()
