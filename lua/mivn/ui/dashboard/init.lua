-- Start screen hook: opens the dashboard when Neovim starts without a file and
-- defines :Dashboard (<leader>od). The HUD itself (ui/dashboard/hud.lua) loads
-- only when shown, so starting Neovim on a file stays fast.
local M = {}

local api = vim.api

local function hud()
	return require("mivn.ui.dashboard.hud")
end

-- Calls the HUD only when it is already loaded.
local function forward(name, ...)
	local loaded = package.loaded["mivn.ui.dashboard.hud"]
	if loaded then
		loaded[name](...)
	end
end

function M.open()
	hud().open()
end

local function empty_start_buffer(buf)
	return api.nvim_buf_get_name(buf) == "" and vim.bo[buf].buftype == "" and not vim.bo[buf].modified
		and api.nvim_buf_line_count(buf) == 1 and api.nvim_buf_get_lines(buf, 0, 1, false)[1] == ""
end

function M.setup()
	local group = api.nvim_create_augroup("MivnDashboard", { clear = true })
	api.nvim_create_user_command("Dashboard", M.open, { desc = "Open the MIVN dashboard" })
	local stdin = false
	api.nvim_create_autocmd("StdinReadPre", { group = group, once = true, callback = function() stdin = true end })
	-- UIEnter comes after VimEnter, so a restored session (auto-session) is already open.
	api.nvim_create_autocmd("UIEnter", { group = group, once = true, callback = function()
		if vim.fn.argc(-1) == 0 and not stdin and empty_start_buffer(api.nvim_get_current_buf()) then
			M.open()
		end
	end })
	api.nvim_create_autocmd({ "VimResized", "WinResized" }, { group = group, callback = function() forward("resized") end })
	api.nvim_create_autocmd({ "FocusLost", "FocusGained" }, { group = group, callback = function(event)
		forward("focus", event.event == "FocusGained")
	end })
	api.nvim_create_autocmd("DirChanged", { group = group, callback = function() forward("dir_changed") end })
	api.nvim_create_autocmd("User", { group = group, pattern = "MivnSettingsReloaded", callback = function() forward("refresh") end })
end

return M
