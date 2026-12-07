-- Start screen (dashboard-nvim, doom theme) in four styles (dashboard.style):
-- classic, modern, minimal, card. Tips come from mivn/tips.lua.
-- Options: `dashboard` and plugin_options.dashboard in user_config.lua. Colors: Dashboard* in theme.lua.
local M = {}

local animation_group = vim.api.nvim_create_augroup("MivnDashboard", { clear = true })
local animation_namespace = vim.api.nvim_create_namespace("MivnDashboardTitleGlow")
local animation_timer
local animation_buffer
local refreshing_dashboards = false

local logo = {
	"    ███╗   ███╗ ██╗ ██╗   ██╗ ███╗  ██╗ ",
	"    ████╗ ████║ ██║ ██║   ██║ ████╗ ██║ ",
	"    ██╔████╔██║ ██║ ██║   ██║ ██╔██╗██║ ",
	"    ██║╚██╔╝██║ ██║ ╚██╗ ██╔╝ ██║╚████║ ",
	"    ██║ ╚═╝ ██║ ██║  ╚████╔╝  ██║ ╚███║ ",
	"    ╚═╝     ╚═╝ ╚═╝   ╚═══╝   ╚═╝  ╚══╝ ",
}

local function config()
	return require("mivn.settings").current()
end

local function stop_animation()
	if animation_timer then
		animation_timer:stop()
		animation_timer:close()
		animation_timer = nil
	end
	if animation_buffer and vim.api.nvim_buf_is_valid(animation_buffer) then
		vim.api.nvim_buf_clear_namespace(animation_buffer, animation_namespace, 0, -1)
	end
	animation_buffer = nil
end

local function title_line(buffer, title)
	for row, line in ipairs(vim.api.nvim_buf_get_lines(buffer, 0, -1, false)) do
		local start_at, end_at = line:find(title, 1, true)
		if start_at then
			return row - 1, start_at - 1, end_at
		end
	end
end

local function draw_glow(buffer, title, width, period_ms, timer)
	if animation_timer ~= timer or not vim.api.nvim_buf_is_valid(buffer) then
		return
	end
	if vim.api.nvim_get_current_buf() ~= buffer or vim.bo[buffer].filetype ~= "dashboard" then
		stop_animation()
		return
	end

	local row, start_at = title_line(buffer, title)
	if not row then
		return
	end
	local length = vim.fn.strchars(title)
	if length < 1 then
		return
	end

	local period = math.max(period_ms, 4000) / 1000
	local phase = (vim.uv.hrtime() / 1e9 % period) / period
	local travel = phase < 0.5 and phase * 2 or (1 - phase) * 2
	local center = math.floor(travel * (length - 1) + 0.5)
	vim.api.nvim_buf_clear_namespace(buffer, animation_namespace, row, row + 1)

	for offset = -width, width do
		local index = center + offset
		if index >= 0 and index < length then
			local first_byte = vim.fn.byteidx(title, index)
			local last_byte = vim.fn.byteidx(title, index + 1)
			local group = math.abs(offset) == 0 and "DashboardTitleGlowCore"
				or math.abs(offset) == 1 and "DashboardTitleGlowSoft"
				or "DashboardTitleGlowWide"
			vim.api.nvim_buf_set_extmark(buffer, animation_namespace, row, start_at + first_byte, {
				end_col = start_at + last_byte,
				hl_group = group,
			})
		end
	end
end

function M.refresh_animation()
	stop_animation()
	local current = vim.api.nvim_get_current_buf()
	local values = config()
	local animation = values.dashboard.animation
	if not animation.enabled or animation.effect ~= "glow" or vim.bo[current].filetype ~= "dashboard" then
		return
	end

	animation_buffer = current
	local timer = vim.uv.new_timer()
	if not timer then
		return
	end
	animation_timer = timer
	local title = values.dashboard.title
	local width = animation.width
	local period_ms = animation.period_ms
	timer:start(110, 110, vim.schedule_wrap(function()
		draw_glow(current, title, width, period_ms, timer)
	end))
end

function M.refresh_open_dashboards()
	if refreshing_dashboards then
		return
	end
	refreshing_dashboards = true
	for _, window in ipairs(vim.api.nvim_list_wins()) do
		local buffer = vim.api.nvim_win_get_buf(window)
		if vim.bo[buffer].filetype == "dashboard" then
			-- dashboard-nvim won't redraw over its own (non-modifiable) buffer: give the
			-- window an empty one first, then drop the old dashboard buffer.
			vim.api.nvim_win_call(window, function()
				vim.cmd("enew")
				-- Wipe the old one before drawing: its cleanup autocmds would otherwise
				-- clear the new dashboard.
				if vim.api.nvim_buf_is_valid(buffer) then
					pcall(vim.api.nvim_buf_delete, buffer, { force = true })
				end
				-- dashboard-nvim forgets its options when it thinks no dashboard is left.
				if M.last_setup then
					require("dashboard").setup(M.last_setup)
				end
				pcall(vim.api.nvim_command, "Dashboard")
			end)
		end
	end
	refreshing_dashboards = false
	M.refresh_animation()
end

vim.api.nvim_create_autocmd({ "BufEnter", "BufLeave", "FileType" }, {
	group = animation_group,
	callback = function(event)
		local buffer = event.buf
		if (event.event == "BufEnter" or event.event == "FileType") and vim.bo[buffer].filetype == "dashboard" then
			vim.schedule(M.refresh_animation)
		elseif event.event == "BufLeave" and buffer == animation_buffer then
			stop_animation()
		end
	end,
})

-- ─── Decoration ─────────────────────────────────────────────────────────────
-- dashboard-nvim paints the header in one color; these extmarks add what each
-- style needs on top: logo gradient, date color, card frame, hovered entry.
local decor_namespace = vim.api.nvim_create_namespace("MivnDashboardDecor")
local hover_namespace = vim.api.nvim_create_namespace("MivnDashboardHover")
local card_width = 56

local function style()
	return config().dashboard.style
end

local function find_row(lines, needle, from)
	for row = from or 1, #lines do
		if lines[row]:find(needle, 1, true) then
			return row
		end
	end
end

local function mark(buffer, row, start_col, end_col, group)
	vim.api.nvim_buf_set_extmark(buffer, decor_namespace, row - 1, start_col, { end_col = end_col, hl_group = group, priority = 150 })
end

local function paint(buffer)
	if not vim.api.nvim_buf_is_valid(buffer) or vim.bo[buffer].filetype ~= "dashboard" then
		return
	end
	vim.api.nvim_buf_clear_namespace(buffer, decor_namespace, 0, -1)
	local current = style()
	if current == "classic" then
		return
	end
	local lines = vim.api.nvim_buf_get_lines(buffer, 0, -1, false)

	local logo_row = find_row(lines, vim.trim(logo[1]))
	if logo_row and current == "modern" then
		for offset = 0, #logo - 1 do
			local text = lines[logo_row + offset]
			if text then
				mark(buffer, logo_row + offset, 0, #text, "DashboardLogo" .. (offset + 1))
			end
		end
	end

	local title_row = find_row(lines, config().dashboard.title)
	if title_row and lines[title_row + 1] and lines[title_row + 1]:find("%S") and current ~= "minimal" then
		mark(buffer, title_row + 1, 0, #lines[title_row + 1], "DashboardDate")
	end

	-- Card: the top and bottom edges are real lines; the sides are drawn at fixed
	-- screen columns so they line up whatever the length of each line.
	if current == "card" then
		local top = find_row(lines, "╭")
		local bottom = top and find_row(lines, "╰", top + 1)
		if top and bottom then
			local left = vim.fn.strdisplaywidth(lines[top]:sub(1, lines[top]:find("╭", 1, true) - 1))
			mark(buffer, top, 0, #lines[top], "DashboardFrame")
			mark(buffer, bottom, 0, #lines[bottom], "DashboardFrame")
			for row = top + 1, bottom - 1 do
				for _, col in ipairs({ left, left + card_width - 1 }) do
					vim.api.nvim_buf_set_extmark(buffer, decor_namespace, row - 1, 0, {
						virt_text = { { "│", "DashboardFrame" } }, virt_text_win_col = col, priority = 150,
					})
				end
				if lines[row]:find("^%s*─+%s*$") then
					mark(buffer, row, 0, #lines[row], "DashboardFrame")
				end
			end
		end
	end
end

local function paint_hover(buffer)
	if not vim.api.nvim_buf_is_valid(buffer) or vim.api.nvim_get_current_buf() ~= buffer then
		return
	end
	vim.api.nvim_buf_clear_namespace(buffer, hover_namespace, 0, -1)
	if style() == "classic" then
		return
	end
	local row, col = unpack(vim.api.nvim_win_get_cursor(0))
	row = row - 1
	local line = vim.api.nvim_buf_get_lines(buffer, row, row + 1, false)[1] or ""
	local start_col = line:find("%S")
	if start_col and col < #line then
		-- The cursor sits on the label; the icon keeps its own color.
		vim.api.nvim_buf_set_extmark(buffer, hover_namespace, row, col, {
			end_col = #line, hl_group = "DashboardDescActive", priority = 160,
		})
		vim.api.nvim_buf_set_extmark(buffer, hover_namespace, row, math.max(start_col - 3, 0), {
			virt_text = { { "▸", "DashboardMarker" } }, virt_text_pos = "overlay", priority = 160,
		})
	end
end

vim.api.nvim_create_autocmd("FileType", {
	group = animation_group,
	pattern = "dashboard",
	callback = function(event)
		vim.schedule(function() paint(event.buf) paint_hover(event.buf) end)
		vim.api.nvim_create_autocmd("CursorMoved", {
			group = animation_group,
			buffer = event.buf,
			-- Scheduled: dashboard-nvim snaps the cursor to the next entry after this event.
			callback = function() vim.schedule(function() paint_hover(event.buf) end) end,
		})
	end,
})

-- ─── Content ────────────────────────────────────────────────────────────────

local text = {
	find = { en = "Find file", fr = "Chercher un fichier" },
	recent = { en = "Recent files", fr = "Fichiers récents" },
	grep = { en = "Live grep", fr = "Recherche dans les fichiers" },
	config = { en = "Config", fr = "Configuration" },
	settings = { en = "Edit MIVN settings", fr = "Modifier les réglages MIVN" },
	contributors = { en = "Contributors", fr = "Contributeurs" },
	quit = { en = "Quit", fr = "Quitter" },
	loaded = { en = "%d/%d plugins loaded", fr = "%d/%d extensions chargées" },
	tip = { en = "Tip", fr = "Astuce" },
}

local days = {
	en = { "Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday" },
	fr = { "dimanche", "lundi", "mardi", "mercredi", "jeudi", "vendredi", "samedi" },
}
local months = {
	en = { "January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December" },
	fr = { "janvier", "février", "mars", "avril", "mai", "juin", "juillet", "août", "septembre", "octobre", "novembre", "décembre" },
}

local function truncate(value, max)
	if vim.fn.strdisplaywidth(value) <= max then
		return value
	end
	return vim.fn.strcharpart(value, 0, max - 1) .. "…"
end

local function random_tip(language)
	local tips = require("mivn.tips")
	local list = tips[language] or tips.en
	math.randomseed(os.time())
	return list[math.random(#list)]
end

-- Actions shared by every style; each style only changes how they look.
local function actions(tr)
	local settings = require("mivn.settings")
	local entries = {}
	if settings.plugin_enabled("telescope") then
		vim.list_extend(entries, {
			{ key = "f", icon = "\u{f15b}", color = "Blue", desc = tr(text.find), action = "Telescope find_files" },
			{ key = "r", icon = "\u{f1da}", color = "Purple", desc = tr(text.recent), action = "Telescope oldfiles" },
			{ key = "g", icon = "\u{f002}", color = "Green", desc = tr(text.grep), action = "Telescope live_grep" },
		})
	end
	vim.list_extend(entries, {
		{ key = "c", icon = "\u{f013}", color = "Orange", desc = tr(text.config), action = function()
			vim.cmd("edit " .. vim.fn.fnameescape(vim.fn.stdpath("config") .. "/init.lua"))
		end },
		{ key = "s", icon = "\u{f1de}", color = "Yellow", desc = tr(text.settings), action = function() settings.open() end },
		{ key = "l", icon = "\u{f091}", color = "Yellow", desc = tr(text.contributors), action = function()
			require("mivn.ui.leaderboard").open()
		end },
		{ key = "q", icon = "\u{f011}", color = "Red", desc = tr(text.quit), action = "qa" },
	})
	return entries
end

local function pad(value, width)
	return value .. string.rep(" ", math.max(width - vim.fn.strdisplaywidth(value), 0))
end

-- Each style returns header, center, footer for the doom theme.
local styles = {}

function styles.classic(dashboard, tr, stats, tip, _)
	local header = {}
	if dashboard.show_logo then
		vim.list_extend(header, logo)
		header[#header + 1] = ""
	end
	vim.list_extend(header, { "      " .. dashboard.title .. "      ", "" })
	local center = {}
	for _, entry in ipairs(actions(tr)) do
		center[#center + 1] = { icon = "  ", icon_hl = "DashboardIcon", desc = entry.desc, desc_hl = "DashboardDesc",
			key = entry.key, key_hl = "DashboardKey", action = entry.action }
	end
	local footer = { "", "     " .. string.format(tr(text.loaded), stats.loaded, stats.count) .. "  ", "", tr(text.tip) .. " · " .. tip }
	return header, center, footer
end

function styles.modern(dashboard, tr, stats, tip, today)
	local header = {}
	if dashboard.show_logo then
		vim.list_extend(header, logo)
		header[#header + 1] = ""
	end
	vim.list_extend(header, { "      " .. dashboard.title .. "      ", today, "", "" })
	local center = {}
	for _, entry in ipairs(actions(tr)) do
		center[#center + 1] = {
			icon = entry.icon .. "   ", icon_hl = "DashboardIcon" .. entry.color,
			desc = pad(entry.desc, 30), desc_hl = "DashboardDesc",
			key = entry.key, key_hl = "DashboardKeyPill", key_format = " %s ", action = entry.action,
		}
	end
	local footer = { "", string.format(tr(text.loaded), stats.loaded, stats.count), "", "\u{f0eb}  " .. tr(text.tip) .. " · " .. tip }
	return header, center, footer
end

function styles.minimal(dashboard, tr, _, tip)
	local header = { "", "" }
	if dashboard.show_logo then
		vim.list_extend(header, logo)
		header[#header + 1] = ""
	end
	vim.list_extend(header, { dashboard.title, "", "", "" })
	local center = {}
	for _, entry in ipairs(actions(tr)) do
		center[#center + 1] = {
			icon = entry.key .. "     ", icon_hl = "DashboardKey",
			desc = pad(entry.desc:lower(), 26), desc_hl = "DashboardDescMuted",
			key = entry.key, key_format = "", action = entry.action,
		}
	end
	return header, center, { "", "", "", tip }
end

function styles.card(dashboard, tr, stats, tip, today)
	local inner = card_width - 2
	local header = { "╭" .. string.rep("─", inner) .. "╮", "" }
	if dashboard.show_logo then
		vim.list_extend(header, logo)
		header[#header + 1] = ""
	end
	vim.list_extend(header, { dashboard.title, today, "", string.rep("─", inner - 8), "" })
	local center = {}
	for _, entry in ipairs(actions(tr)) do
		center[#center + 1] = {
			icon = entry.icon .. "   ", icon_hl = "DashboardIcon" .. entry.color,
			desc = pad(entry.desc, 28), desc_hl = "DashboardDesc",
			key = entry.key, key_hl = "DashboardKeyPill", key_format = " %s ", action = entry.action,
		}
	end
	local footer = {
		"", string.rep("─", inner - 8), "",
		truncate("\u{f0eb}  " .. tip, inner - 6), "",
		"╰" .. string.rep("─", inner) .. "╯", "",
		string.format(tr(text.loaded), stats.loaded, stats.count),
	}
	return header, center, footer
end

function M.setup()
	local settings = require("mivn.settings")
	local dashboard = config().dashboard
	local language = dashboard.language
	local function tr(entry)
		return entry[language] or entry.en
	end
	local date = os.date("*t")
	local today = language == "fr"
		and string.format("%s %d %s", days.fr[date.wday], date.day, months.fr[date.month])
		or string.format("%s, %s %d", days.en[date.wday], months.en[date.month], date.day)

	local build = styles[dashboard.style] or styles.classic
	local header, center, footer = build(dashboard, tr, require("lazy").stats(), random_tip(language), today)
	if dashboard.layout == "compact" then
		header = { dashboard.title, "" }
	end

	local setup = {
		theme = "doom",
		config = { header = header, center = center, footer = footer, vertical_center = dashboard.layout == "centered" },
	}
	setup = vim.tbl_deep_extend("force", setup, settings.plugin_options("dashboard").setup or {})
	M.last_setup = setup
	require("dashboard").setup(setup)
	require("mivn.theme").apply()
	M.refresh_animation()
end

return M
