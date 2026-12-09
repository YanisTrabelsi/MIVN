-- Plugin windows get MIVN's motion, each plugin behind an
-- `animations.plugin_<name>` switch (settings → Animations), on top of the
-- master switch and the shared ones (text_decode, title_shimmer, scanline).
--
-- Plugin windows that re-render on resize are never resized: a terminal would
-- reflow its shell at every frame, Lazy / Oil would redraw; the command line
-- stays instant. which-key, Telescope and the floating terminal get an opening
-- transition (the terminal through a copy of its frame: it is never resized);
-- the others only window-local decoration:
--   border glow  the frame lights up and cools down to its color (~400 ms)
--   title        decodes, then shimmers now and then (ui/float.lua title_fx)
--   scan line    runs once down the content (ui/visuals/motion.lua)
--
--   plugin_toggleterm  floating terminal: its frame deploys horizontally from
--                      its center, fast, while the title decodes; it folds
--                      back to it when it closes
--   plugin_oil         floating explorer: glow, title (decodes again on each
--                      folder); every folder listing gets a scan line
--   plugin_which_key   key popup deploys horizontally from its center, fast;
--                      nothing afterwards (hooked in plugins/whichkey.lua: it
--                      opens without events)
--   plugin_telescope   the picker opens from its center: the preview slides out
--                      from behind the search block (never resized)
--   plugin_noice       command line and its menu: a short border glow
--   plugin_lazy        Lazy and Mason windows: glow, title
--   plugin_hlchunk     the current-block frame draws itself (plugins/hlchunk.lua)
local M = {}

local api = vim.api

local function animate()
	return require("mivn.ui.animate")
end

local function on(kind)
	return animate().on("plugin_" .. kind)
end

local kinds = { toggleterm = "toggleterm", oil = "oil", noice = "noice", lazy = "lazy", mason = "lazy" }

-- Decoration of one plugin float. opts: glow_ms, title, decode_on_change, scan.
function M.decorate(win, opts)
	opts = opts or {}
	if not api.nvim_win_is_valid(win) or vim.w[win].mivn_motion then
		return
	end
	vim.w[win].mivn_motion = true
	local delay = 60 -- scan once the terminal / listing has drawn its first lines
	if opts.open then
		-- The opening transition of MIVN windows (animations.window_open).
		local config = api.nvim_win_get_config(win)
		if type(config.row) == "number" and type(config.col) == "number" then
			require("mivn.ui.float").animate_open(win, {
				relative = config.relative, win = config.win, row = config.row, col = config.col,
				width = config.width, height = config.height,
			}, nil, nil, opts.on_place)
			delay = animate().duration() + 20
		end
	end
	animate().glow(win, opts.glow_ms)
	if opts.title ~= false then
		require("mivn.ui.float").title_fx(win, { decode_on_change = opts.decode_on_change, shimmer = opts.shimmer })
	end
	if opts.scan and animate().on("scanline") then
		vim.defer_fn(function()
			if api.nvim_win_is_valid(win) then
				require("mivn.ui.visuals.motion").scan(win, "MivnScan")
			end
		end, delay)
	end
end

local options = {
	oil = { decode_on_change = true },
	lazy = {},
	noice = { title = false, glow_ms = 260 },
}

-- ─── Floating terminal ──────────────────────────────────────────────────────
-- The terminal opens like the which-key popup: its frame deploys horizontally
-- from its center, fast (~170 ms), and folds back to it when the terminal is
-- hidden or closed. A terminal is never resized (the shell would redraw at
-- every step), so an empty copy of its frame (same border, footer and colors)
-- deploys while the real terminal waits hidden at full size, and takes the
-- frame's place on the last step, in the same redraw. Both edges move by the
-- same number of columns at each step (one margin, taken on each side): the
-- frame opens evenly and the centered title and footer never shift. The
-- title decodes ("matrix" letters locking in from left to right, ui/float.lua
-- title_fx) from the first frame: the copy shows the terminal's title as it
-- decodes, and the decode simply goes on once the terminal is shown. The
-- terminal has the focus from the start: what you type reaches the shell,
-- which keeps starting meanwhile. The fold is a copy too: the terminal is
-- already gone.

-- An empty copy of the frame of `config`, placed as `step` (see inset).
local function frame_copy(config, winhighlight, step)
	local buf = api.nvim_create_buf(false, true)
	vim.bo[buf].bufhidden = "wipe"
	local title = step.title ~= "" and step.title or nil
	local footer = step.footer ~= "" and step.footer or nil
	local ok, win = pcall(api.nvim_open_win, buf, false, {
		relative = "editor", row = step.row, col = step.col, width = step.width, height = config.height,
		style = "minimal", border = config.border, focusable = false, noautocmd = true, zindex = config.zindex,
		title = title, title_pos = title and step.title_pos or nil,
		footer = footer, footer_pos = footer and step.footer_pos or nil,
	})
	if not ok then
		pcall(api.nvim_buf_delete, buf, { force = true })
		return
	end
	vim.wo[win].winhighlight = winhighlight
	return win
end

local function close_window(win)
	if win and api.nvim_win_is_valid(win) then
		pcall(api.nvim_win_close, win, true)
	end
end

-- Ease out without a long still tail: the terminal shows as soon as the
-- frame is full, not after steps too small to see.
local function ease_out(t)
	return 1 - (1 - t) ^ 2
end

local function chunks_width(chunks)
	local width = 0
	for _, chunk in ipairs(type(chunks) == "table" and chunks or {}) do
		width = width + vim.fn.strdisplaywidth(chunk[1] or "")
	end
	return width
end

-- The frame of `config` with `margin` columns taken off each side. Its title
-- (`title`, default config.title) and footer show only where they fit: never
-- cut by Neovim ("<…").
local function inset(config, margin, title)
	margin = math.max(math.min(margin, math.floor((config.width - 2) / 2)), 0)
	local width = config.width - 2 * margin
	local step = { relative = "editor", row = config.row, col = config.col + margin, width = width }
	title = title or config.title
	if type(title) == "table" and #title > 0 then
		local fits = chunks_width(title) + 2 <= width
		step.title, step.title_pos = fits and title or "", fits and (config.title_pos or "center") or nil
	end
	if type(config.footer) == "table" and #config.footer > 0 then
		local fits = chunks_width(config.footer) + 2 <= width
		step.footer, step.footer_pos = fits and config.footer or "", fits and (config.footer_pos or "center") or nil
	end
	return step
end

local function fold(config, winhighlight)
	if not animate().on("window_close") or vim.v.exiting ~= vim.NIL then
		return
	end
	local ghost = frame_copy(config, winhighlight, inset(config, 0))
	if not ghost then
		return
	end
	animate().run(math.max(animate().duration() * 0.7, 110), function(p)
		local margin = math.floor(config.width / 2 * p + 0.5)
		if config.width - 2 * margin < 3 or not api.nvim_win_is_valid(ghost) then
			close_window(ghost)
			error("done")
		end
		api.nvim_win_set_config(ghost, inset(config, margin))
	end, function() close_window(ghost) end, ease_out)
	vim.defer_fn(function() close_window(ghost) end, 600) -- never leave a frame behind
end

local function terminal(win)
	local config = api.nvim_win_get_config(win)
	if vim.w[win].mivn_motion or config.relative ~= "editor" or type(config.row) ~= "number"
		or type(config.col) ~= "number" or (config.width or 0) < 8 then
		return
	end
	vim.w[win].mivn_motion = true
	local winhighlight = vim.wo[win].winhighlight
	-- Decodes on the hidden terminal (first step done now); the copy mirrors it.
	require("mivn.ui.float").title_fx(win)
	local title = api.nvim_win_get_config(win).title
	-- Starts at ~12% of the width, wide enough for the whole title.
	local widest = math.max(math.floor((config.width - chunks_width(title) - 4) / 2), 0)
	local function margin_at(p)
		return math.floor(math.min(config.width * 0.44, widest) * (1 - p) + 0.5)
	end
	local ghost, finished = nil, false
	local function finish()
		if not finished then
			finished = true
			if api.nvim_win_is_valid(win) then
				pcall(api.nvim_win_set_config, win, { hide = false })
			end
			close_window(ghost)
		end
	end
	api.nvim_create_autocmd("WinClosed", { pattern = tostring(win), once = true, callback = function()
		local ok, last = pcall(api.nvim_win_get_config, win)
		if not finished then
			finish() -- closed while deploying: the copy just goes
		elseif ok and on("toggleterm") and last.relative == "editor" and type(last.row) == "number" and type(last.col) == "number" then
			-- At once, not scheduled: the close and the frame share one redraw.
			pcall(fold, last, winhighlight)
		end
	end })
	ghost = frame_copy(config, winhighlight, inset(config, margin_at(0), title))
	if not ghost then
		finished = true
		return
	end
	pcall(api.nvim_win_set_config, win, { hide = true })
	animate().run(math.max(animate().duration() * 0.95, 120), function(p)
		if finished or not api.nvim_win_is_valid(win) or not api.nvim_win_is_valid(ghost) then
			finish()
			error("gone")
		end
		local margin = margin_at(p)
		if margin <= 0 then
			return finish() -- full: the terminal takes its place
		end
		api.nvim_win_set_config(ghost, inset(config, margin, api.nvim_win_get_config(win).title))
	end, finish, ease_out)
	vim.defer_fn(finish, 700) -- never leave the terminal hidden
end

-- Decorates `win` as a window of plugin `kind` right away. Plugin specs call
-- it where they finish setting up their window (before the first redraw);
-- the autocmds below are the fallback for the others.
function M.attach(win, kind)
	if on(kind) and api.nvim_win_is_valid(win) then
		if kind == "toggleterm" then
			terminal(win)
		else
			M.decorate(win, options[kind])
		end
	end
end

-- New floating windows of this tab that belong to a known plugin.
local function scan_windows()
	for _, win in ipairs(api.nvim_tabpage_list_wins(0)) do
		if not vim.w[win].mivn_motion and api.nvim_win_get_config(win).relative ~= "" then
			local buf = api.nvim_win_get_buf(win)
			local kind = kinds[vim.bo[buf].filetype]
			-- (toggleterm: attached by its spec before the first redraw; afterwards
			-- the deploy would hide a terminal already shown)
			if kind and kind ~= "toggleterm" and on(kind) then
				-- Mason has no title option: give its window one like Lazy's (init.lua),
				-- so both managers look alike and the title can decode.
				local config = api.nvim_win_get_config(win)
				if vim.bo[buf].filetype == "mason" and not config.title and config.border and config.border ~= "none" then
					pcall(api.nvim_win_set_config, win, { title = " MIVN · Tools ", title_pos = "center" })
				end
				M.decorate(win, options[kind])
			end
		end
	end
end

local pending = false
local function schedule_scan()
	if pending then
		return
	end
	pending = true
	vim.schedule(function()
		pending = false
		scan_windows()
	end)
end

-- ─── which-key ──────────────────────────────────────────────────────────────
-- The popup deploys horizontally from its center to full width, fast
-- (~120 ms, quick start, soft landing). It is wide, so this moves in many
-- small column steps: fluid, unlike a height change on a 7-line popup. The
-- text stays still on screen while the edges open over it (the window is
-- scrolled sideways by as much as its left edge moved), the title stays
-- centered, and the footer ("close · back") deploys with it. Only the first
-- opening animates; keys answer at once throughout. If which-key places the
-- popup again meanwhile (it redraws as you type), its new size becomes the
-- target and the current step is applied again at once: no jump.
--
-- While its popup is open, which-key waits for your key inside getcharstr(),
-- where Neovim does not redraw the screen by itself (which-key redraws only
-- once, 50 ms after each key). Each animation frame therefore flushes the
-- screen itself, the way which-key does; otherwise the steps would stay
-- invisible until something else redraws (seen as a frozen narrow panel,
-- then a jump to full width).

local wk_open -- the deploying popup: { win, target, progress, run }

local function wk_flush()
	if api.nvim__redraw then
		pcall(api.nvim__redraw, { cursor = true, valid = true, flush = true })
	else
		pcall(vim.cmd.redraw)
	end
end

local function wk_leftcol(win, offset)
	pcall(api.nvim_win_call, win, function()
		if vim.fn.winsaveview().leftcol ~= offset then
			vim.fn.winrestview({ leftcol = offset })
		end
	end)
end

-- `flush`: draw the step now (animation frames). Not when which-key itself
-- is placing its windows: it draws them right after, with its new text.
local function wk_apply(state, progress, flush)
	state.progress = progress
	local target, win = state.target, state.win
	if not api.nvim_win_is_valid(win) then
		error("gone")
	end
	-- Same margin on both sides: the edges move together and the centered
	-- title stays still (a width rounded then centered wobbles by one column).
	local offset = math.min(math.floor(target.width * 0.44 * (1 - progress) + 0.5), math.floor((target.width - 2) / 2))
	local width = target.width - 2 * offset
	api.nvim_win_set_config(win, {
		relative = "editor", row = target.row, col = target.col + offset, width = width, height = target.height,
	})
	wk_leftcol(win, offset)
	for _, other in ipairs(api.nvim_tabpage_list_wins(0)) do
		local config = api.nvim_win_get_config(other)
		if config.relative == "win" and config.win == win then -- the footer
			pcall(api.nvim_win_set_config, other, { relative = "win", win = win, row = config.row, col = 0, width = width })
			wk_leftcol(other, offset)
		end
	end
	if flush then
		wk_flush()
	end
end

-- Called by the hook in plugins/whichkey.lua each time which-key places one
-- of its windows, before it draws it (`new`: the window was just created).
function M.which_key(win, new)
	local config = api.nvim_win_get_config(win)
	local state = wk_open
	if config.relative == "win" then
		-- The footer, placed relative to the popup at full width: follow the popup.
		if state and config.win == state.win then
			pcall(wk_apply, state, state.progress)
		end
		return
	end
	if state and state.win == win then
		-- which-key placed the deploying popup again: aim at its new size.
		state.target = { row = config.row, col = config.col, width = config.width, height = config.height }
		pcall(wk_apply, state, state.progress)
		return
	end
	if not new or not on("which_key") or config.relative ~= "editor"
		or type(config.row) ~= "number" or type(config.col) ~= "number" then
		return
	end
	if state then
		state.run:stop()
	end
	state = { win = win, target = { row = config.row, col = config.col, width = config.width, height = config.height } }
	wk_open = state
	wk_apply(state, 0) -- first step now, before which-key draws the popup
	local function done()
		if wk_open == state then
			wk_open = nil
		end
		if api.nvim_win_is_valid(win) then
			pcall(wk_apply, state, 1, true)
		end
	end
	state.run = animate().run(math.max(math.min(animate().duration() * 0.7, 160), 90), function(p)
		wk_apply(state, p, true)
	end, done, animate().ease.out)
end

-- ─── Telescope ──────────────────────────────────────────────────────────────
-- The picker opens from its center, like the which-key popup: the search
-- block (prompt + results) and the preview start slightly overlapped and slide
-- apart into place, the preview coming out from behind the search block,
-- which stays in front the whole time: what you type is never covered.
-- Without a preview, the prompt and the results open apart the same way
-- (vertically when they are stacked). Windows only move, never resize: some
-- pickers lay out their entries from the results width when they draw them,
-- and the prompt keeps its cursor. Moving by cells gives small steps; while
-- Telescope starts its search (it blocks Neovim for a few dozen ms) the
-- shared clock slows the animation instead of letting it jump (animate.run).
-- The first step is placed when the picker sets its filetype, before the
-- first redraw; it lasts ≈ duration_ms. A window that Telescope moves itself
-- meanwhile (resize, preview toggled) is left where Telescope put it.
local function telescope(args)
	if not on("telescope") then
		return
	end
	local kind = require("mivn.settings").current().animations.window_open
	if not animate().on() or kind == "off" then
		return
	end
	local ok, status = pcall(function() return require("telescope.state").get_status(args.buf) end)
	if not ok or type(status) ~= "table" or not status.prompt_win then
		return
	end
	local function group(list)
		local result = {}
		for _, item in ipairs(list) do
			local win = item[1]
			if win and api.nvim_win_is_valid(win) and not vim.w[win].mivn_motion then
				local config = api.nvim_win_get_config(win)
				if config.relative == "editor" and type(config.row) == "number" and type(config.col) == "number" then
					vim.w[win].mivn_motion = true
					result[#result + 1] = {
						win = win, border = item[2], zindex = config.zindex or 50,
						row = config.row, col = config.col, width = config.width, height = config.height,
					}
				end
			end
		end
		return result
	end
	local function box(list)
		local result = { left = math.huge, right = -math.huge, top = math.huge, bottom = -math.huge }
		for _, entry in ipairs(list) do
			result.left, result.right = math.min(result.left, entry.col), math.max(result.right, entry.col + entry.width)
			result.top, result.bottom = math.min(result.top, entry.row), math.max(result.bottom, entry.row + entry.height)
		end
		return result
	end
	local prompt = group({ { status.prompt_win }, { status.prompt_border_win, true } })
	local results = group({ { status.results_win }, { status.results_border_win, true } })
	local front, back, anchor
	if status.preview_win then
		front, back, anchor = vim.list_extend(vim.list_extend({}, prompt), results), group({ { status.preview_win }, { status.preview_border_win, true } }), results
	else
		front, back, anchor = prompt, results, prompt
	end
	if #anchor == 0 or #back == 0 then
		return
	end
	-- Direction: from the search block towards the other one.
	local near, far = box(anchor), box(back)
	local dx, dy = 0, 0
	if far.left >= near.right - 1 then
		dx = 1
	elseif far.right <= near.left + 1 then
		dx = -1
	elseif far.top >= near.bottom - 1 then
		dy = 1
	elseif far.bottom <= near.top + 1 then
		dy = -1
	else
		return -- overlapping layout: nothing sensible to open
	end
	local whole = box(vim.list_extend(vim.list_extend({}, front), back))
	local distance = dx ~= 0 and math.max(math.floor((whole.right - whole.left) * 0.08 + 0.5), 4) or 2
	-- Each block starts `distance` cells towards the other one. A window that
	-- spans both along the motion (the ivy prompt, above results and preview)
	-- stays where it is.
	for _, entry in ipairs(front) do
		local spans = dx ~= 0 and entry.col < far.right - 1 and entry.col + entry.width > far.left + 1
			or dy ~= 0 and entry.row < far.bottom - 1 and entry.row + entry.height > far.top + 1
		entry.dx, entry.dy = spans and 0 or dx * distance, spans and 0 or dy * distance
	end
	for _, entry in ipairs(back) do
		entry.dx, entry.dy = -dx * distance, -dy * distance
	end
	local windows = vim.list_extend(vim.list_extend({}, front), back)
	-- The search block in front while they overlap (its border under its text).
	local top = 0
	for _, entry in ipairs(windows) do
		top = math.max(top, entry.zindex)
	end
	for _, entry in ipairs(front) do
		pcall(api.nvim_win_set_config, entry.win, { zindex = top + (entry.border and 1 or 2) })
	end
	local function place(p)
		local rest = 1 - p
		for _, entry in ipairs(windows) do
			if not entry.left_alone and api.nvim_win_is_valid(entry.win) then
				local config = api.nvim_win_get_config(entry.win)
				if entry.placed and (config.row ~= entry.placed[1] or config.col ~= entry.placed[2]) then
					entry.left_alone = true -- Telescope moved it: its position wins
				else
					local row = entry.row + math.floor(entry.dy * rest + 0.5)
					local col = entry.col + math.floor(entry.dx * rest + 0.5)
					if pcall(api.nvim_win_set_config, entry.win, { relative = "editor", row = row, col = col }) then
						entry.placed = { row, col }
					end
				end
			end
		end
	end
	place(0) -- before the first redraw
	animate().run(animate().duration(), place, function()
		place(1)
		for _, entry in ipairs(front) do
			if api.nvim_win_is_valid(entry.win) then
				pcall(api.nvim_win_set_config, entry.win, { zindex = entry.zindex })
			end
		end
	end, animate().ease.out)
end

function M.setup(group)
	api.nvim_create_autocmd({ "WinNew", "BufWinEnter", "TermOpen" }, { group = group, callback = schedule_scan })
	api.nvim_create_autocmd("FileType", {
		group = group,
		pattern = { "toggleterm", "oil", "noice", "lazy", "mason" },
		callback = schedule_scan,
	})
	api.nvim_create_autocmd("FileType", { group = group, pattern = "TelescopePrompt", callback = telescope })
	-- Oil: every folder listing (floating or not) gets a scan line: OilEnter when a
	-- folder is first listed, BufWinEnter when you come back to one already listed.
	local function oil_scan(buf)
		if not buf or not on("oil") or not animate().on("scanline") then
			return
		end
		for _, win in ipairs(vim.fn.win_findbuf(buf)) do
			require("mivn.ui.visuals.motion").scan(win, "MivnScan")
		end
	end
	api.nvim_create_autocmd("User", {
		group = group,
		pattern = "OilEnter",
		callback = function(event)
			oil_scan(event.data and event.data.buf)
		end,
	})
	api.nvim_create_autocmd("BufWinEnter", {
		group = group,
		callback = function(event)
			if vim.bo[event.buf].filetype == "oil" and vim.b[event.buf].oil_ready then
				vim.schedule(function()
					oil_scan(event.buf)
				end)
			end
		end,
	})
end

return M
