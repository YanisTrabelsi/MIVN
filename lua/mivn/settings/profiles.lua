-- Settings profiles: a named set of values (same shape as user_config.lua, only
-- plain values: booleans, numbers, strings), applied by writing them into
-- user_config.lua (comments kept, one write, one reload).
--   built-in   zen, writing, focus, minimal, perf, present, classic, demo,
--              default: look and editor only, never plugins (turning one off
--              could uninstall it) nor languages. Each starts from your own
--              settings ("custom", saved when you first switch away from them),
--              so hopping between built-in profiles never stacks them
--   custom     your own settings; applying it brings them back
--   saved      every plain setting of the moment but plugins, languages,
--              installs and updates (switching those installs or deletes
--              files), in stdpath("data")/profiles/<name>.lua
--   previous   saved automatically before each apply: applying it undoes it
-- Export writes a profile to any file; import reads one (the file runs with an
-- empty environment: no access to Neovim or files; only known settings are kept).
-- Used by :MivnProfile (commands.lua) and the settings panel (Advanced).
local M = {}

local defaults = require("mivn.settings.defaults")

local PREVIOUS = "previous"
local CUSTOM = "custom"
-- What built-in profiles change, on top of your own settings ("custom").
local BASE_GROUPS = { "theme", "styles", "dashboard", "animations", "visuals", "statusline", "editor", "diagnostics", "key_history" }
-- Never part of a profile: switching them installs, uninstalls or deletes files.
local EXCLUDED = { plugins = true, languages = true, plugin_install = true, language_servers = true, updates = true }

local function language()
	return require("mivn.settings").current().dashboard.language
end

local function tr(entry)
	return entry[language()] or entry.en
end

local function notify(message, level)
	vim.notify("MIVN: " .. message, level or vim.log.levels.INFO)
end

-- ─── Plain settings ─────────────────────────────────────────────────────────

-- Every plain setting of `reference` (defaults): { path, … }, sorted. Free-form
-- tables (plugin_options), lists and the EXCLUDED groups are not part of profiles.
local function leaves(reference, prefix, found)
	found, prefix = found or {}, prefix or {}
	for key, value in pairs(reference) do
		local path = vim.list_extend(vim.deepcopy(prefix), { key })
		local excluded = #prefix == 0 and EXCLUDED[key]
		if type(value) == "table" then
			if key ~= "plugin_options" and not vim.islist(value) and not excluded then
				leaves(value, path, found)
			end
		else
			found[#found + 1] = path
		end
	end
	table.sort(found, function(a, b) return table.concat(a, ".") < table.concat(b, ".") end)
	return found
end

local function get(tbl, path)
	for _, key in ipairs(path) do
		if type(tbl) ~= "table" then
			return nil
		end
		tbl = tbl[key]
	end
	return tbl
end

local function put(tbl, path, value)
	for depth = 1, #path - 1 do
		tbl[path[depth]] = type(tbl[path[depth]]) == "table" and tbl[path[depth]] or {}
		tbl = tbl[path[depth]]
	end
	tbl[path[#path]] = value
end

-- Profile from a list of { "a.b", value } (or a whole group copied from `from`).
local function build(values)
	local profile = {}
	for _, entry in ipairs(values) do
		put(profile, vim.split(entry[1], ".", { plain = true }), entry[2])
	end
	return profile
end

local function every(group, value, except)
	local found = {}
	for key, default in pairs(defaults[group]) do
		if type(default) == "boolean" and not (except and except[key]) then
			found[#found + 1] = { group .. "." .. key, value }
		end
	end
	return found
end

-- ─── Built-in profiles ──────────────────────────────────────────────────────
-- Each one (but perf, which only removes costs, and default) decides every
-- on-screen element: screen(false) or screen(true) first, then what its name
-- needs. Later values win. What is not on screen (tabs, clipboard, auto-save,
-- colors…) stays yours.

-- Every on-screen switch at once: bars, number column, effects, animations,
-- key history, editor marks, start screen extras.
local function screen(on)
	local values = every("visuals", on, { trailing_whitespace = true })
	vim.list_extend(values, every("animations", on))
	vim.list_extend(values, {
		{ "visuals.trailing_whitespace", false },
		{ "animations.window_open", on and "grow" or "off" },
		{ "key_history.enabled", on },
		{ "editor.line_numbers", on }, { "editor.relative_numbers", on }, { "editor.cursorline", on },
		{ "editor.highlight_yank", on }, { "editor.animated_scroll", on },
		{ "editor.show_invisibles", false }, { "editor.color_column", 0 }, { "editor.inlay_hints", false },
		{ "editor.search_highlight", true },
		{ "diagnostics.virtual_text", on }, { "diagnostics.virtual_lines", false }, { "diagnostics.signs", on },
		{ "diagnostics.underline", true }, { "diagnostics.min_severity", "hint" },
		{ "dashboard.animation.enabled", on }, { "dashboard.tip", on }, { "dashboard.key_hints", on },
	})
	for key in pairs(defaults.dashboard.panels) do
		values[#values + 1] = { "dashboard.panels." .. key, on }
	end
	return values
end

-- { "visuals.<name>", value } for each name.
local function visuals(value, names)
	return vim.tbl_map(function(name) return { "visuals." .. name, value } end, names)
end

local function with(...)
	local values = {}
	for _, list in ipairs({ ... }) do
		vim.list_extend(values, list)
	end
	return values
end

-- Only the text: no bar, number, sign, diagnostic text, spell mark, effect,
-- motion or key history; only errors stay (underlined).
local function zen()
	return with(screen(false), {
		{ "editor.wrap", true }, { "editor.spell", false }, { "editor.scrolloff", 10 },
		{ "diagnostics.min_severity", "error" },
	})
end

local builtin = {
	{
		name = "zen",
		description = { en = "Only the text: no bar, number, sign, effect or motion", fr = "Juste le texte : ni barre, ni numéro, ni signe, ni effet, ni animation" },
		values = zen,
	},
	{
		name = "writing",
		description = { en = "For prose: zen with spell check and the file name", fr = "Pour écrire : zen avec correcteur et nom du fichier" },
		values = function()
			return with(zen(), visuals(true, { "statusline", "status_file" }), {
				{ "editor.spell", true }, { "diagnostics.underline", false },
			})
		end,
	},
	{
		name = "focus",
		description = { en = "Code only: numbers, errors, current block; the rest dimmed or gone", fr = "Le code seul : numéros, erreurs, bloc courant ; le reste atténué ou masqué" },
		values = function()
			return with(screen(false), visuals(true, {
				"statusline", "status_mode", "status_file", "status_diagnostics", "search_count", "macro_indicator",
				"block_frame", "dim_inactive", "cursorline_active_only",
			}), {
				{ "editor.line_numbers", true }, { "editor.relative_numbers", true }, { "editor.cursorline", true },
				{ "editor.scrolloff", 8 },
				{ "diagnostics.virtual_text", true }, { "diagnostics.signs", true }, { "diagnostics.min_severity", "warn" },
			})
		end,
	},
	{
		name = "minimal",
		description = { en = "Sober but complete: plain bars, git, numbers; no effects or motion", fr = "Sobre mais complet : barres simples, git, numéros ; sans effets ni animation" },
		values = function()
			return with(screen(false), visuals(true, {
				"statusline", "status_mode", "status_file", "git_branch", "status_diagnostics", "search_count",
				"selection_count", "macro_indicator", "tabline", "git_signs",
			}), {
				{ "styles.statusline", "minimal" }, { "styles.tabline", "minimal" },
				{ "editor.line_numbers", true }, { "editor.relative_numbers", true }, { "editor.cursorline", true },
				{ "diagnostics.virtual_text", true }, { "diagnostics.signs", true },
				{ "dashboard.panels.project", true }, { "dashboard.panels.recent_files", true }, { "dashboard.key_hints", true },
			})
		end,
	},
	{
		name = "perf",
		description = { en = "Fastest: your look, minus everything that costs (motion, live effects)", fr = "Rapide : ton look, sans ce qui coûte (animations, effets en direct)" },
		values = function()
			return with(every("animations", false), visuals(false, {
				"dim_inactive", "cursor_word", "scrollbar", "scroll_gauge", "color_preview", "selection_hint",
				"number_gradient", "indent_guides", "block_frame", "clock", "yank_fade", "git_diff",
			}), {
				{ "animations.window_open", "off" }, { "key_history.enabled", false },
				{ "editor.animated_scroll", false }, { "editor.inlay_hints", false },
				{ "diagnostics.update_in_insert", false },
				{ "dashboard.animation.enabled", false }, { "dashboard.panels.cpu", false },
				{ "dashboard.panels.memory", false }, { "dashboard.panels.system", false },
			})
		end,
	},
	{
		name = "present",
		description = { en = "Screen sharing: the keys you type shown, absolute numbers, file paths, no motion", fr = "Partage d'écran : touches tapées affichées, numéros absolus, chemins, sans animation" },
		values = function()
			return with(screen(true), every("animations", false), visuals(false, {
				"dim_inactive", "cursorline_active_only", "clock", "number_gradient", "scroll_gauge", "lsp_servers",
			}), {
				{ "animations.window_open", "off" }, { "editor.animated_scroll", false },
				{ "key_history.enabled", true },
				{ "editor.relative_numbers", false }, { "editor.scrolloff", 8 },
				{ "statusline.file_name", "relative" },
				{ "dashboard.animation.enabled", false }, { "dashboard.panels.cpu", false },
				{ "dashboard.panels.memory", false }, { "dashboard.panels.system", false },
			})
		end,
	},
	{
		name = "classic",
		description = { en = "Plain Vim: simple borders and bars, no icons, pills, effects or motion", fr = "Vim sobre : bords et barres simples, sans icônes, pastilles, effets ni animation" },
		values = function()
			return with(screen(false), visuals(true, {
				"statusline", "status_mode", "status_file", "git_branch", "status_diagnostics", "file_type",
				"search_count", "selection_count", "macro_indicator", "tabline", "git_signs",
			}), {
				{ "styles.borders", "single" }, { "styles.titles", "text" }, { "styles.statusline", "minimal" },
				{ "styles.tabline", "minimal" }, { "styles.completion", "plain" }, { "styles.diagnostics", "plain" },
				{ "styles.which_key", "classic" }, { "styles.cmdline", "classic" },
				{ "editor.line_numbers", true }, { "editor.relative_numbers", false }, { "editor.cursorline", false },
				{ "editor.highlight_yank", true },
				{ "diagnostics.virtual_text", true }, { "diagnostics.signs", true },
			})
		end,
	},
	{
		name = "demo",
		description = { en = "Everything on: every bar, effect, animation and panel, to show MIVN off", fr = "Tout activé : chaque barre, effet, animation et panneau, pour montrer MIVN" },
		values = function()
			-- Beyond the defaults: slower, smoother motion (easier to see), the
			-- sliding window opening, inlay hints, the brighter start screen.
			return with(screen(true), {
				{ "animations.window_open", "slide" }, { "animations.duration_ms", 260 }, { "animations.fps", 120 },
				{ "editor.inlay_hints", true },
				{ "dashboard.show_logo", true }, { "dashboard.animation.effect", "glow" }, { "dashboard.animation.fps", 30 },
				{ "dashboard.meter_colors", "heat" },
			})
		end,
	},
	{
		name = "default",
		description = { en = "MIVN's defaults for the look and the editor (plugins and languages untouched)", fr = "Valeurs par défaut de MIVN pour le look et l'éditeur (extensions et langages intacts)" },
		values = function()
			local values = {}
			for _, group in ipairs(BASE_GROUPS) do
				for _, path in ipairs(leaves(defaults[group], { group })) do
					values[#values + 1] = { table.concat(path, "."), get(defaults, path) }
				end
			end
			return values
		end,
	},
}

local function find_builtin(name)
	for _, profile in ipairs(builtin) do
		if profile.name == name then
			return profile
		end
	end
end

-- ─── Saved profiles ─────────────────────────────────────────────────────────

function M.dir()
	return vim.fn.stdpath("data") .. "/profiles"
end

local function path_of(name)
	return M.dir() .. "/" .. name .. ".lua"
end

local function valid_name(name)
	return type(name) == "string" and name:match("^[%w_%-]+$") ~= nil
end

-- Lua source of a profile table: nested, sorted, tab-indented.
local function serialize(tbl, indent)
	indent = indent or ""
	local keys = vim.tbl_keys(tbl)
	table.sort(keys)
	local lines = {}
	for _, key in ipairs(keys) do
		local value = tbl[key]
		local name = key:match("^[%a_][%w_]*$") and key or ("[%q]"):format(key)
		if type(value) == "table" then
			lines[#lines + 1] = indent .. "\t" .. name .. " = {"
			vim.list_extend(lines, serialize(value, indent .. "\t"))
			lines[#lines + 1] = indent .. "\t},"
		else
			local shown = type(value) == "string" and ("%q"):format(value) or tostring(value)
			lines[#lines + 1] = indent .. "\t" .. name .. " = " .. shown .. ","
		end
	end
	return lines
end

-- is_active() results, cleared when the settings or a profile file change
-- (panels ask on every redraw; built-ins re-read "custom" each time).
local active_cache
local function invalidate()
	active_cache = nil
end

local function write(file, name, profile)
	invalidate()
	vim.fn.mkdir(vim.fn.fnamemodify(file, ":h"), "p")
	local lines = { ("-- MIVN settings profile %q (:MivnProfile import <this file>)."):format(name), "return {" }
	vim.list_extend(lines, serialize(profile))
	lines[#lines + 1] = "}"
	return pcall(vim.fn.writefile, lines, file) and vim.fn.filereadable(file) == 1
end

-- Reads a profile file without running its code: empty environment, data only.
local function read(file)
	local ok, lines = pcall(vim.fn.readfile, file)
	if not ok then
		return nil, "cannot read " .. file
	end
	local chunk, err = load(table.concat(lines, "\n"), "=" .. vim.fn.fnamemodify(file, ":t"), "t", {})
	if not chunk then
		return nil, tostring(err)
	end
	local run_ok, profile = pcall(chunk)
	if not run_ok or type(profile) ~= "table" then
		return nil, vim.fn.fnamemodify(file, ":t") .. " must return a table of settings"
	end
	return profile
end

-- Only known plain settings, checked like user_config.lua (schema): wrong
-- types, unknown choices and out-of-range numbers are dropped.
local function clean(profile)
	local schema = require("mivn.settings.schema")
	local validated = schema.validate(vim.tbl_deep_extend("force", vim.deepcopy(defaults), profile))
	local entries = {}
	for _, path in ipairs(leaves(defaults)) do
		local wanted = get(profile, path)
		if wanted ~= nil and get(validated, path) == wanted then
			entries[#entries + 1] = { path, wanted }
		end
	end
	return entries
end

-- Every plain setting as it is now.
local function snapshot()
	local current = require("mivn.settings").current()
	local profile = {}
	for _, path in ipairs(leaves(defaults)) do
		put(profile, path, get(current, path))
	end
	return profile
end

-- ─── Public API ─────────────────────────────────────────────────────────────

-- Every profile: { name, description, builtin }, built-in first.
function M.list()
	local found = {}
	for _, profile in ipairs(builtin) do
		found[#found + 1] = { name = profile.name, description = tr(profile.description), builtin = true }
	end
	local saved = {}
	for _, file in ipairs(vim.fn.glob(M.dir() .. "/*.lua", false, true)) do
		saved[#saved + 1] = vim.fn.fnamemodify(file, ":t:r")
	end
	local rank = { [CUSTOM] = 0, [PREVIOUS] = 2 } -- custom first, previous last
	table.sort(saved, function(a, b)
		if (rank[a] or 1) ~= (rank[b] or 1) then
			return (rank[a] or 1) < (rank[b] or 1)
		end
		return a < b
	end)
	local descriptions = {
		[PREVIOUS] = { en = "Settings before the last profile applied (undo)", fr = "Réglages d'avant le dernier profil appliqué (annuler)" },
		[CUSTOM] = { en = "Your own settings, kept when you switch to a built-in profile", fr = "Tes propres réglages, gardés quand tu passes à un profil fourni" },
	}
	for _, name in ipairs(saved) do
		if not find_builtin(name) then
			found[#found + 1] = { name = name, description = tr(descriptions[name] or { en = "Saved profile", fr = "Profil enregistré" }) }
		end
	end
	return found
end

-- Built-in mode: the name of the built-in profile last applied (in a marker
-- file), or nil once you are back on your own settings or a saved profile.
local function marker()
	return M.dir() .. "/.builtin"
end

local function builtin_mode()
	local ok, lines = pcall(vim.fn.readfile, marker())
	return ok and lines[1] and find_builtin(lines[1]) and lines[1] or nil
end

local function set_builtin_mode(name)
	if name then
		vim.fn.mkdir(M.dir(), "p")
		pcall(vim.fn.writefile, { name }, marker())
	else
		vim.fn.delete(marker())
	end
end

-- Your settings for the groups built-in profiles change: the "custom" profile
-- (saved when you first left your own settings), else the settings of now.
local function base()
	local own = vim.fn.filereadable(path_of(CUSTOM)) == 1 and read(path_of(CUSTOM)) or snapshot()
	local kept = {}
	for _, group in ipairs(BASE_GROUPS) do
		kept[group] = type(own[group]) == "table" and vim.deepcopy(own[group]) or nil
	end
	return kept
end

-- Is `name` what the settings are now (every value it sets is the current one)?
local function compute_active(name)
	local profile = M.get(name)
	if not profile then
		return false
	end
	local current = require("mivn.settings").current()
	local entries = clean(profile)
	for _, entry in ipairs(entries) do
		if get(current, entry[1]) ~= entry[2] then
			return false
		end
	end
	return #entries > 0
end

local cache_hooked = false
function M.is_active(name)
	if not cache_hooked then
		cache_hooked = true
		vim.api.nvim_create_autocmd("User", {
			group = vim.api.nvim_create_augroup("MivnProfilesCache", { clear = true }),
			pattern = "MivnSettingsReloaded",
			callback = invalidate,
		})
	end
	active_cache = active_cache or {}
	if active_cache[name] == nil then
		active_cache[name] = compute_active(name)
	end
	return active_cache[name]
end

function M.names()
	return vim.tbl_map(function(profile) return profile.name end, M.list())
end

-- The profile table of `name`, or nil and a reason.
function M.get(name)
	local profile = find_builtin(name)
	if profile then
		-- Built-in profiles start from your settings ("custom"), so switching from
		-- one to another never keeps what the first one turned off; "default"
		-- starts from MIVN's defaults (its values are all of them).
		local values = build(profile.values())
		return name == "default" and values or vim.tbl_deep_extend("force", base(), values)
	end
	if not valid_name(name) or vim.fn.filereadable(path_of(name)) == 0 then
		return nil, ("no profile named %q"):format(tostring(name))
	end
	return read(path_of(name))
end

function M.apply(name)
	local is_builtin = find_builtin(name) ~= nil
	local active = builtin_mode()
	if is_builtin and not active then
		write(path_of(CUSTOM), CUSTOM, snapshot()) -- leaving your own settings: keep them
	elseif is_builtin then
		-- From one built-in to another: what you changed meanwhile that the active
		-- one does not set is yours, so "custom" takes it (else it would be undone).
		local own = read(path_of(CUSTOM))
		if own then
			local sets = build(find_builtin(active).values())
			local now = snapshot()
			for _, path in ipairs(leaves(defaults)) do
				if get(sets, path) == nil then
					put(own, path, get(now, path))
				end
			end
			write(path_of(CUSTOM), CUSTOM, own)
		end
	end
	local profile, err = M.get(name)
	if not profile then
		return notify(err, vim.log.levels.WARN)
	end
	local current = require("mivn.settings").current()
	local changes = {}
	for _, entry in ipairs(clean(profile)) do
		if get(current, entry[1]) ~= entry[2] then
			changes[#changes + 1] = entry
		end
	end
	if #changes == 0 then
		set_builtin_mode(is_builtin and name or nil)
		return notify(("profile %q: nothing to change"):format(name))
	end
	local before = snapshot()
	if require("mivn.settings").set_many(changes) then
		write(path_of(PREVIOUS), PREVIOUS, before) -- undo: apply "previous"
		set_builtin_mode(is_builtin and name or nil)
		notify(("profile %q applied: %d setting%s changed (undo: :MivnProfile apply %s)"):format(
			name, #changes, #changes > 1 and "s" or "", PREVIOUS))
	end
end

-- Saves every plain setting of the moment (but the EXCLUDED groups) as `name`.
function M.save(name)
	if not valid_name(name) or find_builtin(name) or name == PREVIOUS or name == CUSTOM then
		return notify(("%q: use letters, digits, - and _, and not a built-in name (nor previous, custom)"):format(tostring(name)), vim.log.levels.WARN)
	end
	if write(path_of(name), name, snapshot()) then
		notify(("profile %q saved (%s)"):format(name, vim.fn.fnamemodify(path_of(name), ":~")))
	else
		notify("could not write " .. path_of(name), vim.log.levels.ERROR)
	end
end

function M.delete(name)
	if find_builtin(name) then
		return notify(("%q is built in"):format(name), vim.log.levels.WARN)
	end
	invalidate()
	if not valid_name(name) or vim.fn.delete(path_of(name)) ~= 0 then
		return notify(("no saved profile named %q"):format(tostring(name)), vim.log.levels.WARN)
	end
	notify(("profile %q deleted"):format(name))
end

-- Writes profile `name` ("current" = the settings of the moment) to `file`.
function M.export(name, file)
	local profile, err
	if name == "current" then
		profile = snapshot()
	else
		profile, err = M.get(name)
	end
	if not profile then
		return notify(err, vim.log.levels.WARN)
	end
	file = vim.fn.fnamemodify(vim.fn.expand(file), ":p")
	if write(file, name, profile) then
		notify(("profile %q exported to %s"):format(name, vim.fn.fnamemodify(file, ":~")))
	else
		notify("could not write " .. file, vim.log.levels.ERROR)
	end
end

-- Copies a profile file into the saved profiles, as `name` (default: its file name).
function M.import(file, name)
	file = vim.fn.fnamemodify(vim.fn.expand(file), ":p")
	local profile, err = read(file)
	if not profile then
		return notify(err, vim.log.levels.WARN)
	end
	if not name then
		-- From the file name; an exported built-in (mivn-profile-zen.lua) or
		-- custom/previous gets a suffix, since those names are reserved.
		name = vim.fn.fnamemodify(file, ":t:r"):gsub("^mivn%-profile%-", ""):gsub("[^%w_%-]", "_")
		if find_builtin(name) or name == PREVIOUS or name == CUSTOM then
			name = name .. "-imported"
		end
	end
	if not valid_name(name) or find_builtin(name) or name == PREVIOUS or name == CUSTOM then
		return notify(("%q: choose another name (:MivnProfile import <file> <name>)"):format(name), vim.log.levels.WARN)
	end
	local kept = {}
	for _, entry in ipairs(clean(profile)) do
		put(kept, entry[1], entry[2])
	end
	if next(kept) == nil then
		return notify(vim.fn.fnamemodify(file, ":t") .. " has no MIVN setting", vim.log.levels.WARN)
	end
	if write(path_of(name), name, kept) then
		notify(("profile %q imported: :MivnProfile apply %s"):format(name, name))
	end
end

-- ─── Pickers (settings panel, :MivnProfile without arguments) ────────────────

local function pick(prompt, profiles, on_choice)
	vim.ui.select(profiles, {
		prompt = prompt,
		format_item = function(profile)
			return ("%-10s %s"):format(profile.name, profile.description)
		end,
	}, function(profile)
		if profile then
			on_choice(profile.name)
		end
	end)
end

-- The profiles panel (ui/profiles.lua): every profile, the active one marked.
function M.pick_apply()
	require("mivn.ui.profiles").open()
end

function M.pick_save(done)
	vim.ui.input({ prompt = tr({ en = "Profile name: ", fr = "Nom du profil : " }) }, function(name)
		if name and name ~= "" then
			M.save(vim.trim(name))
		end
		if done then
			done()
		end
	end)
end

-- Asks where to write profile `name`.
function M.ask_export(name, done)
	vim.ui.input({ prompt = tr({ en = "Export to: ", fr = "Exporter vers : " }), default = "~/mivn-profile-" .. name .. ".lua", completion = "file" }, function(file)
		if file and file ~= "" then
			M.export(name, file)
		end
		if done then
			done()
		end
	end)
end

function M.pick_export()
	local profiles = M.list()
	table.insert(profiles, 1, { name = "current", description = tr({ en = "The settings of the moment", fr = "Les réglages actuels" }) })
	pick(tr({ en = "Export a profile", fr = "Exporter un profil" }), profiles, M.ask_export)
end

function M.pick_import(done)
	vim.ui.input({ prompt = tr({ en = "Profile file: ", fr = "Fichier de profil : " }), default = "~/", completion = "file" }, function(file)
		if file and file ~= "" then
			M.import(file)
		end
		if done then
			done()
		end
	end)
end

function M.pick_delete()
	local saved = vim.tbl_filter(function(profile) return not profile.builtin end, M.list())
	if #saved == 0 then
		return notify(tr({ en = "no saved profile", fr = "aucun profil enregistré" }))
	end
	pick(tr({ en = "Delete a profile", fr = "Supprimer un profil" }), saved, M.delete)
end

-- :MivnProfile [apply|save|delete|export|import|list] …
function M.command(args)
	local action, first, second = args[1], args[2], args[3]
	if not action then
		return M.pick_apply()
	elseif action == "list" then
		local lines = vim.tbl_map(function(profile) return ("%-10s %s"):format(profile.name, profile.description) end, M.list())
		return notify("profiles\n" .. table.concat(lines, "\n"))
	end
	-- With a name: act on it; without: ask (the profiles panel for apply).
	local actions = {
		apply = { M.apply, M.pick_apply },
		save = { M.save, M.pick_save },
		delete = { M.delete, M.pick_delete },
		import = { function() M.import(first, second) end, M.pick_import },
		export = { function() M.export(first, second) end, M.pick_export, needs = 2 },
	}
	local chosen = actions[action]
	if action == "export" and first and not second then
		return M.ask_export(first) -- a name but no file: ask where
	end
	if chosen then
		if (chosen.needs == 2 and first and second) or (chosen.needs ~= 2 and first) then
			chosen[1](first)
		else
			chosen[2]()
		end
		return
	end
	notify("usage: :MivnProfile [apply|save|delete|export|import|list] …", vim.log.levels.WARN)
end

function M.complete(lead, line)
	local words = vim.split(line, "%s+", { trimempty = true })
	local position = #words + (line:match("%s$") and 1 or 0)
	local candidates = {}
	if position == 2 then
		candidates = { "apply", "save", "delete", "export", "import", "list" }
	elseif position == 3 and (words[2] == "apply" or words[2] == "export" or words[2] == "delete") then
		candidates = M.names()
		if words[2] == "export" then
			table.insert(candidates, 1, "current")
		end
	elseif (position == 3 and words[2] == "import") or (position == 4 and words[2] == "export") then
		return vim.fn.getcompletion(lead, "file")
	end
	return vim.tbl_filter(function(candidate) return candidate:find(lead, 1, true) == 1 end, candidates)
end

return M
