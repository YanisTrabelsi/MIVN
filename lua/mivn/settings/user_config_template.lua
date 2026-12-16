--  ╭──────────────────────────────────────────────────────────────────────╮
--  │                          MIVN · Settings                             │
--  │                                                                      │
--  │  Change a value, then save (:w). Most changes apply immediately.     │
--  │  Values marked  ⟳  need a Neovim restart.                            │
--  │                                                                      │
--  │  1. Appearance        theme and colors                               │
--  │  2. Dashboard         start screen                                   │
--  │  3. Editing           editor, auto-save, diagnostics, keys           │
--  │  4. Languages         language servers, updates                      │
--  │  5. Plugins      ⟳    turn features on / off                         │
--  │  6. Plugin options ⟳  fine-tune each plugin (advanced)               │
--  │                                                                      │
--  │  Wrong value? MIVN keeps the last valid settings and tells you.      │
--  │  Text goes "in quotes", true / false without, lists in { }.          │
--  ╰──────────────────────────────────────────────────────────────────────╯
return {

	-- ─── 1. Appearance ──────────────────────────────────────────────────────

	theme = {
		flavour = "mocha",              -- "mocha" · "macchiato" · "frappe" · "latte"
		transparent_background = true,  -- false = solid editor background
		transparent_floats = true,      -- false = solid popup windows
		cursorline_style = "tint",      -- "tint" (soft background) · "underline"

		-- Colors as "#RRGGBB". Each role is used everywhere in MIVN.
		colors = {
			primary    = "#CBA6F7", -- borders, titles, title glow
			secondary  = "#A6F7B2", -- cursor, keys, active items
			background = "#1E1E2E", -- used when transparency is off
			text       = "#CDD6F4", -- normal text
			muted      = "#6C7086", -- hints, secondary labels
			surface    = "#313244", -- solid popup background
			error      = "#F38BA8",
			warning    = "#F9E2AF",
			success    = "#A6E3A1",
			info       = "#89B4FA",
			visual     = "#FAB387", -- Visual mode in the status line
		},
	},

	-- Look of each part of MIVN. The dashboard style is set in its own section.
	styles = {
		borders     = "rounded",  -- every window: "rounded" · "single" · "double" · "bold" · "solid" · "brackets" (corners only, HUD)
		titles      = "pill",     -- window titles: "pill" (colored chip) · "text"
		statusline  = "pills",    -- "pills" · "powerline" · "blocks" · "minimal"
		tabline     = "pills",    -- "pills" · "powerline" · "blocks" · "minimal"
		completion  = "chips",    -- kind shown as: "chips" (fn, var…) · "icons" · "plain"
		diagnostics = "tinted",   -- inline errors: "tinted" · "plain" · "icons"
		telescope   = "modern",   -- "modern" · "dropdown" · "ivy" (bottom) · "vertical"
		which_key   = "modern",   -- "modern" · "classic" · "helix"   (restart)
		cmdline     = "bottom",   -- command line: "bottom" · "center" · "top" · "classic"   (restart)
		terminal    = "float",    -- <Space>ot: "float" · "horizontal" · "vertical" · "tab"
		oil         = "float",    -- <Space>of: "float" · "sidebar" · "fullscreen"
		indent      = "line",     -- indent guides: "line" · "thin" · "dashed" · "dotted"   (restart)
	},

	-- ─── 2. Dashboard ───────────────────────────────────────────────────────

	dashboard = {
		title = "MIVN your editor",
		language = "en",       -- "en" · "fr"   (dashboard and leaderboard)
		style = "hud",         -- "hud" (btop-like panels) · "minimal" (menu and recent files)
		layout = "centered",   -- "centered" · "top" · "compact"
		show_logo = true,
		meter_colors = "theme", -- "theme" (palette gradient, calm) · "heat" (green → red with the load)
		-- Parts of the start screen (the menu always stays; cpu / memory / system /
		-- project exist in the "hud" style only).
		panels = {
			cpu = true,
			memory = true,
			system = true,          -- os, host, uptime, plugins, startup time
			project = true,         -- folder, git branch and status, last commit
			recent_files = true,    -- keys 1-7
		},
		tip = true,             -- random tip under the panels
		key_hints = true,       -- j k · ⏎ · 1-7 · q reminder at the bottom

		-- Opening from the center, logo color wave, title glow, light sweep, gliding meters.
		animation = {
			enabled = true,
			effect = "wave",     -- "wave" (all effects) · "glow" (no logo wave) · "off"
			fps = 12,            -- frames per second while animating  (4 – 30)
			period_ms = 9000,    -- title glow: one pass  (4000 – 30000)
			width = 3,           -- lit letters on each side  (1 – 8)
		},
	},

	-- ─── 3. Editing ─────────────────────────────────────────────────────────

	-- Save files automatically after you stop typing (never in Insert mode).
	autosave = {
		enabled = true,
		delay_ms = 200,        -- wait before saving  (50 – 2000)
	},

	-- Recent keys shown on the right of the status line.
	key_history = {
		enabled = true,
		size = 16,             -- keys remembered  (1 – 100)
	},

	navigation = {
		disable_arrow_keys = true, -- true = learn HJKL, arrows do nothing (turning it off has a price)
	},

	editor = {
		relative_numbers = true,   -- line numbers relative to the cursor
		cursorline = true,         -- underline the cursor's line
		wrap = true,               -- wrap long lines
		scrolloff = 0,             -- lines kept visible above / below the cursor  (0 – 30)
		tab_width = 4,             -- columns per indent level  (1 – 16)
		expand_tabs = false,       -- true = indent with spaces
		system_clipboard = false,  -- true = y / p use the macOS clipboard
		mouse = true,
		smart_case = false,        -- search ignores case unless you type a capital
		highlight_yank = true,     -- flash the text you copy
		restore_cursor = true,     -- reopen files where you left them
		trim_whitespace = false,   -- remove trailing spaces on save
		incremental_selection = true, -- Enter selects the code block under the cursor, again = wider; Backspace = narrower

		-- Display
		line_numbers = true,       -- show line numbers
		number_accent_every = 5,   -- color every Nth line number  (0 = never, up to 20)
		color_column = 0,          -- vertical guide at this column  (0 = off, e.g. 80)
		show_invisibles = false,   -- show tabs → and trailing spaces ·
		smooth_scroll = false,     -- scroll wrapped lines smoothly

		-- Behavior
		search_highlight = true,   -- keep search matches highlighted
		split_right = false,       -- :vsplit opens on the right
		split_below = false,       -- :split opens below
		persistent_undo = false,   -- undo history survives closing the file
		spell = false,             -- spell checking
		spell_language = "en",     -- "en" · "fr" · "en,fr"
		inlay_hints = false,       -- type hints inside the code (language servers)
		timeout_ms = 1000,         -- time to finish a key combo  (100 – 3000)
		update_time_ms = 4000,     -- idle time before CursorHold events  (100 – 10000)
		animated_scroll = true,    -- Ctrl-D / Ctrl-U / Ctrl-F / Ctrl-B glide instead of jumping
	},

	-- How errors and warnings from language servers are shown.
	diagnostics = {
		virtual_text = true,       -- message at the end of the line
		underline = true,
		update_in_insert = false,  -- true = refresh while typing
		virtual_lines = false,     -- full message under the line (replaces the end-of-line one)
		severity_sort = false,     -- errors drawn above warnings
		min_severity = "hint",     -- hide below:  "hint" · "info" · "warn" · "error"
		signs = true,              -- error / warning icons left of the line numbers
	},

	-- The bar at the bottom of the screen.
	statusline = {
		file_name = "name",        -- "name" · "relative" (to the project) · "full"
		show_position = true,      -- line:column on the right
	},

	-- Motion everywhere outside the dashboard (it has its own `animation` above).
	animations = {
		enabled = true,                -- false = no animation at all (switches below ignored)
		window_open = "grow",          -- MIVN windows: "grow" · "fade" (opaque popups) · "slide" · "off"
		duration_ms = 180,             -- length of each transition  (60 – 800)
		fps = 60,                      -- frames per second  (20 – 120)
		title_shimmer = true,          -- light sweeping across window titles
		panel_comet = true,            -- light running along the rules of MIVN windows
		mode_transition = true,        -- the mode pill lights up when the mode changes
		jump_flash = true,             -- the line glows after a long jump (G, search, go to definition…)
		lsp_spinner = true,            -- spinner in the status line while a language server works
		text_decode = true,            -- window titles "decrypt" when they appear (text shows at once)
		scanline = true,               -- a scan line runs down MIVN windows once open
		window_close = true,           -- a closed MIVN window's frame folds up quickly
		focus_sweep = true,            -- a light runs along the cursor line when you move to another file window
		typing_glow = true,            -- each typed character glows, then cools down
		search_pulse = true,           -- the search match you land on pulses (/ ? n N * #)
		save_scan = true,              -- a green scan sweeps the window on :w (not on auto-save)
		clock_blink = true,            -- the status-line clock's colon blinks every second
		-- Plugin windows
		plugin_toggleterm = true,      -- floating terminal: deploys from its center, title decodes, folds back (never resized)
		plugin_oil = true,             -- Oil: frame glow, title decodes per folder, scan line per listing
		plugin_which_key = true,       -- which-key: the popup deploys horizontally from its center, fast
		plugin_telescope = true,       -- Telescope: the preview slides out from behind the search block
		plugin_noice = true,           -- command line: brief frame glow (typing never delayed)
		plugin_lazy = true,            -- Lazy and Mason: frame glow and title
		plugin_hlchunk = true,         -- the current-block frame draws itself (restart needed)
	},

	-- Every visual element on its own switch: turn off what feels too busy.
	-- All of them apply live (settings → Bars & columns / Effects).
	visuals = {
		-- Status bar (bottom)
		statusline = true,             -- the whole bar; false = no bar at all
		status_mode = true,            -- NORMAL / INSERT… pill
		mode_icons = true,             -- icon in the mode pill
		status_file = true,            -- file icon, name and flags (● unsaved, lock)
		path_tones = true,             -- folder in a quiet color before the file name
		git_branch = true,             -- current git branch
		git_diff = true,               -- lines added / removed in the file (git)
		macro_indicator = true,        -- ● REC @q while recording a macro
		search_count = true,           -- match 3/12 while a search is highlighted
		selection_count = true,        -- lines / characters selected in Visual mode
		status_diagnostics = true,     -- errors / warnings of the file
		lsp_servers = true,            -- language servers attached to the file
		file_type = true,              -- lua, python…
		clock = true,                  -- time of day
		scroll_gauge = true,           -- ▁▄█ gauge and percentage next to the position
		status_segments = true,        -- file, git, diagnostics… on rounded segments
		-- Tab bar (top, when several tabs are open)
		tabline = true,                -- the whole bar; false = never shown
		tab_icons = true,              -- file icon in each tab
		tab_counter = true,            -- "2/3" on the right of the tab bar
		-- Window bar (top of each file window)
		winbar = true,                 -- file name at the top of each window
		winbar_path = true,            -- folders before the file name
		winbar_diagnostics = true,     -- errors / warnings of the file, on the right
		-- Number column (line numbers themselves: editor.line_numbers)
		git_signs = true,              -- ▎ added / changed lines, ▁ removed, left of the numbers
		number_gradient = true,        -- relative numbers fade with distance
		number_pill = true,            -- current line number in a filled pill
		number_rule = true,            -- thin line between the numbers and the text
		fold_icons = true,             -- ▸ ▾ next to folds
		-- Text area
		indent_guides = true,          -- vertical lines at each indent level (hlchunk plugin)
		block_frame = true,            -- frame around the current block (hlchunk plugin)
		scrollbar = true,              -- scrollbar on the right, with errors and warnings marked
		-- Editor
		mode_colors = true,            -- current line number and its line follow the mode color
		dim_inactive = true,           -- other windows step back (grey numbers), their code stays readable
		cursorline_active_only = true, -- cursor line only in the window you are in
		cursor_word = true,            -- underline other uses of the word under the cursor
		yank_fade = true,              -- copied text fades out instead of blinking
		selection_hint = true,         -- "12 lines" pill next to the cursor in Visual mode
		color_preview = true,          -- #RRGGBB colors shown in their own color
		trailing_whitespace = false,   -- spaces at the end of lines softly highlighted
		-- MIVN windows
		panel_frames = true,           -- colored frame around MIVN windows
		title_brand = true,            -- "MIVN" chip in front of window titles
		key_pills = true,              -- keys drawn as pills in window footers
		menu_icons = true,             -- colored icons in MIVN menus
	},

	-- ─── 4. Languages ───────────────────────────────────────────────────────
	-- Turns the language server (completion, errors, go to definition) on
	-- or off for each language. Servers are installed by Mason.

	languages = {
		assembly = true,       -- asm-lsp (install it yourself: brew / cargo)
		c        = true,       -- clangd  ┐ one server for both:
		cpp      = true,       -- clangd  ┘ either one turns it on
		python   = true,       -- pyright
		bash     = true,       -- bashls
		lua      = true,       -- lua_ls
		javascript = true,     -- ts_ls       ┐ one server for both,
		typescript = true,     -- ts_ls       ┘ Prettier formats on save
		html     = true,       -- html + emmet (abbreviations), Prettier
		css      = true,       -- cssls + emmet, Prettier
	},

	language_servers = {
		-- true: turning a language off also uninstalls its server (Mason) to free
		-- disk space; turning it back on reinstalls it. false: servers stay installed.
		uninstall_disabled = false,
	},

	formatting = {
		-- true: on save, Python lines longer than Flake8 allows (79 characters, or
		-- max-line-length in the project's .flake8 / setup.cfg / tox.ini) are wrapped:
		-- code by Ruff (Mason installs it with the lsp plugin on), comments split between words. Long
		-- strings stay as they are. Loads conform even when its switch is off.
		python_long_lines = false,
	},

	-- New MIVN versions. Works when MIVN was installed with git (git clone, or the
	-- install script with git available). :MivnUpdate checks right away.
	updates = {
		check = true,              -- look for a new version in the background
		interval_hours = 24,       -- at most once every … hours  (1 – 720)
	},

	-- ─── 5. Plugins  ⟳ restart ──────────────────────────────────────────────
	plugin_install = {
		-- true: the files of a plugin turned off are deleted after startup to free
		-- disk space; turning it back on reinstalls it at the next start (needs
		-- internet). false: disabled plugins stay downloaded.
		uninstall_disabled = false,
	},

	-- true = on, false = off. Keymaps of a disabled plugin disappear too.
	plugins = {
		-- Look
		catppuccin      = true,  -- color scheme
		dashboard       = true,  -- start screen
		noice           = true,  -- floating command line
		which_key       = true,  -- shows shortcuts after <Space>
		hlchunk         = true,  -- indent guides, current block highlight
		flash           = true,  -- jump anywhere on screen with s + letters
		harpoon         = true,  -- marked files: <Space>a mark, <Space>1-5 jump, <Space>h list
		render_markdown = true,  -- pretty Markdown headings, lists, code

		-- Navigate
		telescope       = true,  -- search files, text, buffers, Git
		oil             = true,  -- edit folders like a text file
		toggleterm      = true,  -- floating terminal  (<Space>ot)
		undotree        = true,  -- browse edit history  (<Space>u)
		auto_session    = true,  -- save / restore open files per folder

		-- Code
		treesitter      = true,  -- syntax highlighting, indentation
		lsp             = true,  -- language servers  (see 4. Languages)
		completion      = true,  -- completion menu
		luasnip         = true,  -- snippets  (type a trigger + <Tab>)
		friendly_snippets = true, -- extra community snippets
		autopairs       = true, -- auto-close ( [ { " '
		conform         = true, -- format on save: Python (Ruff), JS/TS/HTML/CSS (Prettier)
		lint            = true,  -- warnings: Python (Flake8), Lua (selene)
		python_debug    = true,  -- Python debugger  (<Space>dd)
	},

	-- ─── 6. Plugin options  ⟳ restart ───────────────────────────────────────
	-- Advanced. One block per plugin, same names as above. Each `setup = {}`
	-- accepts that plugin's own options and overrides MIVN's.

	-- Borders, layouts and positions are chosen in `styles` (section 1).
	plugin_options = {

		catppuccin = {
			term_colors = true,
			integrations = { which_key = false },
			styles = {
				comments = { "italic" },
				conditionals = { "italic" },
				functions = { "italic", "bold" },
			},
		},

		which_key = {
			delay = 300,                          -- ms before the popup shows
			icons = true,
			spacing = 3,
			padding = { 1, 2 },
			layout_width = { min = 20, max = 50 },
			setup = {},
		},

		telescope = {
			layout_strategy = "horizontal",       -- "horizontal" · "vertical" · "flex" · "bottom_pane"
			prompt_position = "top",              -- "top" · "bottom"
			sorting_strategy = "ascending",
			width = 0.88,                         -- share of the screen  (0 – 1)
			height = 0.82,
			preview_width = 0.55,
			results_width = 0.45,
			preview_cutoff = 120,                 -- hide preview below this width
			path_display = { "filename_first" },  -- file name, then its folder in grey
			winblend = 0,
			color_devicons = true,
			show_hidden = true,                   -- include dotfiles (.git is always skipped)
			close_on_esc = true,                  -- one Esc closes the picker
			defaults = {},
			extensions = {},
			setup = {},
		},

		oil = {
			show_hidden = true,
			natural_order = true,
			delete_to_trash = true,
			skip_confirm_for_simple_edits = true,
			float = { padding = 2, max_width = 90, max_height = 30 },
			setup = {},
		},

		toggleterm = {
			open_mapping = "<leader>ot",
			opaque = false,                       -- true = solid color; false = see-through to your terminal's background
			winblend = 0,                         -- > 0 also shows the code behind  (0 – 100)
			shade_terminals = false,
			insert_mappings = false,
			terminal_mappings = true,             -- open_mapping also inside the terminal (each space typed waits briefly); false = only after C-Space
			setup = {},
		},

		treesitter = {
			-- Languages to highlight. Add a name to install its parser. The languages
			-- turned on in section 4 get theirs anyway (c and cpp included).
			parsers = { "lua", "vim", "vimdoc", "bash", "python", "javascript", "typescript", "tsx", "html", "css", "scss", "json", "markdown", "asm" },
			indent = true,
			setup = {},
		},

		autopairs = {
			check_treesitter = true,
			setup = {},
		},

		completion = {
			snippets = true,
			friendly_snippets = true,
			select_first = true,                  -- preselect the first item
			snippet_priority = 2000,              -- MIVN snippets win over others
			setup = {},
		},

		conform = {
			format_on_save = true,
			timeout_ms = 500,
			lsp_format = "fallback",              -- "never" · "fallback" · "prefer" · "first" · "last"
			formatters_by_ft = { python = { "ruff_format" } }, -- added to MIVN's (Prettier for JS/TS/HTML/CSS); {} turns one off
			setup = {},
		},

		lint = {
			linters_by_ft = { python = { "flake8" }, lua = { "selene" } }, -- added to MIVN's; {} turns one off
			events = { "BufEnter", "BufWritePost" },
		},

		lsp = {
			ensure_installed = true,              -- let Mason install the servers above (false = never; or a list of names)
			mason = {},
			capabilities = {},
			-- Per-server options. `enabled` overrides 4. Languages.
			-- Add any other server with enabled = true (+ ensure_installed = true).
			servers = {
				-- lua_ls = { settings = { Lua = { telemetry = { enable = false } } } },
				-- pyright = { enabled = false },
			},
		},

		auto_session = {
			auto_save = true,
			auto_restore = false,                 -- true = reopen files on start
			suppressed_dirs = { "~/", "~/Projects", "~/Downloads", "/" }, -- never save here
			setup = {},
		},

		harpoon = {
			max = 5,                              -- files you can mark per project (1–9)
		},

		flash = {
			labels = "asdfghjklqwertyuiopzxcvbnm", -- letters used to label matches
			setup = {},
		},

		hlchunk = {
			chunk = true,                         -- outline the current block
			indent = true,                        -- indent guides
			line_num = true,                      -- highlight the block's line numbers
			blank = false,
			max_file_size = 1048576,              -- bytes; off for bigger files
			indent_colors = { "#313244", "#3B3A52", "#45455A" },
			setup = {},
		},

		noice = {
			cmdline = true,
			popupmenu = true,
			native_notifications = true,          -- keep Neovim's own messages
			cmdline_size = { width = 60, height = "auto" },
			popupmenu_position = { row = 8, col = "50%" },
			popupmenu_size = { width = 60, height = 10 },
			setup = {},
		},

		render_markdown = {},
	},
}
