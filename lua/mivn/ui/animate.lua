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
-- The border of `win` lights up and cools down to its own color: only that
-- window's 'winhighlight' changes (MivnGlow1..6, then its usual border group).
-- If the window's owner sets 'winhighlight' meanwhile (plugins often do right
-- after opening), its new value is adopted and restored at the end.
function M.glow(win, duration)
	if not vim.api.nvim_win_is_valid(win) or not M.on() then
		return
	end
	local original = vim.wo[win].winhighlight
	local function with(group)
		local entries = vim.tbl_filter(function(entry)
			return entry ~= "" and not entry:match("^FloatBorder:")
		end, vim.split(original, ",", { plain = true }))
		entries[#entries + 1] = "FloatBorder:" .. group
		return table.concat(entries, ",")
	end
	local shown
	local function show(step)
		local value = with("MivnGlow" .. step)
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
				original, shown = vim.wo[win].winhighlight, nil
				show(step)
			end
		end,
	})
	local function unwatch()
		pcall(vim.api.nvim_del_autocmd, watcher)
	end
	return M.run(duration or math.max(M.duration() * 2.2, 300), function(p)
		if not vim.api.nvim_win_is_valid(win) then
			unwatch()
			error("gone")
		end
		local current = vim.wo[win].winhighlight
		if current ~= shown then
			original, shown = current, nil -- the owner changed it: adopt
		end
		step = math.min(math.floor(p * 6) + 1, 6)
		show(step)
	end, function()
		unwatch()
		if vim.api.nvim_win_is_valid(win) and vim.wo[win].winhighlight == shown then
			vim.wo[win].winhighlight = original
		end
	end, M.ease.in_out)
end

return M
