-- Catppuccin color scheme, configured from the MIVN palette (mivn/theme.lua).
-- Loaded first, at startup, so every other plugin starts with the right colors.
return {
	"catppuccin/nvim",
	name = "catppuccin",
	enabled = require("mivn.settings").plugin_enabled("catppuccin"),
	lazy = false,
	priority = 1000,
	config = function()
		require("mivn.theme").setup_colorscheme()
	end,
}
