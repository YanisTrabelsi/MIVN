-- Global status line, floating pills on a transparent bar:
--   left   mode pill · file icon + name + modified dot · Git branch
--   right  diagnostics · recent keys (key_history.lua) · filetype · position pill
-- Options: `statusline` in user_config.lua. Colors: Status* groups in theme.lua.
local M = {}

local style = require("mivn.ui.style")

local modes = {
	n = { "NORMAL", "Normal" }, no = { "NORMAL", "Normal" },
	i = { "INSERT", "Insert" }, ic = { "INSERT", "Insert" },
	v = { "VISUAL", "Visual" }, V = { "V-LINE", "Visual" }, ["\22"] = { "V-BLOCK", "Visual" },
	s = { "SELECT", "Visual" }, S = { "S-LINE", "Visual" },
	c = { "COMMAND", "Command" }, R = { "REPLACE", "Replace" }, t = { "TERMINAL", "Terminal" },
}

local diagnostic_icons = {
	{ vim.diagnostic.severity.ERROR, "\u{f057}", "Error" },
	{ vim.diagnostic.severity.WARN, "\u{f071}", "Warn" },
	{ vim.diagnostic.severity.INFO, "\u{f05a}", "Info" },
	{ vim.diagnostic.severity.HINT, "\u{f0eb}", "Hint" },
}

-- Git branch per directory, read asynchronously and cached (never blocks a redraw).
local branches = {}
local function refresh_branch()
	local dir = vim.fn.getcwd()
	branches[dir] = branches[dir] or "" -- pending: don't start a second lookup
	if vim.fn.executable("git") ~= 1 then
		return
	end
	vim.system({ "git", "branch", "--show-current" }, { cwd = dir, text = true }, function(result)
		local branch = result.code == 0 and vim.trim(result.stdout or "") or ""
		if branches[dir] ~= branch then
			branches[dir] = branch
			vim.schedule(function() vim.cmd.redrawstatus() end)
		end
	end)
end
vim.api.nvim_create_autocmd({ "VimEnter", "DirChanged", "FocusGained", "BufWritePost" }, {
	group = vim.api.nvim_create_augroup("MivnStatusBranch", { clear = true }),
	callback = refresh_branch,
})

local function escape(value)
	return (value:gsub("%%", "%%%%"))
end

-- A colored segment in the current styles.statusline (pills, powerline, blocks,
-- minimal). Returns the statusline text and its display width.
local function pill(text, group, side)
	local name = style.get("statusline")
	if name == "minimal" then
		return "%#" .. group .. "Text#" .. text, vim.fn.strdisplaywidth(text)
	end
	local open, close = style.caps(name, side)
	return "%#" .. group .. "Cap#" .. open .. "%#" .. group .. "#" .. text .. "%#" .. group .. "Cap#" .. close,
		vim.fn.strdisplaywidth(text .. open .. close)
end

local function file_icon(name)
	local ok, devicons = pcall(require, "nvim-web-devicons")
	if not ok then
		return ""
	end
	local icon = devicons.get_icon(name, vim.fn.fnamemodify(name, ":e"), { default = true })
	return icon and (icon .. " ") or ""
end

function M.render()
	local bar = require("mivn.settings").current().statusline
	local mode = modes[vim.api.nvim_get_mode().mode] or modes[vim.api.nvim_get_mode().mode:sub(1, 1)] or { "NORMAL", "Normal" }

	-- Left
	local parts, width = {}, 0
	local function add(text, w)
		parts[#parts + 1] = text
		width = width + w
	end
	if style.get("statusline") ~= "powerline" then
		add(" ", 1)
	end
	add(pill(" " .. mode[1] .. " ", "Status" .. mode[2], "left"))

	local name = vim.fn.expand(({ name = "%:t", relative = "%:~:.", full = "%:p:~" })[bar.file_name])
	if name == "" then
		name = "[No Name]"
	end
	local icon = file_icon(vim.fn.expand("%:t"))
	add("%#StatusFile#  " .. escape(icon .. name), 2 + vim.fn.strdisplaywidth(icon .. name))
	if vim.bo.modified then
		add("%#StatusModified# ●", 2)
	end
	local branch = branches[vim.fn.getcwd()]
	if branch == nil then
		refresh_branch() -- first render in this directory
	end
	if branch and branch ~= "" then
		add("%#StatusBranch#   \u{e725} " .. escape(branch), 5 + vim.fn.strdisplaywidth(branch))
	end

	-- Right (built separately so the key history gets the remaining width)
	local right, right_width = {}, 0
	local function push(text, w)
		right[#right + 1] = text
		right_width = right_width + w
	end
	local counts = vim.diagnostic.count(0)
	for _, entry in ipairs(diagnostic_icons) do
		local count = counts[entry[1]]
		if count and count > 0 then
			push("%#StatusDiag" .. entry[3] .. "#" .. entry[2] .. " " .. count .. "  ", vim.fn.strdisplaywidth(entry[2]) + #tostring(count) + 3)
		end
	end
	if vim.bo.filetype ~= "" then
		push("%#StatusMuted#" .. vim.bo.filetype .. "  ", #vim.bo.filetype + 2)
	end
	if bar.show_position then
		local text = string.format(" %d:%d ", vim.fn.line("."), vim.fn.col("."))
		local chip, chip_width = pill(text, "StatusChip", "right")
		if style.get("statusline") == "powerline" then
			push(chip, chip_width)
		else
			push(chip .. "%#StatusLine# ", chip_width + 1)
		end
	end

	local history, history_width = require("mivn.key_history").render(math.max(vim.o.columns - width - right_width - 4, 0))
	if history ~= "" then
		table.insert(right, 1, history .. "%#StatusLine#   ")
		right_width = right_width + history_width + 3
	end

	return table.concat(parts) .. "%#StatusLine#%=" .. table.concat(right)
end

return M
