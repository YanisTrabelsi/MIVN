-- Telescope, MIVN style: a filled search bar on top, results growing beneath it,
-- preview on the right; pill titles, quiet borders, file names before folders.
-- Colors: Telescope* groups in theme.lua. Options: plugin_options.telescope.
local settings = require("mivn.settings")

return {
	"nvim-telescope/telescope.nvim",
	enabled = settings.plugin_enabled("telescope"),
	cmd = "Telescope",
	dependencies = { "nvim-lua/plenary.nvim", "nvim-tree/nvim-web-devicons" },
	config = function()
		local telescope = require("telescope")
		local actions = require("telescope.actions")
		local options = settings.plugin_options("telescope")
		local has_rg = vim.fn.executable("rg") == 1
		local show_hidden = options.show_hidden ~= false

		-- rg arguments, with --hidden only when hidden files are shown.
		local function rg(...)
			local args = { "rg", ... }
			if show_hidden then
				table.insert(args, 2, "--hidden")
			end
			return vim.list_extend(args, { "--glob", "!.git/" })
		end

		local insert_keys = {
			["<C-j>"] = actions.move_selection_next,
			["<C-k>"] = actions.move_selection_previous,
			["<C-d>"] = actions.preview_scrolling_down,
			["<C-u>"] = actions.preview_scrolling_up,
			["<Tab>"] = actions.toggle_selection + actions.move_selection_worse,
			["<S-Tab>"] = actions.toggle_selection + actions.move_selection_better,
			["<C-q>"] = actions.smart_send_to_qflist + actions.open_qflist,
			["<C-s>"] = actions.select_horizontal,
			["<C-v>"] = actions.select_vertical,
			["<C-t>"] = actions.select_tab,
		}
		if options.close_on_esc ~= false then
			insert_keys["<Esc>"] = actions.close -- one Esc closes; no detour through Normal mode
		end

		local defaults = {
			prompt_prefix = "    ",
			selection_caret = "▌  ",
			entry_prefix = "   ",
			multi_icon = "• ",
			sorting_strategy = options.sorting_strategy or "ascending",
			layout_strategy = options.layout_strategy or "horizontal",
			layout_config = {
				horizontal = {
					prompt_position = options.prompt_position or "top",
					preview_width = options.preview_width or 0.55,
					results_width = options.results_width or 0.45,
				},
				vertical = { prompt_position = options.prompt_position or "top", mirror = true },
				width = options.width or 0.88,
				height = options.height or 0.82,
				preview_cutoff = options.preview_cutoff or 120,
			},
			borderchars = options.borderchars or require("mivn.ui.style").borderchars(),
			winblend = options.winblend or 0,
			color_devicons = options.color_devicons ~= false,
			path_display = options.path_display or { "filename_first" },
			results_title = false,
			dynamic_preview_title = true,
			mappings = { i = insert_keys, n = { ["q"] = actions.close } },
			file_ignore_patterns = { "%.git/", "node_modules/", "__pycache__/", "%.DS_Store" },
		}
		if has_rg then
			defaults.vimgrep_arguments = rg("--color=never", "--no-heading", "--with-filename", "--line-number", "--column", "--smart-case")
		end
		defaults = vim.tbl_deep_extend("force", defaults, options.defaults or {})

		-- Every picker gets a "MIVN · …" title, like the other MIVN panels.
		local function titled(title, icon, extra)
			return vim.tbl_extend("force", { prompt_title = "MIVN · " .. icon .. "  " .. title }, extra or {})
		end
		local pickers = {
			find_files = titled("Files", "\u{f15b}", has_rg and {
				find_command = rg("--files", "--color=never"),
			} or { hidden = show_hidden }),
			oldfiles = titled("Recent", "\u{f1da}", { cwd_only = false }),
			live_grep = titled("Search", "\u{f002}"),
			grep_string = titled("Word", "\u{f031}"),
			buffers = titled("Buffers", "\u{f0c5}", { sort_mru = true, ignore_current_buffer = true }),
			help_tags = titled("Help", "\u{f059}"),
			git_files = titled("Git files", "\u{e702}"),
			git_status = titled("Git status", "\u{e725}"),
			git_commits = titled("Commits", "\u{f417}"),
			keymaps = titled("Keymaps", "\u{f11c}"),
			commands = titled("Commands", "\u{f120}"),
			diagnostics = titled("Diagnostics", "\u{f188}"),
			lsp_references = titled("References", "\u{f0c1}"),
			lsp_document_symbols = titled("Symbols", "\u{f02b}"),
			current_buffer_fuzzy_find = titled("In file", "\u{f0f6}"),
			resume = titled("Resume", "\u{f04b}"),
		}

		-- styles.telescope: layout of every picker.
		local function layout()
			local style = require("mivn.ui.style")
			local name, border = style.get("telescope"), style.borderchars()
			local result = {
				borderchars = options.borderchars or border,
				layout_strategy = options.layout_strategy or "horizontal",
				layout_config = defaults.layout_config,
			}
			if name == "dropdown" then
				result.layout_strategy = "center"
				result.layout_config = { center = { width = 0.62, height = 0.45, preview_cutoff = 1, prompt_position = "top", anchor = "N" } }
				result.borderchars = options.borderchars or { prompt = border, results = border, preview = border }
			elseif name == "ivy" then
				result.layout_strategy = "bottom_pane"
				result.layout_config = { bottom_pane = { height = 0.42, prompt_position = "top", preview_width = 0.55 } }
				local top = { border[1], " ", " ", " ", border[1], border[1], " ", " " }
				result.borderchars = options.borderchars or { prompt = top, results = { " ", " ", " ", " ", " ", " ", " ", " " }, preview = { border[1], " ", " ", border[2], border[1], border[1], " ", border[2] } }
			elseif name == "vertical" then
				result.layout_strategy = "vertical"
				result.layout_config = vim.tbl_extend("force", defaults.layout_config, { width = 0.7, height = 0.9, preview_cutoff = 1 })
			end
			return result
		end

		local function apply()
			local setup = { defaults = vim.tbl_extend("force", defaults, layout()), pickers = pickers, extensions = options.extensions or {} }
			setup = vim.tbl_deep_extend("force", setup, options.setup or {})
			telescope.setup(setup)
		end
		apply()
		vim.api.nvim_create_autocmd("User", {
			group = vim.api.nvim_create_augroup("MivnTelescopeStyle", { clear = true }),
			pattern = "MivnSettingsReloaded",
			callback = apply,
		})
	end,
}
