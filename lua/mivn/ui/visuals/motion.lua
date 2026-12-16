-- Digital motion effects, each behind an `animations.<name>` switch
-- (settings → Animations; master switch `animations.enabled`), read at event
-- time so a switch applies at once. Colors: "Motion" in theme.lua. All of
-- them follow the UX rules of ui/animate.lua: text stays visible, input is
-- never delayed, only window-local things move.
--   scanline       a scan line runs down MIVN windows once they are open
--   window_close   a closed MIVN window folds up quickly (an empty frame)
--   focus_sweep    a light runs along the cursor line when you move to
--                  another file window (not when coming back from a popup)
--   typing_glow    each typed character glows, then cools down
--   search_pulse   the match you land on (/, ?, n, N, *, #) pulses
--   save_scan      a green scan line runs down the window on :w
-- text_decode and title_shimmer live in ui/float.lua (title_fx), clock_blink
-- in ui/statusline.lua.
local M = {}

local api = vim.api

local function animate()
	return require("mivn.ui.animate")
end

-- ─── Scan line ──────────────────────────────────────────────────────────────
-- A bright line with a two-line tail runs from the top of the window's view
-- to its bottom at a constant speed (≈ 90 lines a second, 220–650 ms).

local scan_ns = api.nvim_create_namespace("mivn_motion_scan")
local scans = {} -- buf → animation

function M.scan(win, prefix)
	if not api.nvim_win_is_valid(win) then
		return
	end
	local buf = api.nvim_win_get_buf(win)
	if scans[buf] then
		scans[buf]:stop()
	end
	local top = vim.fn.line("w0", win)
	local bottom = vim.fn.line("w$", win)
	local count = bottom - top + 1
	if count < 2 then
		return
	end
	local marks = {}
	local function clear()
		if api.nvim_buf_is_valid(buf) then
			api.nvim_buf_clear_namespace(buf, scan_ns, 0, -1)
		end
	end
	local duration = math.min(math.max(count * 11, 220), 650)
	local handle = animate().run(duration, function(p)
		if not api.nvim_buf_is_valid(buf) then
			error("gone")
		end
		local head = top + math.floor(p * (count + 2))
		local last = api.nvim_buf_line_count(buf)
		for step = 1, 3 do -- 1 = the bright line, 2-3 = its tail
			local line = head - step + 1
			if line >= top and line <= bottom and line <= last then
				marks[step] = api.nvim_buf_set_extmark(buf, scan_ns, line - 1, 0, {
					id = marks[step], line_hl_group = prefix .. step, priority = 45,
				})
			elseif marks[step] then
				api.nvim_buf_del_extmark(buf, scan_ns, marks[step])
				marks[step] = nil
			end
		end
	end, function()
		clear()
		scans[buf] = nil
	end, animate().ease.linear)
	-- Stopped early (a new scan of this buffer): leave nothing behind.
	local stop = handle.stop
	rawset(handle, "stop", function(self)
		stop(self)
		clear()
		scans[buf] = nil
	end)
	scans[buf] = handle
end

-- ─── Window close ───────────────────────────────────────────────────────────
-- An empty copy of the closed window's frame folds to its middle line: fast
-- at first, then settling (~140 ms), and is gone the moment it is flat. It is
-- opened during the close itself (WinClosed), so the screen never shows a
-- blank frame in between, and the real window is already gone: nothing waits.

function M.ghost(config, winhighlight)
	if not animate().on("window_close") or vim.v.exiting ~= vim.NIL or config.relative ~= "editor"
		or not config.height or config.height < 3 then
		return
	end
	local row = type(config.row) == "table" and config.row[false] or config.row
	local col = type(config.col) == "table" and config.col[false] or config.col
	if type(row) ~= "number" or type(col) ~= "number" then
		return
	end
	local buf = api.nvim_create_buf(false, true)
	vim.bo[buf].bufhidden = "wipe"
	local ok, win = pcall(api.nvim_open_win, buf, false, {
		relative = "editor", row = row, col = col, width = config.width, height = config.height,
		style = "minimal", border = config.border, focusable = false, noautocmd = true,
		zindex = config.zindex or 50,
		-- The title stays on the folding frame: no sudden change at the close.
		title = config.title, title_pos = config.title and (config.title_pos or "center") or nil,
	})
	if not ok then
		pcall(api.nvim_buf_delete, buf, { force = true })
		return
	end
	vim.wo[win].winhighlight = winhighlight
	local height, middle = config.height, row + config.height / 2
	local function close()
		if api.nvim_win_is_valid(win) then
			pcall(api.nvim_win_close, win, true)
		end
	end
	animate().run(math.max(animate().duration() * 0.8, 110), function(p)
		if not api.nvim_win_is_valid(win) then
			error("gone")
		end
		local h = math.floor(height * (1 - p) + 0.5)
		if h < 1 then
			return close()
		end
		api.nvim_win_set_config(win, { relative = "editor", row = math.floor(middle - h / 2), col = col, height = h })
	end, close, animate().ease.out)
	vim.defer_fn(close, 600) -- never leave a frame behind
end

-- Called by ui/float.lua for each MIVN window it opens.
function M.watch_close(win)
	api.nvim_create_autocmd("WinClosed", {
		pattern = tostring(win),
		once = true,
		callback = function()
			local ok, config = pcall(api.nvim_win_get_config, win)
			if ok then
				local highlight = vim.wo[win].winhighlight
				-- At once, not scheduled: the close and the frame share one redraw.
				if not pcall(M.ghost, config, highlight) then
					vim.schedule(function() pcall(M.ghost, config, highlight) end)
				end
			end
		end,
	})
end

-- ─── Focus sweep ────────────────────────────────────────────────────────────
-- Moving from one file window to another: a soft band of light runs along the
-- cursor line's text at a constant speed. Not when you come back from a popup,
-- a panel or a terminal (that is not "going somewhere").

local sweep_ns = api.nvim_create_namespace("mivn_motion_sweep")
local sweep, sweep_buf
local left_file_window = false

local function focus_sweep()
	local win = api.nvim_get_current_win()
	local from_file = left_file_window
	left_file_window = false
	if not from_file or not animate().on("focus_sweep") or not require("mivn.ui.visuals").is_file_window(win) then
		return
	end
	local buf = api.nvim_get_current_buf()
	local row = api.nvim_win_get_cursor(win)[1] - 1
	local line = api.nvim_buf_get_lines(buf, row, row + 1, false)[1] or ""
	local first = line:find("%S")
	if not first or #line > 400 then
		return
	end
	if sweep then
		sweep:stop()
		pcall(api.nvim_buf_clear_namespace, sweep_buf, sweep_ns, 0, -1)
	end
	sweep_buf = buf
	local from, to = first - 1, #line
	local BAND = 8 -- bytes: 2 dim + 4 bright + 2 dim
	local duration = math.min(math.max((to - from + BAND) * 6, 200), 520)
	local marks = {}
	sweep = animate().run(duration, function(p)
		if not api.nvim_buf_is_valid(buf) then
			error("gone")
		end
		local current = api.nvim_buf_get_lines(buf, row, row + 1, false)[1] or ""
		local head = from + math.floor(p * (to - from + BAND))
		local parts = { { head - BAND, head - 6, 1 }, { head - 6, head - 2, 3 }, { head - 2, head, 2 } }
		for index, part in ipairs(parts) do
			local s, e = math.max(part[1], from), math.min(part[2], #current)
			if e > s then
				marks[index] = api.nvim_buf_set_extmark(buf, sweep_ns, row, s, {
					id = marks[index], end_col = e, hl_group = "MivnSweep" .. part[3], priority = 60,
				})
			elseif marks[index] then
				api.nvim_buf_del_extmark(buf, sweep_ns, marks[index])
				marks[index] = nil
			end
		end
	end, function()
		pcall(api.nvim_buf_clear_namespace, buf, sweep_ns, 0, -1)
	end, animate().ease.linear)
end

-- ─── Typing glow ────────────────────────────────────────────────────────────
-- Each typed character lights up and cools down (≈ 1.7 × duration, 300 ms by default). Only characters
-- you type (not Backspace, not completion, not pastes).

local glow_ns = api.nvim_create_namespace("mivn_motion_glow")
local glows = {} -- { buf, id, born }
local glow_loop
-- Characters typed since the last change: one or two = a key you pressed (two: an
-- auto-pair like "()"); more = an insertion (<C-a>, a long mapping): no glow then.
-- Pastes (nvim_paste) type nothing; <C-r> (a register) is flagged by its key.
local typed = 0
local from_register = false
local STEPS = 6
local function life() -- ≈ 300 ms with the default duration (180 ms)
	return math.max(animate().duration() * 1.7, 120)
end

local function glow_step()
	local now = vim.uv.now()
	local LIFE = life()
	local alive = {}
	for _, glow in ipairs(glows) do
		local age = (now - glow.born) / LIFE
		local mark = api.nvim_buf_is_valid(glow.buf)
			and api.nvim_buf_get_extmark_by_id(glow.buf, glow_ns, glow.id, { details = true })
		if age >= 1 or not mark or not mark[1] or not mark[3].end_col then
			pcall(api.nvim_buf_del_extmark, glow.buf, glow_ns, glow.id)
		else
			local step = math.min(math.floor(age * STEPS) + 1, STEPS)
			if step ~= glow.step then
				glow.step = step
				pcall(api.nvim_buf_set_extmark, glow.buf, glow_ns, mark[1], mark[2], {
					id = glow.id, end_row = mark[3].end_row, end_col = mark[3].end_col,
					hl_group = "MivnYankFade" .. step, priority = 70,
				})
			end
			alive[#alive + 1] = glow
		end
	end
	glows = alive
	if #glows == 0 then
		glow_loop = nil
		return false
	end
end

local function typing_glow()
	local count, register = typed, from_register
	typed, from_register = 0, false
	if count == 0 or count > 2 or register then
		return
	end
	if not animate().on("typing_glow") or vim.bo.buftype ~= "" or vim.fn.pumvisible() == 1 then
		return
	end
	local buf = api.nvim_get_current_buf()
	local row, col = unpack(api.nvim_win_get_cursor(0))
	if col == 0 then
		return
	end
	local line = api.nvim_get_current_line()
	local start = col + vim.str_utf_start(line, col)
	if start < 1 or line:sub(start, col):match("^%s$") then
		return
	end
	local ok, id = pcall(api.nvim_buf_set_extmark, buf, glow_ns, row - 1, start - 1, {
		end_col = col, hl_group = "MivnYankFade1", priority = 70,
	})
	if not ok then
		return
	end
	glows[#glows + 1] = { buf = buf, id = id, born = vim.uv.now(), step = 1 }
	if #glows > 24 then
		local oldest = table.remove(glows, 1)
		pcall(api.nvim_buf_del_extmark, oldest.buf, glow_ns, oldest.id)
	end
	-- `stopped` without our reset: the step failed once (animate.loop stops it).
	if not glow_loop or glow_loop.stopped then
		glow_loop = animate().loop(40, glow_step)
	end
end

local function clear_glows()
	for _, glow in ipairs(glows) do
		pcall(api.nvim_buf_del_extmark, glow.buf, glow_ns, glow.id)
	end
	glows = {}
end

-- ─── Search pulse ───────────────────────────────────────────────────────────
-- After /, ?, n, N, * or #, the match under the cursor pulses twice.

local pulse_ns = api.nvim_create_namespace("mivn_motion_pulse")
local pulse_pending = false
local pulse
local search_keys = { n = true, N = true, ["*"] = true, ["#"] = true }

local function search_pulse()
	if not pulse_pending then
		return
	end
	pulse_pending = false
	if not animate().on("search_pulse") or api.nvim_get_mode().mode ~= "n" then
		return
	end
	local pattern = vim.fn.getreg("/")
	if pattern == "" then
		return
	end
	local buf = api.nvim_get_current_buf()
	local row, col = unpack(api.nvim_win_get_cursor(0))
	local ok, found = pcall(vim.fn.matchstrpos, api.nvim_get_current_line(), pattern, col)
	if not ok or found[2] ~= col or found[3] <= col then
		return
	end
	if pulse then
		pulse:stop()
	end
	api.nvim_buf_clear_namespace(buf, pulse_ns, 0, -1)
	local mark
	pulse = animate().run(math.max(animate().duration() * 3, 420), function(p)
		if not api.nvim_buf_is_valid(buf) then
			error("gone")
		end
		-- Two beats that fade, from and back to the match's own color: brighter →
		-- base → a little brighter → base.
		local wave = (1 - math.cos(p * 4 * math.pi)) / 2 * (1 - p)
		local step = math.min(math.floor(wave * 8 + 0.5), 6)
		if step == 0 then
			if mark then
				api.nvim_buf_del_extmark(buf, pulse_ns, mark)
				mark = nil
			end
			return
		end
		mark = api.nvim_buf_set_extmark(buf, pulse_ns, row - 1, col, {
			id = mark, end_col = found[3], hl_group = "MivnPulse" .. step, priority = 200,
		})
	end, function()
		pcall(api.nvim_buf_clear_namespace, buf, pulse_ns, 0, -1)
	end, animate().ease.linear)
end

-- ─── Setup ──────────────────────────────────────────────────────────────────

function M.setup(group)
	local visuals = require("mivn.ui.visuals")
	api.nvim_create_autocmd("WinLeave", {
		group = group,
		callback = function()
			left_file_window = visuals.is_file_window(api.nvim_get_current_win())
		end,
	})
	api.nvim_create_autocmd("WinEnter", { group = group, callback = function() vim.schedule(focus_sweep) end })
	api.nvim_create_autocmd("InsertCharPre", { group = group, callback = function() typed = typed + 1 end })
	api.nvim_create_autocmd("TextChangedI", { group = group, callback = typing_glow })
	api.nvim_create_autocmd("TextChangedP", { group = group, callback = function() typed = 0 end })
	api.nvim_create_autocmd("InsertLeave", { group = group, callback = function()
		typed, from_register = 0, false
		clear_glows()
	end })
	api.nvim_create_autocmd("CursorMoved", { group = group, callback = search_pulse })
	api.nvim_create_autocmd("CmdlineLeave", {
		group = group,
		callback = function()
			local kind = vim.fn.getcmdtype()
			if (kind == "/" or kind == "?") and not vim.v.event.abort then
				pulse_pending = true
			end
		end,
	})
	vim.on_key(function(_, key)
		if key == "" then
			return
		end
		local mode = api.nvim_get_mode().mode
		if search_keys[key] and mode == "n" then
			pulse_pending = true
		elseif key == "\18" and mode:sub(1, 1) == "i" then
			from_register = true -- <C-r>: the register's text is inserted, not typed
		end
	end, api.nvim_create_namespace("mivn_motion_keys"))
	api.nvim_create_autocmd("BufWritePost", {
		group = group,
		callback = function(event)
			local win = api.nvim_get_current_win()
			if animate().on("save_scan") and not vim.b[event.buf].mivn_autosaving and api.nvim_win_get_buf(win) == event.buf
				and visuals.is_file_window(win) then
				M.scan(win, "MivnScanSave")
			end
		end,
	})
end

return M
