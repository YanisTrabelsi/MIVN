-- Incremental selection (editor.incremental_selection): Enter selects the node
-- under the cursor, then each press its parent (Neovim's `an`: Treesitter, else
-- the LSP server's selection ranges); Backspace goes back exactly through the
-- selections Enter made (a stack per buffer), then to child nodes (`in`).
-- Keys are set in mivn/keymaps.lua; elsewhere (quickfix, terminal, panels,
-- buffers without parser or server, setting off) they keep their usual meaning.
local M = {}

local stack = { buf = nil, tick = nil, ranges = {} }

local function feed(keys, mode)
	vim.api.nvim_feedkeys(vim.keycode(keys), mode or "n", false)
end

function M.available()
	if not require("mivn.settings").current().editor.incremental_selection or vim.bo.buftype ~= "" then
		return false
	end
	return vim.treesitter.get_parser(nil, nil, { error = false }) ~= nil
		or #vim.lsp.get_clients({ bufnr = 0, method = "textDocument/selectionRange" }) > 0
end

local function reset()
	stack = { buf = vim.api.nvim_get_current_buf(), tick = vim.b.changedtick, ranges = {} }
end

local function valid()
	return stack.buf == vim.api.nvim_get_current_buf() and stack.tick == vim.b.changedtick
end

-- Current visual selection: { anchor line, col, cursor line, col } (1-based).
local function current()
	local v, dot = vim.fn.getpos("v"), vim.fn.getpos(".")
	return { v[2], v[3], dot[2], dot[3] }
end

-- Charwise selection of a range (1-based, columns inclusive), from any mode.
local function select(range)
	local prefix = vim.fn.mode():match("^[vV\22]") and "<Esc>" or ""
	feed(("%s<Cmd>call cursor(%d, %d)<CR>v<Cmd>call cursor(%d, %d)<CR>"):format(prefix, range[1], range[2], range[3], range[4]))
end

local function before(a_line, a_col, b_line, b_col)
	return a_line < b_line or (a_line == b_line and a_col <= b_col)
end

-- Is `inner` within `outer` (both in any orientation)?
local function inside(inner, outer)
	local function sorted(r)
		if before(r[1], r[2], r[3], r[4]) then
			return r[1], r[2], r[3], r[4]
		end
		return r[3], r[4], r[1], r[2]
	end
	local is, ic, ie, iec = sorted(inner)
	local os, oc, oe, oec = sorted(outer)
	return before(os, oc, is, ic) and before(ie, iec, oe, oec)
end

local function count()
	return vim.v.count > 0 and tostring(vim.v.count) or ""
end

-- Normal mode Enter: the smallest node under the cursor.
function M.start()
	if not M.available() then
		return feed(count() .. "<CR>")
	end
	reset()
	local node = vim.treesitter.get_parser(nil, nil, { error = false }) and vim.treesitter.get_node()
	if not node then
		return feed("v" .. count() .. "an", "m") -- server ranges
	end
	local start_row, start_col, end_row, end_col = node:range()
	if end_col == 0 and end_row > start_row then -- ends at the start of a line
		end_row = end_row - 1
		end_col = math.max(#(vim.api.nvim_buf_get_lines(0, end_row, end_row + 1, false)[1] or ""), 1)
	end
	select({ start_row + 1, start_col + 1, end_row + 1, math.max(end_col, start_col + 1) })
end

-- Visual Enter: one level wider.
function M.grow()
	if not M.available() then
		return feed(count() .. "<CR>")
	end
	if not valid() then
		reset()
	end
	-- At the top of the tree Enter no longer grows: don't stack the same range
	-- again and again (each copy would cost one Backspace).
	local now, top = current(), stack.ranges[#stack.ranges]
	if not (top and vim.deep_equal(top, now)) then
		table.insert(stack.ranges, now)
	end
	feed(count() .. "an", "m")
end

-- Visual Backspace: back to the previous selection, else to a child node.
function M.shrink()
	if not M.available() then
		return feed(count() .. "<BS>")
	end
	local previous = valid() and table.remove(stack.ranges)
	if previous and inside(previous, current()) then
		return select(previous)
	end
	reset()
	feed(count() .. "in", "m")
end

return M
