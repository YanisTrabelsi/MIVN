-- MIVN settings: lua/mivn/user_config.lua merged over settings/defaults.lua,
-- validated by settings/schema.lua, reloaded live when the file is saved.
--
--   get()      a safe copy of the settings
--   current()  the shared table, for hot paths (status line…): never modify it
--   set()      writes one value into user_config.lua (settings/file.lua), then reloads
--   set_many() several values, one write and one reload (settings/profiles.lua)
--
-- After every reload the `User MivnSettingsReloaded` event fires: modules that
-- depend on settings listen to it instead of being called from here.
local M = {}

local defaults = require("mivn.settings.defaults")
local schema = require("mivn.settings.schema")
local file = require("mivn.settings.file")

local config_path = vim.fn.stdpath("config") .. "/lua/mivn/user_config.lua"

-- user_config.lua belongs to the user: it is not tracked by git, so updates never
-- touch it. The first start creates it from the neutral template.
-- When an update moved a user's edits into the template (git sees the switch to the
-- template as a rename), the copy carries them over, then git restores the template.
if not vim.uv.fs_stat(config_path) then
	local root = vim.fn.stdpath("config")
	local template = "lua/mivn/settings/user_config_template.lua"
	if pcall(vim.uv.fs_copyfile, root .. "/" .. template, config_path) and vim.uv.fs_stat(root .. "/.git") then
		pcall(vim.system, { "git", "-C", root, "checkout", "--quiet", "--", template })
	end
end

-- ─── Loading ────────────────────────────────────────────────────────────────

-- Deep merge; lists replace instead of merging.
local function merge(base, override)
	if type(override) ~= "table" then
		return base
	end
	for key, value in pairs(override) do
		if type(value) == "table" and not vim.islist(value) then
			base[key] = merge(type(base[key]) == "table" and base[key] or {}, value)
		else
			base[key] = vim.deepcopy(value)
		end
	end
	return base
end

-- Reads and validates user_config.lua. On error, returns `fallback` and false.
local function read(fallback)
	local chunk, compile_error = loadfile(config_path)
	if not chunk then
		if vim.fn.filereadable(config_path) == 1 then
			vim.notify("MIVN: syntax error in user_config.lua; keeping the last valid settings.\n" .. tostring(compile_error), vim.log.levels.ERROR)
		end
		return vim.deepcopy(fallback or defaults), false
	end
	local ok, loaded = pcall(chunk)
	if not ok or type(loaded) ~= "table" then
		vim.notify("MIVN: user_config.lua must return a Lua table; keeping the last valid settings.", vim.log.levels.ERROR)
		return vim.deepcopy(fallback or defaults), false
	end
	return schema.validate(merge(vim.deepcopy(defaults), loaded)), true
end

local config = read()

-- ─── Reading ────────────────────────────────────────────────────────────────

function M.get()
	return vim.deepcopy(config)
end

function M.current()
	return config
end

function M.path()
	return config_path
end

function M.plugin_enabled(name)
	return config.plugins[name] ~= false
end

function M.plugin_options(name)
	local options = config.plugin_options[name]
	return type(options) == "table" and vim.deepcopy(options) or {}
end

-- ─── Applying changes ───────────────────────────────────────────────────────

-- Plugin switches and plugin options only take effect after a restart: say so.
local function report(previous, quiet)
	local changed = {}
	for name, enabled in pairs(config.plugins) do
		if previous.plugins[name] ~= enabled then
			changed[#changed + 1] = name
		end
	end
	-- Python's long lines need conform (plugins/conform.lua): loaded only at startup.
	local lazy_ok, lazy_config = pcall(require, "lazy.core.config")
	if config.formatting.python_long_lines and not previous.formatting.python_long_lines
		and lazy_ok and not lazy_config.plugins["conform.nvim"] and not vim.tbl_contains(changed, "conform") then
		changed[#changed + 1] = "conform"
	end
	local live = { dashboard = true, catppuccin = true } -- reapplied below without restarting
	local function restartable(options)
		local copy = vim.deepcopy(options)
		for name in pairs(live) do
			copy[name] = nil
		end
		return copy
	end
	if #changed > 0 then
		table.sort(changed)
		vim.notify("MIVN: plugin switches saved (restart Neovim to apply): " .. table.concat(changed, ", "), vim.log.levels.INFO)
	elseif not vim.deep_equal(restartable(previous.plugin_options), restartable(config.plugin_options)) then
		vim.notify("MIVN: plugin options saved. Restart Neovim to apply them.", vim.log.levels.INFO)
	elseif not quiet then
		vim.notify("MIVN settings reloaded.", vim.log.levels.INFO)
	end
end

local function apply(previous, quiet)
	local theme = require("mivn.theme")
	if config.plugins.catppuccin and package.loaded.catppuccin then
		pcall(theme.setup_colorscheme)
	else
		pcall(theme.apply)
	end
	if vim.g.mivn_lsp_ready then
		require("mivn.lsp").apply(config)
		require("mivn.lsp").sync_installs(config)
	end
	pcall(vim.api.nvim_exec_autocmds, "User", { pattern = "MivnSettingsReloaded" })
	report(previous, quiet)
end

-- Turning the arrow keys back on must be earned (ui/arrow_shame.lua), whether the
-- change comes from the panel or from editing the file.
local arrows_confirmed = false

local function guard_arrow_keys(previous, updated, opts)
	if not previous.navigation.disable_arrow_keys or updated.navigation.disable_arrow_keys or arrows_confirmed then
		return
	end
	updated.navigation.disable_arrow_keys = true
	vim.schedule(function()
		require("mivn.ui.arrow_shame").ask(function(accepted)
			if accepted then
				arrows_confirmed = true
				M.reload(opts)
				arrows_confirmed = false
			else
				M.set({ "navigation", "disable_arrow_keys" }, true)
			end
		end)
	end)
end

-- Rereads user_config.lua and applies it. opts.quiet: no "reloaded" message.
function M.reload(opts)
	local previous = vim.deepcopy(config)
	local updated, valid = read(previous)
	if not valid then
		return false
	end
	guard_arrow_keys(previous, updated, opts)
	config = updated
	apply(previous, opts and opts.quiet)
	return true
end

-- Writes one value into user_config.lua and reloads. Returns false when nothing was written.
function M.set(path, value)
	local ok, reason = file.write(config_path, path, value)
	if not ok then
		vim.notify("MIVN: " .. reason, vim.log.levels.WARN)
		return false
	end
	M.reload({ quiet = true })
	return true
end

-- Writes several { path, value } at once (settings profiles), then reloads once.
function M.set_many(entries)
	if #entries == 0 then
		return true
	end
	local ok, reason = file.write_many(config_path, entries)
	if not ok then
		vim.notify("MIVN: " .. reason, vim.log.levels.WARN)
		return false
	end
	M.reload({ quiet = true })
	return true
end

-- ─── Opening ────────────────────────────────────────────────────────────────

function M.open()
	require("mivn.ui.settings_panel").open()
end

function M.open_file()
	vim.cmd("tabedit " .. vim.fn.fnameescape(config_path))
end

vim.api.nvim_create_autocmd("BufWritePost", {
	group = vim.api.nvim_create_augroup("MivnSettings", { clear = true }),
	pattern = "user_config.lua",
	callback = function(event)
		if vim.fn.fnamemodify(vim.api.nvim_buf_get_name(event.buf), ":p") == vim.fn.fnamemodify(config_path, ":p") then
			M.reload()
		end
	end,
})

return M
