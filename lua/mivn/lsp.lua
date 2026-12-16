-- Language servers: which ones MIVN knows, how they map to `languages` in
-- user_config.lua, whether each should run, and which ones Mason installs.
-- Used at startup by plugins/lsp.lua and again by settings.lua when
-- user_config.lua is saved.
local M = {}

-- `mason = false`: installed outside Mason (asm-lsp comes from brew/cargo).
-- `package`: Mason package name.
M.servers = {
	{ name = "asm_lsp", languages = { "assembly" }, mason = false },
	{ name = "clangd", languages = { "c", "cpp" }, package = "clangd" },
	{ name = "pyright", languages = { "python" }, package = "pyright" },
	{ name = "bashls", languages = { "bash" }, package = "bash-language-server" },
	{ name = "lua_ls", languages = { "lua" }, package = "lua-language-server" },
	{ name = "ts_ls", languages = { "javascript", "typescript" }, package = "typescript-language-server" },
	{ name = "html", languages = { "html" }, package = "html-lsp" },
	{ name = "cssls", languages = { "css" }, package = "css-lsp" },
	{ name = "emmet_language_server", languages = { "html", "css" }, package = "emmet-language-server" },
}

-- Tools (not servers) Mason installs for a language: formatters and linters,
-- each while `wanted(config)` is true.
M.tools = {
	{ package = "prettier", languages = { "javascript", "typescript", "html", "css" },
		wanted = function(config) return config.plugins.conform end },
	-- Python formatter of conform (ruff_format), also used to wrap long Python
	-- lines (formatting.python_long_lines, mivn/long_lines.lua).
	{ package = "ruff", languages = { "python" },
		wanted = function(config) return config.plugins.conform or config.formatting.python_long_lines end },
	-- Linters used by nvim-lint (plugins/nvim-lint.lua; selene's config in lint/selene/).
	{ package = "flake8", languages = { "python" },
		wanted = function(config) return config.plugins.lint end },
	{ package = "selene", languages = { "lua" },
		wanted = function(config) return config.plugins.lint end },
}

local function language_on(languages, config)
	for _, language in ipairs(languages) do
		if config.languages[language] then
			return true
		end
	end
	return false
end

local known = {}
for _, server in ipairs(M.servers) do
	known[server.name] = server
end

local function linux_arm()
	local uname = vim.uv.os_uname()
	return uname.sysname == "Linux" and uname.machine == "aarch64"
end

-- Mason has no clangd build for Linux aarch64; asm-lsp must be on PATH.
function M.can_install(name)
	local server = known[name]
	return not (server and server.mason == false) and not (name == "clangd" and linux_arm())
end

function M.can_run(name)
	if name == "asm_lsp" then
		return vim.fn.exepath("asm-lsp") ~= ""
	end
	return name ~= "clangd" or not linux_arm() or vim.fn.executable("clangd") == 1
end

-- User options for servers, from plugin_options.lsp.servers.
function M.user_servers(config)
	local lsp = config.plugin_options.lsp
	return type(lsp) == "table" and type(lsp.servers) == "table" and lsp.servers or {}
end

function M.is_known(name)
	return known[name] ~= nil
end

-- A server's own `enabled` wins; otherwise any of its languages turns it on.
-- Extra (unknown) servers run only with `enabled = true`.
local function wanted_by_languages(name, config, user)
	local options = user[name]
	if type(options) == "table" and options.enabled ~= nil then
		return options.enabled == true
	end
	return language_on(known[name] and known[name].languages or {}, config)
end

local function wanted(name, config, user)
	return config.plugins.lsp and wanted_by_languages(name, config, user)
end

-- Should `name` be installed? With language_servers.uninstall_disabled, only
-- the servers that are wanted; otherwise all of them.
function M.should_install(name, config)
	if not M.can_install(name) then
		return false
	end
	if not config.language_servers.uninstall_disabled then
		return true
	end
	return wanted_by_languages(name, config, M.user_servers(config))
end

-- Mason package of every server MIVN should install: the known servers (or the
-- list in plugin_options.lsp.ensure_installed; false = none), plus extra servers
-- with `ensure_installed = true`.
local function packages_to_install(config, registry)
	local lsp_options = config.plugin_options.lsp
	local ensure -- nil, false (never) or a list of names
	if type(lsp_options) == "table" then
		ensure = lsp_options.ensure_installed
	end
	local packages = {}
	for _, server in ipairs(M.servers) do
		local listed = type(ensure) == "table" and vim.tbl_contains(ensure, server.name)
		if server.package and (listed or (ensure ~= false and type(ensure) ~= "table" and M.should_install(server.name, config))) then
			packages[server.package] = true
		end
	end
	if ensure ~= false and type(ensure) ~= "table" then
		for _, tool in ipairs(M.tools) do
			if tool.wanted(config) and (not config.language_servers.uninstall_disabled or language_on(tool.languages, config)) then
				packages[tool.package] = true
			end
		end
	end
	local extra = {}
	for name, options in pairs(M.user_servers(config)) do
		if not known[name] and type(options) == "table" and options.ensure_installed == true then
			extra[name] = true
		end
	end
	if type(ensure) == "table" then
		for _, name in ipairs(ensure) do
			if not known[name] then
				extra[name] = true
			end
		end
	end
	if next(extra) then
		for _, spec in ipairs(registry.get_all_package_specs()) do
			local server = vim.tbl_get(spec, "neovim", "lspconfig")
			if server and extra[server] then
				packages[spec.name] = true
				extra[server] = nil
			end
		end
		for name in pairs(extra) do
			vim.notify(("MIVN: no Mason package for the language server %q."):format(name), vim.log.levels.WARN)
		end
	end
	return packages
end

-- Brings Mason in line with the settings, in the background: installs the servers
-- MIVN should install and, with language_servers.uninstall_disabled, removes the
-- servers of disabled languages. Turning the whole LSP plugin off changes nothing.
function M.sync_installs(config)
	if not config.plugins.lsp then
		return
	end
	-- Deferred: loading Mason costs a few milliseconds, kept off the startup path.
	vim.defer_fn(function()
		local ok, registry = pcall(require, "mason-registry")
		if not ok then
			return
		end
		registry.refresh(vim.schedule_wrap(function()
			local wanted_packages = packages_to_install(config, registry)
			for name in pairs(wanted_packages) do
				local found, package = pcall(registry.get_package, name)
				if found and not package:is_installed() and not package:is_installing() then
					vim.notify(("MIVN: %s installing…"):format(name), vim.log.levels.INFO)
					package:install({}, vim.schedule_wrap(function(success)
						if success then
							vim.notify(("MIVN: %s installed."):format(name), vim.log.levels.INFO)
							pcall(M.apply, require("mivn.settings").current())
						end
					end))
				end
			end
			if not config.language_servers.uninstall_disabled then
				return
			end
			for _, server in ipairs(M.servers) do
				local found, package = server.package ~= nil, nil
				if found then
					found, package = pcall(registry.get_package, server.package)
				end
				-- A package still wanted (listed in ensure_installed) is kept: no
				-- install / uninstall at every reload.
				if found and package and not wanted_packages[server.package] and not M.should_install(server.name, config)
					and package:is_installed() and not package:is_uninstalling() then
					pcall(vim.lsp.enable, server.name, false)
					package:uninstall({}, vim.schedule_wrap(function(success, err)
						vim.notify(success and ("MIVN: %s uninstalled."):format(server.package)
							or ("MIVN: %s: %s"):format(server.package, tostring(err)),
							success and vim.log.levels.INFO or vim.log.levels.ERROR)
					end))
				end
			end
		end))
	end, 300)
end

-- Enables or disables every server according to `config` (settings.current()).
function M.apply(config)
	local user = M.user_servers(config)
	for _, server in ipairs(M.servers) do
		pcall(vim.lsp.enable, server.name, M.can_run(server.name) and wanted(server.name, config, user))
	end
	for name, options in pairs(user) do
		if not known[name] and type(options) == "table" then
			pcall(vim.lsp.enable, name, wanted(name, config, user))
		end
	end
end

return M
