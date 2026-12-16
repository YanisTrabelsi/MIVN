-- Global status line, drawn like the dashboard's panels:
--   left   mode pill (icon + name) · macro · folder (quiet) + file name + flags
--          · git +added -removed · Git branch
--   right  recent keys (key_history.lua) · selection size · search count
--          · diagnostics · LSP servers · filetype · clock · position pill · scroll gauge
-- Every extra is behind a `visuals` switch in user_config.lua.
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
local mode_icons = {
	Normal = "\u{e7c5}", Insert = "\u{f040}", Visual = "\u{f0208}",
	Command = "\u{f120}", Replace = "\u{f0ec}", Terminal = "\u{f489}",
}
local gauge = { "▁", "▂", "▃", "▄", "▅", "▆", "▇", "█" }

-- Name and icon shown for windows that are not files (panels, pickers, tools).
local special = {
	mivn_settings = { "Settings", "\u{f013}" }, mivn_contributors = { "Contributors", "\u{f091}" },
	dashboard = { "Dashboard", "\u{f009}" }, TelescopePrompt = { "Search", "\u{f002}" },
	lazy = { "Plugins", "\u{f1e6}" }, mason = { "Mason", "\u{f487}" }, help = { "Help", "\u{f059}" },
	mivn_harpoon = { "Harpoon", "\u{f02e}" }, mivn_profiles = { "Profiles", "\u{f0c5}" }, mivn_undotree = { "Undo history", "\u{f1da}" }, qf = { "Quickfix", "\u{f0ca}" }, checkhealth = { "Health", "\u{f21e}" },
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
	pcall(vim.system, { "git", "branch", "--show-current" }, { cwd = dir, text = true }, function(result)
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

-- Lines added / removed in each file buffer (git diff --numstat), read
-- asynchronously on open and save (visuals.git_diff).
local diffs = {}
local function refresh_diff(buf)
	local file = vim.api.nvim_buf_get_name(buf)
	-- Only real files on disk (not oil://, fugitive://… or new unsaved names).
	if not require("mivn.settings").current().visuals.git_diff or file == "" or vim.bo[buf].buftype ~= ""
		or file:match("^%a[%w+.-]*://") or vim.fn.isdirectory(vim.fn.fnamemodify(file, ":h")) == 0
		or vim.fn.executable("git") ~= 1 then
		return
	end
	pcall(vim.system, { "git", "diff", "--numstat", "--", vim.fn.fnamemodify(file, ":t") },
		{ cwd = vim.fn.fnamemodify(file, ":h"), text = true }, function(result)
			local added, removed = (result.stdout or ""):match("^(%d+)%s+(%d+)")
			vim.schedule(function()
				if vim.api.nvim_buf_is_valid(buf) then -- not for a buffer wiped meanwhile
					diffs[buf] = { tonumber(added) or 0, tonumber(removed) or 0 }
					vim.cmd.redrawstatus()
				end
			end)
		end)
end
local status_group = vim.api.nvim_create_augroup("MivnStatusExtras", { clear = true })
vim.api.nvim_create_autocmd({ "BufReadPost", "BufWritePost", "FocusGained" }, {
	group = status_group,
	callback = function(event) refresh_diff(event.buf) end,
})
vim.api.nvim_create_autocmd("BufWipeout", { group = status_group, callback = function(event) diffs[event.buf] = nil end })
-- The macro indicator must appear / disappear at once.
vim.api.nvim_create_autocmd({ "RecordingEnter", "RecordingLeave" }, {
	group = status_group,
	callback = function() vim.schedule(function() vim.cmd.redrawstatus() end) end,
})

-- Language server work in progress ($/progress), for the spinner
-- (animations.lsp_spinner). Redraws 12 times per second while something runs.
local progress, spinning = {}, nil
local spinner = { "⠋", "⠙", "⠹", "⠸", "⠼", "⠴", "⠦", "⠧", "⠇", "⠏" }
vim.api.nvim_create_autocmd("LspProgress", {
	group = status_group,
	callback = function(event)
		local data = event.data or {}
		local value = data.params and data.params.value or {}
		local token = tostring(data.client_id) .. ":" .. tostring(data.params and data.params.token)
		if value.kind == "end" then
			progress[token] = nil
		else
			progress[token] = { title = value.title or (progress[token] or {}).title, percent = value.percentage, at = vim.uv.now() }
		end
		local animate = require("mivn.ui.animate")
		if next(progress) and (not spinning or spinning.stopped) and animate.on("lsp_spinner") then
			spinning = animate.loop(12, function()
				for key, entry in pairs(progress) do
					if vim.uv.now() - entry.at > 30000 then
						progress[key] = nil -- a server that never said "end"
					end
				end
				vim.cmd.redrawstatus()
				if not next(progress) then
					spinning = nil
					return false
				end
			end)
		end
	end,
})

-- Clock: one redraw per minute, only while visuals.clock is on.
local clock_timer
local clock_blinks -- whether the running timer ticks every second (animations.clock_blink)
function M.update_clock()
	local wanted = require("mivn.settings").current().visuals.clock
	local blink = wanted and require("mivn.ui.animate").on("clock_blink")
	if clock_timer and (not wanted or blink ~= clock_blinks) then
		clock_timer:stop()
		clock_timer:close()
		clock_timer = nil
	end
	if wanted and not clock_timer then
		clock_timer = assert(vim.uv.new_timer())
		clock_blinks = blink
		local now = vim.uv.now()
		if blink then
			clock_timer:start(1000 - now % 1000, 1000, vim.schedule_wrap(function() vim.cmd.redrawstatus() end))
		else
			clock_timer:start((60 - os.time() % 60) * 1000, 60000, vim.schedule_wrap(function() vim.cmd.redrawstatus() end))
		end
	end
end
vim.api.nvim_create_autocmd("User", { group = status_group, pattern = "MivnSettingsReloaded", callback = M.update_clock })
M.update_clock()

local function selection_text()
	local mode = vim.api.nvim_get_mode().mode:sub(1, 1)
	if mode ~= "v" and mode ~= "V" and mode ~= "\22" then
		return nil
	end
	local first, last = vim.fn.line("v"), vim.fn.line(".")
	local lines = math.abs(last - first) + 1
	if mode == "v" and lines == 1 then
		return (math.abs(vim.fn.col(".") - vim.fn.col("v")) + 1) .. " chars"
	elseif mode == "\22" then
		return lines .. "×" .. (math.abs(vim.fn.virtcol(".") - vim.fn.virtcol("v")) + 1)
	end
	return lines .. " lines"
end

-- A group of chunks { text, group }. With visuals.status_segments (and a style
-- other than minimal) it becomes a rounded segment on its own tinted background;
-- otherwise the chunks are written as they are. Returns the text and its width.
local function segment(chunks, segments)
	local out, width = {}, 0
	for _, chunk in ipairs(chunks) do
		out[#out + 1] = "%#" .. chunk[2] .. "#" .. escape(chunk[1])
		width = width + vim.fn.strdisplaywidth(chunk[1])
	end
	if segments then
		return "%#StatusSegCap#\u{e0b6}" .. table.concat(out) .. "%#StatusSegCap#\u{e0b4}", width + 2
	end
	return table.concat(out), width
end

function M.render()
	local config = require("mivn.settings").current()
	local bar, visuals = config.statusline, config.visuals
	local mode = modes[vim.api.nvim_get_mode().mode] or modes[vim.api.nvim_get_mode().mode:sub(1, 1)] or { "NORMAL", "Normal" }
	local segments = visuals.status_segments and style.get("statusline") ~= "minimal"
	local gap = segments and " " or "  "

	-- Left. Each piece has a priority: when the bar is wider than the screen the
	-- lowest ones are dropped first (instead of Neovim cutting the bar's start).
	local parts = {}
	local function add(text, w, priority, short)
		parts[#parts + 1] = { text = text, width = w, priority = priority, short = short }
	end
	local function add_segment(chunks, priority, short_chunks)
		local text, w = segment(chunks, segments)
		local short
		if short_chunks then
			local short_text, short_w = segment(short_chunks, segments)
			short = { text = "%#StatusLine#" .. gap .. short_text, width = #gap + short_w }
		end
		add("%#StatusLine#" .. gap .. text, #gap + w, priority, short)
	end
	if style.get("statusline") ~= "powerline" then
		add(" ", 1)
	end
	if visuals.status_mode then
		local label = visuals.mode_icons and (mode_icons[mode[2]] .. " " .. mode[1]) or mode[1]
		-- animations.mode_transition: the pill lights up on a mode change (ui/visuals).
		local visuals_module = package.loaded["mivn.ui.visuals"]
		local glow = visuals_module and visuals_module.mode_glow
		local pill_group = "Status" .. mode[2] .. ((glow and style.get("statusline") ~= "minimal") and ("Glow" .. glow) or "")
		add(pill(" " .. label .. " ", pill_group, "left"))
	end

	-- File: icon, folder (quiet), name, flags (visuals.status_file).
	local name = vim.fn.expand(({ name = "%:t", relative = "%:~:.", full = "%:p:~" })[bar.file_name])
	local icon = file_icon(vim.fn.expand("%:t"))
	local raw = vim.api.nvim_buf_get_name(0)
	if vim.bo.buftype == "terminal" then
		name, icon = "Terminal" .. (vim.b.toggle_number and (" " .. vim.b.toggle_number) or ""), "\u{f489} "
	elseif special[vim.bo.filetype] then
		local entry = special[vim.bo.filetype]
		name, icon = vim.bo.filetype == "help" and vim.fn.expand("%:t") or entry[1], entry[2] .. " "
	elseif raw:match("^oil://") then
		name, icon = vim.fn.fnamemodify(raw:gsub("^oil://", ""), ":~"), "\u{f07c} "
	elseif name == "" then
		name = "[No Name]"
	end
	local dir, base = name:match("^(.*/)([^/]+/?)$")
	dir, base = dir or "", base or name
	if not visuals.path_tones then
		dir, base = "", name
	end
	local flags = {}
	if vim.bo.modified then
		flags[#flags + 1] = { "● ", "StatusModified" }
	end
	if vim.bo.readonly or not vim.bo.modifiable then
		flags[#flags + 1] = { "\u{f023} ", "StatusReadonly" }
	end
	local file = { { " " .. icon, "StatusIcon" } }
	if dir ~= "" then
		file[#file + 1] = { dir, "StatusDir" }
	end
	file[#file + 1] = { base .. " ", "StatusFile" }
	-- Narrow screen: the folder goes first, the name is shortened last.
	local short_base = vim.fn.strchars(base) > 20 and (vim.fn.strcharpart(base, 0, 19) .. "…") or base
	local short = vim.list_extend({ { " " .. icon, "StatusIcon" }, { short_base .. " ", "StatusFile" } }, flags)
	if visuals.status_file then
		add_segment(vim.list_extend(file, flags), 4, short)
	end

	-- Git: branch, then lines added / removed in this file.
	local branch = visuals.git_branch and branches[vim.fn.getcwd()]
	if branch == nil then
		refresh_branch() -- first render in this directory
	end
	local git = {}
	if branch and branch ~= "" then
		git[#git + 1] = { " \u{e725} " .. branch .. " ", "StatusBranch" }
	end
	local current_buf = vim.api.nvim_get_current_buf()
	if visuals.git_diff and diffs[current_buf] == nil then
		diffs[current_buf] = { 0, 0 } -- pending; files opened before this module loaded
		refresh_diff(current_buf)
	end
	local diff = visuals.git_diff and diffs[current_buf]
	if diff and (diff[1] > 0 or diff[2] > 0) then
		git[#git + 1] = { "+" .. diff[1] .. " ", "StatusDiffAdded" }
		git[#git + 1] = { "-" .. diff[2] .. " ", "StatusDiffRemoved" }
	end
	if #git > 0 then
		add_segment(git, 3)
	end
	if vim.fn.reg_recording() ~= "" and visuals.macro_indicator then
		add_segment({ { " ● REC @" .. vim.fn.reg_recording() .. " ", "StatusMacro" } }, 9)
	end

	-- Right (built separately so the key history gets the remaining width)
	local right = {}
	local function push(text, w, priority)
		right[#right + 1] = { text = text, width = w, priority = priority }
	end
	local function push_segment(chunks, priority)
		local text, w = segment(chunks, segments)
		push(text .. "%#StatusLine#" .. gap, w + #gap, priority)
	end
	local selection = visuals.selection_count and selection_text()
	if selection then
		push_segment({ { " \u{f0168} " .. selection .. " ", "StatusSelection" } }, 7)
	end
	if visuals.search_count and vim.v.hlsearch == 1 and vim.o.hlsearch then
		local ok, count = pcall(vim.fn.searchcount, { maxcount = 999, timeout = 20 })
		if ok and count.total and count.total > 0 then
			local text = count.current .. "/" .. (count.incomplete == 2 and ">999" or count.total)
			push_segment({ { " \u{f002} " .. text .. " ", "StatusSearch" } }, 6)
		end
	end
	local counts, diagnostics = vim.diagnostic.count(0), {}
	for _, entry in ipairs(diagnostic_icons) do
		local count = counts[entry[1]]
		if count and count > 0 then
			diagnostics[#diagnostics + 1] = { " " .. entry[2] .. " " .. count, "StatusDiag" .. entry[3] }
		end
	end
	if #diagnostics > 0 and visuals.status_diagnostics then
		diagnostics[#diagnostics + 1] = { " ", "StatusMuted" }
		push_segment(diagnostics, 8)
	end
	-- LSP servers and file type share one segment; vim.lsp is only read once loaded.
	local info = {}
	if visuals.lsp_servers and package.loaded["vim.lsp"] then
		local names = {}
		for _, client in ipairs(vim.lsp.get_clients({ bufnr = 0 })) do
			names[#names + 1] = client.name
		end
		if #names > 0 then
			local icon = "\u{f0ad}"
			local busy = next(progress) and require("mivn.ui.animate").on("lsp_spinner")
			if busy then
				icon = spinner[math.floor(vim.uv.now() / 80) % #spinner + 1]
				for _, entry in pairs(progress) do
					if entry.percent then
						icon = icon .. " " .. entry.percent .. "%"
						break
					end
				end
			end
			info[#info + 1] = { " " .. icon .. " ", busy and "StatusLspBusy" or "StatusLsp" }
			info[#info + 1] = { table.concat(names, " "), "StatusLsp" }
		end
	end
	if visuals.file_type and vim.bo.filetype ~= "" and vim.bo.buftype == "" then
		info[#info + 1] = { " " .. vim.bo.filetype .. " ", "StatusMuted" }
	end
	if #info > 0 then
		push_segment(info, 2)
	end
	if visuals.clock then
		-- animations.clock_blink: the colon blinks every second, like a digital clock.
		local separator = (clock_blinks and os.time() % 2 == 1) and " " or ":"
		push_segment({ { " \u{f017} " .. os.date("%H") .. separator .. os.date("%M") .. " ", "StatusClock" } }, 1)
	end
	if bar.show_position and vim.bo.buftype == "" then
		local line, lines = vim.fn.line("."), vim.fn.line("$")
		local chip, chip_width = pill(string.format(" %d:%d ", line, vim.fn.col(".")), "StatusChip", "right")
		if visuals.scroll_gauge then
			local ratio = lines > 1 and (line - 1) / (lines - 1) or 0
			local percent = line == 1 and "top" or line == lines and "end" or (math.floor(ratio * 100) .. "%")
			local glyph = gauge[math.min(math.floor(ratio * #gauge) + 1, #gauge)]
			push(chip .. "%#StatusLine# %#StatusGauge#" .. glyph .. " %#StatusGaugeText#" .. escape(percent) .. " ", chip_width + 4 + #percent, 5)
		elseif style.get("statusline") == "powerline" then
			push(chip, chip_width, 5)
		else
			push(chip .. "%#StatusLine# ", chip_width + 1, 5)
		end
	end

	-- Fit the screen: shorten, then drop, the pieces with the lowest priority.
	local columns = vim.o.laststatus == 3 and vim.o.columns
		or vim.api.nvim_win_get_width(vim.g.statusline_winid or 0)
	local function total(list)
		local sum = 0
		for _, item in ipairs(list) do
			sum = sum + item.width
		end
		return sum
	end
	while total(parts) + total(right) > columns - 1 do
		local lowest, list, index
		for _, candidates in ipairs({ parts, right }) do
			for i, item in ipairs(candidates) do
				if item.priority and (not lowest or item.priority < lowest.priority) then
					lowest, list, index = item, candidates, i
				end
			end
		end
		if not lowest then
			break
		end
		if lowest.short then
			list[index] = { text = lowest.short.text, width = lowest.short.width }
		else
			table.remove(list, index)
		end
	end
	local width, right_width = total(parts), total(right)
	local function texts(list)
		return vim.tbl_map(function(item) return item.text end, list)
	end

	local left_text, right_text = table.concat(texts(parts)), table.concat(texts(right))
	local history, history_width = require("mivn.key_history").render(math.max(columns - width - right_width - 4, 0))
	if history ~= "" and history_width > 0 then
		right_text = history .. "%#StatusLine#   " .. right_text
	end
	return left_text .. "%#StatusLine#%=" .. right_text
end

return M
