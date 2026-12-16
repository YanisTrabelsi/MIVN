-- Default value of every MIVN setting. user_config.lua only needs the values it
-- changes; anything missing or invalid falls back to what is here.
-- Allowed values and ranges: settings/schema.lua.
return {
	theme = {
		flavour = "mocha",
		transparent_background = true,
		transparent_floats = true,
		cursorline_style = "tint",
		colors = {
			primary = "#CBA6F7", secondary = "#A6F7B2", background = "#1E1E2E",
			text = "#CDD6F4", muted = "#6C7086", surface = "#313244",
			error = "#F38BA8", warning = "#F9E2AF", success = "#A6E3A1", info = "#89B4FA", visual = "#FAB387",
		},
	},
	-- One choice per component (see ui/style.lua).
	styles = {
		borders = "rounded", titles = "pill", statusline = "pills", tabline = "pills",
		completion = "chips", diagnostics = "tinted", telescope = "modern", which_key = "modern",
		cmdline = "bottom", terminal = "float", oil = "float", indent = "line",
	},
	dashboard = {
		language = "en",
		style = "hud",
		layout = "centered",
		show_logo = true,
		meter_colors = "theme",
		title = "MIVN your editor",
		-- Parts of the start screen (the menu always stays).
		panels = { cpu = true, memory = true, system = true, project = true, recent_files = true },
		tip = true, key_hints = true,
		animation = { enabled = true, effect = "wave", fps = 12, period_ms = 9000, width = 3 },
	},
	autosave = { enabled = true, delay_ms = 200 },
	key_history = { enabled = true, size = 16 },
	navigation = { disable_arrow_keys = true },
	editor = {
		line_numbers = true, relative_numbers = true, number_accent_every = 5, cursorline = true,
		wrap = true, scrolloff = 0, color_column = 0, show_invisibles = false,
		tab_width = 4, expand_tabs = false, system_clipboard = false, mouse = true,
		smart_case = false, search_highlight = true, split_right = false, split_below = false,
		persistent_undo = false, spell = false, spell_language = "en", inlay_hints = false,
		smooth_scroll = false, animated_scroll = true, timeout_ms = 1000, update_time_ms = 4000,
		highlight_yank = true, restore_cursor = true, trim_whitespace = false, incremental_selection = true,
	},
	diagnostics = {
		virtual_text = true, virtual_lines = false, underline = true, update_in_insert = false,
		severity_sort = false, min_severity = "hint", signs = true,
	},
	statusline = { file_name = "name", show_position = true },
	-- Motion outside the dashboard (which has its own `dashboard.animation`).
	animations = {
		enabled = true, window_open = "grow", duration_ms = 180, fps = 60,
		title_shimmer = true, panel_comet = true, mode_transition = true, jump_flash = true, lsp_spinner = true,
		text_decode = true, scanline = true, window_close = true, focus_sweep = true, typing_glow = true,
		search_pulse = true, save_scan = true, clock_blink = true,
		-- Plugin windows (ui/visuals/plugins.lua).
		plugin_toggleterm = true, plugin_oil = true, plugin_which_key = true, plugin_telescope = true,
		plugin_noice = true, plugin_lazy = true, plugin_hlchunk = true,
	},
	-- Visual elements, each on its own switch (settings → Interface / Effects).
	visuals = {
		statusline = true, status_mode = true, status_file = true, git_branch = true, status_diagnostics = true, file_type = true,
		status_segments = true, mode_icons = true, path_tones = true, git_diff = true, lsp_servers = true, macro_indicator = true,
		search_count = true, selection_count = true, clock = true, scroll_gauge = true,
		tabline = true, tab_icons = true, tab_counter = true,
		winbar_path = true, winbar_diagnostics = true,
		git_signs = true, number_gradient = true, number_pill = true, number_rule = true, fold_icons = true, winbar = true, scrollbar = true,
		indent_guides = true, block_frame = true,
		mode_colors = true, dim_inactive = true, cursorline_active_only = true, cursor_word = true,
		yank_fade = true, selection_hint = true, color_preview = true, trailing_whitespace = false,
		panel_frames = true, title_brand = true, key_pills = true, menu_icons = true,
	},
	languages = {
		assembly = true, c = true, cpp = true, python = true, bash = true, lua = true,
		javascript = true, typescript = true, html = true, css = true,
	},
	-- uninstall_disabled: a server whose languages are all off is removed from
	-- Mason (and reinstalled when one is turned back on).
	language_servers = { uninstall_disabled = false },
	-- python_long_lines: lines over Flake8's limit wrapped on save (mivn/long_lines.lua).
	formatting = { python_long_lines = false },
	-- uninstall_disabled: the files of a plugin turned off are deleted after startup
	-- (lazy.nvim reinstalls it at the next start once it is turned back on).
	plugin_install = { uninstall_disabled = false },
	updates = { check = true, interval_hours = 24 },
	plugins = {
		catppuccin = true, dashboard = true, which_key = true, noice = true,
		telescope = true, oil = true, toggleterm = true, treesitter = true,
		autopairs = true, conform = true, lint = true, lsp = true,
		completion = true, luasnip = true, friendly_snippets = true,
		auto_session = true, undotree = true, hlchunk = true, render_markdown = true, python_debug = true,
		flash = true, harpoon = true,
	},
	-- Free-form, per plugin: read by each spec in lua/plugins/.
	plugin_options = {},
}
