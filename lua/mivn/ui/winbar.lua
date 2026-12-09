-- Window bar (visuals.winbar), at the top of each file window:
--   folder › folder ›  icon file ●                                   ✗ 2  ⚠ 1
-- The file name sits in a pill (filled in the window you are in, outlined in the
-- others); diagnostics of the file on the right. Set per window by options.lua.
-- Parts: visuals.winbar_path (folders), visuals.winbar_diagnostics.
local M = {}

M.expression = "%!v:lua.require('mivn.ui.winbar').render()"

local severities = {
	{ vim.diagnostic.severity.ERROR, "\u{f057}", "Error" },
	{ vim.diagnostic.severity.WARN, "\u{f071}", "Warn" },
	{ vim.diagnostic.severity.INFO, "\u{f05a}", "Info" },
	{ vim.diagnostic.severity.HINT, "\u{f0eb}", "Hint" },
}

local function escape(value)
	return (value:gsub("%%", "%%%%"))
end

function M.render()
	local win = vim.g.statusline_winid or vim.api.nvim_get_current_win()
	local buf = vim.api.nvim_win_get_buf(win)
	local name = vim.api.nvim_buf_get_name(buf)
	if name == "" then
		return ""
	end
	local visuals = require("mivn.settings").current().visuals
	local active = win == vim.api.nvim_get_current_win()
	local suffix = active and "" or "NC"
	local parts = vim.split(vim.fn.fnamemodify(name, ":~:."), "/", { plain = true })
	local file = table.remove(parts)
	if not visuals.winbar_path then
		parts = {}
	elseif #parts > 3 then
		parts = { "…", parts[#parts - 2], parts[#parts - 1], parts[#parts] }
	end

	local out = { "%#MivnWinbarSep# " }
	for _, part in ipairs(parts) do
		vim.list_extend(out, { "%#MivnWinbarDir" .. suffix .. "#", escape(part), "%#MivnWinbarSep# › " })
	end
	local icon = ""
	local ok, devicons = pcall(require, "nvim-web-devicons")
	if ok then
		icon = (devicons.get_icon(file, vim.fn.fnamemodify(file, ":e"), { default = true }) or "") .. " "
	end
	vim.list_extend(out, {
		"%#MivnWinbarPillCap" .. suffix .. "#\u{e0b6}",
		"%#MivnWinbarPill" .. suffix .. "#", icon, escape(file),
		vim.bo[buf].modified and " ●" or "",
		"%#MivnWinbarPillCap" .. suffix .. "#\u{e0b4}",
		"%#MivnWinbarSep#%=",
	})
	local counts = visuals.winbar_diagnostics and vim.diagnostic.count(buf) or {}
	for _, entry in ipairs(severities) do
		local count = counts[entry[1]]
		if count and count > 0 then
			vim.list_extend(out, { "%#StatusDiag" .. entry[3] .. "Bare#", entry[2], " ", tostring(count), "  " })
		end
	end
	return table.concat(out)
end

return M
