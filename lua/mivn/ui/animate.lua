-- Shared animation engine for everything outside the dashboard: transitions
-- (run) and endless loops (loop), easing curves, and the `animations`
-- switches of user_config.lua (enabled is the master switch).
--
-- Every animation runs on ONE clock: a single libuv timer whose ticks are
-- coalesced (a tick never queues behind an unfinished one), so all effects of
-- a frame land in the same redraw and a busy editor skips frames instead of
-- piling them up. The clock stops when nothing animates.
--
-- UX rules for every effect built on this:
--   * content is visible and usable from the first frame: never hide text,
--     never delay input (command line, which-key, completion stay instant);
--   * never resize a window that re-renders on resize (terminals, plugins);
--   * animate window-local things (extmarks, winhighlight, titles), never
--     global highlight groups (nvim_set_hl redraws the whole screen);
--   * short (≈ duration_ms), eased, and constant-speed when something travels.
--   * an effect shown while a plugin waits for a key inside getchar() (which-key)
--     must flush each frame itself (nvim__redraw): Neovim does not redraw there.
local M = {}

local uv = vim.uv

local function config()
	return require("mivn.settings").current().animations
end

-- True when animations are on and, if `name` is given, that one too.
function M.on(name)
	local animations = config()
	return animations.enabled and (name == nil or animations[name] == true)
end

function M.duration()
	return config().duration_ms
end

local function interval()
	return math.max(math.floor(1000 / config().fps), 8)
end

M.ease = {
	linear = function(t) return t end,
	out = function(t) return 1 - (1 - t) ^ 3 end, -- fast start, soft landing
	in_ = function(t) return t ^ 3 end,
	in_out = function(t) return t < 0.5 and 4 * t ^ 3 or 1 - (-2 * t + 2) ^ 3 / 2 end,
	back = function(t) -- overshoots a little, then settles
		local c = 1.4
		return 1 + (c + 1) * (t - 1) ^ 3 + c * (t - 1) ^ 2
	end,
}

-- ─── Clock ──────────────────────────────────────────────────────────────────

local tasks = {}
local timer
local timer_interval -- the interval the timer runs at (animations.fps when started)
local tick_pending = false
local tick

local function start_timer()
	timer_interval = interval()
	timer:start(0, timer_interval, function()
		if not tick_pending then
			tick_pending = true
			vim.schedule(tick)
		end
	end)
end

function tick()
	tick_pending = false
	local now = uv.hrtime()
	local current = tasks
	tasks = {}
	local keep = {}
	for _, task in ipairs(current) do
		if not task.stopped then
			task:step(now)
		end
		if not task.stopped then
			keep[#keep + 1] = task
		end
	end
	-- Tasks added during this tick went to the fresh `tasks` list.
	tasks = vim.list_extend(keep, tasks)
	if #tasks == 0 and timer then
		timer:stop()
	elseif timer and interval() ~= timer_interval then
		-- animations.fps changed while something runs (a title loop never ends
		-- while its window is open): take the new rate now.
		timer:stop()
		start_timer()
	end
end

local function add(task)
	function task:stop()
		self.stopped = true
	end
	tasks[#tasks + 1] = task
	timer = timer or assert(uv.new_timer())
	if not timer:is_active() then
		start_timer()
	end
	return task
end

-- Calls frame(progress) with progress going 0 → 1 (eased) over `duration` ms,
-- then done(). Returns a handle with :stop() (done is not called then).
-- An error in frame stops the animation (that is also how a frame says "my
-- window is gone").
-- Time advances by at most 1.5 frames per frame: when Neovim is busy (a plugin
-- starting its work), the animation slows down instead of jumping ahead, so
-- every step stays small. It ends a little later, never in a leap.
function M.run(duration, frame, done, easing)
	easing = easing or M.ease.out
	local last, elapsed = uv.hrtime(), 0
	local cap = interval() * 1.5
	return add({
		step = function(self, now)
			elapsed = elapsed + math.min((now - last) / 1e6, cap)
			last = now
			local t = math.min(elapsed / math.max(duration, 1), 1)
			local ok = pcall(frame, easing(t))
			if not ok or t >= 1 then
				self.stopped = true
				if ok and done then
					pcall(done)
				end
			end
		end,
	})
end

-- Calls step(elapsed_ms) about `fps` times per second until it returns false.
function M.loop(fps, step)
	local started = uv.hrtime()
	local every = 1000 / fps
	local last = -math.huge
	return add({
		step = function(self, now)
			local elapsed = (now - started) / 1e6
			if elapsed - last < every - 2 then
				return
			end
			last = elapsed
			local ok, keep = pcall(step, elapsed)
			if not ok or keep == false then
				self.stopped = true
			end
		end,
	})
end

-- Color between two "#RRGGBB" (amount 0 → a, 1 → b).
function M.mix(a, b, amount)
	return require("mivn.theme").mix(a, b, math.max(0, math.min(1, amount)))
end

-- Floating windows can fade (winblend) only over an opaque background: with
-- transparent popups their text would blend into the text behind them.
function M.can_fade()
	return not require("mivn.settings").current().theme.transparent_floats and vim.o.termguicolors
end

-- ─── Window border glow ─────────────────────────────────────────────────────

-- Glow step `step` of a window whose usual 'winhighlight' is `value`: from the
-- bright MivnGlow1 to that window's own border color (MivnGlow1..6 lead to MIVN's
-- frame color; other borders, Noice's dim one for instance, get their own steps,
-- made once per color), so the last step meets the real border without a jump.
local glow_groups = {}
-- A group's own colors, links followed by hand: { link = false } resolves through
-- the current window's 'winhighlight', which may be the glow itself.
local function colors_of(name)
	local seen = {}
	local hl = vim.api.nvim_get_hl(0, { name = name })
	while hl.link and not seen[hl.link] do
		seen[hl.link] = true
		hl = vim.api.nvim_get_hl(0, { name = hl.link })
	end
	return hl
end
-- Built from the theme's colors: rebuilt after a color scheme or settings change.
local glow_augroup = vim.api.nvim_create_augroup("MivnGlowGroups", { clear = true })
local function reset_glow_groups()
	glow_groups = {}
end
vim.api.nvim_create_autocmd("ColorScheme", { group = glow_augroup, callback = reset_glow_groups })
vim.api.nvim_create_autocmd("User", { group = glow_augroup, pattern = "MivnSettingsReloaded", callback = reset_glow_groups })
local function glow_group(value, step)
	local border = value:match("FloatBorder:([^,]+)") or "FloatBorder"
	local target = colors_of(border)
	local frame = colors_of("MivnGlow6")
	if not target.fg or target.fg == frame.fg then
		return "MivnGlow" .. step
	end
	local key = string.format("%06x_%s", target.fg, target.bg and string.format("%06x", target.bg) or "none")
	if not glow_groups[key] then
		local bright = colors_of("MivnGlow1")
		local from = string.format("#%06x", bright.fg or target.fg)
		local to = string.format("#%06x", target.fg)
		for index = 1, 6 do
			vim.api.nvim_set_hl(0, "MivnGlowTo" .. key .. "_" .. index, {
				fg = M.mix(from, to, (index - 1) / 5), bg = target.bg or bright.bg,
			})
		end
		glow_groups[key] = true
	end
	return "MivnGlowTo" .. key .. "_" .. step
end
-- The border of `win` lights up and cools down to its own color: only that
-- window's 'winhighlight' changes (bright, then down to its usual border group).
-- If the window's owner sets 'winhighlight' meanwhile (plugins often do right
-- after opening), its new value is adopted and restored at the end.
local glowing = {} -- win → the glow running on it: { original = …, cancel = fn }

function M.glow(win, duration)
	if not vim.api.nvim_win_is_valid(win) or not M.on() then
		return
	end
	local original = vim.wo[win].winhighlight
	-- A glow already running there: this one takes over from it, with the
	-- window's real value (not the previous glow's border) as the one to restore.
	if glowing[win] then
		original = glowing[win].original()
		glowing[win].cancel()
	end
	local function with(group)
		local entries = vim.tbl_filter(function(entry)
			return entry ~= "" and not entry:match("^FloatBorder:")
		end, vim.split(original, ",", { plain = true }))
		entries[#entries + 1] = "FloatBorder:" .. group
		return table.concat(entries, ",")
	end
	local shown
	-- The owner's new value becomes the one to restore. Some owners (Noice) build
	-- it from the current one and so carry our glow border over: put the real
	-- border back in its place, or the glow would be "restored" and stay lit.
	local function adopt(value)
		local border = original:match("FloatBorder:([^,]*)")
		if value:match("FloatBorder:MivnGlow[%w_]*") then
			value = value:gsub("FloatBorder:MivnGlow[%w_]*", border and ("FloatBorder:" .. border) or "")
				:gsub(",,", ","):gsub("^,", ""):gsub(",$", "")
		end
		original, shown = value, nil
	end
	local function show(step)
		local value = with(glow_group(original, step))
		if value ~= shown then
			vim.wo[win].winhighlight = value
			shown = value
		end
	end
	local step = 1
	show(step)
	-- The owner changing 'winhighlight' is answered at once (same redraw), not
	-- at the next frame: no flash of the plain border in between.
	local watcher = vim.api.nvim_create_autocmd("OptionSet", {
		pattern = "winhighlight",
		callback = function()
			if vim.api.nvim_win_is_valid(win) and vim.wo[win].winhighlight ~= shown then
				adopt(vim.wo[win].winhighlight)
				show(step)
			end
		end,
	})
	local entry
	local function unwatch()
		pcall(vim.api.nvim_del_autocmd, watcher)
		if glowing[win] == entry then
			glowing[win] = nil
		end
	end
	local function frame(p)
		if not vim.api.nvim_win_is_valid(win) then
			error("gone")
		end
		local current = vim.wo[win].winhighlight
		if current ~= shown then
			adopt(current) -- the owner changed it
		end
		step = math.min(math.floor(p * 6) + 1, 6)
		show(step)
	end
	local handle = M.run(duration or math.max(M.duration() * 2.2, 300), function(p)
		local ok, err = pcall(frame, p)
		if not ok then
			-- run() skips done on an error: clean up here, border back to normal.
			unwatch()
			if vim.api.nvim_win_is_valid(win) and vim.wo[win].winhighlight == shown then
				vim.wo[win].winhighlight = original
			end
			error(err, 0)
		end
	end, function()
		unwatch()
		if vim.api.nvim_win_is_valid(win) and vim.wo[win].winhighlight == shown then
			vim.wo[win].winhighlight = original
		end
	end, M.ease.in_out)
	entry = {
		original = function() return original end,
		cancel = function()
			unwatch()
			handle:stop()
		end,
	}
	glowing[win] = entry
	return handle
end

return M
