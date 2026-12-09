-- Git signs (visuals.git_signs): lines added, changed or removed since the last
-- commit, shown as a colored bar at the left of the number column
-- (ui/statuscolumn.lua). Read with `git diff -U0` when a file is opened or saved
-- (auto-save makes that almost live). Never blocks: git runs in the background.
local M = {}

local api = vim.api
local signs = {} -- buf → { [lnum] = "add" | "change" | "delete" }

function M.get(buf, lnum)
	local marks = signs[buf]
	return marks and marks[lnum]
end

local function parse(output)
	local marks = {}
	for removed_count, start, added_count in output:gmatch("@@ %-%d+,?(%d*) %+(%d+),?(%d*) @@") do
		local removed = removed_count == "" and 1 or tonumber(removed_count)
		local added = added_count == "" and 1 or tonumber(added_count)
		local first = tonumber(start) or 1
		if added == 0 then
			marks[math.max(first, 1)] = "delete"
		else
			local kind = removed == 0 and "add" or "change"
			for lnum = first, first + added - 1 do
				marks[lnum] = kind
			end
		end
	end
	return marks
end

function M.refresh(buf)
	if not api.nvim_buf_is_valid(buf) or vim.bo[buf].buftype ~= "" then
		return
	end
	local file = api.nvim_buf_get_name(buf)
	if file == "" or file:match("^%a[%w+.-]*://") or vim.fn.isdirectory(vim.fn.fnamemodify(file, ":h")) == 0
		or not require("mivn.settings").current().visuals.git_signs or vim.fn.executable("git") ~= 1 then
		signs[buf] = nil
		return
	end
	pcall(vim.system, { "git", "diff", "-U0", "--no-color", "--no-ext-diff", "--", vim.fn.fnamemodify(file, ":t") },
		{ cwd = vim.fn.fnamemodify(file, ":h"), text = true }, function(result)
			local marks = result.code == 0 and parse(result.stdout or "") or nil
			vim.schedule(function()
				if not api.nvim_buf_is_valid(buf) or vim.deep_equal(signs[buf], marks) then
					return
				end
				signs[buf] = marks
				pcall(api.nvim__redraw, { buf = buf, statuscolumn = true })
			end)
		end)
end

function M.setup(group)
	api.nvim_create_autocmd({ "BufReadPost", "BufWritePost", "FocusGained" }, {
		group = group,
		callback = function(event) M.refresh(event.buf) end,
	})
	api.nvim_create_autocmd("BufWipeout", { group = group, callback = function(event) signs[event.buf] = nil end })
	api.nvim_create_autocmd("User", {
		group = group,
		pattern = "MivnSettingsReloaded",
		callback = function()
			for _, buf in ipairs(api.nvim_list_bufs()) do
				if api.nvim_buf_is_loaded(buf) then
					M.refresh(buf)
				end
			end
		end,
	})
end

return M
