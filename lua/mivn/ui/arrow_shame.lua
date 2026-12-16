-- The price of turning the arrow keys back on: type the confession, then Enter.
-- Called by settings.lua whenever navigation.disable_arrow_keys goes from true to false.
local M = {}

M.phrase = "je suis une honte pour mivn je devrais plutot utiliser vscode"

local active

local float = require("mivn.ui.float")

local function close(info_win, input_win, buf)
	float.close(info_win, input_win)
	float.wipe(buf)
	vim.cmd.stopinsert()
end

-- callback(true) when the phrase is typed exactly, callback(false) on Esc / q.
function M.ask(callback)
	if active then
		return
	end
	local ok, err = pcall(M.open, callback)
	if not ok then
		active = nil -- the prompt can be asked again
		vim.notify("MIVN: " .. tostring(err), vim.log.levels.WARN)
		callback(false)
	end
end

function M.open(callback)
	active = true
	local namespace = vim.api.nvim_create_namespace("MivnArrowShame")
	local width = math.min(math.max(#M.phrase + 6, 50), vim.o.columns - 4)
	local col = math.floor((vim.o.columns - width) / 2)
	local row = math.max(math.floor((vim.o.lines - 10) / 2), 0)
	local previous_win = vim.api.nvim_get_current_win()

	local info_buf = float.buffer()
	local function show(status, status_hl)
		local lines = {
			"",
			"  Tu veux vraiment réactiver les flèches ?",
			"  Recopie exactement cette phrase puis appuie sur Entrée :",
			"",
			"  " .. M.phrase,
			"",
			"  " .. (status or ""),
		}
		vim.bo[info_buf].modifiable = true
		vim.api.nvim_buf_set_lines(info_buf, 0, -1, false, lines)
		vim.bo[info_buf].modifiable = false
		vim.api.nvim_buf_clear_namespace(info_buf, namespace, 0, -1)
		vim.hl.range(info_buf, namespace, "MivnPanelLabel", { 1, 0 }, { 2, -1 })
		vim.hl.range(info_buf, namespace, "MivnPanelSectionOpen", { 4, 0 }, { 4, -1 })
		vim.hl.range(info_buf, namespace, status_hl or "MivnPanelSubtle", { 6, 0 }, { 6, -1 })
	end
	show("Échap pour abandonner (et rester digne).")
	local info_win = float.open(info_buf, {
		layout = { relative = "editor", row = row, col = col, width = width, height = 7 },
		title = "MIVN · Flèches", enter = false, focusable = false, zindex = 80,
	})

	local buf = float.buffer("mivn_confirm")
	local input_win = float.open(buf, {
		layout = { relative = "editor", row = row + 9, col = col, width = width, height = 1 },
		footer = { { "⏎", "valider" }, { "Échap", "abandonner" } }, border_hl = "MivnPanelRestart", zindex = 80,
	})

	local done = false
	local function finish(accepted)
		if done then
			return
		end
		done = true
		active = nil
		close(info_win, input_win, buf)
		if vim.api.nvim_win_is_valid(previous_win) then
			vim.api.nvim_set_current_win(previous_win)
		end
		callback(accepted)
	end
	local function submit()
		local typed = vim.trim(vim.api.nvim_buf_get_lines(buf, 0, 1, false)[1] or "")
		if typed == M.phrase then
			vim.notify("MIVN: flèches réactivées. On t'a à l'œil.", vim.log.levels.WARN)
			finish(true)
		else
			show("Ce n'est pas exactement ça. Recommence.", "MivnPanelRestart")
		end
	end
	local options = { buffer = buf, nowait = true, silent = true }
	vim.keymap.set({ "i", "n" }, "<CR>", submit, options)
	vim.keymap.set("n", "<Esc>", function() finish(false) end, options)
	vim.keymap.set("n", "q", function() finish(false) end, options)
	vim.keymap.set("i", "<Esc>", function() finish(false) end, options)
	vim.api.nvim_create_autocmd({ "BufLeave", "WinClosed" }, {
		buffer = buf,
		once = true,
		callback = function() vim.schedule(function() finish(false) end) end,
	})
	vim.cmd.startinsert()
end

return M
