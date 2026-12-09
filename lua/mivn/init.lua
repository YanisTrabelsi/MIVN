-- Boot order for MIVN. Each step is one module; comment a line out to bisect a problem.
local M = {}

-- Loaded at startup, in this order, from lua/mivn/autocmds/.
local autocmds = { "autosave", "cursor", "editing", "external_changes" }

function M.setup()
	local settings = require("mivn.settings")
	require("mivn.options").setup()
	-- With Catppuccin, the theme is applied once the color scheme loads (plugins/catppuccin.lua).
	if not settings.plugin_enabled("catppuccin") then
		require("mivn.theme").apply()
	end
	for _, name in ipairs(autocmds) do
		require("mivn.autocmds." .. name)
	end
	require("mivn.ui.tabline").setup()
	require("mivn.ui.smooth_scroll").setup()
	require("mivn.ui.visuals").setup() -- effects behind the `visuals` switches
	require("mivn.keymaps").setup()
	require("mivn.key_history").setup()
	require("mivn.commands").setup()
	require("mivn.update").setup()
	if settings.plugin_enabled("dashboard") then
		require("mivn.ui.dashboard").setup() -- start screen (MIVN's own, no plugin)
	end

	-- Built-in plugins MIVN never uses (Oil replaces netrw when it is on).
	local disabled = { "gzip", "tarPlugin", "zipPlugin", "tohtml", "tutor" }
	if settings.plugin_enabled("oil") then
		disabled[#disabled + 1] = "netrwPlugin"
	end
	require("lazy").setup("plugins", { -- one spec per file in lua/plugins/
		ui = { border = require("mivn.ui.style").border(), backdrop = 100, title = " MIVN · Plugins ", title_pos = "center" },
		change_detection = { notify = false },
		rocks = { enabled = false }, -- no plugin needs luarocks
		install = { colorscheme = { "catppuccin", "habamax" } },
		performance = { rtp = { disabled_plugins = disabled } },
	})
	require("mivn.plugin_files").setup() -- deletes disabled plugins if plugin_install.uninstall_disabled
end

return M
