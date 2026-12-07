-- Number column: diagnostic sign, then the line number. The cursor line is bright,
-- every Nth line (editor.number_accent_every; 0 = never) is tinted, the rest stay quiet.
local M = {}

function M.render()
	if vim.v.virtnum ~= 0 then
		return "%s" -- wrapped continuation line: no number
	end
	local group = "StatusColumnPrimary"
	if vim.v.relnum == 0 then
		group = "StatusColumnCurrent"
	else
		local every = require("mivn.settings").current().editor.number_accent_every
		if every > 0 and vim.v.lnum % every == 0 then
			group = "StatusColumnSecondary"
		end
	end
	return "%s%=%#" .. group .. "#%l  "
end

return M
