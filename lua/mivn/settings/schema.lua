-- Validation of user_config.lua. Every value is checked against settings/defaults.lua:
--   choices  must be one of the listed values
--   ranges   numbers, clamped to { min, max } and rounded down
--   colors   "#RRGGBB" (every key under theme.colors)
--   other    must have the same type as its default
-- Anything that fails falls back to its default, so a typo never breaks MIVN.
local M = {}

local defaults = require("mivn.settings.defaults")

local choices = {
	["theme.flavour"] = { "mocha", "macchiato", "frappe", "latte" },
	["theme.cursorline_style"] = { "tint", "underline" },
	["dashboard.language"] = { "en", "fr" },
	["dashboard.style"] = { "hud", "minimal" },
	["dashboard.layout"] = { "centered", "top", "compact" },
	["dashboard.animation.effect"] = { "wave", "glow", "off" },
	["dashboard.meter_colors"] = { "theme", "heat" },
	["animations.window_open"] = { "grow", "fade", "slide", "off" },
	["editor.spell_language"] = { "en", "fr", "en,fr" },
	["diagnostics.min_severity"] = { "hint", "info", "warn", "error" },
	["statusline.file_name"] = { "name", "relative", "full" },
}
for name, values in pairs(require("mivn.ui.style").choices) do
	choices["styles." .. name] = values
end

local ranges = {
	["dashboard.animation.period_ms"] = { 4000, 30000 },
	["dashboard.animation.width"] = { 1, 8 },
	["dashboard.animation.fps"] = { 4, 30 },
	["animations.duration_ms"] = { 60, 800 },
	["animations.fps"] = { 20, 120 },
	["autosave.delay_ms"] = { 50, 2000 },
	["key_history.size"] = { 1, 100 },
	["editor.scrolloff"] = { 0, 30 },
	["editor.tab_width"] = { 1, 16 },
	["editor.number_accent_every"] = { 0, 20 },
	["editor.color_column"] = { 0, 200 },
	["editor.timeout_ms"] = { 100, 3000 },
	["editor.update_time_ms"] = { 100, 10000 },
	["updates.interval_hours"] = { 1, 720 },
}

-- plugin_options entries that must be tables when present (they are passed to
-- vim.tbl_deep_extend or iterated).
local plugin_tables = {
	catppuccin = { "integrations", "styles", "color_overrides", "highlight_overrides" },
	render_markdown = {},
	which_key = { "setup", "padding", "layout_width" },
	telescope = { "setup", "defaults", "extensions", "path_display", "borderchars" },
	oil = { "setup", "float" },
	toggleterm = { "setup" },
	treesitter = { "setup", "parsers" },
	autopairs = { "setup" },
	completion = { "setup" },
	conform = { "setup", "formatters_by_ft" },
	lint = { "linters_by_ft", "events" },
	lsp = { "mason", "capabilities", "servers" },
	auto_session = { "setup", "suppressed_dirs" },
	hlchunk = { "setup", "indent_colors" },
	flash = { "setup" },
	noice = { "setup", "cmdline_size", "popupmenu_position", "popupmenu_size" },
}

M.choices = choices
M.ranges = ranges

local function is_color(value)
	return type(value) == "string" and value:match("^#%x%x%x%x%x%x$") ~= nil
end

local function check(value, fallback, path)
	local allowed = choices[path]
	if allowed then
		return vim.tbl_contains(allowed, value) and value or fallback
	end
	local range = ranges[path]
	if range then
		return type(value) == "number" and math.floor(math.max(range[1], math.min(range[2], value))) or fallback
	end
	if path:match("^theme%.colors%.") then
		return is_color(value) and value or fallback
	end
	if type(value) ~= type(fallback) or (path == "dashboard.title" and value == "") then
		return fallback
	end
	return value
end

-- Checks `section` (already merged over the defaults) against `reference`, in place.
local function walk(section, reference, prefix)
	for key, fallback in pairs(reference) do
		local path = prefix .. key
		if type(fallback) == "table" then
			if type(section[key]) ~= "table" then
				section[key] = vim.deepcopy(fallback)
			end
			walk(section[key], fallback, path .. ".")
		else
			section[key] = check(section[key], fallback, path)
		end
	end
end

-- Returns a valid settings table: `merged` is user_config.lua merged over the defaults.
function M.validate(merged)
	local options = type(merged.plugin_options) == "table" and merged.plugin_options or {}
	merged.plugin_options = nil
	walk(merged, defaults, "")
	for name, keys in pairs(plugin_tables) do
		if type(options[name]) ~= "table" then
			options[name] = {}
		end
		for _, key in ipairs(keys) do
			if options[name][key] ~= nil and type(options[name][key]) ~= "table" then
				options[name][key] = {}
			end
		end
	end
	merged.plugin_options = options
	return merged
end

return M
