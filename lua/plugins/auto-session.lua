-- Sessions per folder: open files are saved on exit; <leader>ss / sr / sf
-- save, restore, find (mivn/keymaps.lua). Options: plugin_options.auto_session.
local options = require("mivn.settings").plugin_options("auto_session")

return {
	"rmagatti/auto-session",
	enabled = require("mivn.settings").plugin_enabled("auto_session"),
	lazy = false,

	opts = vim.tbl_deep_extend("force", {
		auto_save = options.auto_save ~= false,
		auto_restore = options.auto_restore == true,
		suppressed_dirs = options.suppressed_dirs or { "~/", "~/Projects", "~/Downloads", "/" },
		-- Telescope loads on first use (`:AutoSession search`), not at startup.
		session_lens = { load_on_setup = false },
	}, options.setup or {}),
}
