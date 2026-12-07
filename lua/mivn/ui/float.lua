-- Building blocks shared by every MIVN floating window (settings panel, leaderboard,
-- dialogs, debug legend, update prompt) and by plugin footers (Oil, ToggleTerm):
-- one border, one title pill, one footer style, one set of colors.
local M = {}

-- Colors of a MIVN window (groups from theme.lua). `prefix` picks the family,
-- e.g. "MivnPanel" or "MivnLeaderboard".
function M.winhighlight(prefix)
	prefix = prefix or "MivnPanel"
	return ("NormalFloat:%sNormal,FloatBorder:%sBorder,FloatTitle:%sTitle,FloatFooter:%sBorder"):format(prefix, prefix, prefix, prefix)
end

-- Footer key hints: { { "j/k", "move" }, { "q", "close" } } → title/footer chunks.
-- With `max_width`, hints that would not fit are dropped.
function M.hints(items, max_width, prefix)
	prefix = prefix or "MivnPanel"
	local chunks, used = {}, 2
	for _, item in ipairs(items) do
		local cost = vim.fn.strdisplaywidth(item[1]) + vim.fn.strdisplaywidth(item[2]) + 3
		if max_width and used + cost > max_width - 2 then
			break
		end
		used = used + cost
		vim.list_extend(chunks, { { " " .. item[1] .. " ", prefix .. "Key" }, { item[2] .. " ", prefix .. "Muted" } })
	end
	return chunks
end

-- Position of a `width` × `height` window centered in the editor.
function M.center(width, height)
	local lines = vim.o.lines - vim.o.cmdheight - 1
	return {
		relative = "editor",
		width = width,
		height = height,
		row = math.max(math.floor((lines - height) / 2) - 1, 0),
		col = math.max(math.floor((vim.o.columns - width) / 2), 0),
	}
end

-- A scratch buffer for a MIVN window.
function M.buffer(filetype)
	local buf = vim.api.nvim_create_buf(false, true)
	vim.bo[buf].bufhidden = "wipe"
	if filetype then
		vim.bo[buf].filetype = filetype
	end
	return buf
end

-- Opens `buf` in a MIVN window.
--   layout     relative/row/col/width/height (default: centered, see `width`/`height`)
--   title      text shown in the title pill
--   footer     key hints, as for M.hints()
--   enter      focus the window (default true)
--   prefix     color family (default "MivnPanel")
--   border_hl  border color group (default <prefix>Border)
--   any other nvim_open_win option (zindex, focusable…)
function M.open(buf, opts)
	opts = vim.deepcopy(opts or {})
	local prefix = opts.prefix or "MivnPanel"
	local layout = opts.layout or M.center(opts.width or 60, opts.height or 10)
	local config = vim.tbl_extend("force", layout, {
		style = "minimal",
		border = require("mivn.ui.style").border(),
		zindex = opts.zindex or 50,
		focusable = opts.focusable,
	})
	if opts.title then
		config.title = { { " " .. vim.trim(opts.title) .. " ", prefix .. "Title" } }
		config.title_pos = "center"
	end
	if opts.footer then
		config.footer = M.hints(opts.footer, layout.width, prefix)
		config.footer_pos = "center"
	end
	local win = vim.api.nvim_open_win(buf, opts.enter ~= false, config)
	local highlight = M.winhighlight(prefix)
	if opts.border_hl then
		highlight = highlight:gsub("FloatBorder:[%w]+", "FloatBorder:" .. opts.border_hl)
	end
	vim.wo[win].winhighlight = highlight
	vim.wo[win].wrap = false
	vim.wo[win].cursorline = false
	return win
end

-- Closes windows that may already be gone.
function M.close(...)
	for index = 1, select("#", ...) do
		local win = select(index, ...)
		if win and vim.api.nvim_win_is_valid(win) then
			pcall(vim.api.nvim_win_close, win, true)
		end
	end
end

-- Deletes buffers that may already be gone.
function M.wipe(...)
	for index = 1, select("#", ...) do
		local buf = select(index, ...)
		if buf and vim.api.nvim_buf_is_valid(buf) then
			pcall(vim.api.nvim_buf_delete, buf, { force = true })
		end
	end
end

return M
