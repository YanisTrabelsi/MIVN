-- Reload files changed outside Neovim when the buffer has no unsaved edits
-- ('autoread' is on by default; these events make Neovim check more often).
local group = vim.api.nvim_create_augroup("MivnExternalChanges", { clear = true })
vim.api.nvim_create_autocmd({ "BufEnter", "FocusGained", "CursorHold", "CursorHoldI" }, {
	group = group,
	command = "silent! checktime",
})

-- Clean buffer changed on disk: reload silently. Buffer with unsaved edits
-- ("conflict") or file deleted: let Neovim ask, so no edit is ever lost.
vim.api.nvim_create_autocmd("FileChangedShell", {
	group = group,
	callback = function()
		local reason = vim.v.fcs_reason
		if reason == "changed" then
			vim.v.fcs_choice = "reload"
		elseif reason == "conflict" or reason == "deleted" then
			vim.v.fcs_choice = "ask"
		end
	end,
})
