-- Jump anywhere on screen: `s` + 1–2 letters, then the label next to the match
-- (also after an operator: `d` `s` …). Replaces Vim's `s` (same as `cl`).
-- Plain `/` search and f/t/F/T are left as they are. Colors: FlashLabel,
-- FlashMatch, FlashCurrent, FlashBackdrop (mivn/theme.lua).
-- Options: plugin_options.flash (labels, setup).
return {
	"folke/flash.nvim",
	enabled = require("mivn.settings").plugin_enabled("flash"),
	keys = {
		{ "s", function() require("flash").jump() end, mode = { "n", "x", "o" }, desc = "Jump to a match on screen" },
	},
	config = function()
		local options = require("mivn.settings").plugin_options("flash")
		local setup = {
			labels = options.labels or "asdfghjklqwertyuiopzxcvbnm",
			modes = {
				search = { enabled = false },
				char = { enabled = false },
			},
		}
		require("flash").setup(vim.tbl_deep_extend("force", setup, options.setup or {}))
	end,
}
