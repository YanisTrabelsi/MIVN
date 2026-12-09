-- Language servers: Neovim's vim.lsp.config/enable, servers installed by Mason
-- (in the background, see mivn/lsp.lua). nvim-lspconfig provides the default
-- configuration of each server. Options: plugin_options.lsp.
local settings = require("mivn.settings")
-- cmp-nvim-lsp only with the completion menu: on its own it hooks InsertEnter
-- and requires nvim-cmp, which is not there when completion is off.
local completion = settings.plugin_enabled("completion")

return {
	{
		"neovim/nvim-lspconfig",
		enabled = settings.plugin_enabled("lsp"),
		-- Before the first file is read, so its FileType event finds the servers enabled.
		event = { "BufReadPre", "BufNewFile" },
		cmd = "LspInfo",
		dependencies = completion and { "hrsh7th/cmp-nvim-lsp" } or nil,
		config = function()
			local lsp = require("mivn.lsp")
			local options = settings.plugin_options("lsp")
			local user_servers = lsp.user_servers(settings.current())
			local function table_or_empty(value)
				return type(value) == "table" and value or {}
			end
			-- Servers installed by Mason must be on PATH before the first one starts;
			-- Mason itself loads later (installs, :Mason).
			local mason_bin = (table_or_empty(options.mason).install_root_dir or vim.fn.stdpath("data") .. "/mason") .. "/bin"
			if not vim.env.PATH:find(mason_bin, 1, true) then
				vim.env.PATH = mason_bin .. (vim.fn.has("win32") == 1 and ";" or ":") .. vim.env.PATH
			end
			-- Every LSP float (hover, signature, …) gets the MIVN frame.
			local open_floating_preview = vim.lsp.util.open_floating_preview
			---@diagnostic disable-next-line: duplicate-set-field
			vim.lsp.util.open_floating_preview = function(contents, syntax, opts, ...)
				opts = opts or {}
				opts.border = opts.border or require("mivn.ui.style").border()
				opts.max_width = opts.max_width or 90
				return open_floating_preview(contents, syntax, opts, ...)
			end

			local capabilities = vim.tbl_deep_extend("force",
				completion and require("cmp_nvim_lsp").default_capabilities() or {}, table_or_empty(options.capabilities))
			vim.lsp.config("*", { capabilities = capabilities })

			-- MIVN defaults per server; user options are merged on top.
			local defaults = {
				lua_ls = { settings = { Lua = { diagnostics = { globals = { "vim" } } } } },
				-- clangd logs every request to stderr by default, which fills the LSP log.
				clangd = { cmd = { "clangd", "--log=error" } },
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
			lsp.sync_installs(settings.current())
			vim.g.mivn_lsp_ready = true
		end,
	},
	{
		-- Installs language servers (mivn/lsp.lua) and tools (debugpy); loaded on first use.
		"williamboman/mason.nvim",
		enabled = settings.plugin_enabled("lsp") or settings.plugin_enabled("python_debug"),
		cmd = { "Mason", "MasonInstall", "MasonUninstall", "MasonUpdate", "MasonLog" },
		opts = function()
			local options = settings.plugin_options("lsp")
			return vim.tbl_deep_extend("force", {
				ui = { border = require("mivn.ui.style").border(), backdrop = 100, icons = { package_installed = "●", package_pending = "◐", package_uninstalled = "○" } },
			}, type(options.mason) == "table" and options.mason or {})
		end,
	},
}
