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
local state = { open = nil, hovered = 1 }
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

local function plugin(name, help)
	return bool({ "plugins", name }, name, help, true)
end

local sections = {
	{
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
		title = { en = "Styles", fr = "Styles" },
		summary = { en = "look of each part", fr = "apparence de chaque élément" },
		items = {
			style("borders", { en = "Window borders", fr = "Bordures des fenêtres" },
				{ en = "Every popup: rounded, single, double, bold or solid (filled).", fr = "Toutes les fenêtres : arrondies, simples, doubles, épaisses ou pleines." }),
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
			bool({ "dashboard", "animation", "enabled" }, { en = "Animations", fr = "Animations" },
				{ en = "Logo wave, title glow, light sweep, gliding meters. Stats still refresh every second when off.", fr = "Vague du logo, lueur du titre, balayage, jauges fluides. Désactivé, les stats se mettent quand même à jour chaque seconde." }),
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
		title = { en = "Editing", fr = "Édition" },
		summary = { en = "auto-save, keys", fr = "sauvegarde, touches" },
		items = {
			bool({ "autosave", "enabled" }, { en = "Auto-save", fr = "Sauvegarde auto" },
				{ en = "Saves after you stop typing, never in Insert mode.", fr = "Enregistre quand vous arrêtez de taper, jamais en mode Insertion." }),
			{ kind = "number", path = { "autosave", "delay_ms" }, min = 50, max = 2000, step = 50, unit = "ms",
				label = { en = "Auto-save delay", fr = "Délai de sauvegarde" }, help = { en = "Wait before saving.", fr = "Attente avant d'enregistrer." } },
			bool({ "key_history", "enabled" }, { en = "Key history", fr = "Historique des touches" },
				{ en = "Recent keys on the right of the status line.", fr = "Touches récentes à droite de la barre d'état." }),
			{ kind = "number", path = { "key_history", "size" }, min = 1, max = 100, step = 1,
				label = { en = "Keys remembered", fr = "Touches mémorisées" }, help = { en = "Length of the key history.", fr = "Longueur de l'historique." } },
			bool({ "navigation", "disable_arrow_keys" }, { en = "Disable arrow keys", fr = "Désactiver les flèches" },
				{ en = "Learn HJKL: arrows do nothing. Turning it off has a price.", fr = "Apprendre HJKL : les flèches ne font rien. Les réactiver a un prix." }),
		},
	},
	{
		title = { en = "Editor", fr = "Éditeur" },
		summary = { en = "lines, indent, search", fr = "lignes, indentation, recherche" },
		items = {
			bool({ "editor", "relative_numbers" }, { en = "Relative line numbers", fr = "Numéros relatifs" },
				{ en = "Numbers count from the cursor line, handy for 5j / 3k.", fr = "Numéros comptés depuis le curseur, pratique pour 5j / 3k." }),
			bool({ "editor", "cursorline" }, { en = "Cursor line", fr = "Ligne du curseur" }, { en = "Highlight the cursor's line (look: Appearance › Cursor line style).", fr = "Met en valeur la ligne du curseur (aspect : Apparence › Style de la ligne du curseur)." }),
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
			bool({ "editor", "line_numbers" }, { en = "Line numbers", fr = "Numéros de ligne" }, { en = "Show line numbers.", fr = "Affiche les numéros de ligne." }),
			{ kind = "number", path = { "editor", "number_accent_every" }, min = 0, max = 20, step = 1,
				label = { en = "Accent every N lines", fr = "Accent toutes les N lignes" }, help = { en = "Color every Nth line number. 0 = never.", fr = "Colore un numéro sur N. 0 = jamais." } },
			{ kind = "number", path = { "editor", "color_column" }, min = 0, max = 200, step = 10,
				label = { en = "Column guide", fr = "Guide de colonne" }, help = { en = "Vertical line at this column (e.g. 80). 0 = off.", fr = "Ligne verticale à cette colonne (ex. 80). 0 = aucune." } },
			bool({ "editor", "show_invisibles" }, { en = "Show invisibles", fr = "Caractères invisibles" }, { en = "Show tabs → and trailing spaces ·.", fr = "Affiche tabulations → et espaces finaux ·." }),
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
		title = { en = "Diagnostics & status bar", fr = "Diagnostics et barre d'état" },
		summary = { en = "errors, bottom bar", fr = "erreurs, barre du bas" },
		items = {
			bool({ "diagnostics", "virtual_text" }, { en = "Inline errors", fr = "Erreurs en ligne" }, { en = "Show diagnostics at the end of the line.", fr = "Affiche les diagnostics en fin de ligne." }),
			bool({ "diagnostics", "underline" }, { en = "Underline errors", fr = "Souligner les erreurs" }, { en = "Underline the faulty code.", fr = "Souligne le code fautif." }),
			bool({ "diagnostics", "update_in_insert" }, { en = "Errors while typing", fr = "Erreurs pendant la frappe" }, { en = "Refresh diagnostics in Insert mode.", fr = "Met à jour les diagnostics en mode Insertion." }),
			bool({ "diagnostics", "virtual_lines" }, { en = "Errors under the line", fr = "Erreurs sous la ligne" }, { en = "Full message below the code; replaces inline errors.", fr = "Message complet sous le code ; remplace les erreurs en ligne." }),
			bool({ "diagnostics", "severity_sort" }, { en = "Errors first", fr = "Erreurs d'abord" }, { en = "Errors drawn above warnings.", fr = "Les erreurs passent devant les avertissements." }),
			enum({ "diagnostics", "min_severity" }, { en = "Minimum severity", fr = "Gravité minimale" },
				{ en = "Hide diagnostics below this level.", fr = "Masque les diagnostics en dessous de ce niveau." }),
			enum({ "statusline", "file_name" }, { en = "Status bar file name", fr = "Nom du fichier (barre)" },
				{ en = "name, path in the project, or full path.", fr = "nom, chemin dans le projet, ou chemin complet." }),
			bool({ "statusline", "show_position" }, { en = "Status bar position", fr = "Position (barre)" }, { en = "line:column on the right of the status bar.", fr = "ligne:colonne à droite de la barre d'état." }),
		},
	},
	{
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
			bool({ "language_servers", "uninstall_disabled" }, { en = "Uninstall when off", fr = "Désinstaller si désactivé" },
				{ en = "A language turned off also removes its server from Mason (frees disk space); turned back on, it is reinstalled.",
					fr = "Désactiver un langage désinstalle aussi son serveur (Mason, libère de la place) ; le réactiver le réinstalle." }),
		},
	},
	{
		title = { en = "Plugins", fr = "Extensions" },
		summary = { en = "on / off  ⟳", fr = "activer  ⟳" },
		items = {
			plugin("catppuccin", { en = "Color scheme.", fr = "Thème de couleurs." }),
			plugin("dashboard", { en = "Start screen.", fr = "Écran d'accueil." }),
			plugin("noice", { en = "Floating command line.", fr = "Ligne de commande flottante." }),
			plugin("which_key", { en = "Shows shortcuts after <Space>.", fr = "Affiche les raccourcis après <Espace>." }),
			plugin("hlchunk", { en = "Indent guides and current block.", fr = "Guides d'indentation et bloc courant." }),
			plugin("render_markdown", { en = "Pretty Markdown.", fr = "Rendu Markdown." }),
			plugin("telescope", { en = "Search files, text, buffers, Git.", fr = "Recherche de fichiers, texte, buffers, Git." }),
			plugin("oil", { en = "Edit folders like a text file.", fr = "Éditer les dossiers comme un fichier texte." }),
			plugin("toggleterm", { en = "Floating terminal (<Space>ot).", fr = "Terminal flottant (<Espace>ot)." }),
			plugin("undotree", { en = "Edit history (<Space>u).", fr = "Historique des modifications (<Espace>u)." }),
			plugin("auto_session", { en = "Save and restore sessions per folder.", fr = "Sessions par dossier." }),
			plugin("treesitter", { en = "Syntax highlighting and indentation.", fr = "Coloration syntaxique et indentation." }),
			plugin("lsp", { en = "Language servers (see Languages).", fr = "Serveurs de langage (voir Langages)." }),
			plugin("completion", { en = "Completion menu.", fr = "Menu de complétion." }),
			plugin("luasnip", { en = "Snippets: type a trigger, then <Tab>.", fr = "Snippets : tapez un déclencheur puis <Tab>." }),
			plugin("friendly_snippets", { en = "Extra community snippets.", fr = "Snippets communautaires." }),
			plugin("autopairs", { en = "Auto-close brackets and quotes.", fr = "Ferme automatiquement parenthèses et guillemets." }),
			plugin("conform", { en = "Format Python with Ruff on save.", fr = "Formate Python avec Ruff à l'enregistrement." }),
			plugin("lint", { en = "Python warnings with Flake8.", fr = "Avertissements Python avec Flake8." }),
			plugin("python_debug", { en = "Python debugger (<Space>dd).", fr = "Débogueur Python (<Espace>dd)." }),
		},
	},
	{
		title = { en = "Advanced", fr = "Avancé" },
		summary = { en = "updates, plugin options", fr = "mises à jour, options" },
		items = {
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

local function change(item, direction)
	if item.kind == "action" then
		item.run() -- actions have no value to read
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
	return { { "↵", "MivnPanelKey" } }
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
	local function row_with_value(left, right, label_col)
		local used = 0
		for _, segment in ipairs(left) do
			used = used + width_of(segment[1])
		end
		for _, segment in ipairs(right) do
			used = used + width_of(segment[1])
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
	for section_index, section in ipairs(sections) do
		local hovered = #rows + 1 == state.hovered
		local is_open = open == section_index
		local left = {
			{ pad }, { hovered and "▸" or " ", "MivnPanelMarker" }, { " " },
			{ tostring(section_index), "MivnPanelMuted" }, { "  " },
			{ is_open and "▾ " or "▸ ", is_open and "MivnPanelSectionOpen" or "MivnPanelMuted" },
		}
		local col = 0
		for _, segment in ipairs(left) do
			col = col + #segment[1]
		end
		table.insert(left, { tr(section.title), is_open and "MivnPanelSectionOpen" or "MivnPanelSection" })
		local segments = row_with_value(left, { { tr(section.summary), "MivnPanelSubtle" } })
		local row = add(segments, hovered and "MivnPanelHover" or nil)
		rows[#rows + 1] = { row = row, col = col, section = section_index }

		if is_open then
			for _, item in ipairs(section.items) do
				local item_hovered = #rows + 1 == state.hovered
				local item_left = { { pad .. "      " }, { item_hovered and "▸" or " ", "MivnPanelMarker" }, { " " } }
				local item_col = #item_left[1][1] + #item_left[2][1] + 1
				table.insert(item_left, { tr(item.label), "MivnPanelLabel" })
				local item_row = add(row_with_value(item_left, display(item)), item_hovered and "MivnPanelHover" or nil)
				rows[#rows + 1] = { row = item_row, col = item_col, section = section_index, item = item }
			end
			add({})
		end
	end

	-- Feedback: a standalone, highlighted row under the sections.
	add({})
	local feedback_hovered = #rows + 1 == state.hovered
	local feedback_left = { { pad }, { feedback_hovered and "▸" or " ", "MivnPanelMarker" }, { " " } }
	local feedback_col = #pad + #feedback_left[2][1] + 1
	local feedback_label = " ✉  " .. tr(text.feedback) .. " "
	table.insert(feedback_left, { feedback_label, "MivnPanelFeedback" })
	local feedback_row = add(row_with_value(feedback_left, { { "m", "MivnPanelKey" } }), feedback_hovered and "MivnPanelHover" or nil)
	rows[#rows + 1] = { row = feedback_row, col = feedback_col, feedback = true }

	add({})
	add({ { pad }, { string.rep("─", inner), "MivnPanelRule" } })
	add({})
	-- Fixed-height help area so the panel doesn't jump.
	local current = rows[state.hovered]
	local help_start = #lines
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
		add({ { pad }, { #section.items .. "  ·  " .. tr(section.summary), "MivnPanelSubtle" } })
	end
	while #lines - help_start < 3 do
		add({})
	end
	return lines, marks, rows
end

local function is_open()
	return view and vim.api.nvim_win_is_valid(view.win) and vim.api.nvim_buf_is_valid(view.buf)
end

local function render()
	if not is_open() then
		return
	end
	local lines, marks, rows = build(view.width, state.open)
	view.rows = rows
	state.hovered = math.max(1, math.min(state.hovered, #rows))
	vim.bo[view.buf].modifiable = true
	vim.api.nvim_buf_set_lines(view.buf, 0, -1, false, lines)
	vim.bo[view.buf].modifiable = false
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
	if direction == -1 and row.item.kind ~= "enum" and row.item.kind ~= "number" and row.item.kind ~= "bool" then
		toggle_section(row.section) -- h on a text item folds back to its section
		return
	end
	change(row.item, direction)
	vim.schedule(render)
end

local function jump_section(step)
	local current = view.rows[state.hovered] and view.rows[state.hovered].section or #sections
	local target = (current - 1 + step) % #sections + 1
	for position, row in ipairs(view.rows) do
		if row.section == target and not row.item then
			hover(position)
		end
	end
end

-- Tallest possible panel (largest section open), so the window never resizes.
local function geometry()
	local columns, lines = vim.o.columns, vim.o.lines - vim.o.cmdheight - 1
	local width = math.max(math.min(72, columns - 6), math.min(columns - 2, 40))
	local tallest = 0
	for index in ipairs(sections) do
		tallest = math.max(tallest, #(build(width, index)))
	end
	return float.center(width, math.max(math.min(tallest, lines - 4), 5))
end

local function footer(width)
	return float.hints({ { "j/k", tr(text.move) }, { "⏎", tr(text.change) }, { "h/l", tr(text.adjust) }, { "m", tr(text.feedback_key) }, { "e", tr(text.file) }, { "q", tr(text.close) } }, width)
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
		map(tostring(index), function()
			state.open = nil
			toggle_section(index)
		end, "section " .. index)
	end
	map("m", function() M.feedback() end, "report a bug / suggest a feature")
	map("e", function()
		M.close()
		require("mivn.settings").open_file()
	end, "edit file")
	for _, key in ipairs({ "q", "<Esc>" }) do
		map(key, M.close, "close")
	end
end

function M.feedback()
	M.close()
	vim.schedule(function() require("mivn.feedback").open() end)
end

function M.close()
	vim.api.nvim_clear_autocmds({ group = group })
	if view then
		float.close(view.win)
		float.wipe(view.buf)
	end
	view = nil
end

function M.open()
	if is_open() then
		vim.api.nvim_set_current_win(view.win)
		return
	end
	language = require("mivn.settings").current().dashboard.language
	local buf = float.buffer("mivn_settings")
	local layout = geometry()
	local win = float.open(buf, { layout = layout, title = tr(text.title) })
	vim.api.nvim_win_set_config(win, { footer = footer(layout.width), footer_pos = "center" })
	view = { buf = buf, win = win, width = layout.width, rows = {} }
	map_keys(buf)
	render()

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
