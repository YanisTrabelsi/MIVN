-- Language servers via Mason + Neovim's vim.lsp.config/enable.
-- Server list and enable rules: lua/mivn/lsp.lua. Options: plugin_options.lsp.
local settings = require("mivn.settings")

return {
	{
		"neovim/nvim-lspconfig",
		enabled = settings.plugin_enabled("lsp"),
		-- Before the first file is read, so its FileType event finds the servers enabled.
		event = { "BufReadPre", "BufNewFile" },
		cmd = { "Mason", "MasonInstall", "MasonUpdate", "LspInfo" },
		dependencies = {
			"williamboman/mason.nvim",
			"williamboman/mason-lspconfig.nvim",
			"hrsh7th/cmp-nvim-lsp",
		},
		config = function()
			local lsp = require("mivn.lsp")
			local options = settings.plugin_options("lsp")
			local user_servers = lsp.user_servers(settings.current())
			local function table_or_empty(value)
				return type(value) == "table" and value or {}
			end
			require("mason").setup(vim.tbl_deep_extend("force", {
				ui = { border = require("mivn.ui.style").border(), backdrop = 100, icons = { package_installed = "●", package_pending = "◐", package_uninstalled = "○" } },
			}, table_or_empty(options.mason)))
			-- Every LSP float (hover, signature, …) gets the MIVN frame.
			local open_floating_preview = vim.lsp.util.open_floating_preview
			---@diagnostic disable-next-line: duplicate-set-field
			vim.lsp.util.open_floating_preview = function(contents, syntax, opts, ...)
				opts = opts or {}
				opts.border = opts.border or require("mivn.ui.style").border()
				opts.max_width = opts.max_width or 90
				return open_floating_preview(contents, syntax, opts, ...)
			end

			local ensure_installed = {}
			if type(options.ensure_installed) == "table" then
				ensure_installed = vim.deepcopy(options.ensure_installed)
			elseif options.ensure_installed ~= false then
				for _, server in ipairs(lsp.servers) do
					if lsp.can_install(server.name) then
						ensure_installed[#ensure_installed + 1] = server.name
					end
				end
			end
			for name, server_options in pairs(user_servers) do
				if not lsp.is_known(name) and type(server_options) == "table" and server_options.ensure_installed == true then
					ensure_installed[#ensure_installed + 1] = name
				end
			end
			require("mason-lspconfig").setup(vim.tbl_deep_extend("force", {
				ensure_installed = ensure_installed,
				automatic_enable = false,
			}, table_or_empty(options.mason_lspconfig)))

			local capabilities = vim.tbl_deep_extend("force",
				require("cmp_nvim_lsp").default_capabilities(), table_or_empty(options.capabilities))
			vim.lsp.config("*", { capabilities = capabilities })

			-- MIVN defaults per server; user options are merged on top.
			local defaults = {
				lua_ls = { settings = { Lua = { diagnostics = { globals = { "vim" } } } } },
				asm_lsp = {
					cmd = { vim.fn.exepath("asm-lsp") },
					root_dir = function(bufnr, on_dir)
						local filename = vim.api.nvim_buf_get_name(bufnr)
						on_dir(vim.fs.root(filename, { ".asm-lsp.toml", ".git" }) or vim.fs.dirname(filename))
					end,
				},
			}
			local function configure(name)
				local server_options = vim.deepcopy(table_or_empty(user_servers[name]))
				server_options.enabled = nil
				server_options.ensure_installed = nil
				vim.lsp.config(name, vim.tbl_deep_extend("force", defaults[name] or {}, server_options))
			end
			for _, server in ipairs(lsp.servers) do
				if lsp.can_run(server.name) then
					configure(server.name)
				end
			end
			for name, server_options in pairs(user_servers) do
				if not lsp.is_known(name) and type(server_options) == "table" then
					configure(name)
				end
			end

			lsp.apply(settings.current())
			vim.g.mivn_lsp_ready = true
		end,
	},
}
