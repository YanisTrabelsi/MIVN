-- Formatting on save (Python: Ruff; JS/TS/HTML/CSS: Prettier, installed by Mason);
-- <leader>lf formats on demand (mivn/keymaps.lua).
-- formatting.python_long_lines wraps Python lines over Flake8's limit
-- (mivn/long_lines.lua); it loads conform even when the `conform` switch is off.
-- Options: plugin_options.conform.
local settings = require("mivn.settings")

local function long_lines()
	return settings.current().formatting.python_long_lines
end

return {
	{
		"stevearc/conform.nvim",
		enabled = settings.plugin_enabled("conform") or long_lines(),
		event = { "BufWritePre" },
		opts = function()
			local options = settings.plugin_options("conform")
			-- Off: conform is only here for Python's long lines.
			local full = settings.plugin_enabled("conform")
			local format_on_save
			if options.format_on_save ~= false then
				format_on_save = {
					timeout_ms = options.timeout_ms or 500,
					lsp_format = full and (options.lsp_format or "fallback") or "never",
				}
			end
			local formatters = {}
			if full then
				local prettier = { "prettier" }
				formatters.python = { "ruff_format" }
				for _, filetype in ipairs({ "javascript", "javascriptreact", "typescript", "typescriptreact",
					"html", "css", "scss", "less" }) do
					formatters[filetype] = prettier
				end
				-- The user's list per filetype replaces MIVN's; `{}` turns one off.
				formatters = vim.tbl_extend("force", formatters, options.formatters_by_ft or {})
			end
			local python = formatters.python or {}
			-- Read at each format, so the switch applies live.
			formatters.python = function(bufnr)
				local list
				if type(python) == "function" then
					list = python(bufnr)
				else
					list = vim.deepcopy(python)
				end
				if long_lines() then
					list[#list + 1] = "mivn_long_lines"
				end
				return list
			end
			local setup = {
				formatters_by_ft = formatters,
				format_on_save = format_on_save,
				formatters = {
					mivn_long_lines = {
						format = function(_, ctx, lines, callback)
							require("mivn.long_lines").format(ctx, lines, callback)
						end,
					},
					-- Same limit as Flake8, or Ruff would join again the lines split above.
					ruff_format = {
						append_args = function()
							local max = long_lines() and require("mivn.long_lines").limit()
							return max and { "--line-length", tostring(math.min(max, 320)) } or {}
						end,
					},
				},
			}
			return vim.tbl_deep_extend("force", setup, options.setup or {})
		end,
	},
}
