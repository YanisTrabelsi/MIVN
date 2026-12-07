-- Boot order for MIVN. Each step is one module; comment a line out to bisect a problem.
local M = {}

-- Loaded at startup, in this order, from lua/mivn/autocmds/.
local autocmds = { "autosave", "cursor", "editing", "external_changes", "status" }

function M.setup()
	require("mivn.options").setup()
	require("mivn.theme").apply()
	for _, name in ipairs(autocmds) do
		require("mivn.autocmds." .. name)
	end
	require("mivn.ui.tabline").setup()
	require("mivn.ui.smooth_scroll").setup()
	require("mivn.keymaps").setup()
	require("mivn.key_history").setup()
	require("mivn.commands").setup()
	require("mivn.update").setup()
	require("lazy").setup("plugins", { -- one spec per file in lua/plugins/
		ui = { border = require("mivn.ui.style").border(), backdrop = 100, title = " MIVN · Plugins ", title_pos = "center" },
		change_detection = { notify = false },
	})
end

return M
