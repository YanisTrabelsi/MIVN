-- Themed cursor: terminal cursor color plus a drawn block in Normal/Visual modes.
-- The TUI runs in its own process since Neovim 0.10: the editor's stdout is not
-- the terminal, so escape sequences go through nvim_ui_send to a terminal UI.
local function terminal_ok()
	if vim.fn.has("gui_running") == 1 or not vim.api.nvim_ui_send then
		return false
	end
	for _, ui in ipairs(vim.api.nvim_list_uis()) do
		if ui.stdout_tty and (ui.term_name or "") ~= "dumb" then
			return true
		end
	end
	return false
end

local function send(sequence)
	if terminal_ok() then
		pcall(vim.api.nvim_ui_send, sequence)
	end
end

-- OSC 12 sets the terminal's cursor color; OSC 112 gives it back on exit.
local function update_cursor_color()
	send("\27]12;" .. require("mivn.settings").current().theme.colors.primary .. "\7")
end

local group = vim.api.nvim_create_augroup("MivnCursorColor", { clear = true })
vim.api.nvim_create_autocmd({ "VimEnter", "UIEnter" }, { group = group, callback = update_cursor_color })
vim.api.nvim_create_autocmd("VimLeave", {
	group = group,
	callback = function()
		send("\27]112\7")
	end,
})
vim.api.nvim_create_autocmd("User", {
	group = group,
	pattern = "MivnSettingsReloaded",
	callback = update_cursor_color,
})

-- The letter under the cursor is drawn in secondary (green). In block modes the
-- terminal cursor is hidden by 'guicursor' (MivnCursorHidden) and a primary block
-- is drawn here instead, since the terminal decides the text color under its cursor.
local namespace = vim.api.nvim_create_namespace("mivn_cursor_char")
local marked_buffer
local excluded = { dashboard = true, mivn_contributors = true, mivn_settings = true, mivn_confirm = true }
local block_modes = { n = true, v = true, V = true, ["\22"] = true, s = true, S = true, ["\19"] = true }

local function clear_cursor_char()
	if marked_buffer and vim.api.nvim_buf_is_valid(marked_buffer) then
		vim.api.nvim_buf_clear_namespace(marked_buffer, namespace, 0, -1)
	end
	marked_buffer = nil
end

local function draw_cursor_char()
	clear_cursor_char()
	local buffer = vim.api.nvim_get_current_buf()
	if vim.bo[buffer].buftype == "terminal" or excluded[vim.bo[buffer].filetype] then
		return
	end
	local mode = vim.api.nvim_get_mode().mode:sub(1, 1)
	local block = block_modes[mode]
	if not block and mode ~= "i" and mode ~= "R" then
		return
	end
	local row, col = unpack(vim.api.nvim_win_get_cursor(0))
	local line = vim.api.nvim_buf_get_lines(buffer, row - 1, row, false)[1] or ""
	if col < #line then
		local length = vim.str_utf_end(line, col + 1) + 1
		vim.api.nvim_buf_set_extmark(buffer, namespace, row - 1, col, {
			end_col = col + length,
			hl_group = block and "MivnCursorBlock" or "MivnCursorChar",
			priority = 10000,
		})
	elseif block then
		vim.api.nvim_buf_set_extmark(buffer, namespace, row - 1, col, {
			virt_text = { { " ", "MivnCursorBlock" } },
			virt_text_pos = "overlay",
			priority = 10000,
		})
	else
		return
	end
	marked_buffer = buffer
end

local char_group = vim.api.nvim_create_augroup("MivnCursorChar", { clear = true })
vim.api.nvim_create_autocmd(
	{ "CursorMoved", "CursorMovedI", "ModeChanged", "BufEnter", "WinEnter", "TextChanged", "TextChangedI" },
	{ group = char_group, callback = draw_cursor_char }
)
vim.api.nvim_create_autocmd({ "WinLeave", "BufLeave" }, { group = char_group, callback = clear_cursor_char })
