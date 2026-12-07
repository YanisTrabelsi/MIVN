-- Tab bar, shown only when more than one tab is open: the current tab is a
-- rounded pill, the others are quiet labels. Highlights: MIVNTab* in theme.lua.
local M = {}

local style = require("mivn.ui.style")

function M.render()
	local tabs = vim.fn.tabpagenr("$")
	if tabs <= 1 then
		return ""
	end

	local current = vim.fn.tabpagenr()
	local name_style = style.get("tabline")
	local left_cap, right_cap = style.caps(name_style, "left")
	local minimal = name_style == "minimal"
	local result = { "%#MIVNTabFill# " }
	for i = 1, tabs do
		local buflist = vim.fn.tabpagebuflist(i)
		local bufnr = buflist[vim.fn.tabpagewinnr(i)]
		local name = vim.fn.bufname(bufnr)
		name = name == "" and "~" or vim.fn.fnamemodify(name, ":t")
		name = name:gsub("%%", "%%%%")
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
	return table.concat(result)
end

function M.setup()
	vim.o.showtabline = 1
	vim.o.tabline = "%!v:lua.require('mivn.ui.tabline').render()"
end

return M
