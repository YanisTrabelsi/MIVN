-- Selection hint (visuals.selection_hint): in Visual mode, a small pill at the end
-- of the cursor line says how much is selected ("12 lines", "34 chars", "5×8").
local M = {}

local api = vim.api
local ns = api.nvim_create_namespace("mivn_selection_hint")
local marked

local function clear()
	if marked and api.nvim_buf_is_valid(marked) then
		api.nvim_buf_clear_namespace(marked, ns, 0, -1)
	end
	marked = nil
end

local function draw()
	clear()
	local mode = api.nvim_get_mode().mode:sub(1, 1)
	if (mode ~= "v" and mode ~= "V" and mode ~= "\22") or not require("mivn.settings").current().visuals.selection_hint then
		return
	end
	local first, last = vim.fn.line("v"), vim.fn.line(".")
	local lines = math.abs(last - first) + 1
	local text
	if mode == "\22" then
		text = lines .. "×" .. (math.abs(vim.fn.virtcol(".") - vim.fn.virtcol("v")) + 1)
	elseif mode == "v" and lines == 1 then
		text = (math.abs(vim.fn.col(".") - vim.fn.col("v")) + 1) .. " chars"
	else
		text = lines .. " lines"
	end
	local buf = api.nvim_get_current_buf()
	api.nvim_buf_set_extmark(buf, ns, last - 1, 0, {
		virt_text = { { " ", "None" }, { "\u{e0b6}", "MivnSelectionHintCap" }, { "\u{f0168} " .. text, "MivnSelectionHint" }, { "\u{e0b4}", "MivnSelectionHintCap" } },
		virt_text_pos = "eol",
		priority = 300,
	})
	marked = buf
end

function M.setup(group)
	api.nvim_create_autocmd({ "ModeChanged", "CursorMoved" }, { group = group, callback = draw })
	api.nvim_create_autocmd("BufLeave", { group = group, callback = clear })
end

return M
