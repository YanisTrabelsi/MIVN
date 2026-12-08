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
		borders     = "rounded",  -- every window: "rounded" · "single" · "double" · "bold" · "solid"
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

		-- Logo color wave, title glow, light sweep, gliding meters.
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
	},

	-- The bar at the bottom of the screen.
	statusline = {
		file_name = "name",        -- "name" · "relative" (to the project) · "full"
		show_position = true,      -- line:column on the right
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

	-- New MIVN versions. Works when MIVN was installed with git (git clone, or the
	-- install script with git available). :MivnUpdate checks right away.
	updates = {
		check = true,              -- look for a new version in the background
		interval_hours = 24,       -- at most once every … hours  (1 – 720)
	},

	-- ─── 5. Plugins  ⟳ restart ──────────────────────────────────────────────
	-- true = on, false = off. Keymaps of a disabled plugin disappear too.

	plugins = {
		-- Look
		catppuccin      = true,  -- color scheme
		dashboard       = true,  -- start screen
		noice           = true,  -- floating command line
		which_key       = true,  -- shows shortcuts after <Space>
		hlchunk         = true,  -- indent guides, current block highlight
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
		lint            = true,  -- Python warnings with Flake8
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
			setup = {},
		},

		treesitter = {
			-- Languages to highlight. Add a name to install its parser.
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
			linters_by_ft = { python = { "flake8" } },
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
