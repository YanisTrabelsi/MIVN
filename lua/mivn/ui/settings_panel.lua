-- Settings panel (:MivnSettings): a floating window in the leaderboard's style.
-- Sections unfold on select; values change in place and are written back into
-- user_config.lua (only the value is replaced, comments stay), then reloaded.
-- To expose a new setting, add an item to `sections` below.
local M = {}

local namespace = vim.api.nvim_create_namespace("MivnSettingsPanel")
local group = vim.api.nvim_create_augroup("MivnSettingsPanel", { clear = true })
local padding = 2
local float = require("mivn.ui.float")
local language = "en"
local state = { open = nil, hovered = 1, query = nil, typing = false }
local view -- { buf, win, width, height, rows }

local function tr(entry)
	if type(entry) ~= "table" then
		return entry or ""
	end
	return entry[language] or entry.en or ""
end

local text = {
	title = { en = " MIVN · Settings ", fr = " MIVN · Réglages " },
	subtitle = { en = "Changes apply when you make them", fr = "Les changements s'appliquent aussitôt" },
	restart = { en = "⟳ restart Neovim to apply", fr = "⟳ redémarrer Neovim pour appliquer" },
	saved = { en = "✓ saved", fr = "✓ enregistré" },
	on = { en = "on", fr = "oui" },
	off = { en = "off", fr = "non" },
	move = { en = "move", fr = "naviguer" },
	change = { en = "change", fr = "modifier" },
	adjust = { en = "adjust", fr = "ajuster" },
	file = { en = "file", fr = "fichier" },
	close = { en = "close", fr = "fermer" },
	feedback = { en = "Report a bug or suggest a feature", fr = "Signaler un bug ou proposer une idée" },
	feedback_help = {
		en = "Pick a subject, write your message, and MIVN mails it to the maintainer.",
		fr = "Choisis l'objet, écris ton message : MIVN l'envoie par mail au mainteneur.",
	},
	feedback_key = { en = "feedback", fr = "contact" },
	search = { en = "search", fr = "chercher" },
	search_hint = { en = "Search a setting…", fr = "Chercher un réglage…" },
	no_results = { en = "No setting found", fr = "Aucun réglage trouvé" },
}

-- Item types: bool, enum (values), number (min, max, step), color, string, action.
local function bool(path, label, help, restart)
	return { kind = "bool", path = path, label = label, help = help, restart = restart }
end

-- Enum values come from settings/schema.lua, so the panel never offers an invalid one.
local function enum(path, label, help, restart)
	local values = require("mivn.settings.schema").choices[table.concat(path, ".")]
	return { kind = "enum", path = path, values = values, label = label, help = help, restart = restart }
end

local function style(name, label, help, restart)
	return enum({ "styles", name }, label, help, restart)
end

-- Switches of the `visuals` table (settings/defaults.lua); every one applies live.
local function visual(name, label, help)
	return bool({ "visuals", name }, label, help)
end

local BARS = { "statusline", "status_mode", "status_file", "git_branch", "status_diagnostics", "file_type", "status_segments", "git_signs", "number_gradient", "number_pill", "mode_icons", "path_tones", "git_diff", "lsp_servers", "macro_indicator", "search_count", "selection_count", "clock", "scroll_gauge", "tabline", "tab_icons", "tab_counter", "winbar_path", "winbar_diagnostics", "number_rule", "fold_icons", "winbar", "scrollbar", "indent_guides", "block_frame" }
local EFFECTS = { "selection_hint", "mode_colors", "dim_inactive", "cursorline_active_only", "cursor_word", "yank_fade", "color_preview", "trailing_whitespace", "panel_frames", "title_brand", "key_pills", "menu_icons" }

local ANIMATIONS = { "title_shimmer", "panel_comet", "mode_transition", "jump_flash", "lsp_spinner", "text_decode", "scanline", "window_close", "focus_sweep", "typing_glow", "search_pulse", "save_scan", "clock_blink", "plugin_toggleterm", "plugin_oil", "plugin_which_key", "plugin_telescope", "plugin_noice", "plugin_lazy", "plugin_hlchunk" }

-- Action: every animation switch on (or off); the master switch follows.
local function all_animations(value)
	return {
		kind = "action",
		label = value and { en = "Turn all on", fr = "Tout activer" } or { en = "Turn all off (calmer)", fr = "Tout désactiver (plus calme)" },
		help = value and { en = "Every animation on, master switch included (window opening: back to grow if it was off).", fr = "Active toutes les animations, interrupteur général compris (ouverture des fenêtres : grow si elle était sur off)." }
			or { en = "Every animation off, window opening included (the master switch stays as it is).", fr = "Désactive chaque animation, ouverture des fenêtres comprise (l'interrupteur général reste tel quel)." },
		run = function()
			local settings = require("mivn.settings")
			local current = settings.current()
			local changes = {} -- one write and one reload for the whole group
			if value and not current.animations.enabled then
				changes[#changes + 1] = { { "animations", "enabled" }, true }
			end
			for _, key in ipairs(ANIMATIONS) do
				if current.animations[key] ~= value then
					changes[#changes + 1] = { { "animations", key }, value }
				end
			end
			-- Window opening is a choice: off, or back to grow (a chosen style is kept).
			local opening = current.animations.window_open
			if not value and opening ~= "off" then
				changes[#changes + 1] = { { "animations", "window_open" }, "off" }
			elseif value and opening == "off" then
				changes[#changes + 1] = { { "animations", "window_open" }, "grow" }
			end
			-- Also in this section, stored elsewhere: copy fade and animated scroll.
			for _, path in ipairs({ { "visuals", "yank_fade" }, { "editor", "animated_scroll" } }) do
				if current[path[1]][path[2]] ~= value then
					changes[#changes + 1] = { path, value }
				end
			end
			settings.set_many(changes)
			vim.schedule(function() if M.refresh then M.refresh() end end)
		end,
	}
end

-- Action: turns every switch of the group on (or off).
local function all_visuals(keys, value)
	return {
		kind = "action",
		label = value and { en = "Turn all on", fr = "Tout activer" } or { en = "Turn all off (lighter look)", fr = "Tout désactiver (plus léger)" },
		help = value and { en = "Every element of this section on.", fr = "Active tous les éléments de cette section." }
			or { en = "Every element of this section off, for a quieter editor.", fr = "Désactive tous les éléments de cette section, pour un éditeur plus sobre." },
		run = function()
			local settings = require("mivn.settings")
			local changes = {}
			for _, key in ipairs(keys) do
				if settings.current().visuals[key] ~= value then
					changes[#changes + 1] = { { "visuals", key }, value }
				end
			end
			settings.set_many(changes) -- one write and one reload
			vim.schedule(function() if M.refresh then M.refresh() end end)
		end,
	}
end

-- One key per section, so opening one never waits for a second key: 1–9, then
-- letters the panel does not use for anything else.
local SECTION_LETTERS = { "a", "b", "c", "d", "f", "i", "n", "o", "p", "r", "s", "t", "u", "v", "w", "x", "y", "z" }
local function section_key(index)
	return index <= 9 and tostring(index) or SECTION_LETTERS[index - 9]
end

-- A group title inside a section: not selectable, no value.
local function heading(label)
	return { kind = "heading", label = label }
end

local function plugin(name, help)
	return bool({ "plugins", name }, name, help, true)
end

local sections = {
	{
		icon = "\u{f53f}", color = "Purple",
		title = { en = "Appearance", fr = "Apparence" },
		summary = { en = "theme, colors", fr = "thème, couleurs" },
		items = {
			enum({ "theme", "flavour" }, { en = "Flavour", fr = "Variante" }, { en = "Catppuccin palette variant.", fr = "Variante de la palette Catppuccin." }),
			bool({ "theme", "transparent_background" }, { en = "Transparent background", fr = "Fond transparent" },
				{ en = "Off: solid editor background.", fr = "Non : fond d'éditeur opaque." }),
			enum({ "theme", "cursorline_style" }, { en = "Cursor line style", fr = "Style de la ligne du curseur" },
				{ en = "tint: soft background · underline: underlined in the secondary color.", fr = "tint : fond léger · underline : soulignée de la couleur secondaire." }),
			bool({ "theme", "transparent_floats" }, { en = "Transparent popups", fr = "Fenêtres transparentes" },
				{ en = "Off: popups use the surface color.", fr = "Non : les fenêtres flottantes utilisent la couleur surface." }),
			{ kind = "color", path = { "theme", "colors", "primary" }, label = { en = "Primary", fr = "Principale" },
				help = { en = "Borders, titles, title glow.", fr = "Bordures, titres, lueur du titre." } },
			{ kind = "color", path = { "theme", "colors", "secondary" }, label = { en = "Secondary", fr = "Secondaire" },
				help = { en = "Cursor, keys, active items.", fr = "Curseur, touches, éléments actifs." } },
			{ kind = "color", path = { "theme", "colors", "text" }, label = { en = "Text", fr = "Texte" }, help = { en = "Normal text.", fr = "Texte normal." } },
			{ kind = "color", path = { "theme", "colors", "muted" }, label = { en = "Muted", fr = "Atténuée" }, help = { en = "Hints and secondary labels.", fr = "Indications et libellés secondaires." } },
			{ kind = "color", path = { "theme", "colors", "background" }, label = { en = "Background", fr = "Fond" }, help = { en = "Used when transparency is off.", fr = "Utilisée quand la transparence est désactivée." } },
			{ kind = "color", path = { "theme", "colors", "surface" }, label = { en = "Surface", fr = "Surface" }, help = { en = "Solid popup background.", fr = "Fond des fenêtres opaques." } },
			{ kind = "color", path = { "theme", "colors", "visual" }, label = { en = "Visual", fr = "Visuel" }, help = { en = "Visual mode in the status line.", fr = "Mode Visuel dans la barre d'état." } },
			{ kind = "color", path = { "theme", "colors", "error" }, label = { en = "Error", fr = "Erreur" }, help = { en = "Errors.", fr = "Erreurs." } },
			{ kind = "color", path = { "theme", "colors", "warning" }, label = { en = "Warning", fr = "Avertissement" }, help = { en = "Warnings.", fr = "Avertissements." } },
			{ kind = "color", path = { "theme", "colors", "success" }, label = { en = "Success", fr = "Succès" }, help = { en = "Success state.", fr = "État de succès." } },
			{ kind = "color", path = { "theme", "colors", "info" }, label = { en = "Info", fr = "Info" }, help = { en = "Information.", fr = "Informations." } },
		},
	},
	{
		icon = "\u{f1fc}", color = "Orange",
		title = { en = "Styles", fr = "Styles" },
		summary = { en = "look of each part", fr = "apparence de chaque élément" },
		items = {
			style("borders", { en = "Window borders", fr = "Bordures des fenêtres" },
				{ en = "Every popup: rounded, single, double, bold, solid (filled) or brackets (corner marks only, HUD look).", fr = "Toutes les fenêtres : arrondies, simples, doubles, épaisses, pleines ou brackets (coins seuls, style HUD)." }),
			style("titles", { en = "Window titles", fr = "Titres des fenêtres" },
				{ en = "pill: colored chip · text: colored text only.", fr = "pill : pastille colorée · text : texte coloré seul." }),
			style("statusline", { en = "Status bar", fr = "Barre d'état" },
				{ en = "pills: rounded · powerline: arrows · blocks: square · minimal: text only.", fr = "pills : arrondie · powerline : flèches · blocks : carrée · minimal : texte seul." }),
			style("tabline", { en = "Tab bar", fr = "Barre d'onglets" },
				{ en = "Same choices as the status bar, for the current tab.", fr = "Mêmes choix que la barre d'état, pour l'onglet courant." }),
			style("telescope", { en = "Search (Telescope)", fr = "Recherche (Telescope)" },
				{ en = "modern: preview on the right · dropdown: centered · ivy: bottom · vertical: preview above.", fr = "modern : aperçu à droite · dropdown : centré · ivy : en bas · vertical : aperçu au-dessus." }),
			style("completion", { en = "Completion menu", fr = "Menu de complétion" },
				{ en = "Item kind as a chip (fn, var…), an icon, or plain text on the right.", fr = "Type de l'élément en pastille (fn, var…), en icône, ou en texte à droite." }),
			style("diagnostics", { en = "Inline errors", fr = "Erreurs en ligne" },
				{ en = "tinted: on a colored background · plain: text only · icons: severity icon.", fr = "tinted : sur fond coloré · plain : texte seul · icons : icône de gravité." }),
			style("terminal", { en = "Terminal (<Space>ot)", fr = "Terminal (<Espace>ot)" },
				{ en = "Floating, bottom split, side split, or its own tab.", fr = "Flottant, en bas, sur le côté, ou dans son propre onglet." }),
			style("oil", { en = "File explorer (<Space>of)", fr = "Explorateur (<Espace>of)" },
				{ en = "Floating, side panel, or the whole window.", fr = "Flottant, panneau latéral, ou toute la fenêtre." }),
			style("which_key", { en = "Shortcut popup", fr = "Fenêtre des raccourcis" },
				{ en = "modern: bottom right · classic: full width · helix: compact column.", fr = "modern : en bas à droite · classic : toute la largeur · helix : colonne compacte." }, true),
			style("cmdline", { en = "Command line", fr = "Ligne de commande" },
				{ en = "Floating bar at the bottom, center or top; classic: Vim's own line.", fr = "Barre flottante en bas, au centre ou en haut ; classic : ligne Vim d'origine." }, true),
			style("indent", { en = "Indent guides", fr = "Guides d'indentation" },
				{ en = "Character of the guides: │ ▏ ┆ ┊", fr = "Caractère des guides : │ ▏ ┆ ┊" }, true),
		},
	},
	{
		icon = "\u{f0e4}", color = "Blue",
		title = { en = "Interface", fr = "Interface" },
		summary = { en = "bars, columns, guides: what is on screen", fr = "barres, colonnes, guides : ce qui est à l'écran" },
		items = {
			heading({ en = "Status bar", fr = "Barre d'état" }),
			visual("statusline", { en = "Status bar", fr = "Barre d'état" }, { en = "The bar at the bottom of the screen. Off: no bar at all.", fr = "La barre en bas de l'écran. Désactivée : plus de barre du tout." }),
			visual("status_mode", { en = "Mode", fr = "Mode" }, { en = "NORMAL / INSERT… pill on the left.", fr = "Pastille NORMAL / INSERT… à gauche." }),
			visual("mode_icons", { en = "Mode icon", fr = "Icône du mode" }, { en = "Icon in the mode pill of the status line.", fr = "Icône dans la pastille du mode, dans la barre d'état." }),
			visual("status_file", { en = "File", fr = "Fichier" }, { en = "Icon, name and ● (unsaved) / lock flags of the file.", fr = "Icône, nom et marques ● (non enregistré) / cadenas du fichier." }),
			enum({ "statusline", "file_name" }, { en = "File name", fr = "Nom du fichier" },
				{ en = "name, path in the project, or full path.", fr = "nom, chemin dans le projet, ou chemin complet." }),
			visual("path_tones", { en = "Two-tone path", fr = "Chemin en deux tons" }, { en = "Folder in a quiet color before the file name.", fr = "Dossier en couleur discrète avant le nom du fichier." }),
			visual("git_branch", { en = "Git branch", fr = "Branche git" }, { en = "Current branch of the project.", fr = "Branche courante du projet." }),
			visual("git_diff", { en = "Git changes", fr = "Changements git" }, { en = "Lines added / removed in the file since the last commit.", fr = "Lignes ajoutées / supprimées depuis le dernier commit." }),
			visual("macro_indicator", { en = "Macro recording", fr = "Enregistrement de macro" }, { en = "● REC @q while a macro is recorded.", fr = "● REC @q pendant l'enregistrement d'une macro." }),
			visual("search_count", { en = "Search count", fr = "Compteur de recherche" }, { en = "Match 3/12 while a search is highlighted.", fr = "Résultat 3/12 tant qu'une recherche est surlignée." }),
			visual("selection_count", { en = "Selection size", fr = "Taille de la sélection" }, { en = "Lines or characters selected in Visual mode.", fr = "Lignes ou caractères sélectionnés en mode Visuel." }),
			visual("status_diagnostics", { en = "Error count", fr = "Nombre d'erreurs" }, { en = "Errors, warnings, infos and hints of the file.", fr = "Erreurs, avertissements, infos et conseils du fichier." }),
			visual("lsp_servers", { en = "Language servers", fr = "Serveurs de langage" }, { en = "Servers attached to the file.", fr = "Serveurs attachés au fichier." }),
			visual("file_type", { en = "File type", fr = "Type de fichier" }, { en = "lua, python… on the right.", fr = "lua, python… à droite." }),
			visual("clock", { en = "Clock", fr = "Horloge" }, { en = "Time of day in the status line.", fr = "Heure dans la barre d'état." }),
			bool({ "statusline", "show_position" }, { en = "Position", fr = "Position" }, { en = "line:column on the right of the status bar.", fr = "ligne:colonne à droite de la barre d'état." }),
			visual("scroll_gauge", { en = "Scroll gauge", fr = "Jauge de défilement" }, { en = "▁▄█ gauge and percentage next to the position.", fr = "Jauge ▁▄█ et pourcentage à côté de la position." }),
			bool({ "key_history", "enabled" }, { en = "Key history", fr = "Historique des touches" },
				{ en = "Recent keys on the right of the status line.", fr = "Touches récentes à droite de la barre d'état." }),
			visual("status_segments", { en = "Rounded segments", fr = "Segments arrondis" }, { en = "File, git, diagnostics… each on a rounded tinted segment.", fr = "Fichier, git, diagnostics… chacun sur un segment arrondi teinté." }),
			heading({ en = "Tab bar", fr = "Barre d'onglets" }),
			visual("tabline", { en = "Tab bar", fr = "Barre d'onglets" }, { en = "Bar at the top, shown when several tabs are open.", fr = "Barre en haut, affichée quand plusieurs onglets sont ouverts." }),
			visual("tab_icons", { en = "Icons", fr = "Icônes" }, { en = "File icon in each tab.", fr = "Icône du fichier dans chaque onglet." }),
			visual("tab_counter", { en = "Counter", fr = "Compteur" }, { en = "“2/3” on the right of the tab bar.", fr = "« 2/3 » à droite de la barre d'onglets." }),
			heading({ en = "Window bar", fr = "Barre de fenêtre" }),
			visual("winbar", { en = "Window bar", fr = "Barre de fenêtre" }, { en = "File name at the top of each window.", fr = "Nom du fichier en haut de chaque fenêtre." }),
			visual("winbar_path", { en = "Folders", fr = "Dossiers" }, { en = "Folders before the file name.", fr = "Dossiers avant le nom du fichier." }),
			visual("winbar_diagnostics", { en = "Error count", fr = "Nombre d'erreurs" }, { en = "Errors and warnings of the file, on the right.", fr = "Erreurs et avertissements du fichier, à droite." }),
			heading({ en = "Number column", fr = "Colonne des numéros" }),
			bool({ "editor", "line_numbers" }, { en = "Line numbers", fr = "Numéros de ligne" }, { en = "Show line numbers.", fr = "Affiche les numéros de ligne." }),
			bool({ "editor", "relative_numbers" }, { en = "Relative line numbers", fr = "Numéros relatifs" },
				{ en = "Numbers count from the cursor line, handy for 5j / 3k.", fr = "Numéros comptés depuis le curseur, pratique pour 5j / 3k." }),
			{ kind = "number", path = { "editor", "number_accent_every" }, min = 0, max = 20, step = 1,
				label = { en = "Accent every N lines", fr = "Accent toutes les N lignes" }, help = { en = "Color every Nth line number. 0 = never.", fr = "Colore un numéro sur N. 0 = jamais." } },
			visual("git_signs", { en = "Git signs", fr = "Signes git" }, { en = "▎ added / changed lines and ▁ removed ones, left of the numbers.", fr = "▎ lignes ajoutées / modifiées et ▁ supprimées, à gauche des numéros." }),
			bool({ "diagnostics", "signs" }, { en = "Error signs", fr = "Signes d'erreur" }, { en = "Error / warning icons left of the numbers.", fr = "Icônes d'erreur / d'avertissement à gauche des numéros." }),
			visual("number_gradient", { en = "Number gradient", fr = "Dégradé des numéros" }, { en = "Relative line numbers fade with distance from the cursor.", fr = "Les numéros relatifs s'estompent avec la distance au curseur." }),
			visual("number_pill", { en = "Current number pill", fr = "Numéro courant en pastille" }, { en = "Number of the cursor line in a filled pill.", fr = "Numéro de la ligne du curseur dans une pastille pleine." }),
			visual("number_rule", { en = "Number rule", fr = "Trait des numéros" }, { en = "Thin line between the line numbers and the text.", fr = "Trait fin entre les numéros et le texte." }),
			visual("fold_icons", { en = "Fold icons", fr = "Icônes de pli" }, { en = "▸ ▾ next to folds.", fr = "▸ ▾ à côté des plis." }),
			heading({ en = "Text area", fr = "Zone de texte" }),
			visual("indent_guides", { en = "Indent guides", fr = "Guides d'indentation" }, { en = "Vertical lines at each indent level (hlchunk plugin).", fr = "Traits verticaux à chaque niveau d'indentation (plugin hlchunk)." }),
			visual("block_frame", { en = "Block frame", fr = "Cadre du bloc" }, { en = "Frame around the block the cursor is in (hlchunk plugin).", fr = "Cadre autour du bloc où se trouve le curseur (plugin hlchunk)." }),
			bool({ "editor", "cursorline" }, { en = "Cursor line", fr = "Ligne du curseur" }, { en = "Highlight the cursor's line (look: Appearance › Cursor line style).", fr = "Met en valeur la ligne du curseur (aspect : Apparence › Style de la ligne du curseur)." }),
			{ kind = "number", path = { "editor", "color_column" }, min = 0, max = 200, step = 10,
				label = { en = "Column guide", fr = "Guide de colonne" }, help = { en = "Vertical line at this column (e.g. 80). 0 = off.", fr = "Ligne verticale à cette colonne (ex. 80). 0 = aucune." } },
			bool({ "editor", "show_invisibles" }, { en = "Show invisibles", fr = "Caractères invisibles" }, { en = "Show tabs → and trailing spaces ·.", fr = "Affiche tabulations → et espaces finaux ·." }),
			visual("scrollbar", { en = "Scrollbar", fr = "Barre de défilement" }, { en = "Scrollbar on the right, with errors and warnings marked.", fr = "Barre de défilement à droite, avec erreurs et avertissements." }),
			all_visuals(BARS, true),
			all_visuals(BARS, false),
		},
	},
	{
		icon = "\u{f0d0}", color = "Purple",
		title = { en = "Effects", fr = "Effets" },
		summary = { en = "editor and window effects", fr = "effets de l'éditeur et des fenêtres" },
		items = {
			visual("mode_colors", { en = "Mode colors", fr = "Couleurs du mode" }, { en = "Current line number and cursor line take the mode color.", fr = "Le numéro et la ligne du curseur prennent la couleur du mode." }),
			visual("dim_inactive", { en = "Dim other windows", fr = "Assombrir les autres fenêtres" }, { en = "Windows you are not in step back: grey line numbers and, on a solid background, a slightly darker one. Their code keeps its colors, easy to read.", fr = "Les fenêtres inactives passent au second plan : numéros de ligne gris et, sur fond opaque, un fond un peu plus sombre. Leur code garde ses couleurs, facile à lire." }),
			visual("cursorline_active_only", { en = "Cursor line: active window", fr = "Ligne du curseur : fenêtre active" }, { en = "Cursor line only in the window you are in.", fr = "Ligne du curseur seulement dans la fenêtre active." }),
			visual("cursor_word", { en = "Word under cursor", fr = "Mot sous le curseur" }, { en = "Other uses of the word under the cursor are underlined.", fr = "Les autres occurrences du mot sous le curseur sont soulignées." }),
			visual("yank_fade", { en = "Copy fade", fr = "Fondu de copie" }, { en = "Copied text fades out instead of blinking.", fr = "Le texte copié s'estompe au lieu de clignoter." }),
			visual("selection_hint", { en = "Selection hint", fr = "Bulle de sélection" }, { en = "“12 lines” pill next to the cursor in Visual mode.", fr = "Pastille « 12 lines » à côté du curseur en mode Visuel." }),
			visual("color_preview", { en = "Color preview", fr = "Aperçu des couleurs" }, { en = "#RRGGBB colors drawn in their own color.", fr = "Les couleurs #RRGGBB affichées dans leur couleur." }),
			visual("trailing_whitespace", { en = "Trailing spaces", fr = "Espaces en fin de ligne" }, { en = "Spaces at the end of lines softly highlighted.", fr = "Espaces en fin de ligne légèrement surlignés." }),
			visual("panel_frames", { en = "Colored frames", fr = "Cadres colorés" }, { en = "Colored frame around MIVN windows.", fr = "Cadre coloré autour des fenêtres MIVN." }),
			visual("title_brand", { en = "MIVN title chip", fr = "Pastille MIVN" }, { en = "“MIVN” chip in front of window titles.", fr = "Pastille « MIVN » devant les titres des fenêtres." }),
			visual("key_pills", { en = "Key pills", fr = "Touches en pastilles" }, { en = "Keys drawn as pills in window footers.", fr = "Touches en pastilles en bas des fenêtres." }),
			visual("menu_icons", { en = "Menu icons", fr = "Icônes des menus" }, { en = "Colored icons in MIVN menus.", fr = "Icônes colorées dans les menus MIVN." }),
			all_visuals(EFFECTS, true),
			all_visuals(EFFECTS, false),
		},
	},
	{
		icon = "\u{f04b}", color = "Yellow",
		title = { en = "Animations", fr = "Animations" },
		summary = { en = "motion and transitions", fr = "mouvements et transitions" },
		items = {
			bool({ "animations", "enabled" }, { en = "Animations", fr = "Animations" },
				{ en = "Master switch for every animation outside the dashboard (it has its own).", fr = "Interrupteur général de toutes les animations hors dashboard (il a les siennes)." }),
			enum({ "animations", "window_open" }, { en = "Window opening", fr = "Ouverture des fenêtres" },
				{ en = "MIVN windows: grow (unfold around the middle), fade (opaque popups; else grow), slide (rise into place) or off. The text never scrolls inside the window while it opens.", fr = "Fenêtres MIVN : grow (se déplie autour du milieu), fade (fenêtres opaques ; sinon grow), slide (monte en place) ou off. Le texte ne défile jamais dans la fenêtre pendant l'ouverture." }),
			{ kind = "number", path = { "animations", "duration_ms" }, min = 60, max = 800, step = 20, unit = "ms",
				label = { en = "Duration", fr = "Durée" }, help = { en = "Length of each transition.", fr = "Durée de chaque transition." } },
			{ kind = "number", path = { "animations", "fps" }, min = 20, max = 120, step = 10, unit = "fps",
				label = { en = "Frame rate", fr = "Images par seconde" }, help = { en = "Smoother when higher, lighter when lower.", fr = "Plus fluide si élevé, plus léger si bas." } },
			bool({ "animations", "title_shimmer" }, { en = "Title shimmer", fr = "Reflet des titres" },
				{ en = "A band of light sweeps across window titles every few seconds (MIVN and plugin windows).", fr = "Un reflet traverse le titre des fenêtres toutes les quelques secondes (MIVN et plugins)." }),
			bool({ "animations", "panel_comet" }, { en = "Comet on rules", fr = "Comète sur les séparateurs" },
				{ en = "A light runs along the separators of MIVN windows, like on the dashboard.", fr = "Une lumière parcourt les séparateurs des fenêtres MIVN, comme sur le dashboard." }),
			bool({ "animations", "mode_transition" }, { en = "Mode transition", fr = "Transition de mode" },
				{ en = "The mode pill of the status line lights up, then settles, when the mode changes.", fr = "La pastille du mode s'illumine puis se calme quand le mode change." }),
			bool({ "animations", "jump_flash" }, { en = "Jump flash", fr = "Éclair de saut" },
				{ en = "The line glows after a long jump (G, search, go to definition…).", fr = "La ligne s'illumine après un grand saut (G, recherche, aller à la définition…)." }),
			bool({ "animations", "lsp_spinner" }, { en = "LSP spinner", fr = "Indicateur LSP" },
				{ en = "Spinner and progress in the status line while a language server works.", fr = "Indicateur animé et progression dans la barre d'état quand un serveur de langage travaille." }),
			bool({ "animations", "text_decode" }, { en = "Text decode", fr = "Décodage du texte" },
				{ en = "Window titles decrypt when they appear: glyphs lock into letters from left to right. The text itself shows at once.", fr = "Les titres des fenêtres se déchiffrent à leur apparition : des glyphes deviennent des lettres de gauche à droite. Le contenu s'affiche immédiatement." }),
			bool({ "animations", "scanline" }, { en = "Scan line", fr = "Ligne de balayage" },
				{ en = "A scan line runs down MIVN windows once they are open.", fr = "Une ligne de balayage descend dans les fenêtres MIVN une fois ouvertes." }),
			bool({ "animations", "window_close" }, { en = "Window closing", fr = "Fermeture des fenêtres" },
				{ en = "A closed MIVN window leaves a frame that folds up quickly (closing never waits).", fr = "Une fenêtre MIVN fermée laisse un cadre qui se replie rapidement (la fermeture n'attend jamais)." }),
			bool({ "animations", "focus_sweep" }, { en = "Focus sweep", fr = "Balayage au focus" },
				{ en = "A light runs along the cursor line when you move to another file window.", fr = "Une lumière parcourt la ligne du curseur quand vous passez à une autre fenêtre de fichier." }),
			bool({ "animations", "typing_glow" }, { en = "Typing glow", fr = "Lueur de frappe" },
				{ en = "Each typed character glows, then cools down (not Backspace, completion or pastes).", fr = "Chaque caractère tapé s'illumine puis refroidit (pas l'effacement, la complétion ni le collage)." }),
			bool({ "animations", "search_pulse" }, { en = "Search pulse", fr = "Pulsation de recherche" },
				{ en = "The match you land on pulses (/ ? n N * #).", fr = "La correspondance atteinte pulse (/ ? n N * #)." }),
			bool({ "animations", "save_scan" }, { en = "Save scan", fr = "Balayage d'enregistrement" },
				{ en = "A green scan sweeps the window on :w (not on auto-save).", fr = "Un balayage vert parcourt la fenêtre sur :w (pas à l'enregistrement auto)." }),
			bool({ "animations", "clock_blink" }, { en = "Clock blink", fr = "Horloge clignotante" },
				{ en = "The status-line clock's colon blinks every second, like a digital clock.", fr = "Les deux-points de l'horloge clignotent chaque seconde, comme une horloge digitale." }),
			bool({ "animations", "plugin_toggleterm" }, { en = "Terminal", fr = "Terminal" },
				{ en = "Floating terminal: its frame deploys horizontally from its center (~170 ms) while the title decodes, and folds back when hidden. The terminal is never resized; you can type at once.", fr = "Terminal flottant : son cadre se déploie horizontalement depuis le centre (~170 ms) pendant que le titre se déchiffre, et se replie quand on le cache. Le terminal n'est jamais redimensionné ; on peut taper tout de suite." }),
			bool({ "animations", "plugin_oil" }, { en = "Oil explorer", fr = "Explorateur Oil" },
				{ en = "Floating explorer: its frame lights up, the title decodes on each folder, a scan line runs down each listing.", fr = "Explorateur flottant : le cadre s'illumine, le titre se déchiffre à chaque dossier, un balayage parcourt chaque liste." }),
			bool({ "animations", "plugin_which_key" }, { en = "which-key", fr = "which-key" },
				{ en = "Key popup deploys horizontally from its center, fast (~125 ms); its text stays still. Keys answer at once.", fr = "La fenêtre des raccourcis se déploie horizontalement depuis son centre, rapidement (~125 ms) ; son texte ne bouge pas. Les touches répondent immédiatement." }),
			bool({ "animations", "plugin_telescope" }, { en = "Telescope", fr = "Telescope" },
				{ en = "The picker opens from its center: the preview slides out from behind the search block, which stays in front (~180 ms). Nothing is resized; you can type at once.", fr = "La recherche s'ouvre depuis son centre : l'aperçu sort de derrière le bloc de recherche, qui reste devant (~180 ms). Rien n'est redimensionné ; on peut taper tout de suite." }),
			bool({ "animations", "plugin_noice" }, { en = "Command line", fr = "Ligne de commande" },
				{ en = "The command line's frame lights up briefly (Noice). Typing is never delayed.", fr = "Le cadre de la ligne de commande s'illumine brièvement (Noice). La saisie n'est jamais retardée." }),
			bool({ "animations", "plugin_lazy" }, { en = "Lazy & Mason", fr = "Lazy et Mason" },
				{ en = "Plugin and tool manager windows: frame glow and title decode.", fr = "Fenêtres des gestionnaires de plugins et d'outils : cadre lumineux et titre déchiffré." }),
			bool({ "animations", "plugin_hlchunk" }, { en = "Block frame", fr = "Cadre de bloc" },
				{ en = "The frame around the current block draws itself (hlchunk; restart needed).", fr = "Le cadre du bloc courant se dessine progressivement (hlchunk ; redémarrage nécessaire)." }, true),
			bool({ "visuals", "yank_fade" }, { en = "Copy fade", fr = "Fondu de copie" },
				{ en = "Copied text fades out instead of blinking.", fr = "Le texte copié s'estompe au lieu de clignoter." }),
			bool({ "editor", "animated_scroll" }, { en = "Animated scroll", fr = "Défilement animé" },
				{ en = "Ctrl-D / Ctrl-U / Ctrl-F / Ctrl-B glide instead of jumping.", fr = "Ctrl-D / Ctrl-U / Ctrl-F / Ctrl-B glissent au lieu de sauter." }),
			all_animations(true),
			all_animations(false),
		},
	},
	{
		icon = "\u{f009}", color = "Blue",
		title = { en = "Dashboard", fr = "Dashboard" },
		summary = { en = "start screen", fr = "écran d'accueil" },
		items = {
			{ kind = "string", path = { "dashboard", "title" }, label = { en = "Title", fr = "Titre" }, help = { en = "Text under the logo.", fr = "Texte sous le logo." } },
			enum({ "dashboard", "language" }, { en = "Language", fr = "Langue" },
				{ en = "Dashboard, leaderboard, update prompt and this panel.", fr = "Dashboard, leaderboard, mises à jour et ce panneau." }),
			enum({ "dashboard", "style" }, { en = "Style", fr = "Style" },
				{ en = "hud: live panels (cpu, memory, system, git) like btop · minimal: menu and recent files.", fr = "hud : panneaux en direct (cpu, mémoire, système, git) façon btop · minimal : menu et fichiers récents." }),
			enum({ "dashboard", "layout" }, { en = "Layout", fr = "Disposition" },
				{ en = "compact: title only, no logo.", fr = "compact : titre seul, sans logo." }),
			bool({ "dashboard", "show_logo" }, { en = "Show logo", fr = "Afficher le logo" }, { en = "MIVN ASCII logo.", fr = "Logo ASCII MIVN." }),
			bool({ "dashboard", "panels", "cpu" }, { en = "CPU panel", fr = "Panneau CPU" }, { en = "Processor load and its history (hud style).", fr = "Charge du processeur et son historique (style hud)." }),
			bool({ "dashboard", "panels", "memory" }, { en = "Memory panel", fr = "Panneau mémoire" }, { en = "Memory and swap in use (hud style).", fr = "Mémoire et swap utilisés (style hud)." }),
			bool({ "dashboard", "panels", "system" }, { en = "System panel", fr = "Panneau système" }, { en = "System, host, uptime, session, plugins and startup time (hud style).", fr = "Système, hôte, allumage, session, plugins et temps de démarrage (style hud)." }),
			bool({ "dashboard", "panels", "project" }, { en = "Project panel", fr = "Panneau projet" }, { en = "Folder, git branch, status and last commit (hud style).", fr = "Dossier, branche git, état et dernier commit (style hud)." }),
			bool({ "dashboard", "panels", "recent_files" }, { en = "Recent files", fr = "Fichiers récents" }, { en = "Last files opened, keys 1-7.", fr = "Derniers fichiers ouverts, touches 1-7." }),
			bool({ "dashboard", "tip" }, { en = "Tip", fr = "Astuce" }, { en = "A random tip under the panels.", fr = "Une astuce au hasard sous les panneaux." }),
			bool({ "dashboard", "key_hints" }, { en = "Key hints", fr = "Aide des touches" }, { en = "j k · ⏎ · 1-7 · q reminder at the bottom.", fr = "Rappel j k · ⏎ · 1-7 · q en bas." }),
			enum({ "dashboard", "meter_colors" }, { en = "Meter colors", fr = "Couleurs des jauges" },
				{ en = "theme: palette gradient, calm · heat: green → yellow → red with the load.", fr = "theme : dégradé de la palette, sobre · heat : vert → jaune → rouge selon la charge." }),
			bool({ "dashboard", "animation", "enabled" }, { en = "Animations", fr = "Animations" },
				{ en = "Opening from the center, logo wave, title glow, light sweep, gliding meters. Stats still refresh every second when off.", fr = "Ouverture depuis le centre, vague du logo, lueur du titre, balayage, jauges fluides. Désactivé, les stats se mettent quand même à jour chaque seconde." }),
			enum({ "dashboard", "animation", "effect" }, { en = "Effect", fr = "Effet" },
				{ en = "wave: every effect · glow: no logo wave · off: still.", fr = "wave : tous les effets · glow : sans vague du logo · off : immobile." }),
			{ kind = "number", path = { "dashboard", "animation", "fps" }, min = 4, max = 30, step = 2, unit = "fps",
				label = { en = "Frame rate", fr = "Images par seconde" }, help = { en = "Smoother when higher, lighter when lower.", fr = "Plus fluide si élevé, plus léger si bas." } },
			{ kind = "number", path = { "dashboard", "animation", "period_ms" }, min = 4000, max = 30000, step = 1000, unit = "ms",
				label = { en = "Glow duration", fr = "Durée de la lueur" }, help = { en = "Time for one pass across the title.", fr = "Durée d'un passage sur le titre." } },
			{ kind = "number", path = { "dashboard", "animation", "width" }, min = 1, max = 8, step = 1,
				label = { en = "Glow width", fr = "Largeur de la lueur" }, help = { en = "Lit letters on each side.", fr = "Lettres éclairées de chaque côté." } },
		},
	},
	{
		icon = "\u{f044}", color = "Green",
		title = { en = "Editing", fr = "Édition" },
		summary = { en = "auto-save, keys", fr = "sauvegarde, touches" },
		items = {
			bool({ "autosave", "enabled" }, { en = "Auto-save", fr = "Sauvegarde auto" },
				{ en = "Saves after you stop typing, never in Insert mode.", fr = "Enregistre quand vous arrêtez de taper, jamais en mode Insertion." }),
			{ kind = "number", path = { "autosave", "delay_ms" }, min = 50, max = 2000, step = 50, unit = "ms",
				label = { en = "Auto-save delay", fr = "Délai de sauvegarde" }, help = { en = "Wait before saving.", fr = "Attente avant d'enregistrer." } },
			{ kind = "number", path = { "key_history", "size" }, min = 1, max = 100, step = 1,
				label = { en = "Keys remembered", fr = "Touches mémorisées" }, help = { en = "Length of the key history.", fr = "Longueur de l'historique." } },
			bool({ "navigation", "disable_arrow_keys" }, { en = "Disable arrow keys", fr = "Désactiver les flèches" },
				{ en = "Learn HJKL: arrows do nothing. Turning it off has a price.", fr = "Apprendre HJKL : les flèches ne font rien. Les réactiver a un prix." }),
		},
	},
	{
		icon = "\u{e7c5}", color = "Purple",
		title = { en = "Editor", fr = "Éditeur" },
		summary = { en = "lines, indent, search", fr = "lignes, indentation, recherche" },
		items = {
			bool({ "editor", "wrap" }, { en = "Wrap long lines", fr = "Retour à la ligne" }, { en = "Long lines continue on the next screen line.", fr = "Les longues lignes continuent sur la ligne suivante." }),
			{ kind = "number", path = { "editor", "scrolloff" }, min = 0, max = 30, step = 1,
				label = { en = "Scroll margin", fr = "Marge de défilement" }, help = { en = "Lines kept visible above and below the cursor.", fr = "Lignes gardées visibles autour du curseur." } },
			{ kind = "number", path = { "editor", "tab_width" }, min = 1, max = 16, step = 1,
				label = { en = "Tab width", fr = "Largeur des tabulations" }, help = { en = "Columns per indent level.", fr = "Colonnes par niveau d'indentation." } },
			bool({ "editor", "expand_tabs" }, { en = "Indent with spaces", fr = "Indenter avec des espaces" }, { en = "Off: real tab characters.", fr = "Non : vraies tabulations." }),
			bool({ "editor", "system_clipboard" }, { en = "System clipboard", fr = "Presse-papiers système" },
				{ en = "y and p use the system clipboard.", fr = "y et p utilisent le presse-papiers du système." }),
			bool({ "editor", "mouse" }, { en = "Mouse", fr = "Souris" }, { en = "Click, scroll and select with the mouse.", fr = "Cliquer, défiler et sélectionner à la souris." }),
			bool({ "editor", "smart_case" }, { en = "Smart case search", fr = "Recherche intelligente" },
				{ en = "Ignore case unless the search has a capital.", fr = "Ignore la casse sauf si la recherche contient une majuscule." }),
			bool({ "editor", "highlight_yank" }, { en = "Flash copied text", fr = "Surligner la copie" }, { en = "Briefly highlight what you yank.", fr = "Surligne brièvement le texte copié." }),
			bool({ "editor", "restore_cursor" }, { en = "Remember position", fr = "Mémoriser la position" }, { en = "Reopen files where you left them.", fr = "Rouvre les fichiers là où vous étiez." }),
			bool({ "editor", "trim_whitespace" }, { en = "Trim trailing spaces", fr = "Supprimer les espaces finaux" }, { en = "Remove trailing spaces on save.", fr = "Supprime les espaces en fin de ligne à l'enregistrement." }),
			bool({ "editor", "incremental_selection" }, { en = "Select with Enter", fr = "Sélection avec Entrée" },
				{ en = "Enter selects the code under the cursor (word, expression, block…), each press goes one level wider; Backspace goes back. Off: Enter and Backspace move as usual.",
				fr = "Entrée sélectionne le code sous le curseur (mot, expression, bloc…), chaque appui élargit d'un niveau ; Retour arrière revient en arrière. Non : Entrée et Retour arrière déplacent comme d'habitude." }),
			bool({ "editor", "animated_scroll" }, { en = "Animated scrolling", fr = "Défilement animé" },
				{ en = "Ctrl-D / Ctrl-U / Ctrl-F / Ctrl-B glide instead of jumping.", fr = "Ctrl-D / Ctrl-U / Ctrl-F / Ctrl-B glissent au lieu de sauter." }),
			bool({ "editor", "smooth_scroll" }, { en = "Smooth scroll", fr = "Défilement fluide" }, { en = "Scroll wrapped lines screen line by screen line.", fr = "Fait défiler les lignes longues ligne d'écran par ligne d'écran." }),
			bool({ "editor", "search_highlight" }, { en = "Highlight search", fr = "Surligner la recherche" }, { en = "Keep matches highlighted after a search.", fr = "Garde les résultats surlignés après une recherche." }),
			bool({ "editor", "split_right" }, { en = "Split to the right", fr = "Diviser à droite" }, { en = ":vsplit opens the new window on the right.", fr = ":vsplit ouvre la nouvelle fenêtre à droite." }),
			bool({ "editor", "split_below" }, { en = "Split below", fr = "Diviser en dessous" }, { en = ":split opens the new window below.", fr = ":split ouvre la nouvelle fenêtre en dessous." }),
			bool({ "editor", "persistent_undo" }, { en = "Persistent undo", fr = "Annulation persistante" }, { en = "Undo history survives closing the file.", fr = "L'historique d'annulation survit à la fermeture du fichier." }),
			bool({ "editor", "spell" }, { en = "Spell check", fr = "Correcteur orthographique" }, { en = "Underline misspelled words.", fr = "Souligne les fautes d'orthographe." }),
			enum({ "editor", "spell_language" }, { en = "Spell language", fr = "Langue du correcteur" },
				{ en = "French asks once to download its dictionary.", fr = "Le français demande une fois de télécharger son dictionnaire." }),
			bool({ "editor", "inlay_hints" }, { en = "Inlay hints", fr = "Indices dans le code" }, { en = "Types and parameter names shown inside the code.", fr = "Types et noms de paramètres affichés dans le code." }),
			{ kind = "number", path = { "editor", "timeout_ms" }, min = 100, max = 3000, step = 100, unit = "ms",
				label = { en = "Key combo timeout", fr = "Délai des combinaisons" }, help = { en = "Time allowed to finish a key sequence.", fr = "Temps pour terminer une suite de touches." } },
			{ kind = "number", path = { "editor", "update_time_ms" }, min = 100, max = 10000, step = 100, unit = "ms",
				label = { en = "Idle delay", fr = "Délai d'inactivité" }, help = { en = "Idle time before checks such as reloading changed files.", fr = "Inactivité avant des vérifications comme recharger un fichier modifié." } },
		},
	},
	{
		icon = "\u{f0e4}", color = "Yellow",
		title = { en = "Diagnostics", fr = "Diagnostics" },
		summary = { en = "errors in the code", fr = "erreurs dans le code" },
		items = {
			bool({ "diagnostics", "virtual_text" }, { en = "Inline errors", fr = "Erreurs en ligne" }, { en = "Show diagnostics at the end of the line.", fr = "Affiche les diagnostics en fin de ligne." }),
			bool({ "diagnostics", "underline" }, { en = "Underline errors", fr = "Souligner les erreurs" }, { en = "Underline the faulty code.", fr = "Souligne le code fautif." }),
			bool({ "diagnostics", "update_in_insert" }, { en = "Errors while typing", fr = "Erreurs pendant la frappe" }, { en = "Refresh diagnostics in Insert mode.", fr = "Met à jour les diagnostics en mode Insertion." }),
			bool({ "diagnostics", "virtual_lines" }, { en = "Errors under the line", fr = "Erreurs sous la ligne" }, { en = "Full message below the code; replaces inline errors.", fr = "Message complet sous le code ; remplace les erreurs en ligne." }),
			bool({ "diagnostics", "severity_sort" }, { en = "Errors first", fr = "Erreurs d'abord" }, { en = "Errors drawn above warnings.", fr = "Les erreurs passent devant les avertissements." }),
			enum({ "diagnostics", "min_severity" }, { en = "Minimum severity", fr = "Gravité minimale" },
				{ en = "Hide diagnostics below this level.", fr = "Masque les diagnostics en dessous de ce niveau." }),
		},
	},
	{
		icon = "\u{f121}", color = "Blue",
		title = { en = "Languages", fr = "Langages" },
		summary = { en = "language servers", fr = "serveurs de langage" },
		items = {
			bool({ "languages", "python" }, "Python", { en = "pyright: completion, errors, go to definition.", fr = "pyright : complétion, erreurs, aller à la définition." }),
			bool({ "languages", "c" }, "C", { en = "clangd (shared with C++).", fr = "clangd (partagé avec C++)." }),
			bool({ "languages", "cpp" }, "C++", { en = "clangd (shared with C).", fr = "clangd (partagé avec C)." }),
			bool({ "languages", "lua" }, "Lua", { en = "lua_ls.", fr = "lua_ls." }),
			bool({ "languages", "bash" }, "Bash", { en = "bashls.", fr = "bashls." }),
			bool({ "languages", "javascript" }, "JavaScript", { en = "ts_ls (shared with TypeScript), Prettier on save.", fr = "ts_ls (partagé avec TypeScript), Prettier à la sauvegarde." }),
			bool({ "languages", "typescript" }, "TypeScript", { en = "ts_ls (shared with JavaScript), Prettier on save.", fr = "ts_ls (partagé avec JavaScript), Prettier à la sauvegarde." }),
			bool({ "languages", "html" }, "HTML", { en = "html + emmet (abbreviations), Prettier on save.", fr = "html + emmet (abréviations), Prettier à la sauvegarde." }),
			bool({ "languages", "css" }, "CSS", { en = "cssls + emmet, Prettier on save.", fr = "cssls + emmet, Prettier à la sauvegarde." }),
			bool({ "languages", "assembly" }, "Assembly", { en = "asm-lsp (install it with brew or cargo).", fr = "asm-lsp (à installer avec brew ou cargo)." }),
			bool({ "formatting", "python_long_lines" }, { en = "Python: wrap long lines", fr = "Python : couper les lignes longues" },
				{ en = "On save, lines over Flake8's limit (79, or the project's max-line-length) are wrapped: code by Ruff (Mason, lsp plugin on), comments between words. Restart if the conform plugin is off.",
					fr = "À l'enregistrement, les lignes au-delà de la limite de Flake8 (79, ou max-line-length du projet) sont coupées : le code par Ruff (Mason, extension lsp active), les commentaires entre les mots. Redémarrer si l'extension conform est désactivée." }),
			bool({ "language_servers", "uninstall_disabled" }, { en = "Uninstall when off", fr = "Désinstaller si désactivé" },
				{ en = "A language turned off also removes its server from Mason (frees disk space); turned back on, it is reinstalled.",
					fr = "Désactiver un langage désinstalle aussi son serveur (Mason, libère de la place) ; le réactiver le réinstalle." }),
		},
	},
	{
		icon = "\u{f12e}", color = "Green",
		title = { en = "Plugins", fr = "Extensions" },
		summary = { en = "on / off  ⟳", fr = "activer  ⟳" },
		items = {
			plugin("catppuccin", { en = "Color scheme.", fr = "Thème de couleurs." }),
			plugin("dashboard", { en = "Start screen.", fr = "Écran d'accueil." }),
			plugin("noice", { en = "Floating command line.", fr = "Ligne de commande flottante." }),
			plugin("which_key", { en = "Shows shortcuts after <Space>.", fr = "Affiche les raccourcis après <Espace>." }),
			plugin("hlchunk", { en = "Indent guides and current block.", fr = "Guides d'indentation et bloc courant." }),
			plugin("harpoon", { en = "Mark files, jump with <Space>1-5, list with <Space>h.", fr = "Marquer des fichiers, sauter avec <Espace>1-5, liste avec <Espace>h." }),
			plugin("flash", { en = "s + letters jumps anywhere on screen (replaces Vim's s).", fr = "s + lettres saute n'importe où à l'écran (remplace le s de Vim)." }),
			plugin("render_markdown", { en = "Pretty Markdown.", fr = "Rendu Markdown." }),
			plugin("telescope", { en = "Search files, text, buffers, Git.", fr = "Recherche de fichiers, texte, buffers, Git." }),
			plugin("oil", { en = "Edit folders like a text file.", fr = "Éditer les dossiers comme un fichier texte." }),
			plugin("toggleterm", { en = "Floating terminal (<Space>ot).", fr = "Terminal flottant (<Espace>ot)." }),
			plugin("undotree", { en = "Undo history panel, MIVN's own (<Space>u).", fr = "Panneau d'historique des modifications, propre à MIVN (<Espace>u)." }),
			plugin("auto_session", { en = "Save and restore sessions per folder.", fr = "Sessions par dossier." }),
			plugin("treesitter", { en = "Syntax highlighting and indentation.", fr = "Coloration syntaxique et indentation." }),
			plugin("lsp", { en = "Language servers (see Languages).", fr = "Serveurs de langage (voir Langages)." }),
			plugin("completion", { en = "Completion menu.", fr = "Menu de complétion." }),
			plugin("luasnip", { en = "Snippets: type a trigger, then <Tab>.", fr = "Snippets : tapez un déclencheur puis <Tab>." }),
			plugin("friendly_snippets", { en = "Extra community snippets.", fr = "Snippets communautaires." }),
			plugin("autopairs", { en = "Auto-close brackets and quotes.", fr = "Ferme automatiquement parenthèses et guillemets." }),
			plugin("conform", { en = "Format Python with Ruff on save.", fr = "Formate Python avec Ruff à l'enregistrement." }),
			plugin("lint", { en = "Warnings: Python (Flake8), Lua (selene).", fr = "Avertissements : Python (Flake8), Lua (selene)." }),
			plugin("python_debug", { en = "Python debugger (<Space>dd).", fr = "Débogueur Python (<Espace>dd)." }),
			bool({ "plugin_install", "uninstall_disabled" }, { en = "Uninstall when off", fr = "Désinstaller si désactivé" },
				{ en = "Deletes the files of disabled plugins (frees disk space); a plugin turned back on is reinstalled at the next start (needs internet).",
					fr = "Supprime les fichiers des extensions désactivées (libère de la place) ; une extension réactivée est réinstallée au prochain démarrage (connexion nécessaire)." }),
		},
	},
	{
		icon = "\u{f013}", color = "Red",
		title = { en = "Advanced", fr = "Avancé" },
		summary = { en = "profiles, updates, plugin options", fr = "profils, mises à jour, options" },
		items = {
			heading({ en = "Profiles", fr = "Profils" }),
			{ kind = "profile", label = { en = "Profile", fr = "Profil" },
				help = { en = "h / l switch profile at once, from the quietest (zen) to the busiest (demo), then default, then yours; \"custom\" brings your own settings back, \"modified\": none matches. What each one does: All profiles, below.",
					fr = "h / l changent de profil aussitôt, du plus calme (zen) au plus chargé (demo), puis default, puis les tiens ; « custom » rend tes propres réglages, « modifié » : aucun ne correspond. Ce que fait chacun : Tous les profils, ci-dessous." } },
			{ kind = "action", label = { en = "All profiles", fr = "Tous les profils" },
				help = { en = "The list of every profile (● = active), with previous to undo; Enter switches and the list stays open. Also <Space>op.",
					fr = "La liste de tous les profils (● = actif), avec previous pour annuler ; Entrée bascule et la liste reste ouverte. Aussi <Espace>op." },
				run = function()
					M.close()
					require("mivn.settings.profiles").pick_apply()
				end },
			{ kind = "action", label = { en = "Save settings as a profile", fr = "Enregistrer comme profil" },
				help = { en = "Keeps the settings of the moment under a name (not plugins, languages, installs or updates).", fr = "Garde les réglages actuels sous un nom (sauf extensions, langages, installations et mises à jour)." },
				run = function()
					M.close()
					require("mivn.settings.profiles").pick_save()
				end },
			{ kind = "action", label = { en = "Export a profile", fr = "Exporter un profil" },
				help = { en = "Writes a profile (or the current settings) to a file you can share.", fr = "Écrit un profil (ou les réglages actuels) dans un fichier à partager." },
				run = function()
					M.close()
					require("mivn.settings.profiles").pick_export()
				end },
			{ kind = "action", label = { en = "Import a profile", fr = "Importer un profil" },
				help = { en = "Adds a profile file to your profiles; only known settings are kept, and the file cannot reach Neovim or your files.", fr = "Ajoute un fichier de profil à tes profils ; seuls les réglages connus sont gardés, et le fichier n'a accès ni à Neovim ni à tes fichiers." },
				run = function()
					M.close()
					require("mivn.settings.profiles").pick_import()
				end },
			{ kind = "action", label = { en = "Delete a profile", fr = "Supprimer un profil" },
				help = { en = "Removes one of your saved profiles.", fr = "Supprime un de tes profils enregistrés." },
				run = function()
					M.close()
					require("mivn.settings.profiles").pick_delete()
				end },
			heading({ en = "Updates", fr = "Mises à jour" }),
			bool({ "updates", "check" }, { en = "Look for updates", fr = "Chercher les mises à jour" },
				{ en = "Checks in the background for a new MIVN version and offers to install it (git installs).", fr = "Cherche en arrière-plan une nouvelle version de MIVN et propose de l'installer (installation git)." }),
			{ kind = "number", path = { "updates", "interval_hours" }, min = 1, max = 720, step = 12, unit = "h",
				label = { en = "Check every", fr = "Vérifier toutes les" }, help = { en = "Hours between two background checks.", fr = "Heures entre deux vérifications en arrière-plan." } },
			{ kind = "action", label = { en = "Check for updates now", fr = "Chercher une mise à jour" },
				help = { en = "Same as :MivnUpdate.", fr = "Comme :MivnUpdate." },
				run = function()
					M.close()
					require("mivn.update").check({ manual = true })
				end },
			heading({ en = "File", fr = "Fichier" }),
			{ kind = "action", label = { en = "Open user_config.lua", fr = "Ouvrir user_config.lua" },
				help = { en = "Plugin options, LSP servers, Telescope layout… are edited in the file.", fr = "Options des extensions, serveurs LSP, Telescope… se règlent dans le fichier." },
				run = function()
					M.close()
					require("mivn.settings").open_file()
				end },
		},
	},
}

-- ─── Reading and writing values ─────────────────────────────────────────────

local function read(path)
	local value = require("mivn.settings").current()
	for _, key in ipairs(path or {}) do
		value = type(value) == "table" and value[key] or nil
	end
	return value
end

local function write(item, value)
	local settings = require("mivn.settings")
	if settings.set(item.path, value) then
		state.flash = item
		language = settings.current().dashboard.language
	end
	vim.schedule(function()
		if view then M.refresh() end
	end)
end

-- ─── Changing values ────────────────────────────────────────────────────────

-- Profiles the "Profile" row cycles through ("previous" is the undo, not a step).
local function profile_names()
	return vim.tbl_filter(function(name) return name ~= "previous" end, require("mivn.settings.profiles").names())
end

-- The profile the settings match: the last one switched to here if it still
-- matches, else the first that does; nil = "custom".
local function active_profile()
	local profiles = require("mivn.settings.profiles")
	if state.profile and profiles.is_active(state.profile) then
		return state.profile
	end
	for _, name in ipairs(profile_names()) do
		if profiles.is_active(name) then
			return name
		end
	end
end

local function change(item, direction)
	if item.kind == "action" then
		item.run() -- actions have no value to read
		return
	end
	if item.kind == "profile" then
		-- Several profiles can match the same settings (demo and default with the
		-- defaults; perf within minimal): the row shows the one chosen here.
		local names, active = profile_names(), active_profile()
		local position = active and vim.fn.index(names, active) + 1 or (direction == -1 and 1 or 0)
		position = (position - 1 + (direction or 1)) % #names + 1
		require("mivn.settings.profiles").apply(names[position])
		state.profile = names[position]
		state.flash = item
		vim.schedule(function()
			if view then M.refresh() end
		end)
		return
	end
	local value = read(item.path)
	if item.kind == "bool" then
		write(item, not value)
	elseif item.kind == "enum" then
		local position = 1
		for index, option in ipairs(item.values) do
			if option == value then
				position = index
			end
		end
		write(item, item.values[(position - 1 + (direction or 1)) % #item.values + 1])
	elseif item.kind == "number" then
		if direction then
			write(item, math.max(item.min, math.min(item.max, (value or item.min) + direction * item.step)))
			return
		end
		vim.ui.input({ prompt = tr(item.label) .. " (" .. item.min .. "–" .. item.max .. "): ", default = tostring(value) }, function(input)
			local number = tonumber(input or "")
			if number then
				write(item, math.floor(math.max(item.min, math.min(item.max, number))))
			end
		end)
	elseif item.kind == "color" or item.kind == "string" then
		vim.ui.input({ prompt = tr(item.label) .. ": ", default = value }, function(input)
			if not input or input == "" then
				return
			end
			if item.kind == "color" then
				input = input:upper():gsub("^([^#])", "#%1")
				if not input:match("^#%x%x%x%x%x%x$") then
					vim.notify("MIVN: colors look like #CBA6F7", vim.log.levels.WARN)
					return
				end
			end
			write(item, input)
		end)
	end
end

-- ─── Search ─────────────────────────────────────────────────────────────────

-- English and French texts of an entry (plain strings, like plugin names, as is).
local function both(entry)
	if type(entry) ~= "table" then
		return entry or ""
	end
	return (entry.en or "") .. " " .. (entry.fr or "")
end

local function filtering()
	return state.query ~= nil and state.query ~= ""
end

-- Items whose label, help or section title contain every word of the query
-- (English and French texts); label matches come first.
local function matching()
	local words = vim.split(state.query:lower(), "%s+", { trimempty = true })
	local found = {}
	for section_index, section in ipairs(sections) do
		for item_index, item in ipairs(section.items) do
			if item.kind ~= "heading" then
				local label = both(item.label):lower()
				local rest = (both(item.help) .. " " .. both(section.title)):lower()
				local score = 1 ---@type integer?
				for _, word in ipairs(words) do
					if not label:find(word, 1, true) then
						score = rest:find(word, 1, true) and 2 or nil
						if not score then
							break
						end
					end
				end
				if score then
					found[#found + 1] = { section = section_index, item = item, score = score, order = #found }
				end
			end
		end
	end
	table.sort(found, function(a, b)
		if a.score ~= b.score then
			return a.score < b.score
		end
		return a.order < b.order
	end)
	return found
end

-- ─── Drawing ────────────────────────────────────────────────────────────────

local function width_of(value)
	return vim.fn.strdisplaywidth(value)
end

local function wrap(value, max)
	local lines, current = {}, ""
	for word in value:gmatch("%S+") do
		local candidate = current == "" and word or current .. " " .. word
		if current ~= "" and width_of(candidate) > max then
			lines[#lines + 1] = current
			current = word
		else
			current = candidate
		end
	end
	lines[#lines + 1] = current
	return lines
end

-- Returns the value as highlighted segments.
local function display(item)
	local value = read(item.path or {})
	if item.kind == "profile" then
		local active = active_profile()
		return { { "‹ ", "MivnPanelMuted" }, { active or tr({ en = "modified", fr = "modifié" }), active and "MivnPanelValue" or "MivnPanelMuted" }, { " ›", "MivnPanelMuted" } }
	end
	if item.kind == "bool" then
		return value and { { "● " .. tr(text.on), "MivnPanelOn" } } or { { "○ " .. tr(text.off), "MivnPanelOff" } }
	elseif item.kind == "enum" or item.kind == "number" then
		return { { "‹ ", "MivnPanelMuted" }, { tostring(value) .. (item.unit and (" " .. item.unit) or ""), "MivnPanelValue" }, { " ›", "MivnPanelMuted" } }
	elseif item.kind == "color" then
		value = tostring(value or "#000000")
		local swatch = "MivnPanelSwatch" .. value:sub(2)
		vim.api.nvim_set_hl(0, swatch, { fg = value })
		return { { "██ ", swatch }, { value, "MivnPanelValue" } }
	elseif item.kind == "string" then
		value = tostring(value or "")
		local shown = #value > 24 and (value:sub(1, 23) .. "…") or value
		return { { "“" .. shown .. "”", "MivnPanelValue" } }
	end
	return { { " ⏎ ", "MivnPanelKey" } }
end

local function build(width, open)
	local lines, marks, rows = {}, {}, {}
	local inner = width - padding * 2
	local function add(segments, line_hl)
		local row, line = #lines, ""
		for _, segment in ipairs(segments) do
			if segment[2] and segment[1] ~= "" then
				marks[#marks + 1] = { row, #line, #line + #segment[1], segment[2] }
			end
			line = line .. segment[1]
		end
		lines[#lines + 1] = line
		if line_hl then
			marks[#marks + 1] = { row, nil, nil, line_hl }
		end
		return row
	end
	-- Left part, dotted leader, right part: like the leaderboard rows.
	-- Too long for the window (narrow terminal, long translation): the longest
	-- text segment of the row is shortened with "…" so the row always fits.
	local function shorten(segments, excess)
		local longest
		for _, segment in ipairs(segments) do
			if segment[2] and segment[2] ~= "MivnPanelRule" and (not longest or width_of(segment[1]) > width_of(longest[1])) then
				longest = segment
			end
		end
		if not longest then
			return
		end
		local keep = math.max(width_of(longest[1]) - excess - 1, 0)
		local cut = vim.fn.strcharpart(longest[1], 0, keep)
		while width_of(cut) > keep do
			cut = vim.fn.strcharpart(cut, 0, vim.fn.strchars(cut) - 1)
		end
		longest[1] = keep > 0 and (cut .. "…") or ""
	end
	local function row_with_value(left, right, label_col)
		local function measure()
			local used = 0
			for _, segment in ipairs(left) do
				used = used + width_of(segment[1])
			end
			for _, segment in ipairs(right) do
				used = used + width_of(segment[1])
			end
			return used
		end
		local used = measure()
		for pass = 1, 2 do
			local excess = used + 3 - (width - padding)
			if excess <= 0 then
				break
			end
			-- Shorten the right part (summary / value) first, then the label.
			shorten((pass == 1 and #right > 0) and right or left, excess)
			used = measure()
		end
		local leader = math.max(width - padding - used - 2, 1)
		local segments = vim.list_extend(left, { { " " }, { string.rep("·", leader), "MivnPanelRule" }, { " " } })
		return vim.list_extend(segments, right), label_col
	end

	add({})
	local subtitle = tr(text.subtitle)
	add({ { string.rep(" ", math.floor((width - width_of(subtitle)) / 2)) }, { subtitle, "MivnPanelSubtle" } })
	add({})

	local pad = string.rep(" ", padding)
	-- Search line: a hint until `/` is pressed, then the query.
	if state.query == nil then
		add({ { pad }, { " / ", "MivnPanelKey" }, { "  " }, { tr(text.search_hint), "MivnPanelMuted" } })
	else
		add({ { pad }, { " / ", "MivnPanelKeyActive" }, { "  " }, { state.query, "MivnPanelValue" },
			{ state.typing and "▏" or "", "MivnPanelMarker" } })
	end
	add({})
	local results = filtering() and matching() or nil
	for section_index, section in ipairs(results and {} or sections) do
		local hovered = #rows + 1 == state.hovered
		local is_open = open == section_index
		local left = {
			{ pad }, { hovered and "▌" or " ", "MivnPanelMarker" }, { "  " },
			{ " " .. section_key(section_index) .. " ", hovered and "MivnPanelKeyActive" or "MivnPanelKey" }, { "  " },
		}
		if require("mivn.settings").current().visuals.menu_icons then
			vim.list_extend(left, { { section.icon, "DashboardIcon" .. section.color }, { "  " } })
		end
		local col = 0
		for _, segment in ipairs(left) do
			col = col + #segment[1]
		end
		table.insert(left, { tr(section.title), is_open and "MivnPanelSectionOpen" or "MivnPanelSection" })
		local segments = row_with_value(left, {
			{ tr(section.summary), "MivnPanelSubtle" },
			{ is_open and " ▾" or " ▸", is_open and "MivnPanelSectionOpen" or "MivnPanelMuted" },
		})
		local row = add(segments, hovered and "MivnPanelHover" or nil)
		rows[#rows + 1] = { row = row, col = col, section = section_index }

		if is_open then
			for _, item in ipairs(section.items) do
				if item.kind == "heading" then
					add({ { pad .. "     " }, { tr(item.label), "MivnPanelSectionOpen" } })
				else
					local item_hovered = #rows + 1 == state.hovered
					local item_left = { { pad .. "      " }, { item_hovered and "▌" or " ", "MivnPanelMarker" }, { " " } }
					local item_col = #item_left[1][1] + #item_left[2][1] + 1
					table.insert(item_left, { tr(item.label), "MivnPanelLabel" })
					local item_row = add(row_with_value(item_left, display(item)), item_hovered and "MivnPanelHover" or nil)
					rows[#rows + 1] = { row = item_row, col = item_col, section = section_index, item = item }
				end
			end
			add({})
		end
	end

	-- Search results: every match, with its section in front.
	if results then
		for _, result in ipairs(results) do
			local item_hovered = #rows + 1 == state.hovered
			local item_left = { { pad .. "  " }, { item_hovered and "▌" or " ", "MivnPanelMarker" }, { " " } }
			local item_col = #item_left[1][1] + #item_left[2][1] + 1
			table.insert(item_left, { tr(sections[result.section].title) .. " › ", "MivnPanelMuted" })
			table.insert(item_left, { tr(result.item.label), "MivnPanelLabel" })
			local item_row = add(row_with_value(item_left, display(result.item)), item_hovered and "MivnPanelHover" or nil)
			rows[#rows + 1] = { row = item_row, col = item_col, section = result.section, item = result.item }
		end
		if #results == 0 then
			add({ { pad .. "   " }, { tr(text.no_results), "MivnPanelMuted" } })
		end
	end

	-- Feedback: a standalone, highlighted row under the sections.
	add({})
	local feedback_hovered = #rows + 1 == state.hovered
	local feedback_left = { { pad }, { feedback_hovered and "▌" or " ", "MivnPanelMarker" }, { " " } }
	local feedback_col = #pad + #feedback_left[2][1] + 1
	local feedback_label = " ✉  " .. tr(text.feedback) .. " "
	table.insert(feedback_left, { feedback_label, "MivnPanelFeedback" })
	local feedback_row = add(row_with_value(feedback_left, { { " m ", "MivnPanelKey" } }), feedback_hovered and "MivnPanelHover" or nil)
	rows[#rows + 1] = { row = feedback_row, col = feedback_col, feedback = true }

	return lines, marks, rows
end

-- ─── Help area ──────────────────────────────────────────────────────────────
-- The help of the hovered row lives in its own window, docked at the bottom
-- of the panel, so it stays whole and in view however long the open section
-- is (the list scrolls above it). Its height is the longest help of all, so
-- the panel never jumps from one row to the next.

local help_heights = {} -- cache: "<width>:<language>" → lines

local function help_height(width)
	local key = width .. ":" .. language
	if not help_heights[key] then
		local inner, longest = width - padding * 2, #wrap(tr(text.feedback_help), width - padding * 2)
		for _, section in ipairs(sections) do
			for _, item in ipairs(section.items) do
				if item.help then
					longest = math.max(longest, #wrap(tr(item.help), inner) + 1) -- + "restart" / "saved"
				end
			end
		end
		help_heights[key] = 3 + math.max(longest, 3) -- blank, rule, blank, text
	end
	return help_heights[key]
end

local function build_help(width, rows)
	local lines, marks = {}, {}
	local inner, pad = width - padding * 2, string.rep(" ", padding)
	local function add(segments)
		local line = ""
		for _, segment in ipairs(segments) do
			if segment[2] and segment[1] ~= "" then
				marks[#marks + 1] = { #lines, #line, #line + #segment[1], segment[2] }
			end
			line = line .. segment[1]
		end
		lines[#lines + 1] = line
	end
	add({})
	add({ { pad }, { string.rep("─", inner), "MivnPanelRule" } })
	add({})
	local current = rows[state.hovered]
	if current and current.feedback then
		for _, line in ipairs(wrap(tr(text.feedback_help), inner)) do
			add({ { pad }, { line, "MivnPanelLabel" } })
		end
	elseif current and current.item then
		for _, line in ipairs(wrap(tr(current.item.help), inner)) do
			add({ { pad }, { line, "MivnPanelLabel" } })
		end
		if current.item.restart then
			add({ { pad }, { tr(text.restart), "MivnPanelRestart" } })
		elseif state.flash == current.item then
			add({ { pad }, { tr(text.saved), "MivnPanelOn" } })
		end
	elseif current then
		local section = sections[current.section]
		local count = #vim.tbl_filter(function(item) return item.kind ~= "heading" end, section.items)
		add({ { pad }, { count .. "  ·  " .. tr(section.summary), "MivnPanelSubtle" } })
	end
	return lines, marks
end

local function is_open()
	return view and vim.api.nvim_win_is_valid(view.win) and vim.api.nvim_buf_is_valid(view.buf)
end

local geometry -- defined below (needs build)
local resizing

-- Docks the help window on the last rows of the panel (hidden while the
-- panel is still growing open; settle() shows it once it is done).
local function place_help()
	if not (is_open() and view.help_win and vim.api.nvim_win_is_valid(view.help_win)) then
		return
	end
	local height = vim.api.nvim_win_get_height(view.win)
	local help = math.min(help_height(view.width), height)
	vim.api.nvim_win_set_config(view.help_win, {
		relative = "win", win = view.win, row = height - help, col = 0,
		width = vim.api.nvim_win_get_width(view.win), height = math.max(help, 1),
		hide = float.opening[view.win] ~= nil,
	})
end

local function settle()
	if not is_open() then
		return
	end
	if float.opening[view.win] then
		return vim.defer_fn(settle, 40)
	end
	place_help()
end

-- Follows the content height when a section opens or closes: glides with
-- animations on, jumps otherwise.
local function fit_height()
	local target = geometry()
	local current = vim.api.nvim_win_get_height(view.win)
	if target.height == current or target.width ~= view.width then
		return
	end
	if resizing then
		resizing:stop()
	end
	local win = view.win
	if float.opening[win] then
		-- Still opening: grow straight to the new size.
		float.opening[win](float.center(target.width, target.height))
		return
	end
	local function place(height)
		local layout = float.center(target.width, height)
		vim.api.nvim_win_set_config(win, { relative = "editor", row = layout.row, col = layout.col, width = layout.width, height = height })
		place_help()
	end
	local animate = require("mivn.ui.animate")
	if not animate.on() then
		return place(target.height)
	end
	resizing = animate.run(math.min(animate.duration(), 220), function(p)
		if not vim.api.nvim_win_is_valid(win) then
			error("closed")
		end
		place(math.floor(current + (target.height - current) * p + 0.5))
	end, function()
		resizing = nil
		if is_open() then
			local cursor = vim.api.nvim_win_get_cursor(win)
			vim.api.nvim_win_call(win, function() vim.fn.winrestview({ topline = 1 }) end)
			pcall(vim.api.nvim_win_set_cursor, win, cursor)
		end
	end)
end

local function render()
	if not is_open() then
		return
	end
	if view.opened then
		fit_height()
	end
	local lines, marks, rows = build(view.width, state.open)
	view.rows = rows
	state.hovered = math.max(1, math.min(state.hovered, #rows))
	-- Blank lines under the list, as tall as the help window docked over them:
	-- the last rows can scroll above it, and the cursor never goes under it.
	local help = help_height(view.width)
	vim.wo[view.win].scrolloff = help
	vim.bo[view.buf].modifiable = true
	vim.api.nvim_buf_set_lines(view.buf, 0, -1, false, vim.list_extend(vim.deepcopy(lines), vim.fn["repeat"]({ "" }, help)))
	vim.bo[view.buf].modifiable = false
	if view.help_buf and vim.api.nvim_buf_is_valid(view.help_buf) then
		local help_lines, help_marks = build_help(view.width, rows)
		vim.bo[view.help_buf].modifiable = true
		vim.api.nvim_buf_set_lines(view.help_buf, 0, -1, false, help_lines)
		vim.bo[view.help_buf].modifiable = false
		vim.api.nvim_buf_clear_namespace(view.help_buf, namespace, 0, -1)
		for _, mark in ipairs(help_marks) do
			vim.api.nvim_buf_set_extmark(view.help_buf, namespace, mark[1], mark[2], { end_col = mark[3], hl_group = mark[4], priority = 200 })
		end
		place_help()
	end
	vim.api.nvim_buf_clear_namespace(view.buf, namespace, 0, -1)
	for _, mark in ipairs(marks) do
		if mark[2] then
			vim.api.nvim_buf_set_extmark(view.buf, namespace, mark[1], mark[2], { end_col = mark[3], hl_group = mark[4], priority = 200 })
		else
			vim.api.nvim_buf_set_extmark(view.buf, namespace, mark[1], 0, { line_hl_group = mark[4], priority = 100 })
		end
	end
	local target = rows[state.hovered]
	if target then
		view.moving = true
		vim.api.nvim_win_set_cursor(view.win, { target.row + 1, target.col })
		view.moving = false
		local char = vim.fn.strcharpart(lines[target.row + 1]:sub(target.col + 1), 0, 1)
		if char ~= "" then
			vim.api.nvim_buf_set_extmark(view.buf, namespace, target.row, target.col, {
				end_col = target.col + #char, hl_group = "MivnPanelCursorChar", priority = 300,
			})
		end
	end
end

M.refresh = render

local function hover(index)
	state.hovered = (index - 1) % #view.rows + 1
	state.flash = nil
	render()
end

local function toggle_section(index)
	state.open = state.open ~= index and index or nil
	state.flash = nil
	render()
	for position, row in ipairs(view.rows) do
		if row.section == index and not row.item then
			state.hovered = position
		end
	end
	render()
end

local function activate(direction)
	local row = view.rows[state.hovered]
	if not row then
		return
	end
	if row.feedback then
		if direction ~= -1 then
			M.feedback()
		end
		return
	end
	if not row.item then
		if direction == -1 then
			state.open = nil
			render()
		elseif direction ~= 1 or state.open ~= row.section then
			toggle_section(row.section)
		end
		return
	end
	if direction == -1 and row.item.kind ~= "enum" and row.item.kind ~= "number" and row.item.kind ~= "bool" and row.item.kind ~= "profile" then
		if not filtering() then
			toggle_section(row.section) -- h on a text item folds back to its section
		end
		return
	end
	change(row.item, direction)
	vim.schedule(render)
end

local function jump_section(step)
	if filtering() then
		return
	end
	local current = view.rows[state.hovered] and view.rows[state.hovered].section or #sections
	local target = (current - 1 + step) % #sections + 1
	for position, row in ipairs(view.rows) do
		if row.section == target and not row.item then
			hover(position)
		end
	end
end

-- `/`: type to filter every setting. Enter keeps the filtered list (j/k, Enter,
-- h/l work on it), Esc clears the filter. Reads keys itself (getcharstr) so
-- the panel's single-key mappings don't swallow what is typed.
local function search()
	if not is_open() then
		return
	end
	state.query = state.query or ""
	state.typing, state.flash = true, nil
	local keys = {
		escape = "\27", accept = "\r", clear = "\21", word = "\23",
		back = { vim.keycode("<BS>"), "\127", "\8" },
		down = { vim.keycode("<Down>"), "\14", "\10" },
		up = { vim.keycode("<Up>"), "\16" },
	}
	local function drawn()
		render()
		vim.cmd.redraw()
	end
	state.hovered = 1
	drawn()
	while is_open() do
		local ok, key = pcall(vim.fn.getcharstr)
		if not ok or key == keys.escape then
			state.query = nil
			break
		elseif key == keys.accept then
			if state.query == "" then
				state.query = nil
			end
			break
		end
		local before = state.query
		if vim.tbl_contains(keys.back, key) then
			state.query = vim.fn.strcharpart(before, 0, math.max(vim.fn.strchars(before) - 1, 0))
		elseif key == keys.clear then
			state.query = ""
		elseif key == keys.word then
			state.query = before:gsub("%s*%S*$", "")
		elseif vim.tbl_contains(keys.down, key) then
			state.hovered = state.hovered + 1
		elseif vim.tbl_contains(keys.up, key) then
			state.hovered = state.hovered - 1
		elseif (key:byte(1) or 0) >= 32 and key:byte(1) ~= 128 then
			state.query = before .. key
		end
		if state.query ~= before then
			state.hovered = 1
		end
		if is_open() then
			state.hovered = (state.hovered - 1) % math.max(#view.rows, 1) + 1
			drawn()
		end
	end
	state.typing = false
	if is_open() then
		state.hovered = 1
		render()
	end
end

-- Tallest possible panel (largest section open), so the window never resizes.
-- Window fitted to its content (the open section included), centered.
function geometry()
	local columns, lines = vim.o.columns, vim.o.lines - vim.o.cmdheight - 1
	local width = math.max(math.min(72, columns - 6), math.min(columns - 2, 40))
	local help = help_height(width)
	return float.center(width, math.max(math.min(#(build(width, state.open)) + help, lines - 4), help + 2))
end

local function footer(width)
	return float.hints({ { "j/k", tr(text.move) }, { "⏎", tr(text.change) }, { "h/l", tr(text.adjust) }, { "/", tr(text.search) }, { "q", tr(text.close) }, { "m", tr(text.feedback_key) }, { "e", tr(text.file) } }, width)
end

local function map_keys(buf)
	local function map(lhs, rhs, desc)
		vim.keymap.set("n", lhs, rhs, { buffer = buf, nowait = true, silent = true, desc = "Settings: " .. desc })
	end
	map("j", function() hover(state.hovered + vim.v.count1) end, "next")
	map("k", function() hover(state.hovered - vim.v.count1) end, "previous")
	map("<Tab>", function() jump_section(1) end, "next section")
	map("<S-Tab>", function() jump_section(-1) end, "previous section")
	map("gg", function() hover(1) end, "first")
	map("G", function() hover(#view.rows) end, "last")
	for _, key in ipairs({ "<CR>", "<Space>", "<2-LeftMouse>" }) do
		map(key, function() activate() end, "open / change")
	end
	map("l", function() activate(1) end, "open / next value")
	map("h", function() activate(-1) end, "close / previous value")
	if not require("mivn.settings").current().navigation.disable_arrow_keys then
		map("<Down>", function() hover(state.hovered + 1) end, "next")
		map("<Up>", function() hover(state.hovered - 1) end, "previous")
		map("<Right>", function() activate(1) end, "next value")
		map("<Left>", function() activate(-1) end, "previous value")
	end
	for index = 1, #sections do
		map(section_key(index), function()
			if filtering() then
				return
			end
			state.open = nil
			toggle_section(index)
		end, "section " .. section_key(index))
	end
	map("/", search, "search")
	map("m", function() M.feedback() end, "report a bug / suggest a feature")
	map("e", function()
		M.close()
		require("mivn.settings").open_file()
	end, "edit file")
	map("q", M.close, "close")
	map("<Esc>", function()
		if state.query ~= nil then
			state.query = nil -- first Esc clears the filter
			state.hovered = 1
			render()
		else
			M.close()
		end
	end, "clear search / close")
end

function M.feedback()
	M.close()
	vim.schedule(function() require("mivn.feedback").open() end)
end

function M.close()
	vim.api.nvim_clear_autocmds({ group = group })
	if view then
		if view.help_win and vim.api.nvim_win_is_valid(view.help_win) then
			vim.api.nvim_win_close(view.help_win, true)
		end
		float.close(view.win)
		float.wipe(view.buf)
		float.wipe(view.help_buf)
	end
	view = nil
end

function M.open()
	if is_open() then
		vim.api.nvim_set_current_win(view.win)
		return
	end
	language = require("mivn.settings").current().dashboard.language
	state.query, state.typing = nil, false
	local buf = float.buffer("mivn_settings")
	local layout = geometry()
	local win = float.open(buf, { layout = layout, title = tr(text.title) })
	vim.api.nvim_win_set_config(win, { footer = footer(layout.width), footer_pos = "center" })
	view = { buf = buf, win = win, width = layout.width, rows = {} }
	-- Help window (see "Help area"), shown once the panel has finished opening.
	view.help_buf = float.buffer()
	view.help_win = vim.api.nvim_open_win(view.help_buf, false, {
		relative = "win", win = win, row = 0, col = 0, width = layout.width, height = 1,
		style = "minimal", focusable = false, zindex = 51, hide = true,
	})
	vim.wo[view.help_win].winhighlight = float.winhighlight()
	vim.wo[view.help_win].wrap = false
	map_keys(buf)
	render()
	settle()
	view.opened = true -- later renders follow the content height (fit_height)

	vim.api.nvim_create_autocmd("CursorMoved", {
		group = group,
		buffer = buf,
		callback = function()
			if view.moving then
				return
			end
			-- Mouse clicks snap to the nearest row.
			local row = vim.api.nvim_win_get_cursor(win)[1] - 1
			local nearest, distance = state.hovered, math.huge
			for index, position in ipairs(view.rows) do
				if math.abs(position.row - row) < distance then
					nearest, distance = index, math.abs(position.row - row)
				end
			end
			hover(nearest)
		end,
	})
	-- vim.ui.input opens its own window: only close when focus goes to a normal window.
	vim.api.nvim_create_autocmd("WinEnter", {
		group = group,
		callback = function()
			if is_open() and vim.api.nvim_get_current_win() ~= win and vim.api.nvim_win_get_config(0).relative == "" then
				M.close()
			end
		end,
	})
	vim.api.nvim_create_autocmd("VimResized", {
		group = group,
		callback = function()
			if is_open() then
				local resized = geometry()
				view.width = resized.width
				vim.api.nvim_win_set_config(win, vim.tbl_extend("force", resized, { footer = footer(resized.width), footer_pos = "center" }))
				render()
			end
		end,
	})
end

return M
