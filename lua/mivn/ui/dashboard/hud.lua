-- Start screen: a live HUD in the spirit of btop, drawn by MIVN (no plugin).
-- Panels: cpu and memory graphs, system, project (git), menu, recent files.
-- Loaded on first display by ui/dashboard/init.lua (startup hook, :Dashboard).
-- Styles (dashboard.style): hud (every panel) · minimal (menu and recent files).
-- Options: `dashboard` in user_config.lua. Colors: Dashboard* in theme.lua.
local M = {}

local api, uv = vim.api, vim.uv
local ns = api.nvim_create_namespace("MivnDashboard")
local group = api.nvim_create_augroup("MivnDashboardBuffer", { clear = true })

local HISTORY = 200 -- samples kept for the graphs
local SAMPLE_MS = 1000 -- cpu / memory
local GIT_MS = 15000
local OPEN_MS = 300 -- opening from the center
local started_at = uv.hrtime()

local state = {
	buf = nil, timer = nil, interval = nil, selected = 1, items = {}, lines = {},
	opening = nil, open_run = nil, geometry = nil, -- opening animation (see draw_opening)
	cpu = { history = {}, cores = {}, prev = nil, value = 0, shown = 0 },
	mem = { history = {}, used = 0, total = 0, shown = 0, pending = false },
	git = nil, git_pending = false, git_at = -math.huge, sampled_at = -math.huge,
	tip = "", recent = {}, focused = true,
}

local logo = {
	"███╗   ███╗ ██╗ ██╗   ██╗ ███╗  ██╗",
	"████╗ ████║ ██║ ██║   ██║ ████╗ ██║",
	"██╔████╔██║ ██║ ██║   ██║ ██╔██╗██║",
	"██║╚██╔╝██║ ██║ ╚██╗ ██╔╝ ██║╚████║",
	"██║ ╚═╝ ██║ ██║  ╚████╔╝  ██║ ╚███║",
	"╚═╝     ╚═╝ ╚═╝   ╚═══╝   ╚═╝  ╚══╝",
}

local text = {
	find = { en = "Find file", fr = "Chercher un fichier" },
	recent = { en = "Recent files", fr = "Fichiers récents" },
	grep = { en = "Live grep", fr = "Recherche dans les fichiers" },
	config = { en = "Config", fr = "Configuration" },
	settings = { en = "MIVN settings", fr = "Réglages MIVN" },
	contributors = { en = "Contributors", fr = "Contributeurs" },
	quit = { en = "Quit", fr = "Quitter" },
	cpu = { en = "cpu", fr = "cpu" },
	mem = { en = "memory", fr = "mémoire" },
	system = { en = "system", fr = "système" },
	project = { en = "project", fr = "projet" },
	menu = { en = "menu", fr = "menu" },
	files = { en = "recent", fr = "récents" },
	load = { en = "load", fr = "charge" },
	cores = { en = "cores", fr = "cœurs" },
	threads = { en = "threads", fr = "threads" },
	used = { en = "used", fr = "utilisé" },
	avail = { en = "avail", fr = "libre" },
	total = { en = "total", fr = "total" },
	os = { en = "os", fr = "os" },
	host = { en = "host", fr = "hôte" },
	uptime = { en = "uptime", fr = "allumé" },
	session = { en = "session", fr = "session" },
	plugins = { en = "plugins", fr = "plugins" },
	startup = { en = "startup", fr = "démarrage" },
	dir = { en = "dir", fr = "dossier" },
	branch = { en = "branch", fr = "branche" },
	status = { en = "status", fr = "état" },
	commit = { en = "commit", fr = "commit" },
	when = { en = "when", fr = "quand" },
	clean = { en = "clean", fr = "propre" },
	no_git = { en = "not a git repository", fr = "pas un dépôt git" },
	sampling = { en = "sampling…", fr = "mesure…" },
	no_recent = { en = "no recent files", fr = "aucun fichier récent" },
	live = { en = "live", fr = "direct" },
	tip = { en = "Tip", fr = "Astuce" },
	move = { en = "move", fr = "choisir" },
	open = { en = "open", fr = "ouvrir" },
}

local days = {
	en = { "Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday" },
	fr = { "dimanche", "lundi", "mardi", "mercredi", "jeudi", "vendredi", "samedi" },
}
local months = {
	en = { "January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December" },
	fr = { "janvier", "février", "mars", "avril", "mai", "juin", "juillet", "août", "septembre", "octobre", "novembre", "décembre" },
}

local function config()
	return require("mivn.settings").current().dashboard
end

local function tr(entry)
	return entry[config().language] or entry.en
end

local function now_ms()
	return uv.hrtime() / 1e6
end

local function clamp(value, low, high)
	return math.max(low, math.min(high, value))
end

-- ─── Text helpers ───────────────────────────────────────────────────────────
-- A line is a list of segments { text, highlight group }. A segment may carry
-- `anchor = n`: the cursor lands there when item n is selected.

local width = api.nvim_strwidth

local function truncate(value, max)
	if max <= 0 then
		return ""
	end
	if width(value) <= max then
		return value
	end
	local chars = vim.fn.strchars(value)
	local out = vim.fn.strcharpart(value, 0, max - 1)
	while width(out) > max - 1 and chars > 0 do
		chars = chars - 1
		out = vim.fn.strcharpart(out, 0, chars)
	end
	return out .. "…"
end

local function line_width(line)
	local total = 0
	for _, segment in ipairs(line) do
		total = total + width(segment[1])
	end
	return total
end

local function append(target, source)
	for _, segment in ipairs(source) do
		target[#target + 1] = segment
	end
	return target
end

-- Pads or cuts `line` to exactly `size` cells.
local function fit(line, size)
	local out, used = {}, 0
	for _, segment in ipairs(line) do
		local cells = width(segment[1])
		if used + cells > size then
			local cut = truncate(segment[1], size - used)
			out[#out + 1] = { cut, segment[2], anchor = segment.anchor }
			used = used + width(cut)
			break
		end
		out[#out + 1] = segment
		used = used + cells
	end
	if used < size then
		out[#out + 1] = { string.rep(" ", size - used) }
	end
	return out
end

-- `left` and `right` on one line of `size` cells.
local function spread(left, right, size)
	local room = size - line_width(right)
	local out = fit(left, math.max(room, 0))
	return append(out, right)
end

local function center(line, size)
	local left = math.floor((size - line_width(line)) / 2)
	return fit(append({ { string.rep(" ", math.max(left, 0)) } }, line), size)
end

local function human_bytes(bytes)
	local units = { "B", "K", "M", "G", "T" }
	local index = 1
	while bytes >= 1024 and index < #units do
		bytes = bytes / 1024
		index = index + 1
	end
	return string.format(index >= 4 and "%.1f%s" or "%.0f%s", bytes, units[index])
end

local function duration(seconds)
	seconds = math.floor(seconds)
	local d, h, m = math.floor(seconds / 86400), math.floor(seconds % 86400 / 3600), math.floor(seconds % 3600 / 60)
	if d > 0 then
		return string.format("%dd %dh %02dm", d, h, m)
	end
	return string.format("%02d:%02d:%02d", h, m, seconds % 60)
end

local function short_path(path, max)
	path = vim.fn.fnamemodify(path, ":~")
	if width(path) <= max then
		return path
	end
	return "…" .. vim.fn.strcharpart(path, vim.fn.strchars(path) - max + 1)
end

-- ─── Widgets ────────────────────────────────────────────────────────────────

local function heat(value)
	return "DashboardHeat" .. clamp(math.floor(value * 8) + 1, 1, 8)
end

-- Merges neighbouring segments that share a highlight (fewer extmarks).
local function merge(line)
	local out = {}
	for _, segment in ipairs(line) do
		local last = out[#out]
		if last and last[2] == segment[2] and not segment.anchor then
			last[1] = last[1] .. segment[1]
		else
			out[#out + 1] = { segment[1], segment[2], anchor = segment.anchor }
		end
	end
	return out
end

-- Horizontal meter: ■ cells colored by position, empty cells dimmed.
local function meter(value, size)
	local line, filled = {}, math.floor(clamp(value, 0, 1) * size + 0.5)
	for cell = 1, size do
		line[#line + 1] = { "■", cell <= filled and heat((cell - 0.5) / size) or "DashboardDim" }
	end
	return merge(line)
end

-- Braille graph: each character holds two samples, four dots high.
local braille = {}
local function braille_char(bits)
	if not braille[bits] then
		local code = 0x2800 + bits
		braille[bits] = string.char(0xE2, 0x80 + bit.rshift(code, 6) % 64, 0x80 + code % 64)
	end
	return braille[bits]
end
local dots = { { 0, 0x40, 0x44, 0x46, 0x47 }, { 0, 0x80, 0xA0, 0xB0, 0xB8 } } -- filled from the bottom

local function graph(history, size, height, prefix)
	local rows, count = {}, #history
	for row = 1, height do
		rows[row] = {}
	end
	for column = 1, size do
		local samples = {}
		for side = 1, 2 do
			samples[side] = history[count - (size - column) * 2 - (2 - side)]
		end
		for row = 1, height do
			local below, bits = (height - row) * 4, 0
			for side = 1, 2 do
				local value = samples[side]
				if value then
					local level = math.floor(clamp(value, 0, 1) * height * 4 + 0.5)
					if value > 0.005 and level == 0 then
						level = 1
					end
					bits = bits + dots[side][clamp(level - below, 0, 4) + 1]
				end
			end
			local shade = clamp(math.floor((height - row + 0.5) / height * 8) + 1, 1, 8)
			rows[row][#rows[row] + 1] = { braille_char(bits), bits == 0 and "DashboardDim" or prefix .. shade }
		end
	end
	for row = 1, height do
		rows[row] = merge(rows[row])
	end
	return rows
end

local function push(history, value)
	history[#history + 1] = value
	if #history > HISTORY then
		table.remove(history, 1)
	end
end

-- ─── Data ───────────────────────────────────────────────────────────────────

local function sample_cpu()
	local info = uv.cpu_info()
	if not info then
		return
	end
	state.cpu.model = state.cpu.model or (info[1] and vim.trim(info[1].model or ""))
	state.cpu.count = #info
	local current, cores, busy_sum, total_sum = {}, {}, 0, 0
	local previous = state.cpu.prev
	for index, cpu in ipairs(info) do
		local times = cpu.times
		local total = times.user + times.nice + times.sys + times.idle + times.irq
		local busy = total - times.idle
		current[index] = { total = total, busy = busy }
		if previous and previous[index] then
			local dt, db = total - previous[index].total, busy - previous[index].busy
			cores[index] = dt > 0 and db / dt or 0
			busy_sum, total_sum = busy_sum + db, total_sum + dt
		end
	end
	state.cpu.prev = current
	if previous then
		state.cpu.cores = cores
		state.cpu.value = total_sum > 0 and busy_sum / total_sum or 0
		push(state.cpu.history, state.cpu.value)
	end
end

local function store_memory(used, total)
	state.mem.used, state.mem.total = used, total
	push(state.mem.history, total > 0 and used / total or 0)
end

-- macOS counts cache as used in libuv's free memory: read vm_stat instead
-- (app + wired + compressed, as Activity Monitor does).
local function sample_memory()
	local total = uv.get_total_memory()
	if vim.fn.has("mac") == 1 then
		if state.mem.pending then
			return
		end
		state.mem.pending = true
		local ok = pcall(vim.system, { "vm_stat" }, { text = true }, function(result)
			state.mem.pending = false
			local out = result.stdout or ""
			local page = tonumber(out:match("page size of (%d+) bytes")) or 4096
			local function pages(name)
				return tonumber(out:match(name .. ":%s+(%d+)")) or 0
			end
			local used = (pages("Anonymous pages") - pages("Pages purgeable") + pages("Pages wired down")
				+ pages("Pages occupied by compressor")) * page
			if used <= 0 then
				used = (pages("Pages active") + pages("Pages wired down") + pages("Pages occupied by compressor")) * page
			end
			store_memory(clamp(used, 0, total), total)
		end)
		if ok then
			return
		end
		state.mem.pending = false
	end
	local available = uv.get_available_memory and uv.get_available_memory() or uv.get_free_memory()
	store_memory(total - available, total)
end

local function refresh_git()
	state.git_at = now_ms()
	if state.git_pending then
		return
	end
	state.git_pending = true
	local cwd = uv.cwd() or "."
	local result, remaining = { cwd = cwd, staged = 0, changed = 0, untracked = 0 }, 2
	local function done()
		remaining = remaining - 1
		if remaining == 0 then
			state.git, state.git_pending = result, false
		end
	end
	local ok = pcall(vim.system, { "git", "-C", cwd, "status", "--porcelain=v1", "--branch" }, { text = true }, function(out)
		if out.code ~= 0 then
			result.none = true
		else
			for line in (out.stdout or ""):gmatch("[^\n]+") do
				if line:sub(1, 2) == "##" then
					local head = line:sub(4)
					result.branch = head:match("^No commits yet on (%S+)") or head:match("^(.-)%.%.%.") or head:match("^(%S+)")
					result.ahead = tonumber(head:match("ahead (%d+)"))
					result.behind = tonumber(head:match("behind (%d+)"))
				elseif line:sub(1, 2) == "??" then
					result.untracked = result.untracked + 1
				else
					local x, y = line:sub(1, 1), line:sub(2, 2)
					result.staged = result.staged + (x ~= " " and 1 or 0)
					result.changed = result.changed + (y ~= " " and 1 or 0)
				end
			end
		end
		done()
	end)
	if not ok then
		state.git, state.git_pending = { cwd = cwd, none = true }, false
		return
	end
	pcall(vim.system, { "git", "-C", cwd, "log", "-1", "--format=%h%x09%s%x09%cr" }, { text = true }, function(out)
		local hash, subject, when = (out.stdout or ""):match("^(%S+)\t(.-)\t(.-)\n?$")
		result.hash, result.subject, result.when = hash, subject, when
		done()
	end)
end

local function recent_files(max)
	local list, seen, checked = {}, {}, 0
	for _, path in ipairs(vim.v.oldfiles) do
		if #list >= max or checked >= 80 then
			break
		end
		if not path:match("^%a[%w+.-]*://") and not path:find("/.git/", 1, true) and not seen[path] then
			seen[path] = true
			checked = checked + 1
			local stat = uv.fs_stat(path)
			if stat and stat.type == "file" then
				list[#list + 1] = path
			end
		end
	end
	return list
end

-- Is the feature a tip needs on? A plugin name, or a setting path ("a.b.c").
local function tip_applies(needs)
	if not needs then
		return true
	end
	local settings = require("mivn.settings")
	if not needs:find(".", 1, true) then
		return settings.plugin_enabled(needs)
	end
	local value = settings.current()
	for key in needs:gmatch("[^.]+") do
		if type(value) ~= "table" then
			return false
		end
		value = value[key]
	end
	return value and true or false
end

local last_tip
local function random_tip()
	if not last_tip then
		math.randomseed(vim.uv.hrtime())
	end
	local language = config().language
	local list = {}
	for _, tip in ipairs(require("mivn.tips")) do
		if tip_applies(tip.needs) then
			list[#list + 1] = tip[language] or tip.en
		end
	end
	if #list == 0 then
		return ""
	end
	local index = math.random(#list)
	if #list > 1 and list[index] == last_tip then
		index = index % #list + 1 -- never the same tip twice in a row
	end
	last_tip = list[index]
	return last_tip
end

local function actions()
	local settings = require("mivn.settings")
	local list = {}
	if settings.plugin_enabled("telescope") then
		vim.list_extend(list, {
			{ key = "f", icon = "\u{f15b}", color = "Blue", desc = tr(text.find), action = "Telescope find_files" },
			{ key = "r", icon = "\u{f1da}", color = "Purple", desc = tr(text.recent), action = "Telescope oldfiles" },
			{ key = "g", icon = "\u{f002}", color = "Green", desc = tr(text.grep), action = "Telescope live_grep" },
		})
	end
	vim.list_extend(list, {
		{ key = "c", icon = "\u{f013}", color = "Orange", desc = tr(text.config), action = function()
			vim.cmd.edit(vim.fn.fnameescape(vim.fn.stdpath("config") .. "/init.lua"))
		end },
		{ key = "s", icon = "\u{f1de}", color = "Yellow", desc = tr(text.settings), action = function() settings.open() end },
		{ key = "l", icon = "\u{f091}", color = "Yellow", desc = tr(text.contributors), action = function()
			require("mivn.ui.leaderboard").open()
		end },
		{ key = "q", icon = "\u{f011}", color = "Red", desc = tr(text.quit), action = "qa" },
	})
	return list
end

-- ─── Panels ─────────────────────────────────────────────────────────────────
-- Each panel: { title, icon, label?, label_hl?, body(inner_width, inner_height) }.

local function border_chars()
	local chars = require("mivn.ui.style").borderchars()
	if chars[1] == " " then -- "solid" has no lines: the HUD needs them
		chars = { "─", "│", "─", "│", "╭", "╮", "╯", "╰" }
	end
	return chars
end

local function box(panel, size, height, chars)
	local frame = panel.active and "DashboardFrameActive" or "DashboardFrame"
	local lines = {}
	local top = { { chars[5] .. chars[1], frame }, { " " .. panel.icon .. " ", "DashboardBoxIcon" }, { panel.title .. " ", "DashboardBoxTitle" } }
	local right = { { chars[6], frame } }
	if panel.label and panel.label ~= "" then
		right = { { " " .. panel.label .. " ", panel.label_hl or "DashboardBoxLabel" }, { chars[1] .. chars[6], frame } }
	end
	local fill = size - line_width(top) - line_width(right)
	if fill < 1 then
		right, fill = { { chars[6], frame } }, size - line_width(top) - 1
	end
	lines[1] = fit(append(append(top, { { string.rep(chars[1], math.max(fill, 0)), frame } }), right), size)
	local body = panel.body(size - 2, height - 2)
	for row = 1, height - 2 do
		local line = { { chars[4], frame } }
		append(line, fit(body[row] or {}, size - 2))
		line[#line + 1] = { chars[2], frame }
		lines[#lines + 1] = line
	end
	lines[height] = { { chars[8] .. string.rep(chars[3], size - 2) .. chars[7], frame } }
	return lines
end

-- Boxes side by side; `panels` = { { panel, weight }, … }.
local function row(panels, size, height, chars)
	local gap, total = 1, 0
	for _, entry in ipairs(panels) do
		total = total + entry[2]
	end
	local available, used, rendered = size - gap * (#panels - 1), 0, {}
	for index, entry in ipairs(panels) do
		local cells = index == #panels and available - used or math.floor(available * entry[2] / total)
		used = used + cells
		rendered[index] = box(entry[1], cells, height, chars)
	end
	local lines = {}
	for line = 1, height do
		local out = {}
		for index, lines_of in ipairs(rendered) do
			if index > 1 then
				out[#out + 1] = { string.rep(" ", gap) }
			end
			append(out, lines_of[line])
		end
		lines[line] = out
	end
	return lines
end

local function label(name, size)
	return { tr(name) .. string.rep(" ", math.max(size - width(tr(name)), 1)), "DashboardLabel" }
end

local function cpu_panel()
	local cpu = state.cpu
	return {
		title = tr(text.cpu), icon = "\u{f2db}",
		label = #cpu.history > 0 and string.format("%3d%%", math.floor(cpu.shown * 100 + 0.5)) or "",
		label_hl = heat(cpu.shown),
		body = function(size, height)
			local lines = { spread({ { cpu.model or "", "DashboardMuted" } }, { { string.format(" %d %s", cpu.count or 0, tr(text.threads)), "DashboardLabel" } }, size) }
			local graph_height = math.max(height - 3, 1)
			if #cpu.history == 0 then
				for _ = 1, graph_height do
					lines[#lines + 1] = {}
				end
				lines[math.ceil(graph_height / 2) + 1] = center({ { tr(text.sampling), "DashboardMuted" } }, size)
			else
				append(lines, graph(cpu.history, size, graph_height, "DashboardHeat"))
			end
			local bars = { label(text.cores, 7) }
			local levels = { "▁", "▂", "▃", "▄", "▅", "▆", "▇", "█" }
			for _, value in ipairs(cpu.cores) do
				bars[#bars + 1] = { levels[clamp(math.floor(value * 8) + 1, 1, 8)], heat(value) }
			end
			lines[#lines + 1] = merge(bars)
			local one, five, fifteen = uv.loadavg()
			lines[#lines + 1] = { label(text.load, 7), { string.format("%.2f  %.2f  %.2f", one, five, fifteen), "DashboardValue" } }
			return lines
		end,
	}
end

local function mem_panel()
	local mem = state.mem
	return {
		title = tr(text.mem), icon = "\u{f035b}",
		label = mem.total > 0 and string.format("%3d%%", math.floor(mem.shown * 100 + 0.5)) or "",
		label_hl = heat(mem.shown),
		body = function(size, height)
			local amount = string.format(" %s/%s", human_bytes(mem.used), human_bytes(mem.total))
			local lines = { append(append({ label(text.used, 6) }, meter(mem.shown, math.max(size - 6 - #amount, 4))), { { amount, "DashboardValue" } }) }
			append(lines, graph(mem.history, size, math.max(height - 3, 1), "DashboardCool"))
			local rss = uv.resident_set_memory()
			lines[#lines + 1] = { { "nvim  ", "DashboardLabel" }, { human_bytes(rss), "DashboardValue" },
				{ "  lua ", "DashboardLabel" }, { human_bytes(collectgarbage("count") * 1024), "DashboardValue" } }
			lines[#lines + 1] = { label(text.avail, 6), { human_bytes(math.max(mem.total - mem.used, 0)), "DashboardValue" },
				{ "  " .. tr(text.total) .. " ", "DashboardLabel" }, { human_bytes(mem.total), "DashboardValue" } }
			return lines
		end,
	}
end

local function system_panel()
	return {
		title = tr(text.system), icon = "\u{f108}",
		body = function(size)
			local uname = uv.os_uname()
			local version = vim.version()
			local stats = require("lazy").stats()
			local function entry(name, value, hl)
				return { label(name, 9), { truncate(value, size - 9), hl or "DashboardValue" } }
			end
			return {
				entry(text.os, string.format("%s %s · %s", uname.sysname, uname.release:match("^[%d.]+") or uname.release, uname.machine)),
				entry(text.host, uv.os_gethostname() or "?"),
				entry(text.uptime, duration(uv.uptime() or 0)),
				entry(text.session, duration((uv.hrtime() - started_at) / 1e9), "DashboardAccent"),
				entry({ en = "neovim", fr = "neovim" }, string.format("v%d.%d.%d", version.major, version.minor, version.patch)),
				entry(text.plugins, string.format("%d / %d", stats.loaded, stats.count)),
				entry(text.startup, string.format("%.1f ms", stats.startuptime or 0)),
			}
		end,
	}
end

local spinner = { "⠋", "⠙", "⠹", "⠸", "⠼", "⠴", "⠦", "⠧", "⠇", "⠏" }

local function project_panel()
	local git = state.git
	return {
		title = tr(text.project), icon = "\u{e725}",
		label = (not git or state.git_pending) and spinner[math.floor(now_ms() / 80) % #spinner + 1] or nil,
		label_hl = "DashboardAccent",
		body = function(size)
			local function entry(name, value)
				return append({ label(name, 8) }, value)
			end
			local lines = { entry(text.dir, { { short_path(uv.cwd() or ".", size - 8), "DashboardValue" } }) }
			if not git then
				return lines
			end
			if git.none then
				lines[#lines + 1] = entry(text.branch, { { tr(text.no_git), "DashboardMuted" } })
				return lines
			end
			local branch = { { "\u{e0a0} " .. (git.branch or "?"), "DashboardGitBranch" } }
			if git.ahead then
				branch[#branch + 1] = { " ↑" .. git.ahead, "DashboardGitAdded" }
			end
			if git.behind then
				branch[#branch + 1] = { " ↓" .. git.behind, "DashboardGitChanged" }
			end
			lines[#lines + 1] = entry(text.branch, branch)
			local status = {}
			if git.staged > 0 then
				append(status, { { "+" .. git.staged .. " ", "DashboardGitAdded" } })
			end
			if git.changed > 0 then
				append(status, { { "~" .. git.changed .. " ", "DashboardGitChanged" } })
			end
			if git.untracked > 0 then
				append(status, { { "?" .. git.untracked, "DashboardGitUntracked" } })
			end
			if #status == 0 then
				status = { { "✓ " .. tr(text.clean), "DashboardGitAdded" } }
			end
			lines[#lines + 1] = entry(text.status, status)
			if git.hash then
				lines[#lines + 1] = entry(text.commit, { { git.hash, "DashboardAccent" } })
				lines[#lines + 1] = { { "  " .. truncate(git.subject or "", size - 2), "DashboardText" } }
				lines[#lines + 1] = entry(text.when, { { git.when or "", "DashboardMuted" } })
			end
			return lines
		end,
	}
end

local function selected_line(index, content)
	local active = state.selected == index
	local line = { { active and "▌" or " ", active and "DashboardSelectedBar" or nil, anchor = index } }
	for _, segment in ipairs(content) do
		line[#line + 1] = { segment[1], active and segment.active or segment[2] }
	end
	return line, active
end

local function menu_panel(list)
	return {
		title = tr(text.menu), icon = "\u{f135}", active = true,
		body = function(size)
			local lines = {}
			for index, entry in ipairs(list) do
				local line, active = selected_line(index, {
					{ " " .. entry.key .. " ", "DashboardKeyPill", active = "DashboardSelectedPill" },
					{ "  " .. entry.icon .. "  ", "DashboardIcon" .. entry.color, active = "DashboardSelected" },
					{ entry.desc, "DashboardText", active = "DashboardSelected" },
				})
				if active then
					local rest = size - line_width(line)
					line[#line + 1] = { string.rep(" ", math.max(rest - 2, 0)) .. "⏎ ", "DashboardSelected" }
				end
				lines[#lines + 1] = line
			end
			return lines
		end,
	}
end

local function recent_panel(first)
	return {
		title = tr(text.files), icon = "\u{f1da}",
		body = function(size)
			if #state.recent == 0 then
				return { { { " " .. tr(text.no_recent), "DashboardMuted" } } }
			end
			local devicons = package.loaded["nvim-web-devicons"]
			local lines = {}
			for offset, path in ipairs(state.recent) do
				local name = vim.fn.fnamemodify(path, ":t")
				local icon, icon_hl = "\u{f15b}", "DashboardIconBlue"
				if devicons then
					local found, found_hl = devicons.get_icon(name, vim.fn.fnamemodify(path, ":e"), { default = true })
					icon, icon_hl = found or icon, found_hl or icon_hl
				end
				local dir = vim.fn.fnamemodify(path, ":~:h")
				local head = width(name) + 9
				local line, active = selected_line(first + offset - 1, {
					{ " " .. offset .. " ", "DashboardKeyPill", active = "DashboardSelectedPill" },
					{ "  " .. icon .. " ", icon_hl, active = "DashboardSelected" },
					{ name, "DashboardText", active = "DashboardSelected" },
				})
				line[#line + 1] = { "  " .. short_path(dir, math.max(size - head - 3, 1)), active and "DashboardSelected" or "DashboardMuted" }
				lines[#lines + 1] = line
			end
			return lines
		end,
	}
end

-- ─── Header and footer ──────────────────────────────────────────────────────

local function animated()
	local animation = config().animation
	return animation.enabled and animation.effect ~= "off"
end

local function logo_lines(size)
	local wave = animated() and config().animation.effect == "wave"
	local shift = math.floor(now_ms() / 70)
	local lines = {}
	for line_index, line_text in ipairs(logo) do
		local segments, column = {}, 0
		for char in line_text:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
			local hl = wave and "DashboardWave" .. ((column + line_index * 2 - shift) % 12 + 1) or "DashboardLogo" .. line_index
			segments[#segments + 1] = { char, char == " " and nil or hl }
			column = column + 1
		end
		lines[line_index] = center(merge(segments), size)
	end
	return lines
end

local function title_line(size)
	local title = config().title
	local segments, length = {}, vim.fn.strchars(title)
	local glow = animated() and length > 1
	local center_at
	if glow then
		local animation = config().animation
		local period = math.max(animation.period_ms, 4000)
		local phase = now_ms() % period / period
		local travel = phase < 0.5 and phase * 2 or (1 - phase) * 2
		center_at = math.floor(travel * (length - 1) + 0.5)
	end
	for index = 0, length - 1 do
		local hl = "DashboardTitle"
		if glow then
			local distance = math.abs(index - center_at)
			hl = distance == 0 and "DashboardTitleGlowCore" or distance == 1 and "DashboardTitleGlowSoft"
				or distance <= config().animation.width and "DashboardTitleGlowWide" or hl
		end
		segments[#segments + 1] = { vim.fn.strcharpart(title, index, 1), hl }
	end
	return center(merge(segments), size)
end

local function info_line(size)
	local language = config().language
	local date = os.date("*t")
	local today = language == "fr"
		and string.format("%s %d %s", days.fr[date.wday], date.day, months.fr[date.month])
		or string.format("%s, %s %d", days.en[date.wday], months.en[date.month], date.day)
	local pulse = (not animated() or math.floor(now_ms() / 600) % 2 == 0) and "DashboardPulse" or "DashboardPulseDim"
	return center({
		{ "◆ ", "DashboardAccent" }, { today, "DashboardDate" }, { "   " },
		{ os.date("%H:%M:%S"), "DashboardClock" }, { "   " },
		{ "● ", pulse }, { tr(text.live), "DashboardLabel" },
	}, size)
end

-- Separator with a light sweeping across it.
local function comet_line(size)
	if not animated() then
		return { { string.rep("─", size), "DashboardFrame" } }
	end
	local tail = 14
	local head = math.floor(now_ms() / 2600 % 1 * (size + tail))
	local line = {}
	for column = 1, size do
		local distance = head - column
		local hl = "DashboardFrame"
		if distance >= 0 and distance < tail then
			hl = "DashboardComet" .. clamp(4 - math.floor(distance / (tail / 4)), 1, 4)
		end
		line[column] = { distance == 0 and "━" or "─", hl }
	end
	return merge(line)
end

local function hints_line(size, recent_count)
	local function hint(key, desc)
		return { { " " .. key .. " ", "DashboardKeyPill" }, { " " .. desc .. "   ", "DashboardLabel" } }
	end
	local line = append(hint("j k", tr(text.move)), hint("⏎", tr(text.open)))
	if recent_count > 0 then
		append(line, hint("1-" .. recent_count, tr(text.files)))
	end
	append(line, hint("q", tr(text.quit):lower()))
	return center(line, size)
end

-- ─── Layout ─────────────────────────────────────────────────────────────────

local function build(win_width, win_height)
	local cfg = config()
	local size = math.min(win_width - 2, 128)
	local chars = border_chars()
	local list = actions()
	local items = {}
	for _, entry in ipairs(list) do
		items[#items + 1] = { kind = "action", key = entry.key, action = entry.action }
	end
	-- dashboard.panels: each panel can be hidden (the menu always stays).
	local shown = cfg.panels
	local show_recent = shown.recent_files
	local first_recent = #items + 1
	for offset, path in ipairs(show_recent and state.recent or {}) do
		items[#items + 1] = { kind = "recent", key = tostring(offset), path = path }
	end
	state.items = items
	state.selected = clamp(state.selected, 1, #items)

	local menu_height = math.max(#list, 7) + 2
	local menu = menu_panel(list)
	local panel_makers = {
		cpu = cpu_panel, memory = mem_panel, system = system_panel, project = project_panel,
		recent_files = function() return recent_panel(first_recent) end,
	}
	-- { name, weight } → { panel, weight }, without the hidden ones ("menu" always).
	local function panels(...)
		local out = {}
		for _, entry in ipairs({ ... }) do
			if entry[1] == "menu" then
				out[#out + 1] = { menu, entry[2] }
			elseif shown[entry[1]] then
				out[#out + 1] = { panel_makers[entry[1]](), entry[2] }
			end
		end
		return out
	end
	local rows
	if cfg.style == "minimal" or size < 64 then
		rows = size >= 64 and { { panels = panels({ "menu", 2 }, { "recent_files", 3 }), height = menu_height, essential = true } }
			or { { panels = panels({ "menu", 1 }), height = menu_height, essential = true }, { panels = panels({ "recent_files", 1 }), height = math.max(#state.recent, 1) + 2 } }
	elseif size >= 100 then
		rows = {
			{ panels = panels({ "cpu", 4 }, { "memory", 3 }, { "system", 3 }), height = 9 },
			{ panels = panels({ "menu", 3 }, { "recent_files", 4 }, { "project", 3 }), height = menu_height, essential = true },
		}
	else
		rows = {
			{ panels = panels({ "cpu", 1 }, { "memory", 1 }), height = 9 },
			{ panels = panels({ "system", 1 }, { "project", 1 }), height = 9 },
			{ panels = panels({ "menu", 1 }, { "recent_files", 1 }), height = menu_height, essential = true },
		}
	end
	rows = vim.tbl_filter(function(entry) return #entry.panels > 0 end, rows)

	local header = {}
	local show_logo = cfg.show_logo and cfg.layout ~= "compact" and size >= 40
	local function body_height()
		local total = 0
		for _, entry in ipairs(rows) do
			total = total + entry.height
		end
		return total
	end
	local footer_height = (cfg.tip or cfg.key_hints) and (1 + (cfg.tip and 1 or 0) + (cfg.key_hints and 1 or 0)) or 0
	local header_height = (show_logo and #logo + 1 or 0) + 3
	if header_height + body_height() + footer_height > win_height and show_logo then
		show_logo, header_height = false, 3
	end
	-- Too short: drop the monitor rows, the menu row stays.
	while header_height + body_height() + footer_height > win_height do
		local removed = false
		for index, entry in ipairs(rows) do
			if not entry.essential then
				table.remove(rows, index)
				removed = true
				break
			end
		end
		if not removed then
			break
		end
	end

	if show_logo then
		append(header, logo_lines(size))
		header[#header + 1] = {}
	end
	header[#header + 1] = title_line(size)
	header[#header + 1] = info_line(size)
	header[#header + 1] = comet_line(size)

	local lines = header
	for _, entry in ipairs(rows) do
		append(lines, row(entry.panels, size, entry.height, chars))
	end
	if cfg.tip or cfg.key_hints then
		lines[#lines + 1] = {}
	end
	if cfg.tip then
		lines[#lines + 1] = center({ { "\u{f0eb} " .. tr(text.tip) .. " · ", "DashboardAccent" }, { truncate(state.tip, size - 12), "DashboardFooter" } }, size)
	end
	if cfg.key_hints then
		lines[#lines + 1] = hints_line(size, show_recent and #state.recent or 0)
	end

	-- Placement in the window.
	local top = cfg.layout == "centered" and math.max(math.floor((win_height - #lines) / 2), 0) or 1
	local left = { string.rep(" ", math.max(math.floor((win_width - size) / 2), 0)) }
	local out = {}
	for _ = 1, top do
		out[#out + 1] = {}
	end
	for _, line in ipairs(lines) do
		out[#out + 1] = append({ left }, line)
	end
	return out, top + 1, top + #lines, size, #left[1]
end

-- ─── Drawing ────────────────────────────────────────────────────────────────

local function dashboard_window()
	if not state.buf or not api.nvim_buf_is_valid(state.buf) then
		return
	end
	local current = api.nvim_get_current_win()
	if api.nvim_win_get_buf(current) == state.buf then
		return current
	end
	for _, win in ipairs(api.nvim_tabpage_list_wins(0)) do
		if api.nvim_win_get_buf(win) == state.buf then
			return win
		end
	end
end

-- Opening: the dashboard opens from its center, like the which-key popup. A
-- pair of light bars splits at the middle of the content and slides out to
-- both sides, revealing the panels as it passes. The content is in place from
-- the first frame and only masked (overlay extmarks at fixed screen columns):
-- the keys work at once. Driven by the shared animation clock (ui/animate.lua,
-- 60 fps, slowed rather than jumping while Neovim is busy starting), not by
-- the HUD's own refresh timer (dashboard.animation.fps, 12 by default), which
-- would show it in a few large steps.
local ns_open = api.nvim_create_namespace("MivnDashboardOpen")

local function draw_opening()
	local buf, geometry, progress = state.buf, state.geometry, state.opening
	if not buf or not api.nvim_buf_is_valid(buf) then
		return
	end
	api.nvim_buf_clear_namespace(buf, ns_open, 0, -1)
	if not progress or not geometry then
		return
	end
	local width = geometry.width
	local center = geometry.left + geometry.size / 2
	local half = progress * (geometry.size / 2 + 1)
	local from = math.max(math.floor(center - half), 0) -- first visible column
	local to = math.min(math.ceil(center + half), width) -- first masked column on the right
	for row = geometry.first, math.min(geometry.last, api.nvim_buf_line_count(buf)) do
		if from > 0 then
			local chunks = from > 1 and { { string.rep(" ", from - 1) } } or {}
			chunks[#chunks + 1] = { "┃", "DashboardComet4" }
			api.nvim_buf_set_extmark(buf, ns_open, row - 1, 0, { virt_text = chunks, virt_text_win_col = 0, priority = 300 })
		end
		if to < width then
			local chunks = { { "┃", "DashboardComet4" } }
			if width - to > 1 then
				chunks[2] = { string.rep(" ", width - to - 1) }
			end
			api.nvim_buf_set_extmark(buf, ns_open, row - 1, 0, { virt_text = chunks, virt_text_win_col = to, priority = 300 })
		end
	end
end

local function place_cursor(win)
	local item = state.items[state.selected]
	if win == api.nvim_get_current_win() and item and item.row then
		local cursor = api.nvim_win_get_cursor(win)
		if cursor[1] ~= item.row or cursor[2] ~= item.col then
			pcall(api.nvim_win_set_cursor, win, { item.row, item.col })
		end
		state.placed = { item.row, item.col }
	end
end

local function render()
	local win = dashboard_window()
	if not win then
		return false
	end
	local buf = state.buf --[[@as integer]]
	local win_width, win_height = api.nvim_win_get_width(win), api.nvim_win_get_height(win)
	local lines, first, last, size, left = build(win_width, win_height)
	state.geometry = { width = win_width, left = left, size = size, first = first, last = last }

	local strings, marks = {}, {}
	for row_index, line in ipairs(lines) do
		local parts, col = {}, 0
		for _, segment in ipairs(line) do
			local value = segment[1]
			if segment.anchor and state.items[segment.anchor] then
				state.items[segment.anchor].row, state.items[segment.anchor].col = row_index, col
			end
			if segment[2] and #value > 0 then
				marks[#marks + 1] = { row_index - 1, col, col + #value, segment[2] }
			end
			parts[#parts + 1] = value
			col = col + #value
		end
		strings[row_index] = table.concat(parts)
	end
	for _ = #strings + 1, win_height do -- fill the window: no `~` below the content
		strings[#strings + 1] = ""
	end

	if not vim.deep_equal(strings, state.lines) then
		vim.bo[buf].modifiable = true
		api.nvim_buf_set_lines(buf, 0, -1, false, strings)
		vim.bo[buf].modifiable = false
		vim.bo[buf].modified = false
		state.lines = strings
	end
	api.nvim_buf_clear_namespace(buf, ns, 0, -1)
	for _, mark in ipairs(marks) do
		api.nvim_buf_set_extmark(buf, ns, mark[1], mark[2], { end_col = mark[3], hl_group = mark[4], priority = 150 })
	end
	if state.opening then
		draw_opening() -- new lines move the masks: place them again
	end
	place_cursor(win)
	return true
end

-- ─── Loop ───────────────────────────────────────────────────────────────────

local function stop()
	if state.timer then
		state.timer:stop()
		state.timer:close()
		state.timer, state.interval = nil, nil
	end
end

local function sample()
	state.sampled_at = now_ms()
	sample_cpu()
	sample_memory()
end

local function tick()
	local now = now_ms()
	if now - state.sampled_at >= SAMPLE_MS then
		sample()
	end
	if config().style ~= "minimal" and now - state.git_at >= GIT_MS then
		refresh_git()
	end
	-- Meters glide to their value instead of jumping.
	local cpu, mem = state.cpu, state.mem
	local target_mem = mem.total > 0 and mem.used / mem.total or 0
	if animated() then
		cpu.shown = cpu.shown + (cpu.value - cpu.shown) * 0.25
		mem.shown = mem.shown + (target_mem - mem.shown) * 0.25
	else
		cpu.shown, mem.shown = cpu.value, target_mem
	end
	if not render() then
		stop()
	end
end

local function start()
	local cfg = config()
	local interval = (animated() and state.focused) and math.floor(1000 / cfg.animation.fps) or 1000
	if state.timer and state.interval == interval then
		return
	end
	stop()
	local timer = uv.new_timer()
	if not timer then
		return
	end
	state.timer, state.interval = timer, interval
	timer:start(0, interval, vim.schedule_wrap(function()
		if state.timer == timer then
			tick()
		end
	end))
end

-- ─── Actions ────────────────────────────────────────────────────────────────

local function move(step)
	local count = #state.items
	for _ = 1, count do
		state.selected = (state.selected - 1 + step) % count + 1
		if state.items[state.selected].row then
			break
		end
	end
	render()
end

local function run(item)
	if not item then
		return
	end
	if item.kind == "recent" then
		vim.cmd.edit(vim.fn.fnameescape(item.path))
	else
		for _, entry in ipairs(actions()) do
			if entry.key == item.key then
				if type(entry.action) == "string" then
					vim.cmd(entry.action)
				else
					entry.action()
				end
				return
			end
		end
	end
end

local function set_keymaps(buf)
	local function map(lhs, callback)
		vim.keymap.set("n", lhs, callback, { buffer = buf, nowait = true, silent = true })
	end
	for _, lhs in ipairs({ "j", "<Down>", "<Tab>" }) do
		map(lhs, function() move(1) end)
	end
	for _, lhs in ipairs({ "k", "<Up>", "<S-Tab>" }) do
		map(lhs, function() move(-1) end)
	end
	map("<CR>", function() run(state.items[state.selected]) end)
	map("<2-LeftMouse>", function() run(state.items[state.selected]) end)
	for _, key in ipairs({ "f", "r", "g", "c", "s", "l", "q", "1", "2", "3", "4", "5", "6", "7", "8", "9" }) do
		map(key, function()
			for _, item in ipairs(state.items) do
				if item.key == key then
					return run(item)
				end
			end
		end)
	end
end

local window_options = {
	number = false, relativenumber = false, cursorline = false, cursorcolumn = false, signcolumn = "no",
	foldcolumn = "0", statuscolumn = "", list = false, spell = false, colorcolumn = "", wrap = false,
}

function M.open()
	local win = api.nvim_get_current_win()
	local previous = api.nvim_get_current_buf()
	local buf = state.buf
	if not buf or not api.nvim_buf_is_valid(buf) then
		buf = api.nvim_create_buf(false, true)
		state.buf, state.lines = buf, {}
		vim.bo[buf].bufhidden = "wipe"
		vim.bo[buf].buftype = "nofile"
		vim.bo[buf].swapfile = false
		set_keymaps(buf)
		api.nvim_create_autocmd("BufWipeout", { group = group, buffer = buf, callback = function()
			stop()
			state.buf = nil
		end })
		api.nvim_create_autocmd("BufWinEnter", { group = group, buffer = buf, callback = function() vim.schedule(start) end })
		-- A move the dashboard did not make (mouse click, h/l…): select the item under
		-- the cursor (rows hold several panels: pick by column), then snap back to it.
		api.nvim_create_autocmd("CursorMoved", { group = group, buffer = buf, callback = function()
			local cursor_row, cursor_col = unpack(api.nvim_win_get_cursor(0))
			local placed = state.placed
			if placed and placed[1] == cursor_row and placed[2] == cursor_col then
				return
			end
			local best
			for index, item in ipairs(state.items) do
				if item.row == cursor_row and (not best or item.col <= cursor_col and item.col > state.items[best].col) then
					best = index
				end
			end
			if best and best ~= state.selected then
				state.selected = best
				render()
			else
				place_cursor(api.nvim_get_current_win())
			end
		end })
	end
	api.nvim_win_set_buf(win, buf)
	for name, value in pairs(window_options) do
		api.nvim_set_option_value(name, value, { win = win, scope = "local" })
	end
	vim.bo[buf].filetype = "dashboard"
	-- The empty start buffer is no longer needed.
	if previous ~= buf and api.nvim_buf_is_valid(previous) and api.nvim_buf_get_name(previous) == ""
		and vim.bo[previous].buftype == "" and not vim.bo[previous].modified
		and api.nvim_buf_line_count(previous) == 1 and api.nvim_buf_get_lines(previous, 0, 1, false)[1] == ""
		and #vim.fn.win_findbuf(previous) == 0 then
		pcall(api.nvim_buf_delete, previous, {})
	end

	if state.open_run then
		state.open_run:stop()
	end
	state.open_run, state.opening = nil, nil
	if animated() then
		local animate = require("mivn.ui.animate")
		state.opening = 0 -- the first render is already masked
		state.open_run = animate.run(OPEN_MS, function(progress)
			if not dashboard_window() then -- hidden (other tab, file opened): no half-open state left behind
				state.opening, state.open_run = nil, nil
				draw_opening()
				error("gone")
			end
			state.opening = progress
			draw_opening()
		end, function()
			state.opening, state.open_run = nil, nil
			draw_opening() -- removes the masks
		end, function(t) return 1 - (1 - t) ^ 2 end) -- ease out, without a long still tail at the edges
	end
	state.selected = 1
	state.tip = random_tip()
	state.recent = recent_files(7)
	state.cpu.shown, state.mem.shown = 0, 0
	state.git_at = -math.huge
	-- The first cpu value needs two samples: take the second one soon.
	sample()
	state.sampled_at = now_ms() - SAMPLE_MS + 300
	stop()
	start()
end

function M.refresh()
	if dashboard_window() then
		stop()
		start()
	end
end

-- Events forwarded by ui/dashboard/init.lua.
function M.resized()
	if state.timer then
		render()
	end
end

function M.focus(focused)
	state.focused = focused
	if state.timer then
		start()
	end
end

function M.dir_changed()
	state.git, state.git_at = nil, -math.huge
end

return M
