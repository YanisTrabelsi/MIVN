-- Treesitter (main branch): syntax highlighting and indentation. Missing parsers
-- from the list below are installed in the background. Options: plugin_options.treesitter.
return {
	"nvim-treesitter/nvim-treesitter",
	enabled = require("mivn.settings").plugin_enabled("treesitter"),
	branch = "main",
	build = ":TSUpdate",
	lazy = false, -- the main branch does not support lazy loading

	config = function()
		local settings = require("mivn.settings")
		local options = settings.plugin_options("treesitter")
		local ts = require("nvim-treesitter")
		local parsers = vim.deepcopy(options.parsers or {
			"lua", "vim", "vimdoc", "bash", "python", "javascript", "typescript", "tsx",
			"html", "css", "scss", "json", "markdown", "asm",
		})
		if settings.plugin_enabled("noice") and not vim.tbl_contains(parsers, "regex") then
			parsers[#parsers + 1] = "regex" -- search highlighting in Noice's command line
		end
		local install_dir = vim.fn.stdpath("data") .. "/site"
		ts.setup(vim.tbl_deep_extend("force", { install_dir = install_dir }, options.setup or {}))

		-- Filetypes that use each parser (bash → sh, vimdoc → help, …).
		local filetypes = {}
		for _, parser in ipairs(parsers) do
			for _, filetype in ipairs(vim.treesitter.language.get_filetypes(parser)) do
				filetypes[filetype] = true
			end
		end

		local function start(buf)
			if not vim.api.nvim_buf_is_loaded(buf) or not filetypes[vim.bo[buf].filetype] then
				return
			end
			if pcall(vim.treesitter.start, buf) and options.indent ~= false and vim.bo[buf].filetype ~= "asm" then
				vim.bo[buf].indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"
			end
		end

		vim.api.nvim_create_autocmd("FileType", {
			group = vim.api.nvim_create_augroup("MivnTreesitter", { clear = true }),
			pattern = vim.tbl_keys(filetypes),
			callback = function(event) start(event.buf) end,
		})

		local missing = vim.tbl_filter(function(parser)
			return not vim.uv.fs_stat(install_dir .. "/parser/" .. parser .. ".so")
		end, parsers)
		if #missing > 0 then
			-- FileType may have fired before the parsers were ready: start the open buffers again.
			ts.install(missing):await(function()
				vim.schedule(function()
					for _, buf in ipairs(vim.api.nvim_list_bufs()) do
						start(buf)
					end
				end)
			end)
		end
	end,
}
