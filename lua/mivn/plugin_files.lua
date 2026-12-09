-- With plugin_install.uninstall_disabled, the files of plugins that are turned off
-- (or no longer used by MIVN) are deleted after startup to free disk space.
-- Turning a plugin back on reinstalls it: lazy.nvim installs missing plugins on
-- the next start. Enabled plugins that failed to download are reported once,
-- and their shortcuts say so instead of raising a Lua error.
local M = {}

local function french()
	return require("mivn.settings").current().dashboard.language == "fr"
end

-- Folders in lazy.nvim's root that no enabled plugin needs: disabled plugins
-- (lazy.nvim keeps them by default) and leftovers no spec mentions any more.
function M.unused()
	local config = require("lazy.core.config")
	local root = config.options.root .. "/"
	local found = {}
	for name, plugin in pairs(config.spec.disabled or {}) do
		if not config.plugins[name] and plugin.dir and plugin.dir:find(root, 1, true) == 1 then
			found[#found + 1] = plugin.dir
		end
	end
	-- Folders no spec mentions any more. Not when a spec file failed to load: its
	-- plugins drop out of the spec and would look unused.
	local spec_failed = false
	for _, notif in ipairs(config.spec.notifs or {}) do
		spec_failed = spec_failed or notif.level == vim.log.levels.ERROR
	end
	for _, plugin in ipairs(spec_failed and {} or config.to_clean or {}) do
		if not plugin._.is_symlink then
			found[#found + 1] = plugin.dir
		end
	end
	local seen, dirs = {}, {}
	for _, dir in ipairs(found) do
		local stat = vim.uv.fs_lstat(dir)
		if not seen[dir] and stat and stat.type == "directory" then
			seen[dir] = true
			dirs[#dirs + 1] = dir
		end
	end
	return dirs
end

local function size(dir)
	local total = 0
	for name, kind in vim.fs.dir(dir, { depth = math.huge }) do
		if kind == "file" then
			local stat = vim.uv.fs_stat(dir .. "/" .. name)
			total = total + (stat and stat.size or 0)
		end
	end
	return total
end

function M.clean()
	local removed, failed, bytes = {}, {}, 0
	for _, dir in ipairs(M.unused()) do
		local freed = size(dir)
		if pcall(vim.fs.rm, dir, { recursive = true }) then
			removed[#removed + 1] = vim.fs.basename(dir)
			bytes = bytes + freed
		else
			failed[#failed + 1] = vim.fs.basename(dir)
		end
	end
	if #failed > 0 then
		local message = french() and "MIVN : impossible de supprimer %s (droits ou fichier ouvert ?)."
			or "MIVN: could not delete %s (permissions or file in use?)."
		vim.notify(message:format(table.concat(failed, ", ")), vim.log.levels.WARN)
	end
	if #removed > 0 then
		local message = french() and "MIVN : %d extension(s) désactivée(s) supprimée(s), %.0f Mo libérés (%s)."
			or "MIVN: removed %d disabled plugin(s), freed %.0f MB (%s)."
		vim.notify(message:format(#removed, bytes / 1048576, table.concat(removed, ", ")), vim.log.levels.INFO)
	end
	return removed
end

-- Enabled plugins whose download failed (no internet, disk full, …).
function M.missing()
	local found = {}
	for name, plugin in pairs(require("lazy.core.config").plugins) do
		if not plugin._.installed and not plugin._.is_local then
			found[#found + 1] = name
		end
	end
	table.sort(found)
	return found
end

local function missing_message(names)
	return (french() and "MIVN : %s non installé(s) (échec du téléchargement : connexion ou place sur le disque ?). Libère de la place, lance :Lazy install puis redémarre."
		or "MIVN: %s not installed (download failed: no internet or disk full?). Free some space, run :Lazy install, then restart."):format(table.concat(names, ", "))
end

-- Detaches the plugins that are missing: lazy.nvim would raise an error each time
-- one of their events fires (opening a Markdown file, …) and their shortcuts would
-- fail inside MIVN's code. Their shortcuts show the message instead. Returns the
-- names, for the warning shown once the UI is up.
function M.detach_missing()
	local names = M.missing()
	local config = require("lazy.core.config")
	local handler = require("lazy.core.handler")
	local keys = require("lazy.core.handler.keys")
	for _, name in ipairs(names) do
		local plugin = config.plugins[name]
		pcall(handler.disable, plugin)
		for _, key in pairs(keys.resolve(require("lazy.core.plugin").values(plugin, "keys", true))) do
			pcall(vim.keymap.set, key.mode or "n", key.lhs, function()
				vim.notify(missing_message({ name }), vim.log.levels.WARN)
			end, { desc = (key.desc or name) .. " (not installed)" })
		end
	end
	return names
end

local function wanted()
	return require("mivn.settings").current().plugin_install.uninstall_disabled
end

-- Called right after lazy.setup (installs are over). Deleting runs after startup,
-- so it never slows Neovim down; turning the switch on in the settings panel
-- cleans right away. A plugin turned off during the session is still loaded: its
-- files go at the next start.
function M.setup()
	local missing = M.detach_missing()
	local group = vim.api.nvim_create_augroup("MivnPluginFiles", { clear = true })
	vim.api.nvim_create_autocmd("User", {
		group = group,
		pattern = "VeryLazy",
		once = true,
		callback = function()
			if #missing > 0 then
				vim.notify(missing_message(missing), vim.log.levels.WARN)
			end
			vim.defer_fn(function()
				if wanted() then
					M.clean()
				end
			end, 1500)
		end,
	})
	local was_on = wanted()
	vim.api.nvim_create_autocmd("User", {
		group = group,
		pattern = "MivnSettingsReloaded",
		callback = function()
			local on = wanted()
			if on and not was_on then
				M.clean()
			end
			was_on = on
		end,
	})
end

return M
