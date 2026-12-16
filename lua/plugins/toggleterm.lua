-- ToggleTerm, MIVN style: floating terminal with a green pill title, quiet frame,
-- transparent but blend-free (winblend 0), so the code behind stays hidden
-- and key hints in the footer. Terminal colors come from the MIVN palette (theme.lua).
-- Options: plugin_options.toggleterm.
local settings = require("mivn.settings")

local function hints()
	return require("mivn.ui.float").hints({ { "C-Space", "scroll" }, { "i", "type" }, { "<Space>ot", "hide" }, { "C-d", "close" } })
end

return {
	"akinsho/toggleterm.nvim",
	enabled = settings.plugin_enabled("toggleterm"),
	keys = { { "<leader>ot", desc = "Toggle terminal" } },
	cmd = { "ToggleTerm", "TermExec" },
	config = function()
		local options = settings.plugin_options("toggleterm")

		local setup = {
			open_mapping = options.open_mapping or [[<leader>ot]],
			insert_mappings = options.insert_mappings == true,
			-- <Space>ot also hides the terminal from inside it (each space typed then
			-- waits briefly for "ot"); false = only after C-Space.
			terminal_mappings = options.terminal_mappings ~= false,
			direction = options.direction or require("mivn.ui.style").get("terminal"),
			size = function(term)
				if term.direction == "horizontal" then
					return math.floor(vim.o.lines * 0.32)
				elseif term.direction == "vertical" then
					return math.floor(vim.o.columns * 0.42)
				end
			end,
			shade_terminals = options.shade_terminals == true,
			shell = options.shell or vim.o.shell,
			float_opts = {
				border = options.border or require("mivn.ui.style").border(),
				winblend = options.winblend or 0,
				width = function() return math.floor(vim.o.columns * 0.86) end,
				height = function() return math.floor(vim.o.lines * 0.78) end,
				title_pos = "center",
			},
			highlights = {
				NormalFloat = { link = "ToggleTermNormalFloat" },
				FloatBorder = { link = "ToggleTermFloatBorder" },
			},
			on_open = function(term)
				local win = term.window
				vim.wo[win].number = false
				vim.wo[win].relativenumber = false
				vim.wo[win].statuscolumn = ""
				vim.wo[win].signcolumn = "no"
				if vim.api.nvim_win_get_config(win).relative ~= "" then
					local name = term.display_name or ("Terminal " .. term.id)
					pcall(vim.api.nvim_win_set_config, win, {
						border = options.border or require("mivn.ui.style").border(),
						title = { { " MIVN · " .. name .. " ", "ToggleTermTitle" } }, title_pos = "center",
						footer = hints(), footer_pos = "center",
					})
					vim.wo[win].winhighlight = "Normal:ToggleTermNormalFloat,NormalFloat:ToggleTermNormalFloat,FloatBorder:ToggleTermFloatBorder"
					-- Opening motion now, before the first redraw (ui/visuals/plugins.lua).
					require("mivn.ui.visuals.plugins").attach(win, "toggleterm")
				end
			end,
		}
		setup = vim.tbl_deep_extend("force", setup, options.setup or {})
		require("toggleterm").setup(setup)
		if type(setup.open_mapping) == "string" then
			-- Opens in the current styles.terminal layout (float, horizontal, vertical, tab).
			vim.keymap.set("n", setup.open_mapping, function()
				local direction = options.direction or require("mivn.ui.style").get("terminal")
				local term = require("toggleterm.terminal").get_or_create_term(1)
				if not term:is_open() and term.direction ~= direction then
					term:change_direction(direction)
				end
				term:toggle()
			end, { desc = "Toggle terminal", silent = true })
		end
	end,
}
