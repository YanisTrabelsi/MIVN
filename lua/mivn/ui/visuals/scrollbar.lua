-- Scrollbar (visuals.scrollbar): a one-column floating window on the right edge of
-- the current file window, shown while you scroll and hidden 1.5 s later. The
-- thumb shows the visible part of the file; errors / warnings are marked at their
-- position. Never shown when the whole file fits.
local M = {}

local api = vim.api
local ns = api.nvim_create_namespace("mivn_scrollbar")
local state = { win = nil, buf = nil }
local pending = false
local hide_timer
local HIDE_MS = 1500

local severity_groups = {
	[vim.diagnostic.severity.ERROR] = "MivnScrollbarError",
	[vim.diagnostic.severity.WARN] = "MivnScrollbarWarn",
	[vim.diagnostic.severity.INFO] = "MivnScrollbarInfo",
	[vim.diagnostic.severity.HINT] = "MivnScrollbarHint",
}

local function hide()
	if state.win and api.nvim_win_is_valid(state.win) then
		pcall(api.nvim_win_close, state.win, true)
	end
	state.win = nil
end

local function draw()
	pending = false
	local target = api.nvim_get_current_win()
	local visuals = require("mivn.settings").current().visuals
	if not visuals.scrollbar or not require("mivn.ui.visuals").is_file_window(target) then
		return hide()
	end
	local buf = api.nvim_win_get_buf(target)
	local height, width = api.nvim_win_get_height(target), api.nvim_win_get_width(target)
	local total = api.nvim_buf_line_count(buf)
	if total <= height or height < 3 or width < 10 then
		return hide()
	end

	if not (state.buf and api.nvim_buf_is_valid(state.buf)) then
		state.buf = api.nvim_create_buf(false, true)
		vim.bo[state.buf].bufhidden = "hide"
	end
	-- relative = "win" counts the window bar as row 0.
	local top_row = vim.wo[target].winbar ~= "" and 1 or 0
	local config = { relative = "win", win = target, row = top_row, col = width - 1, width = 1, height = height,
		focusable = false, style = "minimal", zindex = 40, noautocmd = true }
	if state.win and api.nvim_win_is_valid(state.win) then
		api.nvim_win_set_config(state.win, config)
	else
		state.win = api.nvim_open_win(state.buf, false, config)
		vim.wo[state.win].winhighlight = "Normal:MivnScrollbarTrack,NormalFloat:MivnScrollbarTrack"
		vim.wo[state.win].winblend = 0
	end

	-- Thumb: rows covering the visible lines.
	local top = vim.fn.line("w0", target)
	local bottom = vim.fn.line("w$", target)
	local first = math.floor((top - 1) / total * height)
	local size = math.max(math.ceil((bottom - top + 1) / total * height), 1)
	first = math.min(first, height - size)
	local lines, groups = {}, {}
	for row = 0, height - 1 do
		local thumb = row >= first and row < first + size
		lines[row + 1] = thumb and "▐" or " "
		groups[row + 1] = thumb and "MivnScrollbarThumb" or "MivnScrollbarTrack"
	end
	-- Diagnostics: the most severe one wins its row.
	local best = {}
	for _, diagnostic in ipairs(vim.diagnostic.get(buf)) do
		local row = math.min(math.floor(diagnostic.lnum / total * height), height - 1)
		if not best[row] or diagnostic.severity < best[row] then
			best[row] = diagnostic.severity
		end
	end
	for row, severity in pairs(best) do
		lines[row + 1] = "━"
		groups[row + 1] = severity_groups[severity] or "MivnScrollbarHint"
	end

	api.nvim_buf_set_lines(state.buf, 0, -1, false, lines)
	api.nvim_buf_clear_namespace(state.buf, ns, 0, -1)
	for row, group in ipairs(groups) do
		api.nvim_buf_set_extmark(state.buf, ns, row - 1, 0, { end_col = #lines[row], hl_group = group })
	end
end

-- Redraws while shown (at most once per event loop turn).
function M.update()
	if state.win and api.nvim_win_is_valid(state.win) and not pending then
		pending = true
		vim.schedule(draw)
	end
end

-- Shows the scrollbar, then hides it once scrolling stops.
local function on_scroll()
	if not require("mivn.settings").current().visuals.scrollbar then
		return hide()
	end
	if not pending then
		pending = true
		vim.schedule(draw)
	end
	hide_timer = hide_timer or assert(vim.uv.new_timer())
	hide_timer:stop()
	hide_timer:start(HIDE_MS, 0, vim.schedule_wrap(hide))
end

function M.setup(group)
	api.nvim_create_autocmd("WinScrolled", { group = group, callback = on_scroll })
	api.nvim_create_autocmd({ "WinResized", "VimResized", "TextChanged", "DiagnosticChanged" }, { group = group, callback = M.update })
	api.nvim_create_autocmd({ "WinEnter", "BufWinEnter", "WinLeave" }, { group = group, callback = hide })
end

return M
