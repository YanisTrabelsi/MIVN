-- Treesitter (main branch): syntax highlighting and indentation. Parsers listed
-- below are installed on first start. Options: plugin_options.treesitter.
return {
	"nvim-treesitter/nvim-treesitter",
	enabled = require("mivn.settings").plugin_enabled("treesitter"),
	branch = "main",
	build = ":TSUpdate",
	lazy = false,

	config = function()
		local options = require("mivn.settings").plugin_options("treesitter")
		local ts = require("nvim-treesitter")
		local parsers = options.parsers or {
			"lua",
			"vim",
			"vimdoc",
			"bash",
			"python",
			"javascript",
			"typescript",
			"html",
			"css",
			"json",
			"markdown",
			"asm",
		}
		local supported = {}
		for _, parser in ipairs(parsers) do
			supported[parser] = true
		end
		supported.help = true -- Neovim's help buffers use the vimdoc parser.

		local setup = {
			install_dir = vim.fn.stdpath("data") .. "/site",
		}
		setup = vim.tbl_deep_extend("force", setup, options.setup or {})
		ts.setup(setup)

		vim.api.nvim_create_autocmd("FileType", {
			group = vim.api.nvim_create_augroup("MivnTreesitter", { clear = true }),
			pattern = vim.tbl_keys(supported),
			callback = function(event)
				if vim.api.nvim_buf_is_loaded(event.buf) then
					local ok = pcall(vim.treesitter.start, event.buf)
					if ok and options.indent ~= false and vim.bo[event.buf].filetype ~= "asm" then
						vim.bo[event.buf].indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"
					end
				end
			end,
		})

		ts.install(parsers):await(function()
			-- FileType may have fired before the asynchronous parser install finished.
			for _, buf in ipairs(vim.api.nvim_list_bufs()) do
				if vim.api.nvim_buf_is_loaded(buf) and supported[vim.bo[buf].filetype] then
					local ok = pcall(vim.treesitter.start, buf)
					if ok and options.indent ~= false and vim.bo[buf].filetype ~= "asm" then
						vim.bo[buf].indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"
					end
				end
			end
		end)
	end,
}
