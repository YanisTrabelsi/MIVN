-- Visual effects of the editing windows, each behind a `visuals` switch in
-- user_config.lua (settings → Effects). Settings are read at event time, so a
-- switch applies at once. Colors: "Visual effects" in theme.lua.
--   mode_colors             current line number / cursor line follow the mode color
--   dim_inactive            other file windows step back, their code untouched: quiet
--                           number column (statuscolumn.lua, M.dimmed) and, on a
--                           solid background, a slightly darker one (NormalNC:MivnDim);
--                           only while you are in a file window: a terminal, a
--                           float or a panel never dims the rest
--   cursorline_active_only  cursor line only in the current window
--   cursor_word             other uses of the word under the cursor underlined
--   trailing_whitespace     spaces at the end of lines in grey (off by default; drawn
--                           by a decoration provider, file windows only)
--   yank_fade               copied text fades out (see autocmds/editing.lua)
--   scrollbar, color_preview  in visuals/scrollbar.lua and visuals/color_preview.lua
local M = {}

local api = vim.api

local function visuals()
	return require("mivn.settings").current().visuals
end

-- A normal window showing a file (not floating, not a terminal / help / plugin).
function M.is_file_window(win)
	if not api.nvim_win_is_valid(win) or api.nvim_win_get_config(win).relative ~= "" then
		return false
	end
	local buf = api.nvim_win_get_buf(win)
	return vim.bo[buf].buftype == "" and vim.bo[buf].filetype ~= "dashboard"
end

-- ─── Mode colors ────────────────────────────────────────────────────────────

local mode_roles = { i = "secondary", v = "visual", V = "visual", ["\22"] = "visual", s = "visual", S = "visual",
	["\19"] = "visual", c = "warning", R = "error", t = "info" }

local mode_groups = { i = "Insert", v = "Visual", V = "Visual", ["\22"] = "Visual", s = "Visual", S = "Visual",
	["\19"] = "Visual", c = "Command", R = "Replace", t = "Terminal" }

local shown_color -- color the mode groups show now

local function set_mode_color(config, t, color)
	if shown_color == color then
		return -- nvim_set_hl redraws the whole screen: only when it changes
	end
	api.nvim_set_hl(0, "CursorLineNr", { fg = color, bold = true })
	api.nvim_set_hl(0, "StatusColumnCurrent", { fg = color, bold = true })
	api.nvim_set_hl(0, "StatusColumnRuleCurrent", { fg = color })
	api.nvim_set_hl(0, "StatusColumnCurrentPill", { fg = t.palette.background, bg = color, bold = true })
	if config.theme.cursorline_style ~= "underline" then
		api.nvim_set_hl(0, "CursorLine", { bg = t.tint(color, 0.92) })
	end
	shown_color = color
end

-- Step of the mode pill's glow (1 = brightest), read by ui/statusline.lua:
-- the pill uses the precomputed Status<Mode>Glow<step> groups of theme.lua,
-- so the animation redraws the status line only.
M.mode_glow = nil
local glow_run
local shown_group

-- Mode colors (visuals.mode_colors) switch at once; with
-- animations.mode_transition the status line's mode pill lights up and
-- settles each time the mode changes.
local function paint_mode(instant)
	local config = require("mivn.settings").current()
	local mode = api.nvim_get_mode().mode:sub(1, 1)
	if config.visuals.mode_colors then
		local t = require("mivn.theme").tokens(config)
		set_mode_color(config, t, t.palette[mode_roles[mode] or "primary"])
	end
	local group = mode_groups[mode] or "Normal"
	local changed = shown_group ~= nil and shown_group ~= group
	shown_group = group
	local animate = require("mivn.ui.animate")
	if instant == true or not changed or not animate.on("mode_transition") then
		return
	end
	if glow_run then
		glow_run:stop()
	end
	-- Starts bright (70 % white) and fades evenly, so the whole fade is visible
	-- next to the pill's own color change.
	local steps = require("mivn.theme").MODE_GLOW_STEPS
	M.mode_glow = 1
	glow_run = animate.run(math.max(animate.duration() * 2.5, 360), function(p)
		local step = math.min(math.floor(p * (steps + 1)) + 1, steps + 1)
		local next_glow = step <= steps and step or nil
		if next_glow ~= M.mode_glow then
			M.mode_glow = next_glow
			vim.cmd.redrawstatus()
		end
	end, function()
		M.mode_glow = nil
		vim.cmd.redrawstatus()
	end, animate.ease.linear)
end

-- ─── Jump flash ─────────────────────────────────────────────────────────────
-- After a long jump (G, search, go to definition…) the new cursor line glows and
-- fades (animations.jump_flash).

local flash_ns = api.nvim_create_namespace("mivn_jump_flash")
local flash
local flash_buf -- the buffer the glow is drawn in (cleared when another starts)
local last_position = {} -- win → { buf, line }
local JUMP = 8

local function check_jump()
	local win = api.nvim_get_current_win()
	local buf = api.nvim_get_current_buf()
	local line = api.nvim_win_get_cursor(win)[1]
	local previous = last_position[win]
	last_position[win] = { buf, line }
	local animate = require("mivn.ui.animate")
	if not previous or not animate.on("jump_flash") or not M.is_file_window(win)
		or (previous[1] == buf and math.abs(previous[2] - line) < JUMP) or api.nvim_get_mode().mode ~= "n" then
		return
	end
	if flash then
		flash:stop()
	end
	if flash_buf and api.nvim_buf_is_valid(flash_buf) then
		api.nvim_buf_clear_namespace(flash_buf, flash_ns, 0, -1)
	end
	api.nvim_buf_clear_namespace(buf, flash_ns, 0, -1)
	flash_buf = buf
	local mark
	flash = animate.run(animate.duration() * 2.5, function(p)
		local step = math.min(math.floor(p * 8) + 1, 8)
		-- Lines may be deleted during the glow: never let a frame fail (done would not run).
		local ok, id = pcall(api.nvim_buf_set_extmark, buf, flash_ns, line - 1, 0,
			{ id = mark, line_hl_group = "MivnFlash" .. step, priority = 50, strict = false })
		mark = ok and id or mark
	end, function()
		pcall(api.nvim_buf_clear_namespace, buf, flash_ns, 0, -1)
	end, animate.ease.in_out)
end

-- ─── Per-window effects ─────────────────────────────────────────────────────

local DIM = "NormalNC:MivnDim"

local function set_dim(win, on)
	-- Read by the number column on every line it draws: a plain table, not w: vars.
	require("mivn.ui.statuscolumn").dimmed[win] = on or nil
	local entries = vim.tbl_filter(function(entry)
		return entry ~= "" and entry ~= DIM
	end, vim.split(vim.wo[win].winhighlight, ",", { plain = true }))
	if on then
		entries[#entries + 1] = DIM
	end
	local value = table.concat(entries, ",")
	if vim.wo[win].winhighlight ~= value then
		vim.wo[win].winhighlight = value
	end
end

-- Trailing spaces (visuals.trailing_whitespace): drawn at redraw time by a
-- decoration provider, so they can only ever appear in a normal file window
-- (never on the dashboard, a panel or a terminal), and never under the cursor
-- while you type.
local trailing_ns = api.nvim_create_namespace("mivn_trailing_space")

local function trailing_window(win, buf)
	if not visuals().trailing_whitespace or not vim.bo[buf].modifiable then
		return false
	end
	return M.is_file_window(win)
end

api.nvim_set_decoration_provider(trailing_ns, {
	on_win = function(_, win, buf)
		return trailing_window(win, buf)
	end,
	on_line = function(_, win, buf, row)
		local line = api.nvim_buf_get_lines(buf, row, row + 1, false)[1]
		if not line or #line > 4000 then
			return
		end
		local first = line:find("%s+$")
		if not first then
			return
		end
		if win == api.nvim_get_current_win() and api.nvim_get_mode().mode:sub(1, 1) == "i"
			and api.nvim_win_get_cursor(win)[1] == row + 1 then
			return -- the line you are typing on
		end
		api.nvim_buf_set_extmark(buf, trailing_ns, row, first - 1, {
			end_col = #line, hl_group = "MivnTrailingSpace", ephemeral = true, priority = 90,
		})
	end,
})

local function clear_word(win)
	win = win or api.nvim_get_current_win()
	local id = api.nvim_win_is_valid(win) and vim.w[win].mivn_word
	if id then
		pcall(vim.fn.matchdelete, id, win)
		vim.w[win].mivn_word = nil
	end
end

-- Applies the per-window switches to `win`.
function M.refresh_window(win)
	if not api.nvim_win_is_valid(win) or api.nvim_win_get_config(win).relative ~= "" then
		return
	end
	local v = visuals()
	local file = M.is_file_window(win)
	-- Only the windows you are not in: setting winhighlight on a change of focus
	-- also redraws their number column.
	local current = api.nvim_get_current_win()
	set_dim(win, file and v.dim_inactive and win ~= current and M.is_file_window(current))
	-- Windows that still carry the match of older MIVN versions.
	if vim.w[win].mivn_trailing then
		pcall(vim.fn.matchdelete, vim.w[win].mivn_trailing, win)
		vim.w[win].mivn_trailing = nil
	end
	if not v.cursor_word then
		clear_word(win)
	end
end

-- ─── Word under the cursor ──────────────────────────────────────────────────

local word_timer
local function mark_word()
	local win = api.nvim_get_current_win()
	clear_word(win)
	if not visuals().cursor_word or not M.is_file_window(win) or api.nvim_get_mode().mode ~= "n" then
		return
	end
	local line = api.nvim_get_current_line()
	local col = api.nvim_win_get_cursor(win)[2]
	local char = line:sub(col + 1, col + 1)
	if char == "" or vim.fn.match(char, [[\k]]) == -1 then
		return
	end
	local word = vim.fn.expand("<cword>")
	if #word < 2 or #word > 80 then
		return
	end
	vim.w[win].mivn_word = vim.fn.matchadd("MivnCursorWord", [[\V\<]] .. vim.fn.escape(word, [[\/]]) .. [[\>]], -2)
end

local function schedule_word()
	clear_word()
	if not visuals().cursor_word then
		return
	end
	word_timer = word_timer or assert(vim.uv.new_timer())
	local timer = word_timer
	timer:stop()
	timer:start(140, 0, vim.schedule_wrap(mark_word))
end

-- ─── Yank fade ──────────────────────────────────────────────────────────────

local yank_ns = api.nvim_create_namespace("mivn_yank_fade")
local yank_run, yank_clear

-- Called on TextYankPost (autocmds/editing.lua) when editor.highlight_yank is on.
function M.yank()
	local event = vim.v.event
	if event.operator ~= "y" then
		return
	end
	local buf = api.nvim_get_current_buf()
	local first, last = api.nvim_buf_get_mark(buf, "["), api.nvim_buf_get_mark(buf, "]")
	if first[1] == 0 then
		return
	end
	local start, finish = { first[1] - 1, first[2] }, { last[1] - 1, last[2] }
	local opts = { regtype = event.regtype, inclusive = event.inclusive ~= false, priority = 250 }
	local animate = require("mivn.ui.animate")
	if yank_run then
		yank_run:stop() -- done is skipped then: clear the previous copy's highlight
		yank_clear()
	end
	-- Holds the bright step for the first 45 %, then fades out (≈ 2.2 × duration).
	local shown
	local function clear()
		if api.nvim_buf_is_valid(buf) then
			api.nvim_buf_clear_namespace(buf, yank_ns, 0, -1)
		end
	end
	yank_run = animate.run(math.max(animate.duration() * 2.2, 250), function(p)
		if not api.nvim_buf_is_valid(buf) then
			error("gone")
		end
		local step = p < 0.45 and 1 or math.min(2 + math.floor((p - 0.45) / 0.55 * 5), 6)
		if step ~= shown then
			shown = step
			clear()
			pcall(vim.hl.range, buf, yank_ns, "MivnYankFade" .. step, start, finish, opts)
		end
	end, clear, animate.ease.linear)
	yank_clear = clear
end

-- ─── Setup ──────────────────────────────────────────────────────────────────

local function refresh_all()
	for _, win in ipairs(api.nvim_list_wins()) do
		M.refresh_window(win)
	end
	shown_color = nil
	M.mode_glow = nil
	paint_mode(true)
	require("mivn.ui.visuals.scrollbar").update()
	require("mivn.ui.visuals.color_preview").update()
end

function M.setup()
	local group = api.nvim_create_augroup("MivnVisuals", { clear = true })
	api.nvim_create_autocmd("ModeChanged", { group = group, callback = function() paint_mode() end })
	api.nvim_create_autocmd("ColorScheme", { group = group, callback = function()
		shown_color = nil
		vim.schedule(function() paint_mode(true) end)
	end })
	api.nvim_create_autocmd("CursorMoved", { group = group, callback = check_jump })
	-- Where each window starts: the first jump in it flashes too, and opening a
	-- file (:e, a picker) is not a jump from the previous file's position.
	api.nvim_create_autocmd({ "BufWinEnter", "WinEnter" }, { group = group, callback = function()
		local win = api.nvim_get_current_win()
		last_position[win] = { api.nvim_get_current_buf(), api.nvim_win_get_cursor(win)[1] }
	end })
	api.nvim_create_autocmd("WinClosed", { group = group, callback = function(event)
		local win = tonumber(event.match)
		if win then
			last_position[win] = nil
			require("mivn.ui.statuscolumn").dimmed[win] = nil
		end
	end })
	-- Dimming depends on the current window: refresh every window of the tab.
	api.nvim_create_autocmd({ "WinEnter", "BufEnter", "BufWinEnter", "WinNew", "TermOpen" }, {
		group = group,
		callback = function()
			for _, win in ipairs(api.nvim_tabpage_list_wins(0)) do
				M.refresh_window(win)
			end
		end,
	})
	api.nvim_create_autocmd("WinLeave", {
		group = group,
		callback = function()
			local win = api.nvim_get_current_win()
			clear_word(win)
			if visuals().cursorline_active_only and M.is_file_window(win) then
				vim.wo[win].cursorline = false
			end
		end,
	})
	api.nvim_create_autocmd("CursorMoved", { group = group, callback = schedule_word })
	api.nvim_create_autocmd({ "InsertEnter", "BufLeave" }, { group = group, callback = function() clear_word() end })
	api.nvim_create_autocmd("User", {
		group = group,
		pattern = "MivnSettingsReloaded",
		callback = function() vim.schedule(refresh_all) end,
	})
	require("mivn.ui.visuals.scrollbar").setup(group)
	require("mivn.ui.visuals.git_signs").setup(group)
	require("mivn.ui.visuals.selection_hint").setup(group)
	require("mivn.ui.visuals.color_preview").setup(group)
	require("mivn.ui.visuals.motion").setup(group)
	require("mivn.ui.visuals.plugins").setup(group)
end

return M
