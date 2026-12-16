-- Color preview (visuals.color_preview): every #RRGGBB in the visible part of the
-- current window is drawn on its own color, with readable text on top.
local M = {}

local api = vim.api
local ns = api.nvim_create_namespace("mivn_color_preview")
local groups = {} -- hex → highlight group, created once per color scheme
local pending = false

local function luminance(hex)
	hex = hex:gsub("^#", "")
	local r, g, b = tonumber(hex:sub(1, 2), 16), tonumber(hex:sub(3, 4), 16), tonumber(hex:sub(5, 6), 16)
	return (0.299 * r + 0.587 * g + 0.114 * b) / 255
end

local function group_for(hex)
	hex = hex:upper()
	local name = groups[hex]
	if not name then
		-- Text in the theme's darkest or brightest color (background or text),
		-- whichever reads on this color, for dark and light themes alike.
		local colors = require("mivn.settings").current().theme.colors
		local dark, bright = colors.background, colors.text
		if luminance(dark) > luminance(bright) then
			dark, bright = bright, dark
		end
		name = "MivnColor" .. hex
		api.nvim_set_hl(0, name, { bg = "#" .. hex, fg = luminance(hex) > 0.55 and dark or bright })
		groups[hex] = name
	end
	return name
end

local function draw()
	pending = false
	local win = api.nvim_get_current_win()
	local buf = api.nvim_win_get_buf(win)
	api.nvim_buf_clear_namespace(buf, ns, 0, -1)
	if not require("mivn.settings").current().visuals.color_preview or vim.bo[buf].buftype ~= ""
		or api.nvim_win_get_config(win).relative ~= "" then
		return
	end
	local top, bottom = vim.fn.line("w0", win), vim.fn.line("w$", win)
	local lines = api.nvim_buf_get_lines(buf, top - 1, bottom, false)
	for index, line in ipairs(lines) do
		if #line < 2000 then
			local from = 1
			while true do
				local first, last, hex = line:find("#(%x%x%x%x%x%x)", from)
				if not first then
					break
				end
				if not line:sub(last + 1, last + 1):match("[%w_]") then
					api.nvim_buf_set_extmark(buf, ns, top - 2 + index, first - 1, { end_col = last, hl_group = group_for(hex), priority = 150 })
				end
				from = last + 1
			end
		end
	end
end

function M.update()
	if not pending then
		pending = true
		vim.schedule(draw)
	end
end

function M.setup(group)
	api.nvim_create_autocmd({ "BufWinEnter", "WinEnter", "WinScrolled", "TextChanged", "TextChangedI", "InsertLeave" },
		{ group = group, callback = M.update })
	api.nvim_create_autocmd("ColorScheme", { group = group, callback = function() groups = {} M.update() end })
	-- Settings saved: theme colors may have changed, and turned off it must leave
	-- every buffer, not only the current one.
	api.nvim_create_autocmd("User", { group = group, pattern = "MivnSettingsReloaded", callback = function()
		groups = {}
		if not require("mivn.settings").current().visuals.color_preview then
			for _, buf in ipairs(api.nvim_list_bufs()) do
				if api.nvim_buf_is_loaded(buf) then
					api.nvim_buf_clear_namespace(buf, ns, 0, -1)
				end
			end
		end
		M.update()
	end })
end

return M
