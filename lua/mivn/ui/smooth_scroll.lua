-- Animated <C-d> / <C-u> / <C-f> / <C-b> (editor.animated_scroll). The view and the
-- cursor move together a few lines per frame, so the jump reads as motion. With a
-- count, or when turned off (or all animations are), the native keys are used unchanged.
local M = {}

local max_frames = 14
local timer
local mapped = false

local function stop()
	if timer then
		timer:stop()
		timer:close()
		timer = nil
	end
end

local function scroll(direction, lines)
	stop()
	local win = vim.api.nvim_get_current_win()
	local buf_lines = vim.api.nvim_buf_line_count(0)
	local start = vim.api.nvim_win_get_cursor(win)[1]
	local target = math.max(1, math.min(buf_lines, start + direction * lines))
	if target == start then
		return
	end
	local frames = math.min(max_frames, math.abs(target - start))
	local done, moved = 0, 0
	local key = direction > 0 and "\5" or "\25" -- <C-e> / <C-y>
	timer = vim.uv.new_timer()
	if not timer then
		return
	end
	local function step()
		if not vim.api.nvim_win_is_valid(win) or vim.api.nvim_get_current_win() ~= win then
			stop()
			return
		end
		done = done + 1
		-- Ease out: big steps first, small at the end.
		local progress = 1 - (1 - done / frames) ^ 2
		local wanted = math.floor(lines * progress + 0.5)
		local delta = wanted - moved
		if delta > 0 then
			pcall(vim.cmd.normal, { args = { delta .. key }, bang = true })
			moved = wanted
		end
		local line = start + direction * moved
		pcall(vim.api.nvim_win_set_cursor, win, { math.max(1, math.min(buf_lines, line)), vim.api.nvim_win_get_cursor(win)[2] })
		if done >= frames then
			stop()
			pcall(vim.api.nvim_win_set_cursor, win, { target, vim.api.nvim_win_get_cursor(win)[2] })
		end
	end
	-- ≈ 0.8 × animations.duration_ms (140 ms by default).
	local duration_ms = math.max(require("mivn.ui.animate").duration() * 0.8, 60)
	timer:start(0, math.floor(duration_ms / frames), function() vim.schedule(step) end)
end

local keys = {
	["<C-d>"] = function() return 1, vim.wo.scroll end,
	["<C-u>"] = function() return -1, vim.wo.scroll end,
	["<C-f>"] = function() return 1, math.max(vim.api.nvim_win_get_height(0) - 2, 1) end,
	["<C-b>"] = function() return -1, math.max(vim.api.nvim_win_get_height(0) - 2, 1) end,
}

function M.apply()
	-- An animation: off with the master switch (animations.enabled) too.
	local config = require("mivn.settings").current()
	local enabled = config.editor.animated_scroll and config.animations.enabled
	if enabled == mapped then
		return
	end
	for lhs, amount in pairs(keys) do
		if enabled then
			vim.keymap.set("n", lhs, function()
				local count = vim.v.count
				if count > 0 then
					vim.cmd("normal! " .. count .. vim.keycode(lhs)) -- native behavior with a count
				else
					scroll(amount())
				end
			end, { silent = true, desc = "Smooth scroll" })
		else
			pcall(vim.keymap.del, "n", lhs)
		end
	end
	mapped = enabled
end

function M.setup()
	M.apply()
	vim.api.nvim_create_autocmd("User", {
		group = vim.api.nvim_create_augroup("MivnSmoothScroll", { clear = true }),
		pattern = "MivnSettingsReloaded",
		callback = M.apply,
	})
end

return M
