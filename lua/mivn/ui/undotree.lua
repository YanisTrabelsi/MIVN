-- Undo history panel (<Space>u, :MivnUndotree): MIVN's own view of Neovim's undo
-- tree, in two floating windows on the right of the screen.
--   History  every state, newest first, on a branch graph: ● a state, ◇ the
--            text the history starts from; the branch leading to the state shown
--            is lit. Time, lines added / removed, and chips: "start" (where the
--            file was when the panel opened), "on disk" (the state last written:
--            with auto-save nearly every state was saved once, so only that one).
--   Changes  what the hovered state changed, compared with the state before it.
-- Moving through the list shows each state in the file at once: changed lines
-- are tinted, removed ones shown struck through above them. ⏎ / q keep the state,
-- Esc goes back to where you were.
-- The diffs are read from a hidden copy of the history (:wundo / :rundo into a
-- scratch buffer), so the file only changes for the live preview. Colors:
-- MivnUndo* in theme.lua; windows from ui/float.lua (MIVN animations included).
local M = {}

local api = vim.api
local float = require("mivn.ui.float")

local ns = api.nvim_create_namespace("MivnUndotree") -- list and diff windows
local preview_ns = api.nvim_create_namespace("MivnUndotreePreview") -- the file
local group = api.nvim_create_augroup("MivnUndotree", { clear = true })

local text = {
	title = { en = "MIVN · History", fr = "MIVN · Historique" },
	changes = { en = "Changes", fr = "Changements" },
	travel = { en = "travel", fr = "parcourir" },
	keep = { en = "keep", fr = "garder" },
	cancel = { en = "cancel", fr = "annuler" },
	original = { en = "original text", fr = "texte d'origine" },
	original_help = { en = "The text the history starts from.", fr = "Le texte au début de l'historique." },
	start = { en = "start", fr = "départ" },
	saved = { en = "on disk", fr = "sur disque" },
	now = { en = "now", fr = "à l'instant" },
	line = { en = "line %d", fr = "ligne %d" },
	more = { en = "… %d more lines", fr = "… %d lignes de plus" },
	no_change = { en = "No change in the text.", fr = "Aucun changement dans le texte." },
	no_history = { en = "MIVN: no changes to browse in this file yet.", fr = "MIVN : aucune modification à parcourir dans ce fichier." },
	not_file = { en = "MIVN: the undo history works on a file.", fr = "MIVN : l'historique fonctionne sur un fichier." },
	too_small = { en = "MIVN: the window is too small for the undo history.", fr = "MIVN : la fenêtre est trop petite pour l'historique." },
	no_copy = { en = "(changes unavailable)", fr = "(changements indisponibles)" },
}

local function tr(entry)
	return entry[require("mivn.settings").current().dashboard.language] or entry.en
end

local view -- the open panel; nil when closed

-- ─── Cursor ─────────────────────────────────────────────────────────────────
-- The list is browsed by rows: the normal-mode cursor is hidden while it has
-- the focus (as in the contributors leaderboard), the hovered row is lit instead.
local saved_guicursor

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

-- ─── History data ───────────────────────────────────────────────────────────

-- Every state of vim.fn.undotree() as { seq, time, save, parent, children },
-- keyed by seq; 0 is the text the history starts from.
local function collect(tree)
	local nodes = { [0] = { seq = 0, children = {} } }
	local function walk(entries, parent)
		local previous = parent
		for _, entry in ipairs(entries) do
			nodes[entry.seq] = { seq = entry.seq, time = entry.time, save = entry.save, parent = previous, children = {} }
			table.insert(nodes[previous].children, entry.seq)
			if entry.alt then
				walk(entry.alt, previous) -- an alternative to `entry`: same parent
			end
			previous = entry.seq
		end
	end
	walk(tree.entries, 0)
	return nodes
end

-- A hidden copy of the file's undo history, to read any state without touching
-- the file. Returns the scratch buffer, or nil if Neovim refuses the copy.
local function copy_history(buf)
	local file = vim.fn.tempname()
	local ok = pcall(api.nvim_buf_call, buf, function()
		vim.cmd("silent wundo! " .. vim.fn.fnameescape(file))
	end)
	if not ok then
		return nil
	end
	local copy = api.nvim_create_buf(false, true)
	vim.bo[copy].bufhidden = "wipe"
	api.nvim_buf_set_lines(copy, 0, -1, false, api.nvim_buf_get_lines(buf, 0, -1, false))
	ok = pcall(api.nvim_buf_call, copy, function()
		vim.cmd("silent noautocmd rundo " .. vim.fn.fnameescape(file))
	end)
	os.remove(file)
	if not ok or vim.fn.undotree(copy).seq_last ~= vim.fn.undotree(buf).seq_last then
		pcall(api.nvim_buf_delete, copy, { force = true })
		return nil
	end
	return copy
end

-- Lines of the file at state `seq`, read from the copy (a few kept: the list
-- asks for a state and its parent, next to each other).
local function content(seq)
	local cache = view.contents
	if cache[seq] then
		return cache[seq]
	end
	api.nvim_buf_call(view.copy, function()
		vim.cmd("silent noautocmd undo " .. seq)
	end)
	local lines = api.nvim_buf_get_lines(view.copy, 0, -1, false)
	cache[seq] = lines
	table.insert(view.content_order, seq)
	if #view.content_order > 12 then
		cache[table.remove(view.content_order, 1)] = nil
	end
	return lines
end

-- Hunks between the state before `seq` and `seq`: { start_a, count_a, start_b, count_b }.
local function hunks(seq)
	local node = view.nodes[seq]
	if not view.copy or not node.parent then
		return nil
	end
	if not view.hunks[seq] then
		local before, after = content(node.parent), content(seq)
		local diff = vim.text.diff(table.concat(before, "\n") .. "\n", table.concat(after, "\n") .. "\n", { result_type = "indices" })
		view.hunks[seq] = diff --[[@as integer[][] ]]
	end
	return view.hunks[seq]
end

-- Lines added and removed by `seq` (nil when not known yet).
local function stats(seq)
	local list = view.hunks[seq]
	if not list then
		return nil
	end
	local added, removed = 0, 0
	for _, hunk in ipairs(list) do
		removed, added = removed + hunk[2], added + hunk[4]
	end
	return added, removed
end

local function ago(time)
	local seconds = math.max(os.time() - (time or os.time()), 0)
	if seconds < 10 then
		return tr(text.now)
	end
	local amount
	if seconds < 60 then
		amount = seconds .. " s"
	elseif seconds < 3600 then
		amount = math.floor(seconds / 60) .. " min"
	elseif seconds < 86400 then
		amount = math.floor(seconds / 3600) .. " h"
	elseif seconds < 86400 * 30 then
		amount = math.floor(seconds / 86400) .. (tr({ en = " d", fr = " j" }))
	else
		return os.date("%d %b", time)
	end
	return amount
end

-- ─── Graph ──────────────────────────────────────────────────────────────────
-- Newest state first. Each branch runs in its own lane, two cells per lane;
-- a branch ends (╯) on the state it grew from.
local function layout_rows()
	local nodes, order = view.nodes, {}
	for seq in pairs(nodes) do
		order[#order + 1] = seq
	end
	table.sort(order, function(a, b) return a > b end)

	-- States on the way from the shown one down to the original text.
	local lit = {}
	local walker = view.nodes[view.applied]
	while walker do
		lit[walker.seq] = true
		walker = walker.parent and nodes[walker.parent]
	end

	local lanes, lane_lit, rows, widest = {}, {}, {}, 1
	for _, seq in ipairs(order) do
		local node = nodes[seq]
		local mine = {}
		for index, waiting in pairs(lanes) do
			if waiting == seq then
				mine[#mine + 1] = index
			end
		end
		table.sort(mine)
		local lane = mine[1]
		if not lane then
			lane = 1
			while lanes[lane] ~= nil do
				lane = lane + 1
			end
		end
		local count = lane
		for index in pairs(lanes) do
			count = math.max(count, index)
		end
		local cells = {}
		for index = 1, count do
			if lanes[index] ~= nil then
				cells[index] = { "│", lane_lit[index] and "MivnUndoPath" or "MivnUndoBranch", " " }
			else
				cells[index] = { " ", "MivnUndoBranch", " " }
			end
		end
		local glyph = seq == 0 and "◇" or "●"
		cells[lane] = { glyph, lit[seq] and "MivnUndoNodePath" or "MivnUndoNode", " " }
		if seq == view.applied then
			cells[lane][2] = "MivnUndoCurrent"
		end
		-- Branches that grew from this state end here.
		for position = 2, #mine do
			local other = mine[position]
			local hl = lane_lit[other] and "MivnUndoPath" or "MivnUndoBranch"
			for index = lane, other - 1 do
				cells[index][3] = "─"
				cells[index][4] = hl
				if index > lane then
					cells[index][1], cells[index][2] = cells[index][1] == "│" and "┼" or "─", hl
				end
			end
			cells[other] = { "╯", hl, " " }
			lanes[other], lane_lit[other] = nil, nil
		end
		lanes[lane], lane_lit[lane] = node.parent, lit[seq] and node.parent ~= nil
		widest = math.max(widest, count)
		rows[#rows + 1] = { seq = seq, cells = cells }
	end
	view.graph_width = widest * 2
	return rows
end

-- ─── Drawing ────────────────────────────────────────────────────────────────

-- Writes rows of { text, group } chunks into `buf`, with their highlights.
local function put(buf, rows)
	local lines, marks = {}, {}
	for index, chunks in ipairs(rows) do
		local line, col = {}, 0
		for _, chunk in ipairs(chunks) do
			line[#line + 1] = chunk[1]
			if chunk[2] and #chunk[1] > 0 then
				marks[#marks + 1] = { index - 1, col, col + #chunk[1], chunk[2] }
			end
			col = col + #chunk[1]
		end
		lines[index] = table.concat(line)
	end
	vim.bo[buf].modifiable = true
	api.nvim_buf_set_lines(buf, 0, -1, false, lines)
	vim.bo[buf].modifiable = false
	api.nvim_buf_clear_namespace(buf, ns, 0, -1)
	for _, mark in ipairs(marks) do
		api.nvim_buf_set_extmark(buf, ns, mark[1], mark[2], { end_col = mark[3], hl_group = mark[4] })
	end
end

local function render_list()
	local rows = layout_rows()
	view.rows = rows
	-- Lines added / removed: computed for the rows in sight only.
	if view.copy and api.nvim_win_is_valid(view.list_win) then
		local first = vim.fn.line("w0", view.list_win)
		local last = math.max(vim.fn.line("w$", view.list_win), first + api.nvim_win_get_height(view.list_win))
		for index = math.max(first - 2, 1), math.min(last + 2, #rows) do
			pcall(hunks, rows[index].seq)
		end
	end
	-- The time column is as wide as its longest value.
	local times, time_width = {}, 0
	for index, row in ipairs(rows) do
		times[index] = row.seq ~= 0 and ago(view.nodes[row.seq].time) or ""
		time_width = math.max(time_width, vim.fn.strdisplaywidth(times[index]))
	end
	local out = {}
	for index, row in ipairs(rows) do
		local node = view.nodes[row.seq]
		local hovered = index == view.hovered
		local chunks = { { hovered and "▌" or " ", "MivnPanelMarker" }, { " " } }
		for _, cell in ipairs(row.cells) do
			chunks[#chunks + 1] = { cell[1], cell[2] }
			chunks[#chunks + 1] = { cell[3], cell[4] or cell[2] }
		end
		local pad = view.graph_width - #row.cells * 2
		chunks[#chunks + 1] = { string.rep(" ", pad + 1) }
		if row.seq == 0 then
			chunks[#chunks + 1] = { tr(text.original), "MivnUndoTime" }
		else
			chunks[#chunks + 1] = { ("#%-4d"):format(row.seq), "MivnUndoSeq" }
			chunks[#chunks + 1] = { times[index] .. string.rep(" ", time_width - vim.fn.strdisplaywidth(times[index]) + 2), "MivnUndoTime" }
			local added, removed = stats(row.seq)
			if added then
				chunks[#chunks + 1] = { ("+%d"):format(added), added > 0 and "MivnUndoAddedText" or "MivnUndoSeq" }
				chunks[#chunks + 1] = { " " }
				chunks[#chunks + 1] = { ("−%d"):format(removed), removed > 0 and "MivnUndoRemovedText" or "MivnUndoSeq" }
			end
		end
		if row.seq == view.start then
			vim.list_extend(chunks, { { "  " }, { " " .. tr(text.start) .. " ", "MivnUndoChipStart" } })
		end
		if node.save and node.save == view.save_last then
			vim.list_extend(chunks, { { "  " }, { " \u{f0c7} " .. tr(text.saved) .. " ", "MivnUndoChipSaved" } })
		end
		out[index] = chunks
	end
	put(view.list_buf, out)
	if view.hovered then
		api.nvim_buf_set_extmark(view.list_buf, ns, view.hovered - 1, 0, { line_hl_group = "MivnPanelHover", priority = 10 })
	end
end

local function truncate(value, width)
	if vim.fn.strdisplaywidth(value) <= width then
		return value
	end
	return vim.fn.strcharpart(value, 0, math.max(width - 1, 0)) .. "…"
end

-- The Changes window: the hovered state against the one before it.
local function render_diff(seq)
	local width = api.nvim_win_get_width(view.diff_win) - 2
	local height = api.nvim_win_get_height(view.diff_win)
	local out = {}
	local function add(chunks)
		out[#out + 1] = chunks
	end
	local list = seq ~= 0 and hunks(seq)
	if seq == 0 then
		add({ { " " .. tr(text.original_help), "MivnUndoHunk" } })
	elseif not view.copy then
		add({ { " " .. tr(text.no_copy), "MivnUndoHunk" } })
	elseif not list or #list == 0 then
		add({ { " " .. tr(text.no_change), "MivnUndoHunk" } })
	else
		local before, after = content(view.nodes[seq].parent), content(seq)
		for _, hunk in ipairs(list) do
			if #out > 0 then
				add({})
			end
			add({ { " " .. tr(text.line):format(math.max(hunk[3], 1)), "MivnUndoHunk" } })
			for index = hunk[1], hunk[1] + hunk[2] - 1 do
				add({ { " − ", "MivnUndoRemovedText" }, { truncate(before[index] or "", width - 3), "MivnUndoRemovedText" } })
			end
			for index = hunk[3], hunk[3] + hunk[4] - 1 do
				add({ { " + ", "MivnUndoAddedText" }, { truncate(after[index] or "", width - 3), "MivnUndoAddedText" } })
			end
		end
		if #out > height then
			local hidden = #out - height + 1
			out = vim.list_slice(out, 1, height - 1)
			add({ { " " .. tr(text.more):format(hidden), "MivnUndoHunk" } })
		end
	end
	put(view.diff_buf, out)
	-- Title: lines added / removed by this state.
	local added, removed = stats(seq)
	local title = { { " " .. tr(text.changes) .. " ", "MivnPanelTitle" } }
	if added and (added > 0 or removed > 0) then
		vim.list_extend(title, { { " +" .. added .. " ", "MivnUndoAddedText" }, { "−" .. removed .. " ", "MivnUndoRemovedText" } })
	end
	pcall(api.nvim_win_set_config, view.diff_win, { title = title, title_pos = "center" })
end

-- In the file: lines the state added or changed are tinted, removed ones are
-- shown struck through (virtual lines) where they were.
local function mark_file(seq)
	local buf = view.target_buf
	api.nvim_buf_clear_namespace(buf, preview_ns, 0, -1)
	local list = seq ~= 0 and hunks(seq)
	if not list then
		return
	end
	local before = content(view.nodes[seq].parent)
	local count = api.nvim_buf_line_count(buf)
	local width = math.max(api.nvim_win_get_width(view.target_win) - 8, 10)
	for _, hunk in ipairs(list) do
		for line = hunk[3], hunk[3] + hunk[4] - 1 do
			if line >= 1 and line <= count then
				api.nvim_buf_set_extmark(buf, preview_ns, line - 1, 0, { line_hl_group = "MivnUndoAdded", priority = 60 })
			end
		end
		if hunk[2] > 0 then
			local virt = {}
			for index = hunk[1], math.min(hunk[1] + hunk[2] - 1, hunk[1] + 7) do
				virt[#virt + 1] = { { truncate(before[index] or "", width), "MivnUndoRemoved" } }
			end
			if hunk[2] > 8 then
				virt[#virt + 1] = { { tr(text.more):format(hunk[2] - 8), "MivnUndoHunk" } }
			end
			-- Above the first line that took their place (or below the last line).
			local anchor = hunk[4] > 0 and hunk[3] or hunk[3] + 1
			local above = anchor <= count
			anchor = math.min(math.max(anchor, 1), count)
			api.nvim_buf_set_extmark(buf, preview_ns, anchor - 1, 0, { virt_lines = virt, virt_lines_above = above })
		end
	end
end

-- Shows state `seq` in the file.
local function apply(seq)
	if seq == view.applied then
		return
	end
	api.nvim_win_call(view.target_win, function()
		vim.cmd("silent undo " .. seq)
	end)
	view.applied = seq
end

local function hover(index)
	if not view or not view.rows then
		return
	end
	index = math.min(math.max(index, 1), #view.rows)
	view.hovered = index
	local seq = view.rows[index].seq
	apply(seq)
	pcall(mark_file, seq)
	render_list()
	render_diff(seq)
	view.moving = true
	api.nvim_win_set_cursor(view.list_win, { index, 0 })
	view.moving = false
end

-- ─── Windows ────────────────────────────────────────────────────────────────

-- Both windows on the right: the list on top, the changes below.
local function geometry(rows)
	local columns = vim.o.columns
	local top = vim.o.showtabline == 2 and 1 or (vim.o.showtabline == 1 and vim.fn.tabpagenr("$") > 1 and 1 or 0)
	local bottom = vim.o.lines - vim.o.cmdheight - (vim.o.laststatus > 0 and 1 or 0)
	local width = math.min(math.max(math.floor(columns * 0.36), 40), 64, columns - 4)
	local col = columns - width - 3
	local available = bottom - top - 4 -- two borders per window
	local list_height = math.max(math.min(rows, math.floor(available * 0.55)), math.min(5, available - 4))
	local diff_height = math.max(math.min(available - list_height, 16), 3)
	return {
		list = { relative = "editor", row = top, col = col, width = width, height = list_height },
		diff = { relative = "editor", row = top + list_height + 2, col = col, width = width, height = diff_height },
	}
end

local function footer(width)
	return float.hints({ { "j/k", tr(text.travel) }, { "⏎", tr(text.keep) }, { "esc", tr(text.cancel) } }, width)
end

local function close(keep)
	if not view or view.closing then
		return
	end
	view.closing = true
	local current = view
	if not keep and api.nvim_buf_is_valid(current.target_buf) and api.nvim_win_is_valid(current.target_win) then
		pcall(apply, current.start)
		pcall(api.nvim_win_call, current.target_win, function() vim.fn.winrestview(current.start_view) end)
	end
	if api.nvim_buf_is_valid(current.target_buf) then
		api.nvim_buf_clear_namespace(current.target_buf, preview_ns, 0, -1)
	end
	show_cursor()
	pcall(api.nvim_clear_autocmds, { group = group })
	float.close(current.list_win, current.diff_win)
	float.wipe(current.copy)
	view = nil
	if api.nvim_win_is_valid(current.target_win) then
		pcall(api.nvim_set_current_win, current.target_win)
	end
end

function M.close(keep)
	close(keep ~= false)
end

function M.is_open()
	return view ~= nil
end

function M.open()
	if view then
		return
	end
	local target_win = api.nvim_get_current_win()
	local target_buf = api.nvim_win_get_buf(target_win)
	if vim.bo[target_buf].buftype ~= "" or not vim.bo[target_buf].modifiable
		or api.nvim_win_get_config(target_win).relative ~= "" then
		vim.notify(tr(text.not_file), vim.log.levels.INFO)
		return
	end
	local tree = vim.fn.undotree(target_buf)
	if tree.seq_last == 0 then
		vim.notify(tr(text.no_history), vim.log.levels.INFO)
		return
	end

	view = {
		target_win = target_win, target_buf = target_buf,
		start = tree.seq_cur, applied = tree.seq_cur, save_last = tree.save_last,
		start_view = api.nvim_win_call(target_win, vim.fn.winsaveview),
		nodes = collect(tree), contents = {}, content_order = {}, hunks = {},
	}
	view.copy = copy_history(target_buf)
	local count = 0
	for _ in pairs(view.nodes) do
		count = count + 1
	end
	local layout = geometry(count)
	if layout.list.height < 1 then
		view = nil
		vim.notify(tr(text.too_small), vim.log.levels.INFO)
		return
	end

	view.diff_buf = float.buffer("mivn_undotree_diff")
	view.diff_win = float.open(view.diff_buf, {
		layout = layout.diff, title = tr(text.changes), enter = false, focusable = false, zindex = 55,
	})
	view.list_buf = float.buffer("mivn_undotree")
	view.list_win = float.open(view.list_buf, { layout = layout.list, title = tr(text.title), zindex = 56 })
	api.nvim_win_set_config(view.list_win, { footer = footer(layout.list.width), footer_pos = "center" })
	vim.wo[view.list_win].scrolloff = 3
	hide_cursor()

	-- The row of the state the file is at.
	view.rows = layout_rows()
	local start_index = 1
	for index, row in ipairs(view.rows) do
		if row.seq == view.start then
			start_index = index
		end
	end
	local function map(lhs, rhs)
		vim.keymap.set("n", lhs, rhs, { buffer = view.list_buf, nowait = true, silent = true })
	end
	map("<CR>", function() close(true) end)
	map("q", function() close(true) end)
	map("<Esc>", function() close(false) end)
	map("l", "<Nop>")
	map("h", "<Nop>")
	-- Keys first: if the first state cannot be shown, the windows still close.
	local shown, err = pcall(hover, start_index)
	if not shown then
		close(false)
		vim.notify("MIVN: " .. tostring(err), vim.log.levels.WARN)
		return
	end

	api.nvim_create_autocmd("CursorMoved", {
		group = group,
		buffer = view.list_buf,
		callback = function()
			-- j/k, mouse, gg/G…: the row under the cursor becomes the hovered one.
			local row = view and api.nvim_win_get_cursor(view.list_win)[1]
			if view and not view.moving and row ~= view.hovered then
				hover(row)
			end
		end,
	})
	api.nvim_create_autocmd("WinScrolled", {
		group = group,
		pattern = tostring(view.list_win),
		callback = function()
			if view then
				render_list()
			end
		end,
	})
	api.nvim_create_autocmd({ "WinLeave", "BufLeave" }, {
		group = group,
		buffer = view.list_buf,
		callback = function() vim.schedule(function() close(true) end) end,
	})
	api.nvim_create_autocmd("VimResized", {
		group = group,
		callback = function()
			if not view then
				return
			end
			local resized = geometry(#view.rows)
			api.nvim_win_set_config(view.list_win, vim.tbl_extend("force", resized.list, { footer = footer(resized.list.width), footer_pos = "center" }))
			api.nvim_win_set_config(view.diff_win, resized.diff)
			hover(view.hovered)
		end,
	})
end

function M.toggle()
	if view then
		close(true)
	else
		M.open()
	end
end

return M
