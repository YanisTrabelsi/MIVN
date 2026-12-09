-- Building blocks shared by every MIVN floating window (settings panel, leaderboard,
-- dialogs, debug legend, update prompt) and by plugin footers (Oil, ToggleTerm):
-- one border, one title pill, one footer style, one set of colors.
local M = {}

-- Colors of a MIVN window (groups from theme.lua). `prefix` picks the family,
-- e.g. "MivnPanel" or "MivnLeaderboard".
function M.winhighlight(prefix)
	prefix = prefix or "MivnPanel"
	return ("NormalFloat:%sNormal,FloatBorder:%sBorder,FloatTitle:%sTitle,FloatFooter:%sBorder"):format(prefix, prefix, prefix, prefix)
end

-- Footer key hints: { { "j/k", "move" }, { "q", "close" } } → title/footer chunks,
-- each key as a pill followed by its label (the dashboard's hint line).
-- With `max_width`, hints that would not fit are dropped.
function M.hints(items, max_width, prefix)
	prefix = prefix or "MivnPanel"
	local chunks, used = {}, 2
	for _, item in ipairs(items) do
		local cost = vim.fn.strdisplaywidth(item[1]) + vim.fn.strdisplaywidth(item[2]) + 5
		if max_width and used + cost > max_width - 2 then
			break
		end
		used = used + cost
		vim.list_extend(chunks, { { " " .. item[1] .. " ", prefix .. "Key" }, { " " .. item[2] .. "  ", prefix .. "Muted" } })
	end
	return chunks
end

-- Two-tone title, like the dashboard panels: "MIVN · Settings" → brand chip
-- " MIVN " followed by " Settings " in the title color. Titles without "·" stay plain.
function M.title(text, prefix)
	prefix = prefix or "MivnPanel"
	text = vim.trim(text)
	local brand, name = text:match("^(.-)%s*·%s*(.+)$")
	if brand and not require("mivn.settings").current().visuals.title_brand then
		text = name -- visuals.title_brand off: the name alone
		brand = nil
	end
	if not brand or brand == "" then
		return { { " " .. text .. " ", prefix .. "Title" } }
	end
	return { { " " .. brand .. " ", prefix .. "Brand" }, { " " .. name .. " ", prefix .. "Title" } }
end

-- Position of a `width` × `height` window centered in the editor.
function M.center(width, height)
	local lines = vim.o.lines - vim.o.cmdheight - 1
	return {
		relative = "editor",
		width = width,
		height = height,
		row = math.max(math.floor((lines - height) / 2) - 1, 0),
		col = math.max(math.floor((vim.o.columns - width) / 2), 0),
	}
end

-- A scratch buffer for a MIVN window.
function M.buffer(filetype)
	local buf = vim.api.nvim_create_buf(false, true)
	vim.bo[buf].bufhidden = "wipe"
	if filetype then
		vim.bo[buf].filetype = filetype
	end
	return buf
end

-- Opens `buf` in a MIVN window.
--   layout     relative/row/col/width/height (default: centered, see `width`/`height`)
--   title      text shown in the title pill
--   footer     key hints, as for M.hints()
--   enter      focus the window (default true)
--   prefix     color family (default "MivnPanel")
--   border_hl  border color group (default <prefix>Border)
--   any other nvim_open_win option (zindex, focusable…)
function M.open(buf, opts)
	opts = vim.deepcopy(opts or {})
	local prefix = opts.prefix or "MivnPanel"
	local layout = opts.layout or M.center(opts.width or 60, opts.height or 10)
	local config = vim.tbl_extend("force", layout, {
		style = "minimal",
		border = require("mivn.ui.style").border(),
		zindex = opts.zindex or 50,
		focusable = opts.focusable,
	})
	if opts.title then
		config.title = M.title(opts.title, prefix)
		config.title_pos = "center"
	end
	if opts.footer then
		config.footer = M.hints(opts.footer, layout.width, prefix)
		config.footer_pos = "center"
	end
	local win = vim.api.nvim_open_win(buf, opts.enter ~= false, config)
	local highlight = M.winhighlight(prefix)
	if opts.border_hl then
		highlight = highlight:gsub("FloatBorder:[%w]+", "FloatBorder:" .. opts.border_hl)
	end
	vim.wo[win].winhighlight = highlight
	vim.wo[win].wrap = false
	vim.wo[win].cursorline = false
	if opts.animate ~= false then
		M.motion(win, layout)
	end
	return win
end

-- ─── Motion (animations.* in user_config.lua) ──────────────────────────────
-- See the UX rules at the top of ui/animate.lua.

-- Every effect of a MIVN window, started once its content is written (callers
-- fill the buffer right after open()).
function M.motion(win, layout)
	local animate = require("mivn.ui.animate")
	local motion = require("mivn.ui.visuals.motion")
	M.animate_open(win, layout)
	-- The title is set at open: decode it now, so it never shows in clear first.
	M.title_fx(win)
	vim.schedule(function()
		if not vim.api.nvim_win_is_valid(win) then
			return
		end
		M.comet(win)
		-- The scan starts when the window has reached its size.
		local settled = (animate.on() and M.open_kind() ~= "off") and animate.duration() or 0
		vim.defer_fn(function()
			if vim.api.nvim_win_is_valid(win) and animate.on("scanline") then
				motion.scan(win, "MivnScan")
			end
		end, settled)
	end)
	motion.watch_close(win)
end

-- The opening transition in use: "fade" falls back to "grow" over
-- transparent popups (see animate.can_fade).
function M.open_kind(force_kind)
	local animate = require("mivn.ui.animate")
	local kind = force_kind or require("mivn.settings").current().animations.window_open
	if (kind == "fade" or kind == "slide") and not animate.can_fade() then
		kind = kind == "fade" and "grow" or "slide_plain"
	end
	return kind
end

-- Opening transition (animations.window_open) of MIVN windows and of the
-- which-key popup:
--   grow   unfolds around its middle, from 55 % of its height (35 % for
--          small windows, so they too visibly unfold) to full size
--   fade   appears from transparent (opaque popups only, else grow)
--   slide  rises four rows into place (fading in when popups are opaque)
-- The first frame is applied at once (no flash of the full window), the text
-- never scrolls inside the window while it opens, and if the window's owner
-- sets a new size meanwhile (a panel fitting its content, which-key redrawing
-- its popup) it calls M.opening[win](new_layout): the animation carries on
-- toward the new size instead of jumping.
-- `force_kind` and `duration` override the settings; `on_place(height, row)`
-- runs after each step (to move windows attached to this one).
M.opening = {}

function M.animate_open(win, layout, force_kind, duration, on_place)
	local animate = require("mivn.ui.animate")
	if not animate.on() then
		return
	end
	local kind = M.open_kind(force_kind)
	if kind == "off" then
		return
	end
	if (layout.relative == "cursor" or layout.relative == "mouse") and kind ~= "fade" then
		return -- attached to the cursor: moving it would look like lag
	end
	local target = vim.deepcopy(layout)
	local topline = vim.api.nvim_win_call(win, vim.fn.winsaveview).topline
	local final_blend = vim.wo[win].winblend
	local placed
	local progress = 0
	local function place(height, row)
		local config = { relative = target.relative or "editor", row = row, col = target.col, width = target.width, height = height }
		if config.relative == "win" then
			config.win = target.win
		end
		vim.api.nvim_win_set_config(win, config)
		placed = { height = height, width = target.width }
		vim.api.nvim_win_call(win, function()
			if vim.fn.line("w0") ~= topline then
				local cursor = vim.api.nvim_win_get_cursor(0)
				vim.fn.winrestview({ topline = topline, lnum = cursor[1], col = cursor[2] })
			end
		end)
		if on_place then
			pcall(on_place, height, row)
		end
	end
	local function apply(t)
		progress = t
		if kind == "grow" then
			local start = target.height <= 12 and 0.35 or 0.55
			local height = math.max(math.floor(target.height * (start + (1 - start) * t) + 0.5), 1)
			place(height, target.row + math.floor((target.height - height) / 2))
		elseif kind == "fade" then
			vim.wo[win].winblend = math.floor(100 - (100 - final_blend) * t)
		else -- slide, slide_plain
			place(target.height, target.row + math.floor(4 * (1 - t) + 0.5))
			if kind == "slide" then
				vim.wo[win].winblend = math.floor(60 - (60 - final_blend) * t)
			end
		end
	end
	local function finish()
		M.opening[win] = nil
		if vim.api.nvim_win_is_valid(win) then
			if kind ~= "fade" then
				place(target.height, target.row)
			end
			vim.wo[win].winblend = final_blend
		end
	end
	-- The owner's new geometry becomes the target; the current step is redrawn
	-- toward it at once.
	M.opening[win] = function(new)
		for _, key in ipairs({ "relative", "win", "row", "col", "width", "height" }) do
			if new[key] ~= nil then
				target[key] = new[key]
			end
		end
		if vim.api.nvim_win_is_valid(win) then
			pcall(apply, progress)
		end
	end
	apply(0) -- before the first redraw
	animate.run(duration or animate.duration(), function(t)
		if not vim.api.nvim_win_is_valid(win) then
			M.opening[win] = nil
			error("closed")
		end
		local current = vim.api.nvim_win_get_config(win)
		if placed and (current.height ~= placed.height or current.width ~= placed.width) then
			-- Resized behind our back (not through M.opening): leave it alone.
			M.opening[win] = nil
			vim.wo[win].winblend = final_blend
			error("resized")
		end
		apply(t)
	end, finish)
end

-- Title effects (animations.text_decode, animations.title_shimmer), one loop
-- per window for both, on whatever title the window has: MIVN titles and
-- titles that their owner sets and changes (Oil's folder, which-key's keys).
--   decode   when the title appears, its letters scramble then lock in place
--            from left to right (~2 × duration); with opts.decode_on_change,
--            again each time the owner changes the title
--   shimmer  then, every few seconds, a band of light sweeps across it
--            (not with opts.shimmer = false: the title settles and stays)
-- The "MIVN" chip (groups ending in "Brand") stays still. Only the title moves:
-- the window's text is never hidden.
local GLYPHS = vim.split("01<>/\\|=+*#%$&@?!:;{}[]~^", "")

function M.title_fx(win, opts)
	opts = opts or {}
	local animate = require("mivn.ui.animate")
	if not (animate.on("text_decode") or animate.on("title_shimmer")) then
		return
	end
	local function text_of(chunks)
		local parts = {}
		for _, chunk in ipairs(chunks or {}) do
			parts[#parts + 1] = chunk[1] or ""
		end
		return table.concat(parts)
	end
	-- source: the owner's title, as a list of { char, group, fixed }
	local source, source_text, shown_text, shown_key
	local decode_from -- elapsed ms at which the current decode started
	local PERIOD, SWEEP = 5000, 1000
	local DECODE = math.max(animate.duration() * 2, 240)
	local scramble, scramble_at = {}, -math.huge -- scrambled from the very first frame
	local function step(elapsed)
		if not vim.api.nvim_win_is_valid(win) then
			return false
		end
		local config = vim.api.nvim_win_get_config(win)
		local title = type(config.title) == "table" and config.title or nil
		local text = text_of(title)
		if not title or text == "" then
			source = nil
			return
		end
		if not source or (text ~= source_text and text ~= shown_text) then
			-- First frame, or the owner set a new title.
			local first = source == nil
			source, source_text = {}, text
			for _, chunk in ipairs(title) do
				local group = type(chunk[2]) == "table" and chunk[2][#chunk[2]] or chunk[2]
				local fixed = type(group) == "string" and group:match("Brand$") ~= nil
				for _, char in ipairs(vim.fn.split(chunk[1] or "", [[\zs]])) do
					source[#source + 1] = { char, group, fixed }
				end
			end
			if animate.on("text_decode") and (first or opts.decode_on_change) then
				decode_from = elapsed
			end
		end
		local decoding = decode_from and elapsed - decode_from < DECODE
		if not decoding then
			decode_from = nil
		end
		local phase = (elapsed - (DECODE + 600)) % PERIOD
		-- No sweep over a title that is decoding (a new Oil folder): one effect at a time.
		local head = not decoding and opts.shimmer ~= false and animate.on("title_shimmer") and elapsed > DECODE + 600 and phase < SWEEP
			and (phase / SWEEP * (#source + 6) - 3) or nil
		if not decoding and not head and shown_text == source_text and shown_key == "still" then
			if opts.shimmer == false then
				return false -- opening only: the title is settled, stop here
			end
			return -- nothing moves: no work between two sweeps
		end
		-- Scrambled letters change every 60 ms (not every frame: readable flicker).
		if decoding and elapsed - scramble_at >= 60 then
			scramble_at = elapsed
			for index = 1, #source do
				scramble[index] = GLYPHS[math.random(#GLYPHS)]
			end
		end
		local locked = decoding and math.floor((elapsed - decode_from) / DECODE * (#source + 4)) - 2 or math.huge
		local chunks = {}
		for index, entry in ipairs(source) do
			local char, group = entry[1], entry[2]
			if not entry[3] then
				if index > locked and char ~= " " and vim.fn.strdisplaywidth(char) == 1 then
					char, group = scramble[index] or char, "MivnDecode"
				elseif head then
					local distance = math.abs(index - head)
					if distance < 3 then
						group = distance < 1 and "MivnShimmer3" or distance < 2 and "MivnShimmer2" or "MivnShimmer1"
					end
				end
			end
			local previous = chunks[#chunks]
			if previous and previous[2] == group then
				previous[1] = previous[1] .. char
			else
				chunks[#chunks + 1] = { char, group }
			end
		end
		local key = (decoding or head) and vim.inspect(chunks) or "still"
		if key ~= shown_key then
			shown_key, shown_text = key, text_of(chunks)
			pcall(vim.api.nvim_win_set_config, win, { title = chunks, title_pos = config.title_pos or "center" })
		end
		if not animate.on("text_decode") and not animate.on("title_shimmer") then
			return false
		end
	end
	-- The first step now, before the next redraw: a decoding title never shows
	-- its plain text first. Then on the shared clock.
	local started = vim.uv.hrtime()
	if step(0) ~= false then
		local watcher
		animate.loop(30, function(elapsed)
			local result = step(elapsed)
			if result == false and watcher then
				pcall(vim.api.nvim_del_autocmd, watcher)
				watcher = nil
			end
			return result
		end)
		if opts.decode_on_change then
			-- The owner changes the title on BufWinEnter (Oil, a new folder): take the
			-- change at once, so the new title never shows plain until the next frame.
			-- Removed with the window or once the effects stop (step returns false).
			watcher = vim.api.nvim_create_autocmd("BufWinEnter", {
				group = vim.api.nvim_create_augroup("MivnTitleFx", { clear = false }),
				callback = function()
					if not vim.api.nvim_win_is_valid(win) then
						return true
					end
					if vim.api.nvim_get_current_win() == win then
						return step((vim.uv.hrtime() - started) / 1e6) == false
					end
				end,
			})
		end
	end
end

-- A light running along the horizontal rules (lines made of ─) of the window,
-- like the dashboard's separator (animations.panel_comet). The rules are
-- looked up again only when the text changes; one extmark per cell, reused.
local comet_ns = vim.api.nvim_create_namespace("mivn_float_comet")

function M.comet(win)
	local animate = require("mivn.ui.animate")
	if not animate.on("panel_comet") then
		return
	end
	local TAIL, SPEED = 12, 0.045 -- cells per ms: same speed on every rule
	local rules, tick
	local function find_rules(buf)
		rules = {}
		for row, line in ipairs(vim.api.nvim_buf_get_lines(buf, 0, -1, false)) do
			local first = line:find("─", 1, true)
			if first and line:match("^%s*[─]+%s*$") then
				rules[#rules + 1] = { row = row - 1, first = first - 1, count = vim.fn.strchars(vim.trim(line)) }
			end
		end
	end
	animate.loop(30, function(elapsed)
		if not vim.api.nvim_win_is_valid(win) then
			return false
		end
		local buf = vim.api.nvim_win_get_buf(win)
		if not animate.on("panel_comet") then
			vim.api.nvim_buf_clear_namespace(buf, comet_ns, 0, -1)
			return false
		end
		if vim.b[buf].changedtick ~= tick then
			tick = vim.b[buf].changedtick
			find_rules(buf)
		end
		vim.api.nvim_buf_clear_namespace(buf, comet_ns, 0, -1)
		for _, rule in ipairs(rules) do
			local travel = rule.count + TAIL
			local head = math.floor(elapsed * SPEED % (travel * 2.2)) -- runs, then rests
			for offset = 0, TAIL - 1 do
				local cell = head - offset
				if cell >= 0 and cell < rule.count then
					local col = rule.first + cell * 3
					vim.api.nvim_buf_set_extmark(buf, comet_ns, rule.row, col, {
						end_col = col + 3, hl_group = "DashboardComet" .. math.max(4 - math.floor(offset / (TAIL / 4)), 1), priority = 250,
					})
				end
			end
		end
	end)
end

function M.close(...)
	for index = 1, select("#", ...) do
		local win = select(index, ...)
		if win and vim.api.nvim_win_is_valid(win) then
			pcall(vim.api.nvim_win_close, win, true)
		end
	end
end

-- Deletes buffers that may already be gone.
function M.wipe(...)
	for index = 1, select("#", ...) do
		local buf = select(index, ...)
		if buf and vim.api.nvim_buf_is_valid(buf) then
			pcall(vim.api.nvim_buf_delete, buf, { force = true })
		end
	end
end

return M
