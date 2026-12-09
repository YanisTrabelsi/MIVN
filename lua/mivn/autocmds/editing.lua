-- Small editing comforts, each behind a switch under `editor` in user_config.lua:
-- highlight_yank, restore_cursor, trim_whitespace. Settings are read at event time,
-- so changes apply immediately.
local group = vim.api.nvim_create_augroup("MivnEditing", { clear = true })

local function editor()
	return require("mivn.settings").current().editor
end

vim.api.nvim_create_autocmd("TextYankPost", {
	group = group,
	callback = function()
		if not editor().highlight_yank then
			return
		end
		-- The fade is an animation: off with the master switch (animations.enabled).
		if require("mivn.settings").current().visuals.yank_fade and require("mivn.ui.animate").on() then
			require("mivn.ui.visuals").yank() -- fades out instead of blinking
		else
			vim.hl.on_yank({ higroup = "Visual", timeout = 180 })
		end
	end,
})

-- Reopen a file where you left it.
vim.api.nvim_create_autocmd("BufReadPost", {
	group = group,
	callback = function(event)
		if not editor().restore_cursor or vim.bo[event.buf].buftype ~= "" then
			return
		end
		local mark = vim.api.nvim_buf_get_mark(event.buf, '"')
		if mark[1] > 1 and mark[1] <= vim.api.nvim_buf_line_count(event.buf) then
			pcall(vim.api.nvim_win_set_cursor, 0, mark)
		end
	end,
})

vim.api.nvim_create_autocmd("BufWritePre", {
	group = group,
	callback = function(event)
		if not editor().trim_whitespace or vim.bo[event.buf].buftype ~= "" or not vim.bo[event.buf].modifiable then
			return
		end
		local view = vim.fn.winsaveview()
		vim.cmd([[silent! keeppatterns %s/\s\+$//e]])
		vim.fn.winrestview(view)
	end,
})
