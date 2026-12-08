-- Start screen, shown when Neovim starts without a file; :Dashboard (<leader>od)
-- opens it later. Content and styles: mivn/ui/dashboard.lua.
return {
	"nvimdev/dashboard-nvim",
	-- Loaded at startup only when there is no file to open.
	event = function() return vim.fn.argc(-1) == 0 and { "VimEnter" } or {} end,
	cmd = "Dashboard",
	enabled = require("mivn.settings").plugin_enabled("dashboard"),
	dependencies = { "nvim-tree/nvim-web-devicons" },
	config = function()
		require("mivn.ui.dashboard").setup()
	end,
}
