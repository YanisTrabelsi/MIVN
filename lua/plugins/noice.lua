-- Noice, MIVN style: the command line is a filled bar with a pill title, like the
-- Telescope prompt; each mode (command, search, Lua, help, shell) has its own icon
-- and title. Completion menu matches Telescope results. Options: plugin_options.noice.
return {
	"folke/noice.nvim",
	event = "VeryLazy",
	enabled = require("mivn.settings").plugin_enabled("noice"),
	dependencies = {
		"MunifTanjim/nui.nvim",
	},
	config = function()
		local options = require("mivn.settings").plugin_options("noice")
		local cmdline_size = options.cmdline_size or { width = 25, height = "auto" }
		local style = require("mivn.ui.style")
		local positions = { bottom = { row = "95%", col = "50%" }, center = { row = "40%", col = "50%" }, top = { row = 2, col = "50%" } }
		local cmdline_style = style.get("cmdline")
		local border = options.border or style.border()
		local popupmenu_size = options.popupmenu_size or { width = 60, height = 10 }
		local setup = {
			notify = {
				-- Keep vim.notify and Neovim's native message display untouched.
				enabled = options.native_notifications == false,
			},
			cmdline = {
				enabled = options.cmdline ~= false,
				view = cmdline_style == "classic" and "cmdline" or "cmdline_popup",
				format = {
					cmdline = { pattern = "^:", icon = "❯", lang = "vim", title = " MIVN · Command " },
					search_down = { kind = "search", pattern = "^/", icon = " ↓", lang = "regex", title = " Search " },
					search_up = { kind = "search", pattern = "^%?", icon = " ↑", lang = "regex", title = " Search " },
					filter = { pattern = "^:%s*!", icon = "", lang = "bash", title = " Shell " },
					lua = { pattern = { "^:%s*lua%s+", "^:%s*lua%s*=%s*", "^:%s*=%s*" }, icon = "", lang = "lua", title = " Lua " },
					help = { pattern = "^:%s*he?l?p?%s+", icon = "", title = " Help " },
					input = { view = "cmdline_input", icon = "✎ ", title = " Input " },
				},
			},
			popupmenu = {
				enabled = options.popupmenu ~= false,
			},
			-- Hover and signature stay Neovim's, so they get the MIVN frame
			-- (plugins/lsp.lua wraps open_floating_preview); progress: statusline spinner.
			lsp = {
				progress = { enabled = false },
				hover = { enabled = false },
				signature = { enabled = false },
			},
			views = {
				cmdline_popup = {
					position = options.cmdline_position or positions[cmdline_style] or positions.bottom,
					size = cmdline_size,
					border = { style = border, padding = { 0, 1 } },
					win_options = {
						winhighlight = { Normal = "NoiceCmdlinePopup", FloatBorder = "NoiceCmdlinePopupBorder" },
					},
				},
				popupmenu = {
					relative = "editor",
					position = options.popupmenu_position or { row = 8, col = "50%" },
					size = popupmenu_size,
					border = {
						style = border,
						padding = { 0, 1 },
					},
					win_options = {
						winhighlight = { Normal = "NoicePopupmenu", FloatBorder = "NoicePopupmenuBorder",
							CursorLine = "NoicePopupmenuSelected", PmenuMatch = "NoicePopupmenuMatch" },
					},
				},
			},
		}
		setup = vim.tbl_deep_extend("force", setup, options.setup or {})
		require("noice").setup(setup)
	end,
}
