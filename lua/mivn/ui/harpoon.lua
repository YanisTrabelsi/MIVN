-- Marks panel (<Space>h, :MivnHarpoon): the files marked in this project, one per
-- row. Logic and storage: mivn/harpoon.lua.
local M = {}

local harpoon = require("mivn.harpoon")
local float = require("mivn.ui.float")
local namespace = vim.api.nvim_create_namespace("MivnHarpoon")
local group = vim.api.nvim_create_augroup("MivnHarpoon", { clear = true })
local padding = 2
local view -- { buf, win, width, origin, hovered }

local text = {
	title = { en = " MIVN · Harpoon ", fr = " MIVN · Marques " },
	empty = { en = "No file marked yet: press a to mark the file you came from.", fr = "Aucun fichier marqué : a marque le fichier d'où tu viens." },
	missing = { en = "missing", fr = "introuvable" },
	open = { en = "open", fr = "ouvrir" },
	jump = { en = "jump", fr = "sauter" },
	mark = { en = "mark", fr = "marquer" },
	remove = { en = "remove", fr = "retirer" },
	move = { en = "move", fr = "déplacer" },
	close = { en = "close", fr = "fermer" },
}

local function tr(entry)
	local language = require("mivn.settings").current().dashboard.language
	return entry[language] or entry.en
end

local function is_open()
	return view and vim.api.nvim_win_is_valid(view.win) and vim.api.nvim_buf_is_valid(view.buf)
end

local function width_of(value)
	return vim.fn.strdisplaywidth(value)
end

local function footer(width)
	return float.hints({ { "⏎", tr(text.open) }, { "1-9", tr(text.jump) }, { "a", tr(text.mark) },
		{ "d", tr(text.remove) }, { "J/K", tr(text.move) }, { "q", tr(text.close) } }, width)
end

local function geometry()
	local columns = vim.o.columns
	local width = math.max(math.min(70, columns - 6), math.min(columns - 2, 40))
	return float.center(width, math.max(#harpoon.list(), 1) + 2)
end

-- Directory part of a path shown after the file name, shortened from the left.
local function shown_dir(path, max)
	local dir = vim.fn.fnamemodify(vim.fn.fnamemodify(path, ":.:h"), ":~")
	if dir == "." then
		return ""
	end
	if width_of(dir) > max then
		local tail = dir
		while width_of("…" .. tail) > max and vim.fn.strchars(tail) > 1 do
			tail = vim.fn.strcharpart(tail, 1)
		end
		dir = "…" .. tail
	end
	return dir
end

local function render()
	if not is_open() then
		return
	end
	local list = harpoon.list()
	local lines, marks = { "" }, {}
	local pad = string.rep(" ", padding)
	local width = view.width
	view.hovered = math.max(1, math.min(view.hovered, math.max(#list, 1)))
	for index, path in ipairs(list) do
		local exists = vim.fn.filereadable(path) == 1
		local hovered = index == view.hovered
		local key = " " .. index .. " "
		local name = vim.fn.fnamemodify(path, ":t")
		local right = exists and shown_dir(path, math.floor(width / 2)) or tr(text.missing)
		local left = pad .. (hovered and "▌" or " ") .. "  " .. key .. "  " .. name
		local leader = math.max(width - padding - width_of(left) - width_of(right) - 2, 1)
		local line = left .. " " .. string.rep("·", leader) .. " " .. right
		local row = #lines
		lines[#lines + 1] = line
		local key_start = #pad + #(hovered and "▌" or " ") + 2
		marks[#marks + 1] = { row, #pad, #pad + #(hovered and "▌" or " "), "MivnPanelMarker" }
		marks[#marks + 1] = { row, key_start, key_start + #key, hovered and "MivnPanelKeyActive" or "MivnPanelKey" }
		marks[#marks + 1] = { row, key_start + #key + 2, key_start + #key + 2 + #name, exists and "MivnPanelLabel" or "MivnPanelMuted" }
		marks[#marks + 1] = { row, #left + 1, #left + 1 + #string.rep("·", leader), "MivnPanelRule" }
		marks[#marks + 1] = { row, #line - #right, #line, "MivnPanelSubtle" }
		if hovered then
			marks[#marks + 1] = { row, nil, nil, "MivnPanelHover" }
		end
	end
	if #list == 0 then
		lines[#lines + 1] = pad .. tr(text.empty)
		marks[#marks + 1] = { 1, #pad, #lines[2], "MivnPanelMuted" }
	end
	lines[#lines + 1] = ""
	vim.bo[view.buf].modifiable = true
	vim.api.nvim_buf_set_lines(view.buf, 0, -1, false, lines)
	vim.bo[view.buf].modifiable = false
	vim.api.nvim_buf_clear_namespace(view.buf, namespace, 0, -1)
	for _, mark in ipairs(marks) do
		if mark[2] then
			vim.api.nvim_buf_set_extmark(view.buf, namespace, mark[1], mark[2], { end_col = mark[3], hl_group = mark[4], priority = 200 })
		else
			vim.api.nvim_buf_set_extmark(view.buf, namespace, mark[1], 0, { line_hl_group = mark[4], priority = 100 })
		end
	end
	local layout = geometry()
	vim.api.nvim_win_set_config(view.win, { footer = footer(layout.width), footer_pos = "center" })
	if float.opening[view.win] then
		float.opening[view.win](layout) -- still opening: the animation grows toward the new size
	else
		vim.api.nvim_win_set_config(view.win, layout)
	end
	view.moving = true
	pcall(vim.api.nvim_win_set_cursor, view.win, { math.min(view.hovered + 1, #lines), padding + 1 })
	view.moving = false
end

function M.close()
	vim.api.nvim_clear_autocmds({ group = group })
	if view then
		float.close(view.win)
		float.wipe(view.buf)
	end
	view = nil
end

local function jump(index)
	if not harpoon.list()[index] then
		return
	end
	M.close()
	harpoon.jump(index)
end

local function map_keys(buf)
	local function map(lhs, rhs, desc)
		vim.keymap.set("n", lhs, rhs, { buffer = buf, nowait = true, silent = true, desc = "Harpoon: " .. desc })
	end
	local function hover(index)
		view.hovered = (index - 1) % math.max(#harpoon.list(), 1) + 1
		render()
	end
	map("j", function() hover(view.hovered + vim.v.count1) end, "next")
	map("k", function() hover(view.hovered - vim.v.count1) end, "previous")
	map("<Down>", function() hover(view.hovered + 1) end, "next")
	map("<Up>", function() hover(view.hovered - 1) end, "previous")
	for _, key in ipairs({ "<CR>", "l", "<2-LeftMouse>" }) do
		map(key, function() jump(view.hovered) end, "open")
	end
	for index = 1, 9 do
		map(tostring(index), function() jump(index) end, "jump to " .. index)
	end
	map("a", function()
		if view.origin and view.origin ~= "" then
			harpoon.toggle(view.origin)
			view.hovered = harpoon.index_of(vim.fn.fnamemodify(view.origin, ":p")) or view.hovered
			render()
		end
	end, "mark / unmark the file you came from")
	map("d", function()
		harpoon.remove(view.hovered)
		render()
	end, "remove")
	map("J", function() view.hovered = harpoon.move(view.hovered, 1); render() end, "move down")
	map("K", function() view.hovered = harpoon.move(view.hovered, -1); render() end, "move up")
	for _, key in ipairs({ "q", "<Esc>" }) do
		map(key, M.close, "close")
	end
end

function M.open()
	if is_open() then
		vim.api.nvim_set_current_win(view.win)
		return
	end
	local origin = vim.bo.buftype == "" and vim.api.nvim_buf_get_name(0) or ""
	local buf = float.buffer("mivn_harpoon")
	local layout = geometry()
	local win = float.open(buf, { layout = layout, title = tr(text.title) })
	view = { buf = buf, win = win, width = layout.width, origin = origin, hovered = harpoon.index_of(vim.fn.fnamemodify(origin, ":p")) or 1 }
	map_keys(buf)
	render()
	vim.api.nvim_create_autocmd("CursorMoved", {
		group = group,
		buffer = buf,
		callback = function()
			if not view or view.moving then
				return
			end
			local row = vim.api.nvim_win_get_cursor(win)[1] - 1 -- mouse clicks snap to a row
			if row >= 1 and row <= #harpoon.list() and row ~= view.hovered then
				view.hovered = row
				render()
			end
		end,
	})
	vim.api.nvim_create_autocmd({ "WinLeave", "BufLeave" }, { group = group, buffer = buf, callback = M.close })
	vim.api.nvim_create_autocmd("VimResized", { group = group, callback = function() render() end })
end

function M.toggle()
	if is_open() then
		M.close()
	else
		M.open()
	end
end

return M
