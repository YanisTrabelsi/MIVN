-- Contributors leaderboard: a floating panel opened from the dashboard.
-- Data lives in mivn/contributors.lua; colors come from mivn/theme.lua.
local M = {}

local namespace = vim.api.nvim_create_namespace("MivnLeaderboard")
local group = vim.api.nvim_create_augroup("MivnLeaderboard", { clear = true })
local padding = 2
local float = require("mivn.ui.float")

local state = { hovered = 1, selected = nil }
local view -- { buf, win, rows = { [index] = { row, col } }, width }
local reveal_timer
local saved_guicursor

-- The panel is browsed by rows, so the normal-mode cursor is hidden while it is
-- focused (blend = 100 hides it in the TUI) and render() paints the letter under it
-- in MIVN green; the command line keeps its cursor.
local function hide_cursor()
	if saved_guicursor == nil then
		saved_guicursor = vim.o.guicursor
		vim.o.guicursor = saved_guicursor .. ",n:block-MivnLeaderboardCursor"
	end
end

local function show_cursor()
	if saved_guicursor ~= nil then
		vim.o.guicursor = saved_guicursor
		saved_guicursor = nil
	end
end

local text = {
	title = { en = " MIVN · Contributors ", fr = " MIVN · Contributeurs " },
	subtitle = { en = "Hall of fame", fr = "Panthéon" },
	count = { en = "%d contributors", fr = "%d contributeurs" },
	above = { en = "Out of competition", fr = "Hors catégorie" },
	hint = {
		en = "Select a name to reveal their contribution.",
		fr = "Sélectionnez un nom pour révéler sa contribution.",
	},
	move = { en = "move", fr = "naviguer" },
	select = { en = "select", fr = "choisir" },
	jump = { en = "jump", fr = "aller" },
	close = { en = "close", fr = "fermer" },
}

-- Refreshed on open and resize; settings.get() deep-copies, so avoid it per string.
local language = "en"

local function refresh_language()
	language = require("mivn.settings").current().dashboard.language
end

local function tr(entry)
	if type(entry) ~= "table" then
		return entry or ""
	end
	return entry[language] or entry.en or ""
end

local function width_of(value)
	return vim.fn.strdisplaywidth(value)
end

local function truncate(value, max)
	if width_of(value) <= max then
		return value
	end
	local chars = vim.fn.strchars(value)
	while chars > 0 and width_of(vim.fn.strcharpart(value, 0, chars) .. "…") > max do
		chars = chars - 1
	end
	return vim.fn.strcharpart(value, 0, chars) .. "…"
end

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
	if current ~= "" then
		lines[#lines + 1] = current
	end
	return lines
end

local function rank_group(rank)
	return rank <= 3 and ("MivnLeaderboardRank" .. rank) or "MivnLeaderboardRankN"
end

-- Collects lines as highlighted segments and turns them into text + extmarks.
local function canvas()
	local lines, marks = {}, {}
	local function add(segments, line_group)
		local row, line = #lines, ""
		for _, segment in ipairs(segments) do
			local value, hl = segment[1], segment[2]
			if hl and value ~= "" then
				marks[#marks + 1] = { row, #line, #line + #value, hl }
			end
			line = line .. value
		end
		lines[#lines + 1] = line
		if line_group then
			marks[#marks + 1] = { row, nil, nil, line_group }
		end
		return row
	end
	return lines, marks, add
end

local function stop_reveal()
	if reveal_timer then
		reveal_timer:stop()
		reveal_timer:close()
		reveal_timer = nil
	end
end

-- Fades the contribution text in from the background color.
local function reveal()
	stop_reveal()
	local colors = require("mivn.settings").current().theme.colors
	local mix = require("mivn.theme").mix
	local frames, frame = 7, 0
	local timer = vim.uv.new_timer()
	if not timer then
		vim.api.nvim_set_hl(0, "MivnLeaderboardReveal", { fg = colors.text })
		return
	end
	reveal_timer = timer
	local function step()
		frame = frame + 1
		local amount = 1 - frame / frames
		vim.api.nvim_set_hl(0, "MivnLeaderboardReveal", { fg = mix(colors.text, colors.background, amount * 0.85) })
		if frame >= frames and reveal_timer == timer then
			stop_reveal()
		end
	end
	step()
	timer:start(28, 28, vim.schedule_wrap(function()
		if reveal_timer == timer then
			step()
		end
	end))
end

local function build(contributors, width)
	local lines, marks, add = canvas()
	local inner = width - padding * 2
	local pad = string.rep(" ", padding)
	local rows = {}
	-- Prepends the spaces that center `segments` in the panel width.
	local function centered(segments)
		local used = 0
		for _, segment in ipairs(segments) do
			used = used + width_of(segment[1])
		end
		table.insert(segments, 1, { string.rep(" ", math.max(padding, math.floor((width - used) / 2))) })
		return segments
	end

	local subtitle = tr(text.subtitle)
	local count = string.format(tr(text.count), #contributors)
	add({})
	local above = contributors.above
	if above then
		add(centered({ { tr(text.above), "MivnLeaderboardSubtle" } }))
		add(centered({ { above.icon, "MivnLeaderboardGod" }, { " " }, { above.name, "MivnLeaderboardGod" },
			{ "  ·  ", "MivnLeaderboardRule" }, { above.tag, "MivnLeaderboardGod" }, { " " }, { above.icon, "MivnLeaderboardGod" } }))
		add({})
		add({ { pad }, { string.rep("─", inner), "MivnLeaderboardRule" } })
		add({})
	end
	if width_of(subtitle) + width_of(count) + 5 <= inner then
		add(centered({ { subtitle, "MivnLeaderboardSubtle" }, { "  ·  ", "MivnLeaderboardRule" }, { count, "MivnLeaderboardMuted" } }))
	else
		add(centered({ { truncate(subtitle, inner), "MivnLeaderboardSubtle" } }))
	end
	add({})

	local rank_width = #tostring(#contributors)
	for index, person in ipairs(contributors) do
		local hovered, selected = index == state.hovered, index == state.selected
		local marker = hovered and "▌" or selected and "•" or " "
		local rank = string.rep(" ", rank_width - #tostring(index)) .. index
		local icon = person.icon or "•"
		local prefix = { { pad }, { marker, selected and not hovered and "MivnLeaderboardAccent" or "MivnLeaderboardMarker" },
			{ " " }, { rank, rank_group(index) }, { "  " }, { icon, rank_group(index) }, { " " } }
		local used = padding + 1 + 1 + rank_width + 2 + width_of(icon) + 1 + padding
		local tag = tr(person.tag)
		local name = person.name
		local room = inner + padding * 2 - used
		local leader = room - width_of(name) - width_of(tag) - 2
		if tag == "" or leader < 2 then
			tag, leader = "", 0
			name = truncate(name, room)
		end
		local name_col = 0
		for _, segment in ipairs(prefix) do
			name_col = name_col + #segment[1]
		end
		local segments = vim.list_extend(prefix, {
			{ name, selected and "MivnLeaderboardNameSelected" or "MivnLeaderboardName" },
		})
		if tag ~= "" then
			vim.list_extend(segments, {
				{ " " }, { string.rep("·", leader), "MivnLeaderboardRule" }, { " " }, { tag, "MivnLeaderboardSubtle" },
			})
		end
		local line_group = selected and "MivnLeaderboardSelected" or hovered and "MivnLeaderboardHover" or nil
		local row = add(segments, line_group)
		rows[index] = { row = row, col = name_col }
	end

	add({})
	add({ { pad }, { string.rep("─", inner), "MivnLeaderboardRule" } })
	add({})

	-- Fixed-height detail area so the panel never jumps while browsing.
	local body = inner - 2
	local height = 0
	for _, person in ipairs(contributors) do
		height = math.max(height, 2 + #wrap(tr(person.contribution), body))
	end
	height = math.max(height, #wrap(tr(text.hint), inner))
	local start = #lines
	local person = state.selected and contributors[state.selected]
	if person then
		local tag = tr(person.tag)
		local heading = {
			{ person.icon or "•", rank_group(state.selected) }, { " " },
			{ person.name, "MivnLeaderboardNameSelected" }, { "  ·  ", "MivnLeaderboardRule" },
			{ "#" .. state.selected, rank_group(state.selected) },
		}
		if tag ~= "" and width_of(person.name) + width_of(tag) + 14 <= inner then
			vim.list_extend(heading, { { "  ·  ", "MivnLeaderboardRule" }, { tag, "MivnLeaderboardSubtle" } })
		end
		add(centered(heading))
		add({})
		for _, line in ipairs(wrap(tr(person.contribution), body)) do
			add(centered({ { line, "MivnLeaderboardReveal" } }))
		end
	else
		for _, line in ipairs(wrap(tr(text.hint), inner)) do
			add(centered({ { line, "MivnLeaderboardSubtle" } }))
		end
	end
	while #lines - start < height do
		add({})
	end
	add({})
	return lines, marks, rows
end

local function footer(width)
	local count = #require("mivn.contributors")
	local chunks = float.hints({
		{ "j/k", tr(text.move) },
		{ "⏎", tr(text.select) },
		{ count > 1 and ("1-" .. math.min(count, 9)) or "1", tr(text.jump) },
		{ "q", tr(text.close) },
	}, width, "MivnLeaderboard")
	return #chunks > 0 and chunks or nil
end

local function is_open()
	return view and vim.api.nvim_win_is_valid(view.win) and vim.api.nvim_buf_is_valid(view.buf)
end

local function render()
	if not is_open() then
		return
	end
	local lines, marks, rows = build(require("mivn.contributors"), view.width)
	view.rows = rows
	vim.bo[view.buf].modifiable = true
	vim.api.nvim_buf_set_lines(view.buf, 0, -1, false, lines)
	vim.bo[view.buf].modifiable = false
	vim.api.nvim_buf_clear_namespace(view.buf, namespace, 0, -1)
	for _, mark in ipairs(marks) do
		local row, start_col, end_col, hl = mark[1], mark[2], mark[3], mark[4]
		if start_col then
			vim.api.nvim_buf_set_extmark(view.buf, namespace, row, start_col, { end_col = end_col, hl_group = hl, priority = 200 })
		else
			vim.api.nvim_buf_set_extmark(view.buf, namespace, row, 0, { line_hl_group = hl, priority = 100 })
		end
	end
	local target = rows[state.hovered]
	if target then
		view.moving = true
		vim.api.nvim_win_set_cursor(view.win, { target.row + 1, target.col })
		view.moving = false
		-- The terminal cursor is hidden; the letter beneath it is drawn in MIVN green instead.
		local line = lines[target.row + 1]
		local char = vim.fn.strcharpart(line:sub(target.col + 1), 0, 1)
		if char ~= "" then
			vim.api.nvim_buf_set_extmark(view.buf, namespace, target.row, target.col, {
				end_col = target.col + #char, hl_group = "MivnLeaderboardCursorChar", priority = 300,
			})
		end
	end
end

local function hover(index)
	local count = #require("mivn.contributors")
	if count == 0 then
		return
	end
	state.hovered = (index - 1) % count + 1
	render()
end

local function select(index)
	index = index or state.hovered
	if not require("mivn.contributors")[index] then
		return
	end
	state.hovered = index
	state.selected = index
	render()
	reveal()
end

function M.close()
	stop_reveal()
	show_cursor()
	vim.api.nvim_clear_autocmds({ group = group })
	if view then
		float.close(view.win)
		float.wipe(view.buf)
	end
	view = nil
	local colors = require("mivn.settings").current().theme.colors
	vim.api.nvim_set_hl(0, "MivnLeaderboardReveal", { fg = colors.text })
end

local function geometry()
	local columns, lines = vim.o.columns, vim.o.lines - vim.o.cmdheight - 1
	local width = math.max(math.min(64, columns - 6), math.min(columns - 2, 30))
	local probe = build(require("mivn.contributors"), width)
	return float.center(width, math.max(math.min(#probe, lines - 4), 3))
end

local function map_keys(buf)
	local function map(lhs, rhs, desc)
		vim.keymap.set("n", lhs, rhs, { buffer = buf, nowait = true, silent = true, desc = "Contributors: " .. desc })
	end
	map("j", function() hover(state.hovered + vim.v.count1) end, "next")
	map("k", function() hover(state.hovered - vim.v.count1) end, "previous")
	map("<Tab>", function() hover(state.hovered + 1) end, "next")
	map("<S-Tab>", function() hover(state.hovered - 1) end, "previous")
	map("gg", function() hover(1) end, "first")
	map("G", function() hover(#require("mivn.contributors")) end, "last")
	if not require("mivn.settings").current().navigation.disable_arrow_keys then
		map("<Down>", function() hover(state.hovered + 1) end, "next")
		map("<Up>", function() hover(state.hovered - 1) end, "previous")
	end
	for _, key in ipairs({ "<CR>", "<Space>", "l", "<2-LeftMouse>" }) do
		map(key, function() select() end, "reveal contribution")
	end
	for index = 1, math.min(#require("mivn.contributors"), 9) do
		map(tostring(index), function() select(index) end, "reveal #" .. index)
	end
	for _, key in ipairs({ "q", "<Esc>", "h" }) do
		map(key, M.close, "close")
	end
end

function M.open()
	if is_open() then
		vim.api.nvim_set_current_win(view.win)
		return
	end
	if #require("mivn.contributors") == 0 then
		vim.notify("MIVN: no contributors yet", vim.log.levels.INFO)
		return
	end
	refresh_language()
	local buf = float.buffer("mivn_contributors")
	local layout = geometry()
	local win = float.open(buf, { layout = layout, title = tr(text.title), prefix = "MivnLeaderboard" })
	vim.api.nvim_win_set_config(win, { footer = footer(layout.width), footer_pos = "center" })
	view = { buf = buf, win = win, width = layout.width, rows = {} }
	hide_cursor()
	map_keys(buf)
	render()
	if state.selected then
		reveal()
	end

	vim.api.nvim_create_autocmd("CursorMoved", {
		group = group,
		buffer = buf,
		callback = function()
			if view.moving then
				return
			end
			-- Mouse clicks and other motions snap to the nearest contributor.
			local row = vim.api.nvim_win_get_cursor(win)[1] - 1
			local nearest, distance = state.hovered, math.huge
			for index, position in pairs(view.rows) do
				if math.abs(position.row - row) < distance then
					nearest, distance = index, math.abs(position.row - row)
				end
			end
			local col = vim.api.nvim_win_get_cursor(win)[2]
			if nearest ~= state.hovered or distance ~= 0 or col ~= view.rows[nearest].col then
				hover(nearest)
			end
		end,
	})
	vim.api.nvim_create_autocmd({ "WinLeave", "BufLeave" }, { group = group, buffer = buf, callback = M.close })
	vim.api.nvim_create_autocmd("VimResized", {
		group = group,
		callback = function()
			if not is_open() then
				return
			end
			refresh_language()
			local resized = geometry()
			view.width = resized.width
			vim.api.nvim_win_set_config(win, vim.tbl_extend("force", resized, { footer = footer(resized.width), footer_pos = "center" }))
			render()
		end,
	})
end

function M.toggle()
	if is_open() then
		M.close()
	else
		M.open()
	end
end

return M
