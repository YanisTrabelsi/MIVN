-- Python debugger: nvim-dap + debugpy as the engine, a MIVN interface on top.
-- A debug session opens its own tab: code on the left (with a key bar as its
-- winbar), the program's console below it, a live panel on the right
-- (state, changes since the last step, variables, watches, call stack,
-- breakpoints). While stopped, single keys drive the session in the code buffer
-- (made read-only meanwhile). Views: ui/debugger.lua. Plugin spec: plugins/python_debug.lua.
local M = {}

local api = vim.api
local view = require("mivn.ui.debugger")
local t = view.t

local function dap()
	return require("dap")
end

local state = {
	status = "idle", -- idle | starting | running | paused | exception | ended
	file = nil, args = {}, root = nil,
	steps = 0, trail = {}, frame = nil, frames = {}, scopes = {}, raw_scopes = nil,
	watches = {}, watch_nodes = {}, expanded = { Locals = true }, collapsed = {},
	changed = {}, diff = nil, snapshots = {}, last = nil, exception = nil, exit_code = nil,
	tab = nil, code_win = nil, panel_win = nil, panel_buf = nil, console_win = nil, console_buf = nil,
	actions = {}, bound = {}, protected = {}, generation = 0, pending_diff = false, relaunch = false,
}
M.state = state

local function valid_win(win)
	return win ~= nil and api.nvim_win_is_valid(win)
end
local function valid_buf(buf)
	return buf ~= nil and api.nvim_buf_is_valid(buf)
end
local function notify(message, level)
	vim.notify(message, level or vim.log.levels.INFO, { title = "MIVN Debug" })
end
local function paused()
	return state.status == "paused" or state.status == "exception"
end
local function set_local(win, name, value)
	api.nvim_set_option_value(name, value, { scope = "local", win = win })
end

-- ─── Async requests ─────────────────────────────────────────────────────
local function async(fn)
	coroutine.wrap(function()
		local ok, err = xpcall(fn, debug.traceback)
		if not ok then
			vim.schedule(function() notify(tostring(err), vim.log.levels.ERROR) end)
		end
	end)()
end

local function request(session, command, arguments)
	local co = coroutine.running()
	session:request(command, arguments, function(err, response)
		vim.schedule(function() coroutine.resume(co, err, response) end)
	end)
	return coroutine.yield()
end

local function error_text(err)
	if type(err) ~= "table" then
		return tostring(err)
	end
	local body = err.body and err.body.error
	return (body and body.format) or err.message or tostring(err)
end

-- ─── Variables ──────────────────────────────────────────────────────────
-- debugpy groups (special/function/class variables) are noise; in Globals only
-- user data is kept (no modules, functions, classes or dunders).
local hidden_groups = { ["special variables"] = true, ["function variables"] = true,
	["class variables"] = true, ["protected variables"] = true }
local hidden_types = { module = true, ["function"] = true, type = true, builtin_function_or_method = true }

local function visible(var, globals)
	if hidden_groups[var.name] then
		return false
	end
	return not (globals and (var.name:match("^__") or hidden_types[var.type or ""]))
end

local function load_children(session, node, depth)
	if not node.ref or node.ref == 0 then
		return
	end
	local _, response = request(session, "variables", { variablesReference = node.ref })
	local children = {}
	for _, var in ipairs(response and response.variables or {}) do
		if visible(var, node.scope and node.globals) then
			children[#children + 1] = {
				name = var.name, value = var.value or "", type = var.type, ref = var.variablesReference or 0,
				path = node.path .. "\31" .. var.name, parent_ref = node.ref, evaluate_name = var.evaluateName,
			}
		end
	end
	node.children = children
	if depth < 6 then
		for _, child in ipairs(children) do
			if state.expanded[child.path] then
				load_children(session, child, depth + 1)
			end
		end
	end
end

-- What changed in the top frame's locals since the previous stop.
local function compute_diff(frame, locals, depth)
	local key = ("%s:%s:%d"):format(frame.source and frame.source.path or "", frame.name, depth)
	local now, order = {}, {}
	for _, node in ipairs(locals and locals.children or {}) do
		now[node.name] = node.value
		order[#order + 1] = node.name
	end
	local diff = { items = {} }
	state.changed = {}
	local function compare(before)
		for _, name in ipairs(order) do
			if before[name] == nil then
				diff.items[#diff.items + 1] = { name = name, new = now[name] }
				state.changed[name] = true
			elseif before[name] ~= now[name] then
				diff.items[#diff.items + 1] = { name = name, old = before[name], new = now[name] }
				state.changed[name] = true
			end
		end
	end
	local last = state.last
	if not last then
		diff.note = t("first_stop")
	elseif last.key ~= key then
		diff.note = (depth > last.depth and t("entered") or t("returned")):format(frame.name)
		if depth < last.depth and state.snapshots[key] then
			compare(state.snapshots[key])
		end
	else
		compare(last.values)
	end
	state.snapshots[key] = now
	state.last = { key = key, values = now, depth = depth }
	state.diff = diff
end

-- ─── Rendering ──────────────────────────────────────────────────────────
function M.render()
	if valid_win(state.panel_win) and valid_buf(state.panel_buf) then
		local view_state = setmetatable({
			changed = (state.frames[1] and state.frame and state.frames[1].id == state.frame.id) and state.changed or false,
		}, { __index = state })
		state.actions = view.render_panel(view_state, state.panel_buf, api.nvim_win_get_width(state.panel_win))
	end
	if valid_win(state.code_win) then
		vim.cmd("redrawstatus!")
	end
end

function M.winbar()
	local win = vim.g.statusline_winid
	return view.winbar(state, valid_win(win) and api.nvim_win_get_width(win) or vim.o.columns)
end

-- Fetches scopes, watches and stack for the current frame, then renders.
function M.refresh()
	local session = dap().session()
	if not session or not session.current_frame or not state.raw_scopes or not paused() then
		return M.render()
	end
	state.generation = state.generation + 1
	local generation = state.generation
	async(function()
		local frame = session.current_frame
		local scopes = {}
		for index, scope in ipairs(state.raw_scopes) do
			local node = {
				name = scope.name, value = "", ref = scope.variablesReference, path = scope.name, scope = true,
				globals = scope.name:lower():find("global") ~= nil,
			}
			if state.expanded[node.path] == nil then
				state.expanded[node.path] = index == 1
			end
			if index == 1 or state.expanded[node.path] then
				load_children(session, node, 0)
			end
			scopes[#scopes + 1] = node
		end
		local watch_nodes = {}
		for index, expression in ipairs(state.watches) do
			local err, response = request(session, "evaluate", { expression = expression, frameId = frame.id, context = "watch" })
			local node = { name = expression, path = "watch\31" .. expression, ref = 0, watch = true }
			if err or not response then
				node.value, node.error = err and error_text(err) or "?", true
			else
				node.value, node.type, node.ref = response.result, response.type, response.variablesReference or 0
				if state.expanded[node.path] then
					load_children(session, node, 1)
				end
			end
			watch_nodes[index] = node
		end
		if generation ~= state.generation or session ~= dap().session() then
			return
		end
		local thread = session.stopped_thread_id and session.threads[session.stopped_thread_id]
		local frames = vim.tbl_filter(function(item)
			return item.source ~= nil and item.source.path ~= nil
		end, thread and thread.frames or {})
		if state.pending_diff then
			state.pending_diff = false
			local position = 1
			for index, item in ipairs(frames) do
				if item.id == frame.id then
					position = index
				end
			end
			compute_diff(frame, scopes[1], #frames - position + 1)
			local trail_last = state.trail[#state.trail]
			if not trail_last or trail_last.line ~= frame.line or trail_last.path ~= (frame.source and frame.source.path) then
				state.trail[#state.trail + 1] = { line = frame.line, path = frame.source and frame.source.path }
			end
		end
		state.frame, state.frames, state.scopes, state.watch_nodes = frame, frames, scopes, watch_nodes
		M.render()
	end)
end

-- ─── Key bindings in the debugged buffers ───────────────────────────────
local code_keys = {
	{ "c", "continue" }, { "n", "next" }, { "i", "into" }, { "o", "out" }, { "<CR>", "cursor" },
	{ "p", "pause" }, { "x", "stop" }, { "r", "restart" }, { "b", "breakpoint" }, { "B", "condition" },
	{ "L", "logpoint" }, { "e", "inspect", { "n", "x" } }, { "K", "inspect", { "n", "x" } },
	{ "a", "watch", { "n", "x" } }, { "u", "panel" }, { "?", "help" }, { "<Tab>", "focus" }, { "t", "console" },
}

local function bind(buf)
	if not valid_buf(buf) or state.bound[buf] then
		return
	end
	state.bound[buf] = true
	if state.protected[buf] == nil then
		state.protected[buf] = vim.bo[buf].modifiable
	end
	vim.bo[buf].modifiable = false
	-- The buffer's own maps on these keys (LSP's K…) come back after the session.
	local saved = {}
	for _, key in ipairs(code_keys) do
		for _, mode in ipairs(type(key[3]) == "table" and key[3] or { "n" }) do
			local existing = vim.api.nvim_buf_call(buf, function() return vim.fn.maparg(key[1], mode, false, true) end)
			if existing.buffer == 1 then
				saved[#saved + 1] = { mode, existing }
			end
		end
		vim.keymap.set(key[3] or "n", key[1], function() M.actions[key[2]]() end,
			{ buffer = buf, nowait = true, silent = true, desc = "Debug: " .. t(key[2]) })
	end
	state.saved_maps = state.saved_maps or {}
	state.saved_maps[buf] = saved
end

local function unbind_all()
	for buf in pairs(state.bound) do
		if valid_buf(buf) then
			for _, key in ipairs(code_keys) do
				for _, mode in ipairs(type(key[3]) == "table" and key[3] or { "n" }) do
					pcall(vim.keymap.del, mode, key[1], { buffer = buf })
				end
			end
			for _, entry in ipairs((state.saved_maps or {})[buf] or {}) do
				vim.api.nvim_buf_call(buf, function() pcall(vim.fn.mapset, entry[1], false, entry[2]) end)
			end
		end
	end
	state.bound, state.saved_maps = {}, {}
	for buf, was_modifiable in pairs(state.protected) do
		if valid_buf(buf) then
			vim.bo[buf].modifiable = was_modifiable
		end
	end
	state.protected = {}
end

-- ─── Layout ─────────────────────────────────────────────────────────────
local panel_keys -- set below

local function open_panel()
	if valid_win(state.panel_win) or not valid_win(state.code_win) then
		return
	end
	if not valid_buf(state.panel_buf) then
		state.panel_buf = api.nvim_create_buf(false, true)
		vim.bo[state.panel_buf].bufhidden = "hide"
		vim.bo[state.panel_buf].filetype = "mivn-debug"
		panel_keys(state.panel_buf)
	end
	local width = math.max(math.min(math.floor(vim.o.columns * 0.3), 54), 38)
	local win = api.nvim_open_win(state.panel_buf, false, { split = "right", win = -1, width = width })
	state.panel_win = win
	for name, value in pairs({
		number = false, relativenumber = false, signcolumn = "no", statuscolumn = "", foldcolumn = "0",
		wrap = false, cursorline = true, winfixwidth = true, winfixbuf = true, spell = false, list = false,
		fillchars = "eob: ", winbar = "%{%v:lua.require'mivn.ui.debugger'.panel_winbar()%}",
		winhighlight = "Normal:MivnDebugNormal,NormalNC:MivnDebugNormal,CursorLine:MivnDebugCursorLine,"
			.. "WinBar:MivnDebugBar,WinBarNC:MivnDebugBar,EndOfBuffer:MivnDebugNormal",
	}) do
		set_local(win, name, value)
	end
end

local function style_console(win)
	for name, value in pairs({
		number = false, relativenumber = false, signcolumn = "no", statuscolumn = "", foldcolumn = "0",
		winfixheight = true, spell = false, winbar = "%{%v:lua.require'mivn.ui.debugger'.console_winbar()%}",
		winhighlight = "WinBar:MivnDebugBar,WinBarNC:MivnDebugBar",
	}) do
		set_local(win, name, value)
	end
end

local function console_height()
	return math.max(math.floor(vim.o.lines * 0.25), 8)
end

-- dap's terminal_win_cmd: the program's console, under the code window.
function M.console_window()
	if not valid_win(state.code_win) then
		vim.cmd("belowright new")
		local buf, win = api.nvim_get_current_buf(), api.nvim_get_current_win()
		vim.cmd("wincmd p")
		return buf, win
	end
	local buf = api.nvim_create_buf(false, false)
	local win = api.nvim_open_win(buf, false, { split = "below", win = state.code_win, height = console_height() })
	style_console(win)
	state.console_win, state.console_buf = win, buf
	-- The program waits for stdin (OSC sent by python/debug/sitecustomize.py).
	api.nvim_create_autocmd("TermRequest", {
		buffer = buf,
		callback = function(event)
			local sequence = type(event.data) == "table" and event.data.sequence or event.data
			local payload = type(sequence) == "string" and sequence:match("1337;MivnStdin;([%w+/=]*)")
			if not payload then
				return
			end
			local ok, prompt = pcall(vim.base64.decode, payload)
			vim.schedule(function() M.ask_input(ok and prompt or "") end)
		end,
	})
	-- The program died before the debugger could attach (broken interpreter,
	-- syntax error…): stop waiting, the console shows why.
	api.nvim_create_autocmd("TermClose", {
		buffer = buf,
		once = true,
		callback = function()
			vim.schedule(function()
				if state.status == "starting" then
					state.status = "ended"
					unbind_all()
					pcall(dap().terminate)
					M.render()
					notify(t("failed"), vim.log.levels.ERROR)
				end
			end)
		end,
	})
	return buf, win
end

-- Shows the console again if its window was closed.
local function ensure_console()
	local session = dap().session()
	local buf = session and session.term_buf
	if not valid_buf(buf) or not valid_win(state.code_win) then
		return
	end
	state.console_buf = buf
	if valid_win(state.console_win) and api.nvim_win_get_buf(state.console_win) == buf then
		return
	end
	state.console_win = api.nvim_open_win(buf, false, { split = "below", win = state.code_win, height = console_height() })
	style_console(state.console_win)
end

local function open_layout(buf)
	if state.tab and api.nvim_tabpage_is_valid(state.tab) then
		api.nvim_set_current_tabpage(state.tab)
	else
		vim.cmd("tabnew")
		vim.bo.bufhidden = "wipe"
		state.tab = api.nvim_get_current_tabpage()
		state.code_win = api.nvim_get_current_win()
	end
	if not valid_win(state.code_win) or api.nvim_win_get_tabpage(state.code_win) ~= state.tab then
		state.code_win = nil
		for _, win in ipairs(api.nvim_tabpage_list_wins(state.tab)) do
			if win ~= state.panel_win and win ~= state.console_win and api.nvim_win_get_config(win).relative == "" then
				state.code_win = win
				break
			end
		end
		state.code_win = state.code_win or api.nvim_get_current_win()
	end
	api.nvim_set_current_win(state.code_win)
	api.nvim_win_set_buf(state.code_win, buf)
	vim.w[state.code_win].mivn_debug = true -- options.lua leaves this winbar alone
	set_local(state.code_win, "winbar", "%{%v:lua.require'mivn.debugger'.winbar()%}")
	set_local(state.code_win, "winhighlight", "WinBar:MivnDebugBar,WinBarNC:MivnDebugBar")
	open_panel()
end

-- dap's switchbuf: every stop lands in the code window.
function M.switchbuf(bufnr, line, column)
	if not valid_win(state.code_win) then
		open_layout(bufnr)
	end
	local win = state.code_win --[[@as integer]]
	if api.nvim_win_get_buf(win) ~= bufnr then
		api.nvim_win_set_buf(win, bufnr)
	end
	bind(bufnr)
	pcall(api.nvim_win_set_cursor, win, { line, math.max((column or 1) - 1, 0) })
	api.nvim_win_call(win, function()
		local top, bottom = vim.fn.line("w0"), vim.fn.line("w$")
		if line < top + 3 or line > bottom - 3 then
			vim.cmd("normal! zz")
		end
	end)
end

local function reset_run()
	state.steps, state.trail, state.frame, state.frames, state.scopes = 0, {}, nil, {}, {}
	state.raw_scopes, state.watch_nodes, state.changed, state.diff = nil, {}, {}, nil
	state.snapshots, state.last, state.exception, state.exit_code = {}, nil, nil, nil
	state.pending_diff = false
end

-- ─── Floating windows: inspector and help ───────────────────────────────
local floats = {}
local close_input -- defined with the stdin window

local function close_floats()
	local float = require("mivn.ui.float")
	for _, item in pairs(floats) do
		float.close(item.win)
	end
	floats = {}
end

local function render_inspector()
	local item = floats.inspector
	if not item or not valid_win(item.win) then
		return
	end
	local b = view.builder()
	view.tree(b, { item.root }, 0, { expanded = state.expanded, width = 78 })
	view.flush(item.buf, b)
	item.actions = b.actions
	local width = 30
	for _, line in ipairs(b.lines) do
		width = math.max(width, vim.fn.strdisplaywidth(line) + 2)
	end
	api.nvim_win_set_config(item.win, { width = math.min(width, 84), height = math.min(#b.lines, 20) })
end

-- Expands or folds a variable node, loading its children on demand.
local function toggle_node(node, after, force)
	if not node.ref or node.ref == 0 then
		return
	end
	local open = force
	if open == nil then
		open = not state.expanded[node.path]
	end
	state.expanded[node.path] = open
	local session = dap().session()
	if open and not node.children and paused() and session then
		async(function()
			load_children(session, node, 1)
			after()
		end)
		return
	end
	after()
end

local function add_watch(default)
	vim.ui.input({ prompt = t("watch") .. ": ", default = default or "" }, function(expression)
		expression = expression and vim.trim(expression)
		if not expression or expression == "" then
			return
		end
		if not vim.tbl_contains(state.watches, expression) then
			state.watches[#state.watches + 1] = expression
		end
		state.collapsed.watches = nil
		if paused() then
			M.refresh()
		else
			M.render()
		end
	end)
end

local function set_value(node, after)
	local session = dap().session()
	if not session or not paused() then
		return
	end
	if not node.parent_ref or node.scope then
		notify(t("edit_only"), vim.log.levels.WARN)
		return
	end
	vim.ui.input({ prompt = node.name .. " = ", default = node.value }, function(value)
		if not value or value == "" then
			return
		end
		session:request("setVariable", { variablesReference = node.parent_ref, name = node.name, value = value },
			function(err)
				vim.schedule(function()
					if err then
						notify(error_text(err), vim.log.levels.ERROR)
					end
					if after then after() end
					M.refresh()
				end)
			end)
	end)
end

local function copy_value(node)
	vim.fn.setreg('"', node.value or "")
	pcall(vim.fn.setreg, "+", node.value or "")
	notify(t("copied"):format(node.name))
end

local function selection_or_word()
	local mode = vim.fn.mode()
	if mode == "v" or mode == "V" or mode == "\22" then
		local lines = vim.fn.getregion(vim.fn.getpos("v"), vim.fn.getpos("."), { type = mode })
		api.nvim_feedkeys(api.nvim_replace_termcodes("<Esc>", true, false, true), "nx", false)
		return vim.trim(table.concat(lines, " "))
	end
	return vim.fn.expand("<cexpr>")
end

function M.inspect(expression)
	local session = dap().session()
	if not session or not paused() or not session.current_frame then
		notify(t("inspect") .. ": " .. t("running_short"), vim.log.levels.WARN)
		return
	end
	expression = expression or selection_or_word()
	if not expression or expression == "" then
		return
	end
	async(function()
		local err, response = request(session, "evaluate", { expression = expression, frameId = session.current_frame.id, context = "hover" })
		local root = { name = expression, path = "inspect\31" .. expression, ref = 0, watch = true }
		if err or not response then
			root.value, root.error = err and error_text(err) or "?", true
		else
			root.value, root.type, root.ref = response.result, response.type, response.variablesReference or 0
			if root.ref > 0 then
				state.expanded[root.path] = true
				load_children(session, root, 1)
			end
		end
		local float = require("mivn.ui.float")
		if floats.inspector then
			float.close(floats.inspector.win)
		end
		local buf = float.buffer("mivn-debug")
		local win = float.open(buf, {
			layout = { relative = "cursor", row = 1, col = 0, width = 40, height = 1 },
			title = "󰈈 " .. vim.fn.strcharpart(expression, 0, 40),
			footer = { { "⏎", t("open") }, { "a", t("watch") }, { "s", t("edit") }, { "q", t("close") } },
			prefix = "MivnPanel", zindex = 70,
		})
		set_local(win, "cursorline", true)
		set_local(win, "winhighlight", require("mivn.ui.float").winhighlight("MivnPanel") .. ",CursorLine:MivnDebugCursorLine")
		floats.inspector = { win = win, buf = buf, root = root, actions = {} }
		render_inspector()
		local function current()
			local item = floats.inspector
			return item and item.actions[api.nvim_win_get_cursor(0)[1]]
		end
		local function map(keys, fn)
			for _, key in ipairs(keys) do
				vim.keymap.set("n", key, fn, { buffer = buf, nowait = true, silent = true })
			end
		end
		map({ "<CR>", "l", "<Tab>", "<2-LeftMouse>" }, function()
			local action = current()
			if action and action.node then toggle_node(action.node, render_inspector) end
		end)
		map({ "h" }, function()
			local action = current()
			if action and action.node then toggle_node(action.node, render_inspector, false) end
		end)
		map({ "a" }, function()
			local action = current()
			local node = action and action.node
			float.close(win)
			add_watch(node and (node.evaluate_name or (node == root and expression)) or expression)
		end)
		map({ "s" }, function()
			local action = current()
			if action and action.node then set_value(action.node, function() float.close(win) end) end
		end)
		map({ "y" }, function()
			local action = current()
			if action and action.node then copy_value(action.node) end
		end)
		map({ "q", "<Esc>", "e", "K" }, function() float.close(win) end)
		api.nvim_create_autocmd("WinLeave", { buffer = buf, once = true, callback = function() float.close(win) end })
	end)
end

function M.help()
	local float = require("mivn.ui.float")
	if floats.help and valid_win(floats.help.win) then
		float.close(floats.help.win)
		floats.help = nil
		return
	end
	local b = view.help_lines()
	local width = 40
	for _, line in ipairs(b.lines) do
		width = math.max(width, vim.fn.strdisplaywidth(line) + 3)
	end
	local buf = float.buffer("mivn-debug")
	view.flush(buf, b)
	local height = math.min(#b.lines, vim.o.lines - 6)
	local win = float.open(buf, {
		width = math.min(width, vim.o.columns - 4), height = height,
		title = "󰃤 " .. t("help_title"), footer = { { "q", t("close") } }, zindex = 80,
	})
	floats.help = { win = win, buf = buf }
	for _, key in ipairs({ "q", "<Esc>", "?" }) do
		vim.keymap.set("n", key, function()
			float.close(win)
			floats.help = nil
		end, { buffer = buf, nowait = true, silent = true })
	end
	api.nvim_create_autocmd("WinLeave", { buffer = buf, once = true, callback = function() float.close(win) end })
end

-- ─── Program input (stdin) ─────────────────────────────────────────────

close_input = function()
	if floats.input then
		require("mivn.ui.float").close(floats.input.win)
		floats.input = nil
	end
end

local function send_input(text)
	local buf = state.console_buf
	local channel = valid_buf(buf) and vim.bo[buf].channel or 0
	if channel <= 0 then
		notify(t("input") .. ": console ?", vim.log.levels.ERROR)
		return
	end
	vim.fn.chansend(channel, text)
	state.awaiting_input = nil
	close_input()
	if valid_win(state.console_win) then
		api.nvim_win_call(state.console_win, function() vim.cmd("normal! G") end)
	end
	M.render()
end

-- Small window to answer the program's input(); opened automatically when it
-- reads stdin. Enter sends the line, Ctrl-d sends end of file, Esc hides it
-- (`t` brings it back).
function M.ask_input(prompt)
	if state.status ~= "running" and state.status ~= "starting" then
		return
	end
	state.awaiting_input = prompt or ""
	M.render()
	close_input()
	local float = require("mivn.ui.float")
	local buf = float.buffer("mivn-debug-input")
	vim.bo[buf].bufhidden = "wipe"
	local width = math.min(math.max(vim.fn.strdisplaywidth(prompt or "") + 10, 52), vim.o.columns - 8)
	local layout = float.center(width, 1)
	if valid_win(state.console_win) then
		local position = api.nvim_win_get_position(state.console_win)
		layout.row = math.max(position[1] - 4, 1)
		layout.col = position[2] + math.max(math.floor((api.nvim_win_get_width(state.console_win) - width) / 2), 0)
	end
	local title = vim.trim(prompt or "") ~= "" and vim.trim(prompt) or t("input_title")
	local win = float.open(buf, {
		layout = layout,
		title = "⌨ " .. vim.fn.strcharpart(title, 0, width - 8),
		footer = { { "⏎", t("send") }, { "^d", t("eof") }, { "Esc", t("later") } },
		border_hl = "MivnDebugInputBorder", zindex = 90,
	})
	set_local(win, "winhighlight", float.winhighlight("MivnPanel") .. ",FloatBorder:MivnDebugInputBorder")
	floats.input = { win = win, buf = buf }
	local function line()
		return api.nvim_buf_get_lines(buf, 0, 1, false)[1] or ""
	end
	local options = { buffer = buf, nowait = true, silent = true }
	vim.keymap.set({ "i", "n" }, "<CR>", function()
		vim.cmd.stopinsert()
		send_input(line() .. "\r")
	end, options)
	vim.keymap.set({ "i", "n" }, "<C-d>", function()
		vim.cmd.stopinsert()
		local text = line()
		send_input((text ~= "" and text or "") .. "\4")
	end, options)
	vim.keymap.set({ "i", "n" }, "<Esc>", function()
		vim.cmd.stopinsert()
		close_input()
		if valid_win(state.code_win) then api.nvim_set_current_win(state.code_win) end
	end, options)
	vim.keymap.set("n", "q", close_input, options)
	vim.cmd.startinsert()
end

-- ─── Session lifecycle ──────────────────────────────────────────────────
local stdin_hook = vim.fn.stdpath("config") .. "/python/debug"

local function debugpy_python()
	return vim.fn.stdpath("data") .. "/mason/packages/debugpy"
		.. (vim.fn.has("win32") == 1 and "/venv/Scripts/python.exe" or "/venv/bin/python")
end
M.debugpy_python = debugpy_python

local function debugpy_ready()
	if vim.fn.executable(debugpy_python()) == 1 then
		return true
	end
	local ok, registry = pcall(require, "mason-registry")
	if ok and registry.has_package("debugpy") then
		local package = registry.get_package("debugpy")
		if not package:is_installed() and not package:is_installing() then
			package:install()
		end
	end
	notify("debugpy: installation (Mason)… ⟳", vim.log.levels.WARN)
	return false
end

local function when_idle(fn, tries)
	tries = tries or 40
	if not dap().session() or tries <= 0 then
		return fn()
	end
	vim.defer_fn(function() when_idle(fn, tries - 1) end, 50)
end

function M.launch(file, args)
	file = vim.fn.fnamemodify(file, ":p")
	if vim.fn.filereadable(file) == 0 then
		notify(file .. " ?", vim.log.levels.ERROR)
		return
	end
	if not debugpy_ready() then
		return
	end
	state.file, state.args = file, args or state.args or {}
	if dap().session() then
		state.relaunch = true
		dap().terminate()
		return
	end
	close_floats()
	unbind_all()
	reset_run()
	local buf = vim.fn.bufadd(file)
	vim.fn.bufload(buf)
	vim.bo[buf].buflisted = true
	if vim.bo[buf].modified then
		api.nvim_buf_call(buf, function() vim.cmd("silent! write") end)
	end
	if valid_buf(state.console_buf) then
		pcall(api.nvim_buf_delete, state.console_buf, { force = true })
	end
	state.console_win, state.console_buf = nil, nil
	open_layout(buf)
	bind(buf)
	state.root = vim.fn.getcwd()
	state.status = "starting"
	M.render()
	local config = {
		type = "python", request = "launch", name = "MIVN · " .. vim.fn.fnamemodify(file, ":t"),
		program = file, args = state.args, cwd = state.root, console = "integratedTerminal",
		-- Without any breakpoint, stop on the first line so there is something to step through.
		stopOnEntry = next(require("dap.breakpoints").get()) == nil, justMyCode = true,
		-- python/debug/sitecustomize.py announces stdin reads (→ M.ask_input).
		-- …and never shows up while stepping (`i` on an input() line).
		rules = { { path = stdin_hook .. "/**", include = false }, { module = "sitecustomize", include = false } },
		env = {
			PYTHONPATH = stdin_hook .. (vim.env.PYTHONPATH and ((vim.fn.has("win32") == 1 and ";" or ":") .. vim.env.PYTHONPATH) or ""),
			PYTHONUNBUFFERED = "1",
		},
	}
	local ok, err = pcall(dap().run, config)
	if not ok then
		state.status = "ended"
		unbind_all()
		M.render()
		notify(tostring(err), vim.log.levels.ERROR)
	end
end

local function on_end(exit_code)
	state.awaiting_input = nil
	close_input()
	if exit_code ~= nil then
		state.exit_code = exit_code
	end
	if state.status == "idle" then
		return
	end
	if state.status ~= "ended" then
		state.status = "ended"
		unbind_all()
		close_floats()
	end
	if state.relaunch and not dap().session() then
		state.relaunch = false
		vim.schedule(function() M.launch(state.file, state.args) end)
		return
	end
	M.render()
end

function M.close()
	state.relaunch = false
	state.status = "idle"
	state.awaiting_input = nil
	if dap().session() then
		pcall(dap().terminate)
	end
	close_floats()
	unbind_all()
	local float = require("mivn.ui.float")
	float.wipe(state.console_buf)
	if state.tab and api.nvim_tabpage_is_valid(state.tab) then
		if #api.nvim_list_tabpages() > 1 then
			pcall(vim.cmd.tabclose, api.nvim_tabpage_get_number(state.tab))
		else
			float.close(state.panel_win, state.console_win)
			if valid_win(state.code_win) then
				vim.w[state.code_win].mivn_debug = nil
				set_local(state.code_win, "winhighlight", "")
				require("mivn.options").apply_window(state.code_win) -- the usual winbar back
			end
		end
	end
	float.wipe(state.panel_buf)
	state.tab, state.code_win, state.panel_win, state.panel_buf, state.console_win, state.console_buf = nil, nil, nil, nil, nil, nil
	reset_run()
end

-- ─── Actions (code buffer and panel keys) ───────────────────────────────
local function when_paused(fn)
	local function run(tries)
		-- nvim-dap records the stopped thread a moment after the stop event:
		-- stepping before that would open its "not stopped" menu.
		local session = dap().session()
		if paused() and not (session and session.stopped_thread_id) then
			if tries > 0 then
				vim.defer_fn(function() run(tries - 1) end, 30)
			end
			return
		end
		if paused() then
			state.status = "running"
			state.exception = nil
			fn()
			-- Only show "running" if the next stop takes a while (no flicker on steps).
			vim.defer_fn(function()
				if state.status == "running" then M.render() end
			end, 150)
		elseif state.status == "ended" then
			M.actions.restart()
		end
	end
	return function() run(40) end
end

local function from_code(fn)
	return function(...)
		if valid_win(state.code_win) and api.nvim_get_current_win() ~= state.code_win then
			api.nvim_set_current_win(state.code_win)
		end
		return fn(...)
	end
end

local function with_input(prompt, fn)
	local win = api.nvim_get_current_win()
	vim.ui.input({ prompt = prompt }, function(value)
		if value and value ~= "" and valid_win(win) then
			api.nvim_win_call(win, function() fn(value) end)
			M.render()
		end
	end)
end

M.actions = {
	continue = function()
		if paused() then
			when_paused(dap().continue)()
		elseif state.status == "ended" or state.status == "idle" then
			M.actions.restart()
		end
	end,
	next = when_paused(function() dap().step_over() end),
	into = when_paused(function() dap().step_into() end),
	out = when_paused(function() dap().step_out() end),
	cursor = function()
		if paused() and api.nvim_get_current_win() == state.code_win then
			when_paused(dap().run_to_cursor)()
		end
	end,
	pause = function()
		if state.status == "running" then dap().pause() end
	end,
	stop = function()
		if dap().session() then
			dap().terminate()
		else
			M.close()
		end
	end,
	restart = function()
		if state.file then M.launch(state.file, state.args) end
	end,
	breakpoint = from_code(function()
		dap().toggle_breakpoint()
		M.render()
	end),
	condition = from_code(function()
		with_input("Condition: ", function(value) dap().set_breakpoint(value) end)
	end),
	logpoint = from_code(function()
		with_input("Log ({var}): ", function(value) dap().set_breakpoint(nil, nil, value) end)
	end),
	inspect = function() M.inspect() end,
	watch = function()
		local default = api.nvim_get_current_win() == state.code_win and selection_or_word() or ""
		add_watch(default)
	end,
	panel = function()
		if valid_win(state.panel_win) then
			require("mivn.ui.float").close(state.panel_win)
			state.panel_win = nil
		else
			open_panel()
			M.refresh()
		end
	end,
	help = function() M.help() end,
	focus = function()
		if api.nvim_get_current_win() == state.panel_win then
			if valid_win(state.code_win) then api.nvim_set_current_win(state.code_win) end
		else
			open_panel()
			if valid_win(state.panel_win) then api.nvim_set_current_win(state.panel_win) end
		end
	end,
	console = function()
		if state.awaiting_input and state.status == "running" then
			return M.ask_input(state.awaiting_input)
		end
		ensure_console()
		if valid_win(state.console_win) then
			api.nvim_set_current_win(state.console_win)
			vim.cmd.startinsert()
		end
	end,
}

-- Panel buffer keys.
function panel_keys(buf)
	local function current()
		return state.actions[api.nvim_win_get_cursor(0)[1]]
	end
	local function map(keys, fn, desc)
		for _, key in ipairs(keys) do
			vim.keymap.set("n", key, fn, { buffer = buf, nowait = true, silent = true, desc = desc })
		end
	end
	map({ "<CR>", "l", "<2-LeftMouse>" }, function()
		local action = current()
		if not action then
			return
		end
		if action.kind == "section" then
			state.collapsed[action.id] = not state.collapsed[action.id] or nil
			M.render()
		elseif action.kind == "node" then
			toggle_node(action.node, M.render)
		elseif action.kind == "frame" then
			local session = dap().session()
			if session and paused() then
				session:_frame_set(action.frame)
			end
		elseif action.kind == "breakpoint" and valid_win(state.code_win) and valid_buf(action.buf) then
			api.nvim_win_set_buf(state.code_win, action.buf)
			pcall(api.nvim_win_set_cursor, state.code_win, { action.line, 0 })
			api.nvim_set_current_win(state.code_win)
		elseif action.kind == "add_watch" then
			add_watch()
		end
	end, "Debug: " .. t("open"))
	map({ "h" }, function()
		local action = current()
		if action and action.kind == "node" then
			toggle_node(action.node, M.render, false)
		elseif action and action.kind == "section" then
			state.collapsed[action.id] = true
			M.render()
		end
	end)
	map({ "a" }, function()
		local action = current()
		add_watch(action and action.node and action.node.evaluate_name or "")
	end, "Debug: " .. t("watch"))
	map({ "s" }, function()
		local action = current()
		if action and action.node then set_value(action.node) end
	end, "Debug: " .. t("edit"))
	map({ "y" }, function()
		local action = current()
		if action and action.node then copy_value(action.node) end
	end, "Debug: " .. t("copy"))
	map({ "d", "<Del>" }, function()
		local action = current()
		if not action then
			return
		end
		if action.watch then
			table.remove(state.watches, action.watch)
			table.remove(state.watch_nodes, action.watch)
			M.render()
		elseif action.kind == "breakpoint" and valid_buf(action.buf) then
			api.nvim_buf_call(action.buf, function()
				local cursor = api.nvim_win_get_cursor(0)
				pcall(api.nvim_win_set_cursor, 0, { action.line, 0 })
				dap().toggle_breakpoint()
				pcall(api.nvim_win_set_cursor, 0, cursor)
			end)
			M.render()
		end
	end, "Debug: " .. t("delete"))
	map({ "q", "<Tab>" }, M.actions.focus, "Debug: " .. t("focus"))
	for _, key in ipairs({ { "c", "continue" }, { "n", "next" }, { "i", "into" }, { "o", "out" }, { "p", "pause" },
		{ "x", "stop" }, { "r", "restart" }, { "u", "panel" }, { "?", "help" }, { "t", "console" } }) do
		map({ key[1] }, function() M.actions[key[2]]() end, "Debug: " .. t(key[2]))
	end
end

-- ─── Entry points ───────────────────────────────────────────────────────
-- Debug the current Python file; while stopped, continue.
function M.start()
	if paused() then
		return M.actions.continue()
	end
	if dap().session() then
		return
	end
	local file = api.nvim_buf_get_name(0)
	if vim.bo.filetype == "python" and file ~= "" and vim.fn.filereadable(file) == 1 then
		return M.launch(file, {})
	end
	M.pick()
end

function M.start_with_args()
	local file = vim.bo.filetype == "python" and api.nvim_buf_get_name(0) or state.file
	if not file or file == "" then
		return M.pick()
	end
	vim.ui.input({ prompt = "Arguments: ", default = table.concat(state.args or {}, " ") }, function(input)
		if input then
			M.launch(file, vim.split(input, "%s+", { trimempty = true }))
		end
	end)
end

-- Telescope picker of the project's Python files (fallback: vim.ui.select).
function M.pick()
	local cwd = vim.fn.getcwd()
	local telescope = require("mivn.settings").plugin_enabled("telescope") and vim.fn.executable("rg") == 1
	if not telescope then
		local files = vim.fs.find(function(name) return name:match("%.py$") end, { path = cwd, type = "file", limit = 200 })
		vim.ui.select(files, {
			prompt = "Python",
			format_item = function(path) return vim.fs.relpath(cwd, path) or path end,
		}, function(choice)
			if choice then M.launch(choice, {}) end
		end)
		return
	end
	local pickers = require("telescope.pickers")
	local finders = require("telescope.finders")
	local conf = require("telescope.config").values
	local actions = require("telescope.actions")
	local action_state = require("telescope.actions.state")
	pickers.new({}, {
		prompt_title = "󰃤 MIVN · Python debug",
		finder = finders.new_oneshot_job({ "rg", "--files", "-g", "*.py" }, {
			cwd = cwd,
			entry_maker = function(path)
				local full = vim.fs.joinpath(cwd, path)
				return { value = full, display = path, ordinal = path, filename = full }
			end,
		}),
		sorter = conf.generic_sorter({}),
		previewer = conf.file_previewer({}),
		attach_mappings = function(prompt_bufnr)
			actions.select_default:replace(function()
				local entry = action_state.get_selected_entry()
				actions.close(prompt_bufnr)
				if entry then
					vim.schedule(function() M.launch(entry.value, {}) end)
				end
			end)
			return true
		end,
	}):find()
end

function M.toggle_breakpoint()
	dap().toggle_breakpoint()
	M.render()
end

function M.conditional_breakpoint()
	with_input("Condition: ", function(value) dap().set_breakpoint(value) end)
end

function M.clear_breakpoints()
	dap().clear_breakpoints()
	M.render()
end

-- ─── Setup (called once by the plugin spec) ─────────────────────────────
local function define_signs(exception)
	local signs = {
		DapBreakpoint = { text = "●", texthl = "MivnDebugBreakpoint" },
		DapBreakpointCondition = { text = "◆", texthl = "MivnDebugBreakpointCondition" },
		DapLogPoint = { text = "◉", texthl = "MivnDebugLogPoint" },
		DapBreakpointRejected = { text = "○", texthl = "MivnDebugBreakpointRejected" },
		DapStopped = {
			text = "▶", texthl = exception and "MivnDebugError" or "MivnDebugStopped",
			linehl = exception and "MivnDebugExceptionLine" or "MivnDebugStoppedLine",
			numhl = exception and "MivnDebugError" or "MivnDebugStopped",
		},
	}
	for name, sign in pairs(signs) do
		vim.fn.sign_define(name, sign)
	end
end

function M.setup()
	local engine = dap()
	define_signs(false)
	local defaults = engine.defaults.python
	defaults.terminal_win_cmd = M.console_window
	defaults.switchbuf = M.switchbuf
	defaults.focus_terminal = false
	defaults.exception_breakpoints = { "uncaught" }

	local id = "mivn-debugger"
	local listeners = engine.listeners
	listeners.after.event_initialized[id] = function()
		if state.status == "starting" then
			state.status = "running"
		end
		ensure_console()
		M.render()
	end
	listeners.after.event_stopped[id] = function(session, body)
		local exception = body and body.reason == "exception"
		define_signs(exception)
		state.status = exception and "exception" or "paused"
		if state.diff or state.last then
			state.steps = state.steps + 1
		end
		state.pending_diff = true
		state.exception = nil
		state.awaiting_input = nil
		close_input()
		ensure_console()
		if exception and session.capabilities.supportsExceptionInfoRequest then
			async(function()
				local _, info = request(session, "exceptionInfo", { threadId = body.threadId })
				if info and state.status == "exception" then
					state.exception = {
						type = info.details and info.details.typeName or info.exceptionId,
						message = info.description or (info.details and info.details.message),
					}
					M.render()
				end
			end)
		end
		M.render()
	end
	listeners.after.event_continued[id] = function()
		if paused() then
			state.status = "running"
			vim.defer_fn(function()
				if state.status == "running" then M.render() end
			end, 150)
		end
	end
	listeners.after.scopes[id] = function(session, err, response, arguments)
		local frame = session.current_frame
		if err or not response or not frame or (arguments and arguments.frameId ~= frame.id) then
			return
		end
		state.raw_scopes = response.scopes
		M.refresh()
	end
	listeners.after.setBreakpoints[id] = function()
		vim.schedule(M.render)
	end
	listeners.after.event_exited[id] = function(_, body)
		on_end(body and body.exitCode)
	end
	listeners.after.event_terminated[id] = function()
		on_end()
	end
	listeners.on_session[id] = function(old, new)
		if old and not new then
			vim.schedule(function()
				when_idle(function() on_end() end)
			end)
		end
	end

	local group = api.nvim_create_augroup("MivnDebugger", { clear = true })
	api.nvim_create_autocmd({ "WinResized", "VimResized" }, {
		group = group,
		callback = function()
			if valid_win(state.panel_win) then M.render() end
		end,
	})
	api.nvim_create_autocmd("TabClosed", {
		group = group,
		callback = function()
			if state.tab and not api.nvim_tabpage_is_valid(state.tab) then
				state.tab = nil
				M.close()
			end
		end,
	})
	api.nvim_create_autocmd("VimLeavePre", {
		group = group,
		callback = function()
			if state.tab then pcall(M.close) end
		end,
	})
end

return M
