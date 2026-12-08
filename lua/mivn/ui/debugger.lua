-- Views of the Python debugger (controller: mivn/debugger.lua): the side panel
-- ("HUD"), the key bar shown as the code window's winbar, the help sheet and the
-- variable trees. Pure rendering: everything reads the controller's `state`.
local M = {}

local api = vim.api
local namespace = api.nvim_create_namespace("MivnDebug")

-- ─── Texts ──────────────────────────────────────────────────────────────
local texts = {
	en = {
		idle = "READY", starting = "STARTING", running = "RUNNING", paused = "PAUSED",
		exception = "EXCEPTION", ended = "FINISHED",
		step = "step", steps = "steps", line = "line",
		continue = "continue", next = "next line", into = "step into", out = "step out",
		cursor = "run to cursor", pause = "pause", stop = "stop", breakpoint = "breakpoint",
		condition = "conditional breakpoint", logpoint = "log point", inspect = "inspect",
		watch = "watch", restart = "restart", panel = "panel", help = "help", console = "console",
		focus = "panel ⇄ code", close = "close", open = "open / select", edit = "edit value",
		copy = "copy value", delete = "delete", quit = "quit debugger", clear = "clear breakpoints",
		changes = "CHANGES", variables = "VARIABLES", watches = "WATCHES", stack = "CALL STACK",
		breakpoints = "BREAKPOINTS",
		entered = "entered %s()", returned = "back in %s()", first_stop = "first stop",
		nothing_changed = "nothing changed", no_watch = "a  add an expression to follow",
		no_breakpoint = "b  on a line to stop there", more = "… %d more",
		exit = "exit code %s", waiting = "running… type input in the console (t)",
		last_state = "last known state", starting_text = "launching debugpy…",
		running_short = "running", stopped_at = "line %d",
		help_title = "MIVN · Python debugger",
		group_flow = "Move through the code", group_points = "Breakpoints",
		group_look = "Inspect", group_session = "Session", group_panel = "In the panel",
		group_start = "From anywhere (Space d …)",
		start_here = "debug this file", start_pick = "choose a file", start_args = "with arguments",
		next_hint = "run the line, stay in this function",
		into_hint = "enter the function called on this line",
		out_hint = "finish the function, back to the caller",
		continue_hint = "run until the next breakpoint",
		cursor_hint = "run until the cursor line",
		input = "input", input_title = "Program input", send = "send", eof = "end of input",
		later = "later", awaiting = "waiting for your input",
		copied = "“%s” copied", failed = "the program could not start: see the console", edit_only = "only variables can be edited",
	},
	fr = {
		idle = "PRÊT", starting = "DÉMARRAGE", running = "EN COURS", paused = "EN PAUSE",
		exception = "EXCEPTION", ended = "TERMINÉ",
		step = "pas", steps = "pas", line = "ligne",
		continue = "continuer", next = "ligne suivante", into = "entrer", out = "sortir",
		cursor = "aller au curseur", pause = "pause", stop = "arrêter", breakpoint = "point d’arrêt",
		condition = "point d’arrêt conditionnel", logpoint = "point de log", inspect = "inspecter",
		watch = "surveiller", restart = "relancer", panel = "panneau", help = "aide", console = "console",
		focus = "panneau ⇄ code", close = "fermer", open = "ouvrir / choisir", edit = "modifier la valeur",
		copy = "copier la valeur", delete = "supprimer", quit = "quitter le débogueur",
		clear = "effacer les points d’arrêt",
		changes = "CHANGEMENTS", variables = "VARIABLES", watches = "SURVEILLANCES", stack = "PILE D’APPELS",
		breakpoints = "POINTS D’ARRÊT",
		entered = "entrée dans %s()", returned = "retour dans %s()", first_stop = "premier arrêt",
		nothing_changed = "rien n’a changé", no_watch = "a  ajouter une expression à suivre",
		no_breakpoint = "b  sur une ligne pour s’y arrêter", more = "… %d de plus",
		exit = "code de sortie %s", waiting = "en cours… saisie dans la console (t)",
		last_state = "dernier état connu", starting_text = "lancement de debugpy…",
		running_short = "en cours", stopped_at = "ligne %d",
		help_title = "MIVN · Débogueur Python",
		group_flow = "Avancer dans le code", group_points = "Points d’arrêt",
		group_look = "Inspecter", group_session = "Session", group_panel = "Dans le panneau",
		group_start = "Depuis n’importe où (Espace d …)",
		start_here = "déboguer ce fichier", start_pick = "choisir un fichier", start_args = "avec arguments",
		next_hint = "exécute la ligne, reste dans la fonction",
		into_hint = "entre dans la fonction appelée",
		out_hint = "finit la fonction, retour à l’appelant",
		continue_hint = "jusqu’au prochain point d’arrêt",
		cursor_hint = "jusqu’à la ligne du curseur",
		input = "saisie", input_title = "Saisie du programme", send = "envoyer", eof = "fin de saisie",
		later = "plus tard", awaiting = "attend ta saisie",
		copied = "« %s » copié", failed = "le programme n’a pas pu démarrer : voir la console", edit_only = "seules les variables sont modifiables",
	},
}

function M.t(key)
	local language = require("mivn.settings").current().dashboard.language
	local list = texts[language] or texts.en
	return list[key] or texts.en[key] or key
end
local t = M.t

-- ─── Helpers ────────────────────────────────────────────────────────────
local width_of = vim.fn.strdisplaywidth

local function truncate(text, width)
	if width <= 0 then
		return ""
	end
	if width_of(text) <= width then
		return text
	end
	return vim.fn.strcharpart(text, 0, math.max(width - 1, 0)) .. "…"
end

local function one_line(text)
	return (tostring(text or ""):gsub("\r?\n", " ⏎ "))
end

local function short_path(path)
	if not path then
		return "?"
	end
	return vim.fn.fnamemodify(path, ":t")
end

-- Line builder: chunks { text, group } per line, highlights as extmarks, one
-- action per line (what <CR> does there).
local function builder()
	local self = { lines = {}, marks = {}, actions = {} }
	function self.add(chunks, action)
		local text, col = {}, 0
		local row = #self.lines
		for _, chunk in ipairs(chunks) do
			local piece = chunk[1] or ""
			if chunk[2] and #piece > 0 then
				self.marks[#self.marks + 1] = { row, col, col + #piece, chunk[2] }
			end
			text[#text + 1] = piece
			col = col + #piece
		end
		self.lines[#self.lines + 1] = table.concat(text)
		self.actions[row + 1] = action
	end
	function self.blank()
		self.add({})
	end
	return self
end

-- Writes a builder into `buf`.
function M.flush(buf, built)
	vim.bo[buf].modifiable = true
	api.nvim_buf_set_lines(buf, 0, -1, false, built.lines)
	vim.bo[buf].modifiable = false
	api.nvim_buf_clear_namespace(buf, namespace, 0, -1)
	for _, mark in ipairs(built.marks) do
		vim.hl.range(buf, namespace, mark[4], { mark[1], mark[2] }, { mark[1], mark[3] })
	end
end

-- ─── Variable trees ─────────────────────────────────────────────────────
local function value_group(node)
	if node.error then
		return "MivnDebugError"
	end
	local kind = node.type or ""
	if kind == "int" or kind == "float" or kind == "complex" or kind == "decimal" then
		return "MivnDebugNumber"
	elseif kind == "str" or kind == "bytes" then
		return "MivnDebugString"
	elseif kind == "bool" or kind == "NoneType" then
		return "MivnDebugConst"
	end
	return "MivnDebugValue"
end

local LIMIT = 100

-- Appends `nodes` to builder `b` (each node: name, value, type, ref, path,
-- children). opts: expanded (set of paths), changed (name → true), width.
function M.tree(b, nodes, depth, opts)
	local name_width = 0
	for index, node in ipairs(nodes) do
		if index > LIMIT then
			break
		end
		name_width = math.max(name_width, width_of(node.name))
	end
	name_width = math.min(name_width, math.max(math.floor(opts.width / 3), 8))
	for index, node in ipairs(nodes) do
		if index > LIMIT then
			b.add({ { ("  "):rep(depth + 2) }, { t("more"):format(#nodes - LIMIT), "MivnDebugMuted" } })
			break
		end
		local open = opts.expanded[node.path]
		local arrow = node.ref and node.ref > 0 and (open and "▾ " or "▸ ") or "  "
		local indent = ("  "):rep(depth + 1)
		local changed = depth == 0 and opts.changed and opts.changed[node.name]
		local name_group = changed and "MivnDebugChanged" or (node.scope and "MivnDebugScope" or "MivnDebugName")
		local name = node.scope and node.name or truncate(node.name, name_width)
		name = name .. (" "):rep(node.scope and 0 or name_width - width_of(name))
		local chunks = { { indent }, { arrow, "MivnDebugArrow" }, { name, name_group } }
		local used = width_of(indent .. arrow .. name)
		if not node.scope then
			local value = one_line(node.value)
			local kind = node.type and node.type ~= "" and ("  " .. node.type) or ""
			local room = opts.width - used - 3
			if width_of(value) + width_of(kind) > room then
				kind = ""
			end
			chunks[#chunks + 1] = { changed and " ● " or "   ", "MivnDebugChanged" }
			chunks[#chunks + 1] = { truncate(value, room), value_group(node) }
			chunks[#chunks + 1] = { kind, "MivnDebugType" }
		end
		b.add(chunks, { kind = "node", node = node })
		if open and node.children then
			M.tree(b, node.children, depth + 1, opts)
		end
	end
end

-- ─── Side panel ─────────────────────────────────────────────────────────
local status_icon = {
	idle = "◌", starting = "◌", running = "▶", paused = "⏸", exception = "✖", ended = "■",
}
local status_group = {
	idle = "Ended", starting = "Starting", running = "Running", paused = "Paused",
	exception = "Exception", ended = "Ended",
}

-- Chip with rounded caps when titles are pills: { chunks }.
local function chip(label, family)
	local text_titles = require("mivn.ui.style").get("titles") == "text"
	local group = "MivnDebugStatus" .. family
	if text_titles then
		return { { label, group } }
	end
	return { { "", group .. "Cap" }, { label, group }, { "", group .. "Cap" } }
end

local function section(b, state, id, title, count, width)
	local open = not state.collapsed[id]
	local head = ("  %s %s "):format(open and "▾" or "▸", title)
	local tail = count and (" " .. count) or ""
	local rule = ("─"):rep(math.max(width - width_of(head) - width_of(tail) - 2, 2))
	b.add({
		{ "  " }, { open and "▾ " or "▸ ", "MivnDebugArrow" },
		{ title, open and "MivnDebugSection" or "MivnDebugSectionClosed" },
		{ " " .. rule, "MivnDebugRule" }, { tail, "MivnDebugMuted" },
	}, { kind = "section", id = id })
	return open
end

function M.render_panel(state, buf, width)
	local b = builder()
	local status = state.status
	-- Header: status chip, step counter, location, trail.
	b.blank()
	local header = { { "  " } }
	vim.list_extend(header, chip(" " .. status_icon[status] .. " " .. t(status) .. " ", status_group[status]))
	if state.steps > 0 then
		header[#header + 1] = { ("  %d %s"):format(state.steps, state.steps > 1 and t("steps") or t("step")), "MivnDebugMuted" }
	end
	b.add(header)
	local frame = state.frame
	if status == "starting" then
		b.add({ { "  " .. t("starting_text"), "MivnDebugMuted" } })
	elseif status == "running" and state.awaiting_input then
		b.add({ { "  ⌨ ", "MivnDebugChanged" }, { t("awaiting"), "MivnDebugChanged" }, { "  " }, { "t", "MivnDebugKey" } })
		if vim.trim(state.awaiting_input) ~= "" then
			b.add({ { "    " .. truncate(vim.trim(one_line(state.awaiting_input)), width - 6), "MivnDebugText" } })
		end
	elseif status == "running" then
		b.add({ { "  " .. t("waiting"), "MivnDebugMuted" } })
	elseif frame then
		b.add({
			{ "  " }, { short_path(frame.source and frame.source.path), "MivnDebugFile" },
			{ ":" .. frame.line, "MivnDebugLine" }, { "  " }, { frame.name .. "()", "MivnDebugName" },
		})
	end
	if #state.trail > 1 then
		local chunks = { { "  ⟲ ", "MivnDebugMuted" } }
		local first = math.max(#state.trail - 5, 1)
		for index = first, #state.trail do
			local last = index == #state.trail
			chunks[#chunks + 1] = { tostring(state.trail[index].line), last and "MivnDebugLine" or "MivnDebugTrail" }
			if not last then
				chunks[#chunks + 1] = { " › ", "MivnDebugRule" }
			end
		end
		b.add(chunks)
	end
	if state.exception then
		b.blank()
		b.add({ { "  ✖ ", "MivnDebugError" }, { state.exception.type or "Exception", "MivnDebugError" } })
		for _, line in ipairs(vim.split(state.exception.message or "", "\n", { trimempty = true })) do
			for piece = 0, math.max(math.ceil(width_of(line) / (width - 6)) - 1, 0) do
				b.add({ { "    " }, { vim.fn.strcharpart(line, piece * (width - 6), width - 6), "MivnDebugText" } })
			end
		end
	end
	if status == "ended" and state.exit_code ~= nil then
		b.add({ { "  " .. t("exit"):format(state.exit_code), state.exit_code == 0 and "MivnDebugAdded" or "MivnDebugError" } })
	elseif status == "ended" and not frame then
		b.add({ { "  ✖ " .. t("failed"), "MivnDebugError" } })
	end
	b.blank()

	local live = status == "paused" or status == "exception"

	-- Changes since the previous stop.
	if live and state.diff then
		if section(b, state, "changes", t("changes"), nil, width) then
			local diff = state.diff
			if diff.note then
				b.add({ { "    " }, { diff.note, "MivnDebugMuted" } })
			end
			for _, change in ipairs(diff.items) do
				local name = "    " .. (change.old and "~ " or "+ ") .. change.name .. "  "
				local room = math.max(width - width_of(name) - 4, 6)
				local chunks = { { "    " }, { change.old and "~ " or "+ ", change.old and "MivnDebugChanged" or "MivnDebugAdded" },
					{ change.name, "MivnDebugName" }, { "  " } }
				if change.old then
					local half = math.max(math.floor((room - 3) / 2), 3)
					chunks[#chunks + 1] = { truncate(one_line(change.old), half), "MivnDebugOld" }
					chunks[#chunks + 1] = { " → ", "MivnDebugArrow" }
					chunks[#chunks + 1] = { truncate(one_line(change.new), half), "MivnDebugChanged" }
				else
					chunks[#chunks + 1] = { truncate(one_line(change.new), room), "MivnDebugAdded" }
				end
				b.add(chunks)
			end
			if not diff.note and #diff.items == 0 then
				b.add({ { "    " .. t("nothing_changed"), "MivnDebugMuted" } })
			end
			b.blank()
		end
	end

	-- Variables (scopes), kept after the end as the last known state.
	if #state.scopes > 0 then
		local title = t("variables")
		if section(b, state, "variables", title, not live and t("last_state") or nil, width) then
			M.tree(b, state.scopes, 0, { expanded = state.expanded, changed = live and state.changed, width = width })
			b.blank()
		end
	end

	-- Watches.
	if section(b, state, "watches", t("watches"), #state.watches > 0 and tostring(#state.watches) or nil, width) then
		if #state.watches == 0 then
			b.add({ { "    " }, { "a", "MivnDebugKey" }, { t("no_watch"):sub(2), "MivnDebugMuted" } }, { kind = "add_watch" })
		end
		for index, expression in ipairs(state.watches) do
			local node = state.watch_nodes[index]
			if node and live then
				local row = #b.lines + 1
				M.tree(b, { node }, 0, { expanded = state.expanded, width = width })
				b.actions[row] = { kind = "node", node = node, watch = index }
			else
				b.add({ { "    " }, { expression, "MivnDebugName" }, { "   …", "MivnDebugMuted" } }, { kind = "watch", watch = index })
			end
		end
		b.blank()
	end

	-- Call stack.
	if live and #state.frames > 0 then
		if section(b, state, "stack", t("stack"), tostring(#state.frames), width) then
			for _, item in ipairs(state.frames) do
				local current = item.id == (frame and frame.id)
				local location = (" %s:%s"):format(short_path(item.source and item.source.path), item.line)
				local mine = item.source and item.source.path and vim.startswith(item.source.path, state.root or "")
				local name = truncate(item.name, math.max(width - width_of(location) - 8, 6))
				b.add({
					{ "    " }, { current and "▶ " or "  ", "MivnDebugCurrent" },
					{ name, current and "MivnDebugCurrent" or (mine and "MivnDebugName" or "MivnDebugMuted") },
					{ (" "):rep(math.max(width - 8 - width_of(name) - width_of(location), 1)) },
					{ location, "MivnDebugMuted" },
				}, { kind = "frame", frame = item })
			end
			b.blank()
		end
	end

	-- Breakpoints (all buffers).
	local points = {}
	for bufnr, list in pairs(require("dap.breakpoints").get()) do
		for _, point in ipairs(list) do
			points[#points + 1] = { buf = bufnr, line = point.line, condition = point.condition, log = point.logMessage, state = point.state }
		end
	end
	table.sort(points, function(a, c)
		local name_a, name_c = api.nvim_buf_get_name(a.buf), api.nvim_buf_get_name(c.buf)
		return name_a == name_c and a.line < c.line or name_a < name_c
	end)
	if section(b, state, "breakpoints", t("breakpoints"), #points > 0 and tostring(#points) or nil, width) then
		if #points == 0 then
			b.add({ { "    " }, { "b", "MivnDebugKey" }, { t("no_breakpoint"):sub(2), "MivnDebugMuted" } })
		end
		for _, point in ipairs(points) do
			local verified = not point.state or point.state.verified ~= false
			local icon, group = "● ", "MivnDebugBreakpoint"
			if point.log then
				icon, group = "◉ ", "MivnDebugLogPoint"
			elseif point.condition then
				icon, group = "◆ ", "MivnDebugBreakpointCondition"
			end
			if not verified then
				icon, group = "○ ", "MivnDebugBreakpointRejected"
			end
			local hit = frame and frame.line == point.line and frame.source
				and frame.source.path == api.nvim_buf_get_name(point.buf) and live
			local extra = point.condition and ("  if " .. point.condition) or point.log and ("  log " .. point.log) or ""
			b.add({
				{ "    " }, { icon, group }, { short_path(api.nvim_buf_get_name(point.buf)), hit and "MivnDebugCurrent" or "MivnDebugName" },
				{ ":" .. point.line, "MivnDebugLine" }, { truncate(extra, math.max(width - 20, 4)), "MivnDebugMuted" },
			}, { kind = "breakpoint", buf = point.buf, line = point.line })
		end
		b.blank()
	end

	-- Panel keys.
	b.add({ { "  " .. ("─"):rep(math.max(width - 4, 2)), "MivnDebugRule" } })
	local hints = { { "⏎", t("open") }, { "a", t("watch") }, { "s", t("edit") }, { "d", t("delete") }, { "?", t("help") } }
	local line, used = { { "  " } }, 2
	for _, hint in ipairs(hints) do
		local cost = width_of(hint[1]) + width_of(hint[2]) + 4
		if used + cost > width then
			b.add(line)
			line, used = { { "  " } }, 2
		end
		vim.list_extend(line, { { " " .. hint[1] .. " ", "MivnDebugKey" }, { " " .. hint[2] .. " ", "MivnDebugHint" } })
		used = used + cost
	end
	b.add(line)

	M.flush(buf, b)
	return b.actions
end

-- ─── Key bar (winbar of the code window) ───────────────────────────────
local function escape(text)
	return (tostring(text):gsub("%%", "%%%%"))
end

local bar_keys = {
	paused = { { "c", "continue" }, { "n", "next" }, { "i", "into" }, { "o", "out" }, { "⏎", "cursor" },
		{ "b", "breakpoint" }, { "e", "inspect" }, { "a", "watch" }, { "x", "stop" }, { "?", "help" } },
	running = { { "p", "pause" }, { "t", "console" }, { "x", "stop" }, { "?", "help" } },
	starting = { { "x", "stop" }, { "?", "help" } },
	ended = { { "␣dr", "restart" }, { "␣dq", "close" } },
}
bar_keys.exception = bar_keys.paused
bar_keys.idle = bar_keys.ended

function M.winbar(state, width)
	local status = state.status
	local parts, used = {}, 0
	local function add(text, group)
		parts[#parts + 1] = (group and ("%#" .. group .. "#") or "") .. escape(text)
		used = used + width_of(text)
	end
	add(" ", "MivnDebugBar")
	for _, piece in ipairs(chip(" " .. status_icon[status] .. " " .. t(status) .. " ", status_group[status])) do
		add(piece[1], piece[2])
	end
	local frame = state.frame
	if (status == "paused" or status == "exception") and frame then
		add("  " .. frame.name .. "()", "MivnDebugBarText")
		add(" · " .. t("stopped_at"):format(frame.line), "MivnDebugBarMuted")
	elseif status == "ended" and state.exit_code ~= nil then
		add("  " .. t("exit"):format(state.exit_code), "MivnDebugBarMuted")
	end
	-- Key hints on the right: drop from the end until they fit (help stays).
	local keys = vim.deepcopy(bar_keys[status] or {})
	if status == "running" and state.awaiting_input then
		add("  ⌨ " .. t("awaiting"), "MivnDebugChanged")
		keys = { { "t", "input" }, { "x", "stop" }, { "?", "help" } }
	end
	-- Labels on the first `labeled` keys only; the narrower the window, the fewer
	-- labels, then the fewer keys (help stays last).
	local function cost(list, labeled)
		local total = 0
		for index, key in ipairs(list) do
			total = total + width_of(key[1]) + 3 + (index <= labeled and width_of(t(key[2])) + 1 or 0)
		end
		return total
	end
	local labeled = #keys
	while labeled > 0 and used + cost(keys, labeled) + 2 > width do
		labeled = labeled - 1
	end
	while labeled == 0 and #keys > 1 and used + cost(keys, 0) + 2 > width do
		table.remove(keys, #keys - 1)
	end
	parts[#parts + 1] = "%#MivnDebugBar#%="
	for index, key in ipairs(keys) do
		parts[#parts + 1] = "%#MivnDebugKey# " .. escape(key[1]) .. " "
			.. (index <= labeled and ("%#MivnDebugBarMuted# " .. escape(t(key[2])) .. " ") or "%#MivnDebugBar# ")
	end
	parts[#parts + 1] = "%#MivnDebugBar# "
	return table.concat(parts)
end

function M.console_winbar()
	local pieces = {}
	for _, piece in ipairs(chip("  " .. t("console") .. " ", "Console")) do
		pieces[#pieces + 1] = "%#" .. piece[2] .. "#" .. escape(piece[1])
	end
	return "%#MivnDebugBar# " .. table.concat(pieces) .. "%#MivnDebugBarMuted#  stdin · stdout%#MivnDebugBar#"
end

function M.panel_winbar()
	local pieces = {}
	for _, piece in ipairs(chip(" 󰃤 DEBUG ", "Title")) do
		pieces[#pieces + 1] = "%#" .. piece[2] .. "#" .. escape(piece[1])
	end
	return "%#MivnDebugBar# " .. table.concat(pieces) .. "%#MivnDebugBarMuted#  Python%#MivnDebugBar#"
end

-- ─── Help sheet ─────────────────────────────────────────────────────────
function M.help_lines()
	local b = builder()
	local groups = {
		{ t("group_flow"), {
			{ "n", t("next"), t("next_hint") }, { "i", t("into"), t("into_hint") }, { "o", t("out"), t("out_hint") },
			{ "c", t("continue"), t("continue_hint") }, { "⏎", t("cursor"), t("cursor_hint") }, { "p", t("pause") },
		} },
		{ t("group_points"), { { "b", t("breakpoint") }, { "B", t("condition") }, { "L", t("logpoint") } } },
		{ t("group_look"), { { "e  K", t("inspect") }, { "a", t("watch") }, { "Tab", t("focus") }, { "t", t("console") .. " · " .. t("input") } } },
		{ t("group_session"), { { "r", t("restart") }, { "x", t("stop") }, { "u", t("panel") }, { "?", t("help") } } },
		{ t("group_panel"), { { "⏎  l  h", t("open") }, { "s", t("edit") }, { "y", t("copy") }, { "d", t("delete") }, { "q", t("focus") } } },
		{ t("group_start"), {
			{ "d", t("start_here") }, { "p", t("start_pick") }, { "a", t("start_args") }, { "b", t("breakpoint") },
			{ "C", t("clear") }, { "r", t("restart") }, { "q", t("quit") },
		} },
	}
	for index, group in ipairs(groups) do
		if index > 1 then
			b.blank()
		end
		b.add({ { "  " }, { group[1], "MivnDebugSection" } })
		for _, item in ipairs(group[2]) do
			local key = " " .. item[1] .. " "
			local chunks = { { "   " }, { key, "MivnDebugKey" }, { (" "):rep(math.max(9 - width_of(key), 1)) }, { item[2], "MivnDebugText" } }
			if item[3] then
				chunks[#chunks + 1] = { "  " .. item[3], "MivnDebugMuted" }
			end
			b.add(chunks)
		end
	end
	return b
end

M.builder = builder
M.namespace = namespace
return M
