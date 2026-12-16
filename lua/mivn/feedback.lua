-- :MivnFeedback: pick a subject, write the message, and MIVN mails it to the maintainer
-- through Formspree (formspree.io), with curl.
local float = require("mivn.ui.float")

local M = {}

M.address = "yanistrabelsi.dev@gmail.com"
-- Formspree form that forwards messages to M.address (formspree.io → Forms).
M.form_id = "xzegzljy"

M.subjects = {
	{ label = "Bug report", icon = "\u{f188}", color = "Red", hint = "something is broken", template = { "What happened:", "", "", "Steps to reproduce:", "1. ", "", "Expected:", "" } },
	{ label = "Feature request", icon = "\u{f0eb}", color = "Yellow", hint = "a new feature idea", template = { "Feature:", "", "", "Why it would help:", "" } },
	{ label = "Improvement", icon = "\u{f0e7}", color = "Purple", hint = "make something better", template = {} },
	{ label = "Question", icon = "\u{f059}", color = "Blue", hint = "ask the maintainer", template = {} },
	{ label = "Other", icon = "\u{f0e0}", color = "Green", hint = "anything else", template = {} },
}

local namespace = vim.api.nvim_create_namespace("mivn_feedback")

local function system_info()
	local version = vim.version()
	-- vim.system throws when git is missing: the message must still go.
	local ok, commit = pcall(function()
		return vim.system({ "git", "-C", vim.fn.stdpath("config"), "rev-parse", "--short", "HEAD" }, { text = true }):wait(2000)
	end)
	local uname = vim.uv.os_uname()
	return ("MIVN %s · Neovim %d.%d.%d · %s %s"):format(
		ok and commit.code == 0 and vim.trim(commit.stdout) or "unknown",
		version.major, version.minor, version.patch, uname.sysname, uname.release)
end

-- Posts the message to the Formspree form, which forwards it by mail to M.address:
-- the user needs no mail client and no account.
local function send(subject, lines)
	local text = vim.trim(table.concat(lines, "\n"))
	local template = vim.trim(table.concat(subject.template, "\n"))
	if text == "" or text == template then
		vim.notify("MIVN: the message is empty", vim.log.levels.WARN)
		return false
	end
	if M.form_id == "" then
		vim.notify("MIVN: feedback is not set up yet (no Formspree form id)", vim.log.levels.ERROR)
		return false
	end
	if vim.fn.executable("curl") == 0 then
		vim.notify("MIVN: curl is needed to send the message", vim.log.levels.ERROR)
		return false
	end
	local body = text .. "\n\n---\n" .. system_info()
	local function fail(reason)
		vim.fn.setreg("+", body)
		vim.notify(("MIVN: message not sent (%s). It was copied to the clipboard: send it to %s"):format(reason, M.address), vim.log.levels.ERROR)
	end
	vim.notify("MIVN: sending…")
	vim.system({
		"curl", "--silent", "--show-error", "--max-time", "45",
		"--header", "Accept: application/json",
		"--form-string", "_subject=[MIVN] " .. subject.label,
		"--form-string", "subject=" .. subject.label,
		"--form-string", "message=" .. body,
		"https://formspree.io/f/" .. M.form_id,
	}, { text = true }, vim.schedule_wrap(function(result)
		if result.code ~= 0 then
			return fail(vim.trim(result.stderr or "") ~= "" and vim.trim(result.stderr) or ("curl exit " .. result.code))
		end
		local ok, response = pcall(vim.json.decode, result.stdout or "")
		if not ok or type(response) ~= "table" then
			return fail("unexpected answer from the mail service")
		end
		if response.ok == true then
			vim.notify("MIVN: message sent, thank you!")
		else
			local first = type(response.errors) == "table" and response.errors[1] or {}
			fail(tostring(first.message or response.error or "refused by the mail service"))
		end
	end))
	return true
end

-- Step 2: write the message.
function M.compose(subject)
	local width = math.min(76, vim.o.columns - 4)
	local height = math.min(16, vim.o.lines - 6)
	local buf = float.buffer("markdown")
	vim.bo[buf].bufhidden = "wipe"
	local lines = #subject.template > 0 and subject.template or { "" }
	vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
	local win = float.open(buf, {
		title = "MIVN · " .. (require("mivn.settings").current().visuals.menu_icons and (subject.icon .. "  ") or "") .. subject.label,
		width = width,
		height = height,
		footer = { { "<C-s>", "send" }, { "q", "cancel" } },
	})
	vim.wo[win].wrap = true
	vim.wo[win].linebreak = true
	-- Two blank columns of margin on the left (no line numbers in this window).
	vim.wo[win].foldcolumn = "2"
	vim.wo[win].statuscolumn = "  "
	vim.api.nvim_win_set_cursor(win, { math.min(2, #lines), 0 })
	vim.cmd.startinsert({ bang = true })

	local function close()
		vim.cmd.stopinsert()
		float.close(win)
	end
	local opts = { buffer = buf, nowait = true, silent = true }
	vim.keymap.set({ "n", "i" }, "<C-s>", function()
		if send(subject, vim.api.nvim_buf_get_lines(buf, 0, -1, false)) then
			close()
		end
	end, opts)
	vim.keymap.set("n", "q", close, opts)
	vim.keymap.set("n", "<Esc>", close, opts)
	vim.api.nvim_create_autocmd("WinLeave", { buffer = buf, once = true, callback = close })
end

-- Step 1: pick the subject (drawn like the dashboard menu: key pill, colored
-- icon, label, hint; the selected row gets the ▌ bar).
function M.open()
	local width = 50
	local buf = float.buffer()
	local win = float.open(buf, {
		title = "MIVN · Contact",
		width = width,
		height = #M.subjects + 2,
		footer = { { "j/k", "move" }, { "⏎", "choose" }, { "q", "close" } },
	})
	local blank = {}
	for index = 1, #M.subjects + 2 do
		blank[index] = string.rep(" ", width)
	end
	vim.api.nvim_buf_set_lines(buf, 0, -1, false, blank)
	vim.bo[buf].modifiable = false

	local selected = 1
	local function render()
		local icons = require("mivn.settings").current().visuals.menu_icons
		vim.api.nvim_buf_clear_namespace(buf, namespace, 0, -1)
		for index, subject in ipairs(M.subjects) do
			local active = index == selected
			vim.api.nvim_buf_set_extmark(buf, namespace, index, 0, {
				virt_text = {
					{ active and "▌ " or "  ", "MivnPanelMarker" },
					{ " " .. index .. " ", active and "MivnPanelKeyActive" or "MivnPanelKey" },
					{ icons and ("  " .. subject.icon .. "  ") or "  ", "DashboardIcon" .. subject.color },
					{ subject.label, active and "MivnPanelSectionOpen" or "MivnPanelLabel" },
				},
				virt_text_pos = "overlay",
				line_hl_group = active and "MivnPanelHover" or nil,
			})
			vim.api.nvim_buf_set_extmark(buf, namespace, index, 0, {
				virt_text = { { subject.hint .. "  ", "MivnPanelSubtle" } },
				virt_text_pos = "right_align",
			})
		end
		vim.api.nvim_win_set_cursor(win, { selected + 1, 0 })
	end
	render()

	local function move(step)
		selected = (selected - 1 + step) % #M.subjects + 1
		render()
	end
	local function choose(index)
		float.close(win)
		if M.subjects[index] then
			M.compose(M.subjects[index])
		end
	end
	local opts = { buffer = buf, nowait = true, silent = true }
	for _, key in ipairs({ "j", "<Down>", "<Tab>" }) do
		vim.keymap.set("n", key, function() move(1) end, opts)
	end
	for _, key in ipairs({ "k", "<Up>", "<S-Tab>" }) do
		vim.keymap.set("n", key, function() move(-1) end, opts)
	end
	vim.keymap.set("n", "<CR>", function() choose(selected) end, opts)
	for index = 1, #M.subjects do
		vim.keymap.set("n", tostring(index), function() choose(index) end, opts)
	end
	vim.keymap.set("n", "q", function() float.close(win) end, opts)
	vim.keymap.set("n", "<Esc>", function() float.close(win) end, opts)
	vim.api.nvim_create_autocmd("WinLeave", { buffer = buf, once = true, callback = function() float.close(win) end })
end

return M
