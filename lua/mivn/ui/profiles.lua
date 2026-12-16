-- Profiles panel (<Space>op, :MivnProfile, settings → Advanced): every settings
-- profile, built-in ones first; ● marks the ones the settings match right now.
-- Enter switches to the hovered profile and the panel stays open, so profiles
-- can be tried one after the other. Logic: settings/profiles.lua.
local M = {}

local profiles = require("mivn.settings.profiles")
local float = require("mivn.ui.float")
local namespace = vim.api.nvim_create_namespace("MivnProfiles")
local group = vim.api.nvim_create_augroup("MivnProfiles", { clear = true })
local padding = 2
local view -- { buf, win, width, hovered, rows, items }

local text = {
	title = { en = " MIVN · Profiles ", fr = " MIVN · Profils " },
	builtin = { en = "Built in", fr = "Fournis" },
	saved = { en = "Yours", fr = "Les tiens" },
	none = { en = "None saved yet: s saves the current settings.", fr = "Aucun pour l'instant : s enregistre les réglages actuels." },
	active = { en = "active", fr = "actif" },
	active_now = { en = "active now", fr = "actif en ce moment" },
	switch_to = { en = "switch to this profile", fr = "passer à ce profil" },
	apply = { en = "switch", fr = "basculer" },
	save = { en = "save", fr = "enregistrer" },
	delete = { en = "delete", fr = "supprimer" },
	export = { en = "export", fr = "exporter" },
	import = { en = "import", fr = "importer" },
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

-- `value` cut to `max` display columns, with "…".
local function fit(value, max)
	if width_of(value) <= max then
		return value
	end
	local cut = value
	while width_of(cut .. "…") > max and vim.fn.strchars(cut) > 0 do
		cut = vim.fn.strcharpart(cut, 0, vim.fn.strchars(cut) - 1)
	end
	return cut .. "…"
end

-- `value` split between words into lines of at most `max` display columns.
local function wrap(value, max)
	local lines, current = {}, ""
	for word in value:gmatch("%S+") do
		local candidate = current == "" and word or current .. " " .. word
		if current ~= "" and width_of(candidate) > max then
			lines[#lines + 1] = current
			current = word
		else
			current = candidate
		end
	end
	lines[#lines + 1] = current
	return lines
end

local function footer(width)
	return float.hints({ { "⏎", tr(text.apply) }, { "s", tr(text.save) }, { "d", tr(text.delete) },
		{ "x", tr(text.export) }, { "i", tr(text.import) }, { "q", tr(text.close) } }, width)
end

local function width()
	local columns = vim.o.columns
	return math.max(math.min(78, columns - 6), math.min(columns - 2, 40))
end

-- Lines of the panel: { segments… } per line, and the profile of each row.
local function build(items, w)
	local lines, rows = { {} }, {}
	local saved = vim.tbl_filter(function(item) return not item.builtin end, items)
	local pad = string.rep(" ", padding)
	local function heading(label)
		lines[#lines + 1] = { { pad .. " " }, { label, "MivnPanelSectionOpen" } }
	end
	local function row(item)
		local index = #rows + 1
		local hovered = index == view.hovered
		local active = profiles.is_active(item.name)
		local left = pad .. (hovered and "▌" or " ") .. "  "
		local mark = active and "●" or "○"
		local name = ("%-10s"):format(item.name)
		local used = width_of(left) + width_of(mark) + 2 + width_of(name) + 2
		local status = active and ("  " .. tr(text.active)) or ""
		local room = w - padding - used - width_of("  " .. tr(text.active)) - 1
		-- One line per profile; the whole description shows below for the hovered one.
		local description = fit(item.description, room)
		description = description .. string.rep(" ", math.max(room - width_of(description), 0)) -- "active" lines up
		lines[#lines + 1] = {
			{ left:sub(1, #pad) }, { hovered and "▌" or " ", "MivnPanelMarker" }, { "  " },
			{ mark, active and "MivnPanelOn" or "MivnPanelMuted" }, { "  " },
			{ name, hovered and "MivnPanelSectionOpen" or "MivnPanelLabel" }, { "  " },
			{ description, "MivnPanelSubtle" }, { status, "MivnPanelOn" },
			hovered = hovered or nil,
		}
		rows[index] = { line = #lines, last = #lines, item = item, col = #left }
	end
	heading(tr(text.builtin))
	for _, item in ipairs(items) do
		if item.builtin then
			row(item)
		end
	end
	lines[#lines + 1] = {}
	heading(tr(text.saved))
	if #saved == 0 then
		lines[#lines + 1] = { { pad .. "    " }, { tr(text.none), "MivnPanelMuted" } }
	end
	for _, item in ipairs(saved) do
		row(item)
	end
	-- Details of the hovered profile: its whole description, then what Enter
	-- does. As tall as the longest one, so the window never jumps.
	local inner = w - padding * 2
	local tallest = 1
	for _, item in ipairs(items) do
		tallest = math.max(tallest, #wrap(item.description, inner))
	end
	lines[#lines + 1] = {}
	lines[#lines + 1] = { { pad }, { string.rep("─", inner), "MivnPanelRule" } }
	lines[#lines + 1] = {}
	local current = items[view.hovered]
	local details = current and wrap(current.description, inner) or {}
	for index = 1, tallest do
		lines[#lines + 1] = details[index] and { { pad }, { details[index], "MivnPanelLabel" } } or {}
	end
	if current then
		local active = profiles.is_active(current.name)
		lines[#lines + 1] = active and { { pad }, { "● " .. tr(text.active_now), "MivnPanelOn" } }
			or { { pad }, { "⏎ ", "MivnPanelKey" }, { tr(text.switch_to), "MivnPanelSubtle" } }
	end
	lines[#lines + 1] = {}
	return lines, rows
end

local function render()
	if not is_open() then
		return
	end
	view.items = profiles.list()
	view.hovered = math.max(1, math.min(view.hovered, #view.items))
	local lines, rows = build(view.items, view.width)
	view.rows = rows
	local text_lines, marks = {}, {}
	for index, segments in ipairs(lines) do
		local line = ""
		for _, segment in ipairs(segments) do
			if segment[2] and segment[1] ~= "" then
				marks[#marks + 1] = { index - 1, #line, #line + #segment[1], segment[2] }
			end
			line = line .. segment[1]
		end
		text_lines[index] = line
		if segments.hovered then
			marks[#marks + 1] = { index - 1, nil, nil, "MivnPanelHover" }
		end
	end
	vim.bo[view.buf].modifiable = true
	vim.api.nvim_buf_set_lines(view.buf, 0, -1, false, text_lines)
	vim.bo[view.buf].modifiable = false
	vim.api.nvim_buf_clear_namespace(view.buf, namespace, 0, -1)
	for _, mark in ipairs(marks) do
		if mark[2] then
			vim.api.nvim_buf_set_extmark(view.buf, namespace, mark[1], mark[2], { end_col = mark[3], hl_group = mark[4], priority = 200 })
		else
			vim.api.nvim_buf_set_extmark(view.buf, namespace, mark[1], 0, { line_hl_group = mark[4], priority = 100 })
		end
	end
	local layout = float.center(view.width, math.min(#text_lines, vim.o.lines - 6))
	vim.api.nvim_win_set_config(view.win, { footer = footer(view.width), footer_pos = "center" })
	if float.opening[view.win] then
		float.opening[view.win](layout) -- still opening: the animation grows toward the new size
	else
		vim.api.nvim_win_set_config(view.win, layout)
	end
	local target = rows[view.hovered]
	if target then
		view.moving = true
		pcall(vim.api.nvim_win_set_cursor, view.win, { target.line, target.col })
		view.moving = false
	end
end

function M.close()
	vim.api.nvim_clear_autocmds({ group = group })
	if view then
		float.close(view.win)
		float.wipe(view.buf)
	end
	view = nil
end

local function hovered_item()
	return view and view.items and view.items[view.hovered]
end

-- Back to the panel after a prompt (vim.ui.input).
local function refocus()
	vim.schedule(function()
		if is_open() then
			vim.api.nvim_set_current_win(view.win)
			render()
		end
	end)
end

local function map_keys(buf)
	local function map(lhs, rhs, desc)
		vim.keymap.set("n", lhs, rhs, { buffer = buf, nowait = true, silent = true, desc = "Profiles: " .. desc })
	end
	local function hover(index)
		view.hovered = (index - 1) % math.max(#view.items, 1) + 1
		render()
	end
	map("j", function() hover(view.hovered + vim.v.count1) end, "next")
	map("k", function() hover(view.hovered - vim.v.count1) end, "previous")
	map("<Down>", function() hover(view.hovered + 1) end, "next")
	map("<Up>", function() hover(view.hovered - 1) end, "previous")
	map("gg", function() hover(1) end, "first")
	map("G", function() hover(#view.items) end, "last")
	for _, key in ipairs({ "<CR>", "l", "<Space>", "<2-LeftMouse>" }) do
		map(key, function()
			local item = hovered_item()
			if item then
				profiles.apply(item.name)
				vim.schedule(render) -- the look may have changed: redraw with it
			end
		end, "switch to this profile")
	end
	map("s", function() profiles.pick_save(refocus) end, "save the current settings")
	map("d", function()
		local item = hovered_item()
		if item and not item.builtin then
			profiles.delete(item.name)
			render()
		end
	end, "delete")
	map("x", function()
		local item = hovered_item()
		if item then
			profiles.ask_export(item.name, refocus)
		end
	end, "export")
	map("i", function() profiles.pick_import(refocus) end, "import")
	for _, key in ipairs({ "q", "<Esc>" }) do
		map(key, M.close, "close")
	end
end

function M.open()
	if is_open() then
		vim.api.nvim_set_current_win(view.win)
		return
	end
	local buf = float.buffer("mivn_profiles")
	local w = width()
	local win = float.open(buf, { layout = float.center(w, 10), title = tr(text.title) })
	view = { buf = buf, win = win, width = w, hovered = 1, rows = {}, items = {} }
	-- Start on the active profile, if any.
	for index, item in ipairs(profiles.list()) do
		if profiles.is_active(item.name) then
			view.hovered = index
			break
		end
	end
	map_keys(buf)
	render()
	vim.api.nvim_create_autocmd("CursorMoved", {
		group = group,
		buffer = buf,
		callback = function()
			if not view or view.moving then
				return
			end
			local line = vim.api.nvim_win_get_cursor(win)[1] -- mouse clicks snap to the nearest row
			local nearest, distance = view.hovered, math.huge
			for index, row in ipairs(view.rows) do
				local gap = (line >= row.line and line <= row.last) and 0 or math.abs(row.line - line)
				if gap < distance then
					nearest, distance = index, gap
				end
			end
			if nearest ~= view.hovered then
				view.hovered = nearest
				render()
			end
		end,
	})
	-- Prompts open their own window: close only when focus goes to a normal window.
	vim.api.nvim_create_autocmd("WinEnter", {
		group = group,
		callback = function()
			if is_open() and vim.api.nvim_get_current_win() ~= win and vim.api.nvim_win_get_config(0).relative == "" then
				M.close()
			end
		end,
	})
	local function refresh()
		if is_open() then
			view.width = width()
			render()
		end
	end
	vim.api.nvim_create_autocmd("VimResized", { group = group, callback = refresh })
	vim.api.nvim_create_autocmd("User", { group = group, pattern = "MivnSettingsReloaded", callback = refresh })
end

function M.toggle()
	if is_open() then
		M.close()
	else
		M.open()
	end
end

return M
