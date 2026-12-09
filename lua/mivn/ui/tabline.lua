-- Tab bar, shown only when more than one tab is open: the current tab is a
-- rounded pill, the others are quiet labels, each with its file icon; a tab
-- counter sits on the right. Highlights: MIVNTab* in theme.lua.
local M = {}

local style = require("mivn.ui.style")

local function icon(name)
	local ok, devicons = pcall(require, "nvim-web-devicons")
	if not ok or name == "~" then
		return ""
	end
	local glyph = devicons.get_icon(name, vim.fn.fnamemodify(name, ":e"), { default = true })
	return glyph and (glyph .. " ") or ""
end

-- Name and icon of a tab, from the buffer of its current window. Terminals and
-- Oil folders have technical buffer names (term://…//123:zsh;#toggleterm#1,
-- oil:///path/): show "Terminal 1" or the program, and the folder.
local function label(bufnr)
	local name = vim.fn.bufname(bufnr)
	if vim.bo[bufnr].buftype == "terminal" then
		local number = vim.b[bufnr].toggle_number
		local program = name:match("^term://.-//%d+:([^;]+)") or "terminal"
		return number and ("Terminal " .. number) or vim.fn.fnamemodify(program, ":t"), "\u{f120} "
	end
	if vim.bo[bufnr].filetype == "oil" then
		local folder = vim.fn.fnamemodify((name:gsub("^oil://", ""):gsub("/$", "")), ":t")
		return (folder == "" and "/" or folder) .. "/", "\u{f07b} "
	end
	name = name == "" and "~" or vim.fn.fnamemodify(name, ":t")
	return name, icon(name)
end

function M.render()
	local tabs = vim.fn.tabpagenr("$")
	if tabs <= 1 then
		return ""
	end

	local current = vim.fn.tabpagenr()
	local visuals = require("mivn.settings").current().visuals
	local name_style = style.get("tabline")
	local left_cap, right_cap = style.caps(name_style, "left")
	local minimal = name_style == "minimal"
	local result = { "%#MIVNTabFill# " }
	for i = 1, tabs do
		local buflist = vim.fn.tabpagebuflist(i)
		local bufnr = buflist[vim.fn.tabpagewinnr(i)]
		local name, glyph = label(bufnr)
		name = ((visuals.tab_icons and glyph or "") .. name):gsub("%%", "%%%%")
		local modified = vim.bo[bufnr].modified

		result[#result + 1] = "%" .. i .. "T" -- clickable
		if i == current then
			if minimal then
				result[#result + 1] = "%#MIVNTabActiveText# " .. i .. "  " .. name .. " "
				if modified then
					result[#result + 1] = "%#MIVNTabModified#● "
				end
			else
				vim.list_extend(result, { "%#MIVNTabCorner#", left_cap, "%#MIVNTabActive#", " " .. i .. "  " .. name .. " " })
				if modified then
					result[#result + 1] = "%#MIVNTabModifiedActive#● "
				end
				vim.list_extend(result, { "%#MIVNTabCorner#", right_cap })
			end
		else
			result[#result + 1] = "%#MIVNTabInactive#  " .. i .. "  " .. name .. " "
			if modified then
				result[#result + 1] = "%#MIVNTabModified#● "
			end
			result[#result + 1] = " "
		end
		if i < tabs then
			result[#result + 1] = "%#MIVNTabSeparator# "
		end
	end
	result[#result + 1] = "%T%#MIVNTabFill#"
	if visuals.tab_counter then
		result[#result + 1] = ("%%=%%#MIVNTabCount# \u{f04e9} %d/%d "):format(current, tabs)
	end
	return table.concat(result)
end

-- Shown only with several tabs (visuals.tabline; 'showtabline' set by options.lua).
function M.setup()
	vim.o.tabline = "%!v:lua.require('mivn.ui.tabline').render()"
end

return M
