-- Visual styles chosen in settings (`styles` in user_config.lua, "Styles" in the
-- settings panel). Every component reads its style here, so the choices stay in
-- one place. Values and their meaning: see `M.choices`.
local M = {}

M.choices = {
	borders = { "rounded", "single", "double", "bold", "solid", "brackets" },
	titles = { "pill", "text" },
	statusline = { "pills", "powerline", "blocks", "minimal" },
	tabline = { "pills", "powerline", "blocks", "minimal" },
	completion = { "chips", "icons", "plain" },
	diagnostics = { "tinted", "plain", "icons" },
	telescope = { "modern", "dropdown", "ivy", "vertical" },
	which_key = { "modern", "classic", "helix" },
	cmdline = { "bottom", "center", "top", "classic" },
	terminal = { "float", "horizontal", "vertical", "tab" },
	oil = { "float", "sidebar", "fullscreen" },
	indent = { "line", "thin", "dashed", "dotted" },
}

function M.get(name)
	local styles = require("mivn.settings").current().styles
	return styles and styles[name] or M.choices[name][1]
end

-- Border for nvim_open_win / plugin options: a built-in name, or 8 characters
-- (nvim order: top-left, top, top-right, right, bottom-right, bottom, bottom-left,
-- left) for MIVN's own styles.
---@return any
function M.border()
	local name = M.get("borders")
	if name == "brackets" then
		return { "┌", " ", "┐", " ", "┘", " ", "└", " " }
	end
	return name
end

-- Same border as 8 characters (Telescope's borderchars order: top, right, bottom,
-- left, top-left, top-right, bottom-right, bottom-left).
local chars = {
	rounded = { "─", "│", "─", "│", "╭", "╮", "╯", "╰" },
	single = { "─", "│", "─", "│", "┌", "┐", "┘", "└" },
	double = { "═", "║", "═", "║", "╔", "╗", "╝", "╚" },
	bold = { "━", "┃", "━", "┃", "┏", "┓", "┛", "┗" },
	solid = { " ", " ", " ", " ", " ", " ", " ", " " },
	brackets = { " ", " ", " ", " ", "┌", "┐", "┘", "└" }, -- corner marks only (HUD)
}
function M.borderchars()
	return vim.deepcopy(chars[M.get("borders")] or chars.rounded)
end

-- Ends of a status/tab bar segment. side = "left" (segment on the left of the bar)
-- or "right". Returns opening and closing characters ("" = none).
local caps = {
	pills = { left = { "\u{e0b6}", "\u{e0b4}" }, right = { "\u{e0b6}", "\u{e0b4}" } },
	powerline = { left = { "", "\u{e0b0}" }, right = { "\u{e0b2}", "" } },
	blocks = { left = { "", "" }, right = { "", "" } },
	minimal = { left = { "", "" }, right = { "", "" } },
}
function M.caps(style, side)
	local entry = (caps[style] or caps.pills)[side or "left"]
	return entry[1], entry[2]
end

return M
