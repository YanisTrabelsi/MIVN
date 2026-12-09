-- Recent typed keys for the status line (settings: key_history).
-- Only commands are kept: what you type in Insert, Command-line or Terminal
-- mode is not; a whole ":command" or "/search" is kept as one entry.
local M = {}

local keys = {}
local namespace
local redraw_pending = false

local function key_limit()
	local config = require("mivn.settings").current().key_history
	return config.size, config.enabled
end

local function redraw()
	if redraw_pending then
		return
	end
	redraw_pending = true
	vim.schedule(function()
		redraw_pending = false
		vim.cmd.redrawstatus()
	end)
end

function M.setup()
	if namespace then
		return
	end
	namespace = vim.api.nvim_create_namespace("MivnKeyHistory")
	vim.on_key(function(_, typed)
		local limit, enabled = key_limit()
		if not enabled or typed == "" then
			return
		end
		local mode = vim.api.nvim_get_mode().mode:sub(1, 1)
		if mode == "i" or mode == "c" or mode == "t" or mode == "R" or mode == "r" then
			return -- text, not commands
		end
		keys[#keys + 1] = vim.fn.keytrans(typed)
		while #keys > limit do
			table.remove(keys, 1)
		end
		redraw()
	end, namespace)
	-- ":" / "/" / "?" typed in Normal mode become the whole command once it runs.
	vim.api.nvim_create_autocmd("CmdlineLeave", {
		group = vim.api.nvim_create_augroup("MivnKeyHistoryCmdline", { clear = true }),
		callback = function()
			local kind = vim.fn.getcmdtype()
			if not (kind == ":" or kind == "/" or kind == "?") or #keys == 0 or keys[#keys] ~= kind then
				return
			end
			if vim.v.event.abort then
				table.remove(keys)
			else
				local line = vim.fn.getcmdline()
				keys[#keys] = kind .. (vim.fn.strchars(line) > 24 and (vim.fn.strcharpart(line, 0, 23) .. "…") or line)
			end
			redraw()
		end,
	})
	vim.api.nvim_create_autocmd("User", {
		group = vim.api.nvim_create_augroup("MivnKeyHistory", { clear = true }),
		pattern = "MivnSettingsReloaded",
		callback = redraw,
	})
end

function M.render(max_width)
	local _, enabled = key_limit()
	if not enabled or #keys == 0 then
		return "", 0
	end

	local visible = {}
	local width = 0
	for index = #keys, 1, -1 do
		local token = keys[index]
		local token_width = vim.fn.strdisplaywidth(token) + (#visible > 0 and 1 or 0)
		if width + token_width > max_width then
			break
		end
		table.insert(visible, 1, token)
		width = width + token_width
	end
	if #visible == 0 then
		return "", 0
	end

	local parts = {}
	for index, token in ipairs(visible) do
		if index > 1 then
			parts[#parts + 1] = "%#StatusKeyHistorySeparator# "
		end
		local highlight = index == #visible and "StatusKeyHistoryRecent" or "StatusKeyHistory"
		parts[#parts + 1] = "%#" .. highlight .. "#" .. token:gsub("%%", "%%%%")
	end
	return table.concat(parts), width
end

return M
