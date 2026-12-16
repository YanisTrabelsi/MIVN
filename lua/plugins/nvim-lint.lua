-- Linters (Python: Flake8, Lua: selene). A linter that is not installed is skipped silently.
-- Options: plugin_options.lint (linters_by_ft added to MIVN's, {} turns one off; events).
return {
	"mfussenegger/nvim-lint",
	enabled = require("mivn.settings").plugin_enabled("lint"),
	event = { "BufReadPre", "BufNewFile" },
	config = function()
		local lint = require("lint")
		local options = require("mivn.settings").plugin_options("lint")
		lint.linters_by_ft = vim.tbl_extend("force", { python = { "flake8" }, lua = { "selene" } }, options.linters_by_ft or {})
		-- selene reads selene.toml (and its std .yml) from its working folder: the
		-- project's, found upward from the file, else MIVN's (Neovim Lua: vim global).
		local selene = require("lint.linters.selene")
		local own = vim.fn.stdpath("config") .. "/lint/selene"
		lint.linters.selene = function()
			local found = vim.fs.find("selene.toml", { upward = true, path = vim.fs.dirname(vim.api.nvim_buf_get_name(0)) })[1]
			return vim.tbl_extend("force", selene, { cwd = found and vim.fs.dirname(found) or own })
		end

		vim.api.nvim_create_autocmd(options.events or { "BufEnter", "BufWritePost" }, {
			group = vim.api.nvim_create_augroup("MivnLint", { clear = true }),
			callback = function()
				lint.try_lint(nil, { ignore_errors = true })
			end,
		})
	end,
}
