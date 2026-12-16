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
	command("MivnUndotree", function() require("mivn.ui.undotree").toggle() end, "Browse the undo history of the file")
	vim.api.nvim_create_user_command("MivnProfile", function(opts) require("mivn.settings.profiles").command(opts.fargs) end, {
		nargs = "*",
		desc = "Settings profiles: apply, save, delete, export, import, list",
		complete = function(lead, line) return require("mivn.settings.profiles").complete(lead, line) end,
	})
	if require("mivn.settings").plugin_enabled("harpoon") then
		command("MivnHarpoon", function() require("mivn.ui.harpoon").toggle() end, "Show the files marked in this project")
		command("MivnHarpoonMark", function() require("mivn.harpoon").toggle() end, "Mark or unmark the current file")
	end
	command("MivnFeedback", function() require("mivn.feedback").open() end, "Report a bug or suggest a feature by mail")
end

return M
