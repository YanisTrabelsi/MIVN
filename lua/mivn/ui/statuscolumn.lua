-- Number column, left to right:
--   git sign (visuals.git_signs)  ▎ added / changed, ▁ removed
--   diagnostic sign
--   line number, right-aligned: the cursor line is bright (a pill with
--     visuals.number_pill), relative numbers fade with distance
--     (visuals.number_gradient), every Nth line is tinted (editor.number_accent_every)
--   fold icon ▸ ▾ (visuals.fold_icons)
--   thin rule before the text (visuals.number_rule)
local M = {}

-- Windows dimmed by visuals.dim_inactive (win → true), set by ui/visuals.
M.dimmed = {}

local git_glyphs = { add = "▎", change = "▎", delete = "▁" }
local git_groups = { add = "MivnGitAdd", change = "MivnGitChange", delete = "MivnGitDelete" }

function M.render()
	local win = vim.g.statusline_winid
	local buf = vim.api.nvim_win_get_buf(win)
	local config = require("mivn.settings").current()
	local visuals = config.visuals
	local lnum, relnum = vim.v.lnum, vim.v.relnum

	local git = ""
	if visuals.git_signs then
		local kind = vim.v.virtnum == 0 and require("mivn.ui.visuals.git_signs").get(buf, lnum)
		git = kind and ("%#" .. git_groups[kind] .. "#" .. git_glyphs[kind]) or " "
	end
	-- A window you are not in (visuals.dim_inactive): quiet numbers, no pill.
	local dimmed = M.dimmed[win] == true
	local rule = ""
	if visuals.number_rule then
		rule = (relnum == 0 and not dimmed) and "%#StatusColumnRuleCurrent#▎" or "%#StatusColumnRule#▏"
	end
	if vim.v.virtnum ~= 0 then
		return git .. "%s%=" .. rule .. " " -- wrapped continuation line: no number
	end

	-- The number itself (same rules as Vim: absolute on the cursor line); no
	-- room kept for it when line numbers are off.
	local wo = vim.wo[win]
	local number_part = ""
	if wo.number or wo.relativenumber then
		local number
		if relnum == 0 then
			number = wo.number and tostring(lnum) or "0"
		else
			number = tostring(wo.relativenumber and relnum or lnum)
		end
		local size = math.max(#tostring(vim.api.nvim_buf_line_count(buf)), 2)
		number = string.rep(" ", size - #number) .. number

		local group = "StatusColumnPrimary"
		if dimmed then
			group = relnum == 0 and "StatusColumnDimCurrent" or "StatusColumnDim"
		elseif relnum == 0 then
			group = visuals.number_pill and "StatusColumnCurrentPill" or "StatusColumnCurrent"
		else
			local every = config.editor.number_accent_every
			if every > 0 and lnum % every == 0 then
				group = "StatusColumnSecondary"
			elseif visuals.number_gradient and wo.relativenumber then
				group = "StatusColumnFade" .. math.min(math.ceil(relnum / 3), 5)
			end
		end
		-- " 12 " in the number's color (a filled pill on the cursor line with number_pill).
		number_part = "%#" .. group .. "# " .. number .. " "
	end

	local fold = ""
	if visuals.fold_icons then
		fold = "%#StatusColumnRule# "
		if vim.fn.foldclosed(lnum) == lnum then
			fold = "%#StatusColumnFold#\u{f0da}"
		elseif vim.fn.foldlevel(lnum) > vim.fn.foldlevel(lnum - 1) then
			fold = "%#StatusColumnFoldOpen#\u{f0d7}"
		end
	end
	if git == "" and number_part == "" and fold == "" and rule == "" then
		return "%s" -- every part off: only signs, when there are some
	end
	return git .. "%s" .. number_part .. fold .. rule .. "%#StatusColumnRule# "
end

return M
