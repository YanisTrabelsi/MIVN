-- Formatting on save (Python: Ruff; JS/TS/HTML/CSS: Prettier, installed by Mason);
-- <leader>lf formats on demand (mivn/keymaps.lua).
-- Options: plugin_options.conform.
local settings = require("mivn.settings")

return {
	{
		"stevearc/conform.nvim",
		enabled = settings.plugin_enabled("conform"),
		event = { "BufWritePre" },
		opts = function()
			local options = settings.plugin_options("conform")
			local format_on_save
			if options.format_on_save ~= false then
				format_on_save = {
					timeout_ms = options.timeout_ms or 500,
					lsp_format = options.lsp_format or "fallback",
				}
			end
			local prettier = { "prettier" }
			local formatters = { python = { "ruff_format" } }
			for _, filetype in ipairs({ "javascript", "javascriptreact", "typescript", "typescriptreact",
				"html", "css", "scss", "less" }) do
				formatters[filetype] = prettier
			end
			local setup = {
				-- The user's list per filetype replaces MIVN's; `{}` turns one off.
				formatters_by_ft = vim.tbl_extend("force", formatters, options.formatters_by_ft or {}),
				format_on_save = format_on_save,
			}
			return vim.tbl_deep_extend("force", setup, options.setup or {})
		end,
	},
}
