-- Editor options, filetypes and diagnostics. Colors are set in theme.lua, not here.
-- Values under `editor` and `diagnostics` in user_config.lua are applied by apply(),
-- at startup and again whenever the settings are saved.
local M = {}

local applied_tabs -- tab_width + expand_tabs last applied (see M.apply)
local statusline = "%!v:lua.require('mivn.ui.statusline').render()"
local statuscolumn = "%!v:lua.require('mivn.ui.statuscolumn').render()"

local severities = { hint = vim.diagnostic.severity.HINT, info = vim.diagnostic.severity.INFO,
	warn = vim.diagnostic.severity.WARN, error = vim.diagnostic.severity.ERROR }

-- Window-local options from `editor`, for file windows. They are also set
-- globally, so new windows start with them.
local function window_options(config)
	local editor = config.editor
	return {
		number = editor.line_numbers,
		relativenumber = editor.line_numbers and editor.relative_numbers, -- no numbers at all when off
		cursorline = editor.cursorline,
		wrap = editor.wrap,
		colorcolumn = editor.color_column > 0 and tostring(editor.color_column) or "",
		-- Room for diagnostic signs (drawn by ui/statuscolumn.lua); without them, a
		-- column only when something else has a sign (breakpoints).
		signcolumn = config.diagnostics.signs and "yes:1" or "auto:1",
		list = editor.show_invisibles,
		spell = editor.spell,
		smoothscroll = editor.smooth_scroll,
		statuscolumn = statuscolumn,
		statusline = statusline,
	}
end

-- Options of a window, by what it shows. A window keeps its options when its buffer
-- changes, so a file opened where the dashboard or a terminal was gets its look back.
--   file      every `editor` option
--   terminal  no numbers, guides or spelling
--   other     (help, Oil, quickfix…) numbers, but no guides or spelling
--   drawn     (floating windows, dashboard) no guides or spelling; the rest is
--             the window's own look
local plain = { colorcolumn = "", list = false, spell = false, signcolumn = "no", winbar = "" }

local function options_for(win)
	local buf = vim.api.nvim_win_get_buf(win)
	if vim.api.nvim_win_get_config(win).relative ~= "" or vim.bo[buf].filetype == "dashboard" then
		return plain
	end
	local config = require("mivn.settings").current()
	local editor = config.editor
	local buftype = vim.bo[buf].buftype
	if buftype == "" then
		-- winbar is set per file window only: never globally, or floats would get it.
		-- The debugger's code window keeps its own key bar (vim.w.mivn_debug).
		return vim.tbl_extend("force", window_options(config), {
			winbar = vim.w[win].mivn_debug and vim.wo[win].winbar
				or config.visuals.winbar and require("mivn.ui.winbar").expression or "",
			cursorline = editor.cursorline and (not config.visuals.cursorline_active_only or win == vim.api.nvim_get_current_win()),
		})
	end
	local terminal = buftype == "terminal"
	return vim.tbl_extend("force", plain, {
		number = not terminal and editor.line_numbers,
		relativenumber = not terminal and editor.line_numbers and editor.relative_numbers,
		statuscolumn = terminal and "" or statuscolumn,
		statusline = statusline,
	})
end

function M.apply_window(win)
	if not vim.api.nvim_win_is_valid(win) then
		return
	end
	for name, value in pairs(options_for(win)) do
		if vim.wo[win][name] ~= value then
			vim.wo[win][name] = value
		end
	end
end

function M.apply()
	local config = require("mivn.settings").current()
	local editor, diagnostics = config.editor, config.diagnostics

	vim.o.laststatus = config.visuals.statusline and 3 or 0 -- one global status line, or none
	vim.o.showtabline = config.visuals.tabline and 1 or 0 -- tab bar: only with several tabs
	vim.o.scrolloff = editor.scrolloff
	vim.o.clipboard = editor.system_clipboard and "unnamedplus" or ""
	vim.o.mouse = editor.mouse and "nvi" or ""
	vim.o.ignorecase = editor.smart_case
	vim.o.smartcase = editor.smart_case
	vim.o.hlsearch = editor.search_highlight
	vim.o.splitright = editor.split_right
	vim.o.splitbelow = editor.split_below
	vim.o.undofile = editor.persistent_undo -- history kept in stdpath("data")/undodir
	vim.o.spelllang = editor.spell_language
	vim.o.timeoutlen = editor.timeout_ms
	vim.o.updatetime = editor.update_time_ms
	vim.o.listchars = "tab:→ ,trail:·,nbsp:␣,extends:›,precedes:‹"
	vim.opt.fillchars = config.visuals.fold_icons
		and { eob = " ", fold = " ", foldopen = "\u{f0d7}", foldclose = "\u{f0da}", foldsep = " ", diff = "╱" }
		or { eob = " " }
	-- Global defaults for new buffers. The current buffer too, but only when these
	-- settings change: any other save must not undo a filetype's own indent
	-- (a Makefile's tabs, an ftplugin, .editorconfig).
	local tabs = editor.tab_width .. (editor.expand_tabs and "s" or "t")
	for _, scope in ipairs(tabs ~= applied_tabs and { vim.go, vim.bo } or { vim.go }) do
		scope.tabstop = editor.tab_width
		scope.shiftwidth = editor.tab_width
		scope.expandtab = editor.expand_tabs
	end
	applied_tabs = tabs
	if not editor.search_highlight then
		vim.cmd.nohlsearch()
	end
	-- New windows inherit the global values.
	for name, value in pairs(window_options(config)) do
		vim.go[name] = value
	end
	for _, win in ipairs(vim.api.nvim_list_wins()) do
		M.apply_window(win)
	end
	-- Requiring vim.lsp costs startup time: before it is loaded, wait for the first
	-- server to attach.
	if package.loaded["vim.lsp"] then
		pcall(vim.lsp.inlay_hint.enable, editor.inlay_hints)
	elseif editor.inlay_hints then
		vim.api.nvim_create_autocmd("LspAttach", {
			group = vim.api.nvim_create_augroup("MivnInlayHints", { clear = true }),
			once = true,
			callback = function()
				pcall(vim.lsp.inlay_hint.enable, require("mivn.settings").current().editor.inlay_hints)
			end,
		})
	end

	local minimum = { min = severities[diagnostics.min_severity] }
	local icons = { "\u{f057}", "\u{f071}", "\u{f05a}", "\u{f0eb}" } -- error, warn, info, hint
	local prefix = "●" ---@type string|fun(diagnostic: vim.Diagnostic): string
	if config.styles.diagnostics == "icons" then
		prefix = function(diagnostic) return icons[diagnostic.severity] .. " " end
	end
	vim.diagnostic.config({
		-- Lines under the code replace the end-of-line message, never both.
		virtual_text = diagnostics.virtual_text and not diagnostics.virtual_lines and { spacing = 2, prefix = prefix, severity = minimum } or false,
		virtual_lines = diagnostics.virtual_lines and { severity = minimum } or false,
		signs = diagnostics.signs and { text = icons } or false,
		float = { border = require("mivn.ui.style").border(), source = "if_many", header = "", prefix = "" },
		underline = diagnostics.underline and { severity = minimum } or false,
		update_in_insert = diagnostics.update_in_insert,
		severity_sort = diagnostics.severity_sort,
	})
end

function M.setup()
	vim.filetype.add({
		extension = { asm = "asm", s = "asm" },
		pattern = { [".*%.S"] = "asm" },
	})

	-- No remote plugins: skip the provider probes (the Python one alone costs ~85 ms
	-- the first time a Python file is opened).
	for _, provider in ipairs({ "python3", "node", "perl", "ruby" }) do
		vim.g["loaded_" .. provider .. "_provider"] = 0
	end

	vim.opt.termguicolors = true
	vim.opt.cmdheight = 0
	vim.opt.showmode = false -- the status line shows the mode
	local undodir = vim.fn.stdpath("data") .. "/undodir"
	vim.fn.mkdir(undodir, "p")
	vim.o.undodir = undodir
	vim.o.undolevels = 10000
	-- Block modes hide the terminal cursor; autocmds/cursor.lua draws a themed one instead.
	vim.opt.guicursor = "n-v-ve-o:block-MivnCursorHidden,c:block,i:ver25,r:hor20"

	M.apply()
	local group = vim.api.nvim_create_augroup("MivnOptions", { clear = true })
	vim.api.nvim_create_autocmd("User", { group = group, pattern = "MivnSettingsReloaded", callback = M.apply })
	-- Scheduled: plugins (dashboard, terminals) set their window options on these events too.
	vim.api.nvim_create_autocmd({ "BufEnter", "WinEnter" }, {
		group = group,
		callback = function()
			local win = vim.api.nvim_get_current_win()
			vim.schedule(function() M.apply_window(win) end)
		end,
	})
	-- Some plugins (Oil) set the buffer type only after BufEnter, just before the
	-- filetype: look at their windows again then, or they keep the file look.
	vim.api.nvim_create_autocmd("FileType", {
		group = group,
		callback = function(event)
			vim.schedule(function()
				if vim.api.nvim_buf_is_valid(event.buf) then
					for _, win in ipairs(vim.fn.win_findbuf(event.buf)) do
						M.apply_window(win)
					end
				end
			end)
		end,
	})
end

return M
