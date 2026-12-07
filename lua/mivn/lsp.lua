-- Language servers: which ones MIVN knows, how they map to `languages` in
-- user_config.lua, and whether each should run. Used at startup by plugins/lsp.lua
-- and again by settings.lua when user_config.lua is saved.
local M = {}

-- `mason = false`: installed outside Mason (asm-lsp comes from brew/cargo).
M.servers = {
	{ name = "asm_lsp", languages = { "assembly" }, mason = false },
	{ name = "clangd", languages = { "c", "cpp" } },
	{ name = "pyright", languages = { "python" } },
	{ name = "bashls", languages = { "bash" } },
	{ name = "lua_ls", languages = { "lua" } },
}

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
local function wanted(name, config, user)
	if not config.plugins.lsp then
		return false
	end
	local options = user[name]
	if type(options) == "table" and options.enabled ~= nil then
		return options.enabled == true
	end
	for _, language in ipairs(known[name] and known[name].languages or {}) do
		if config.languages[language] then
			return true
		end
	end
	return false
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
