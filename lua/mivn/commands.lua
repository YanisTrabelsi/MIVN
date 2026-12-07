-- Every MIVN user command, in one place. Plugin commands stay with their plugin spec.
local M = {}

function M.setup()
	local function command(name, fn, desc)
		vim.api.nvim_create_user_command(name, fn, { desc = desc })
	end
	command("MivnSettings", function() require("mivn.settings").open() end, "Edit MIVN settings")
	command("MivnSettingsReload", function() require("mivn.settings").reload() end, "Reload MIVN settings")
	command("MivnSettingsFile", function() require("mivn.settings").open_file() end, "Edit user_config.lua directly")
	command("MivnContributors", function() require("mivn.ui.leaderboard").toggle() end, "Show the MIVN contributors leaderboard")
	command("MivnUpdate", function() require("mivn.update").check({ manual = true }) end, "Look for a new MIVN version now")
end

return M
