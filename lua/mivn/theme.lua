-- Applies MIVN's palette (settings: theme.colors) to every highlight group MIVN
-- and its plugins use, and configures Catppuccin. Re-applied on ColorScheme and
-- when the settings are saved. Plugins define their groups with `default`, so
-- groups set here are never overwritten when a plugin loads later.
local M = {}

-- Brightness steps of the mode pill's glow on a mode change (ui/visuals).
M.MODE_GLOW_STEPS = 6

local function mix(first, second, amount)
	local output = { "#" }
	for index = 2, 7, 2 do
		local left = tonumber(first:sub(index, index + 1), 16)
		local right = tonumber(second:sub(index, index + 1), 16)
		output[#output + 1] = string.format("%02X", math.floor(left * (1 - amount) + right * amount + 0.5))
	end
	return table.concat(output)
end

local function settings()
	return require("mivn.settings").current()
end

-- Design tokens. Every MIVN surface is built from these, so a change here
-- restyles the whole editor consistently:
--   frame      quiet border of every floating window
--   bar        filled background of input bars (Telescope prompt, command line)
--   selection  selected / current item, everywhere
--   pill(c)    title chip: background color c, dark text
function M.tokens(config)
	config = config or settings()
	local palette = config.theme.colors
	local float = config.theme.transparent_floats and "NONE" or palette.surface
	local text_titles = config.styles.titles == "text"
	return {
		palette = palette,
		float = float,
		frame = mix(palette.muted, palette.background, 0.35),
		-- frame of a focused MIVN window: the dashboard's active panel
		frame_active = mix(palette.primary, palette.background, 0.35),
		rule = mix(palette.muted, palette.background, 0.5),
		bar = mix(palette.primary, palette.background, 0.86),
		selection = mix(palette.primary, palette.background, 0.84),
		hover = mix(palette.surface, palette.background, 0.35),
		subtle = mix(palette.text, palette.muted, 0.35),
		-- styles.titles = "text": titles become colored text instead of chips.
		pill = function(color)
			if text_titles then
				return { fg = color, bg = float, bold = true }
			end
			return { fg = palette.background, bg = color, bold = true }
		end,
		chip = function(color) return { fg = palette.background, bg = color, bold = true } end,
		tint = function(color, amount) return mix(color, palette.background, amount or 0.85) end,
	}
end

function M.apply()
	local config = settings()
	local t = M.tokens(config)
	local palette = t.palette
	local primary, secondary = palette.primary, palette.secondary
	local float_background, frame, bar, selection = t.float, t.frame, t.bar, t.selection
	local transparent = config.theme.transparent_background
	local visuals = config.visuals
	local function set(name, value)
		vim.api.nvim_set_hl(0, name, value)
	end
	-- A floating window family: body, frame, pill title.
	local function surface(prefix, title_color, background, border)
		background = background or float_background
		set(prefix .. "Normal", { fg = palette.text, bg = background })
		set(prefix .. "Border", { fg = border or frame, bg = background })
		set(prefix .. "Title", t.pill(title_color or primary))
	end

	-- ─── Editor ─────────────────────────────────────────────────────────────
	if config.theme.cursorline_style == "underline" then
		set("CursorLine", { underline = true, sp = secondary })
	else
		set("CursorLine", { bg = t.tint(primary, 0.92) })
	end
	set("CursorLineNr", { fg = primary, bold = true })
	set("MivnCursorHidden", { blend = 100, nocombine = true })
	set("MivnCursorBlock", { fg = secondary, bg = primary, nocombine = true })
	set("MivnCursorChar", { fg = secondary })
	set("Visual", { bg = t.tint(primary, 0.75) })
	set("Search", { fg = palette.text, bg = t.tint(secondary, 0.7) })
	set("IncSearch", { fg = palette.background, bg = secondary, bold = true })
	set("CurSearch", { link = "IncSearch" })
	set("MatchParen", { fg = secondary, bg = t.tint(secondary, 0.8), bold = true })
	set("WinSeparator", { fg = frame })
	set("VertSplit", { link = "WinSeparator" })
	set("ColorColumn", { bg = t.tint(palette.muted, 0.9) })
	set("NonText", { fg = t.rule })
	set("Whitespace", { fg = t.rule })
	set("Folded", { fg = palette.muted, bg = t.tint(primary, 0.93), italic = true })
	set("LspReferenceText", { bg = t.tint(primary, 0.88) })
	set("LspReferenceRead", { link = "LspReferenceText" })
	set("LspReferenceWrite", { bg = t.tint(primary, 0.88), underline = true, sp = primary })
	set("LspInlayHint", { fg = t.subtle, bg = t.tint(palette.muted, 0.88), italic = true })

	-- Diagnostics: colored text on a faint tint of the same color, wavy underline.
	local tinted = config.styles.diagnostics == "tinted"
	for name, color in pairs({ Error = palette.error, Warn = palette.warning, Info = palette.info, Hint = secondary, Ok = palette.success }) do
		set("Diagnostic" .. name, { fg = color })
		set("DiagnosticVirtualText" .. name, { fg = color, bg = tinted and t.tint(color, 0.88) or "NONE", italic = true })
		set("DiagnosticVirtualLines" .. name, { fg = color, italic = true })
		set("DiagnosticUnderline" .. name, { undercurl = true, sp = color })
		set("DiagnosticSign" .. name, { fg = color })
		set("DiagnosticFloating" .. name, { fg = color })
	end

	-- ─── Floating windows (generic: LSP hover, Lazy, Mason, plugins) ───────
	set("NormalFloat", { fg = palette.text, bg = float_background })
	set("FloatBorder", { fg = frame, bg = float_background })
	-- Catppuccin gives titles/footers a dark background; a window that draws its
	-- title before its own colors (Oil) would flash it. Keep them see-through.
	set("FloatTitle", { fg = primary, bg = float_background, bold = true })
	set("FloatFooter", { fg = palette.muted, bg = float_background })
	set("Pmenu", { fg = palette.text, bg = float_background })
	set("PmenuSel", { fg = palette.text, bg = selection, bold = true })
	set("PmenuSbar", { bg = t.tint(palette.muted, 0.85) })
	set("PmenuThumb", { bg = frame })
	set("PmenuMatch", { fg = secondary, bold = true })
	set("PmenuMatchSel", { fg = secondary, bg = selection, bold = true })
	set("LazyNormal", { fg = palette.text, bg = float_background })
	set("LazyButton", { fg = palette.muted, bg = t.tint(palette.muted, 0.88) })
	set("LazyButtonActive", t.chip(primary))
	set("LazyH1", t.chip(primary))
	set("MasonNormal", { fg = palette.text, bg = float_background })
	set("MasonHeader", t.chip(primary))
	set("MasonHighlight", { fg = secondary })
	set("MasonHighlightBlockBold", t.chip(secondary))

	-- ─── Status line, tab line, number column ──────────────────────────────
	local bar_bg = transparent and "NONE" or mix(palette.background, "#000000", 0.2)
	set("StatusLine", { fg = palette.muted, bg = bar_bg })
	set("StatusLineNC", { fg = palette.muted, bg = bar_bg })
	-- visuals.status_segments: file, git, diagnostics… each on a rounded tinted segment.
	local seg = (visuals.status_segments and config.styles.statusline ~= "minimal")
		and mix(palette.surface, palette.background, 0.35) or bar_bg
	set("StatusSegCap", { fg = seg == "NONE" and palette.background or seg, bg = bar_bg })
	set("StatusGauge", { fg = primary, bg = bar_bg })
	set("StatusGaugeText", { fg = palette.muted, bg = bar_bg })
	for mode, color in pairs({ Normal = primary, Insert = secondary, Visual = palette.visual,
		Command = palette.warning, Replace = palette.error, Terminal = palette.info }) do
		set("Status" .. mode, t.chip(color)) -- mode pill
		set("Status" .. mode .. "Text", { fg = color, bg = bar_bg, bold = true }) -- minimal style
		set("Status" .. mode .. "Cap", { fg = color, bg = bar_bg }) -- its rounded ends
		-- Mode pill lighting up on a mode change (animations.mode_transition):
		-- precomputed steps (1 = brightest, the step count is M.MODE_GLOW_STEPS),
		-- so the animation only redraws the status line.
		for step = 1, M.MODE_GLOW_STEPS do
			local glow = mix(color, "#FFFFFF", 0.7 * (M.MODE_GLOW_STEPS + 1 - step) / M.MODE_GLOW_STEPS)
			set("Status" .. mode .. "Glow" .. step, t.chip(glow))
			set("Status" .. mode .. "Glow" .. step .. "Cap", { fg = glow, bg = bar_bg })
		end
	end
	set("StatusFile", { fg = palette.text, bg = seg, bold = true })
	set("StatusDir", { fg = t.subtle, bg = seg })
	set("StatusIcon", { fg = secondary, bg = seg })
	set("StatusReadonly", { fg = palette.error, bg = seg })
	set("StatusSep", { fg = t.rule, bg = bar_bg })
	set("StatusLsp", { fg = t.subtle, bg = seg, italic = true })
	set("StatusLspBusy", { fg = secondary, bg = seg, bold = true })
	set("StatusScroll", { fg = primary, bg = bar_bg })
	set("StatusDiffAdded", { fg = palette.success, bg = seg })
	set("StatusDiffRemoved", { fg = palette.error, bg = seg })
	set("StatusMacro", { fg = palette.error, bg = seg, bold = true })
	set("StatusSearch", { fg = palette.warning, bg = seg })
	set("StatusSelection", { fg = palette.visual, bg = seg, bold = true })
	set("StatusClock", { fg = primary, bg = seg, bold = true })

	-- ─── Visual effects (ui/visuals/, each behind a `visuals` switch) ───────
	set("WinBar", { fg = palette.muted, bg = "NONE" })
	set("WinBarNC", { fg = t.rule, bg = "NONE" })
	set("MivnWinbarDir", { fg = t.subtle })
	set("MivnWinbarDirNC", { fg = t.rule })
	set("MivnWinbarSep", { fg = t.rule })
	set("MivnWinbarPill", { fg = palette.text, bg = t.tint(primary, 0.78), bold = true })
	set("MivnWinbarPillCap", { fg = t.tint(primary, 0.78) })
	set("MivnWinbarPillNC", { fg = palette.muted, bg = t.tint(palette.muted, 0.85) })
	set("MivnWinbarPillCapNC", { fg = t.tint(palette.muted, 0.85) })
	for name, color in pairs({ Error = palette.error, Warn = palette.warning, Info = palette.info, Hint = secondary }) do
		set("StatusDiag" .. name .. "Bare", { fg = color })
	end
	set("MivnScrollbarTrack", { fg = t.rule, bg = "NONE" })
	set("MivnScrollbarThumb", { fg = t.tint(primary, 0.35), bg = "NONE" })
	for name, color in pairs({ Error = palette.error, Warn = palette.warning, Info = palette.info, Hint = secondary }) do
		set("MivnScrollbar" .. name, { fg = color, bg = "NONE" })
	end
	set("MivnCursorWord", { underline = true, sp = t.tint(secondary, 0.5) })
	set("MivnSelectionHint", { fg = palette.background, bg = palette.visual, bold = true })
	set("MivnSelectionHintCap", { fg = palette.visual })
	set("MivnTrailingSpace", { bg = t.tint(palette.muted, 0.7) }) -- quiet grey, not an alarm
	for step = 1, 6 do -- yank fade: strong secondary tint → background
		set("MivnYankFade" .. step, { bg = t.tint(secondary, 0.45 + step * 0.08) })
	end
	-- Motion (ui/animate.lua users): title shimmer, jump flash.
	for step = 1, 3 do
		set("MivnShimmer" .. step, { fg = mix(primary, "#FFFFFF", 0.12 + step * 0.16), bg = float_background, bold = true })
	end
	-- Jump flash: bright → just above the cursor line's own tint (0.895 vs 0.92),
	-- never darker than it, so the line does not dip before the flash ends.
	for step = 1, 8 do
		set("MivnFlash" .. step, { bg = t.tint(primary, 0.58 + (step - 1) * 0.045) })
	end
	-- Search pulse: the current match (CurSearch) lights up towards white and
	-- back, so it always stays at least as visible as without the pulse.
	for step = 1, 6 do
		set("MivnPulse" .. step, { fg = palette.background, bg = mix(secondary, "#FFFFFF", 0.1 * step), bold = true })
	end
	-- Digital motion (ui/visuals/motion.lua, ui/float.lua): decoding title
	-- letters, scan lines, focus sweep, border glow (bright → quiet frame).
	set("MivnDecode", { fg = secondary, bg = float_background, bold = true })
	for step = 1, 6 do
		set("MivnGlow" .. step, { fg = mix(mix(primary, "#FFFFFF", 0.45), t.frame_active, (step - 1) / 5), bg = float_background })
	end
	for step = 1, 3 do -- 1 = head of the band (brightest)
		set("MivnScan" .. step, { bg = t.tint(primary, 0.62 + step * 0.1) })
		set("MivnScanSave" .. step, { bg = t.tint(palette.success, 0.66 + step * 0.09) })
		set("MivnSweep" .. step, { bg = t.tint(primary, 0.9 - step * 0.06) }) -- 3 = center of the band
	end
	-- Inactive file windows (winhighlight NormalNC:MivnDim, set by ui/visuals): the
	-- code keeps its colors (easy to read); only a slightly darker solid background
	-- (none when transparent: an opaque block would break the see-through look).
	set("MivnDim", transparent and {} or { bg = mix(palette.background, "#000000", 0.1) })
	set("StatusModified", { fg = palette.warning, bg = seg })
	set("StatusMuted", { fg = palette.muted, bg = seg })
	set("StatusBranch", { fg = secondary, bg = seg, bold = true })
	set("StatusChip", { fg = palette.text, bg = t.tint(primary, 0.82) })
	set("StatusChipCap", { fg = t.tint(primary, 0.82), bg = bar_bg })
	set("StatusChipText", { fg = palette.text, bg = bar_bg })
	set("MIVNTabActiveText", { fg = primary, bg = bar_bg, bold = true, underline = true, sp = primary })
	for name, color in pairs({ Error = palette.error, Warn = palette.warning, Info = palette.info, Hint = secondary }) do
		set("StatusDiag" .. name, { fg = color, bg = seg })
	end
	set("StatusKeyHistory", { fg = t.subtle, bg = bar_bg })
	set("StatusKeyHistoryRecent", { fg = secondary, bg = bar_bg, bold = true })
	set("StatusKeyHistorySeparator", { fg = t.rule, bg = bar_bg })
	set("StatusColumnPrimary", { fg = t.tint(primary, 0.45) })
	set("StatusColumnSecondary", { fg = t.tint(secondary, 0.35) })
	set("StatusColumnCurrent", { fg = primary, bold = true })
	set("StatusColumnRule", { fg = t.rule })
	set("StatusColumnRuleCurrent", { fg = primary })
	set("StatusColumnCurrentPill", { fg = palette.background, bg = primary, bold = true })
	for step = 1, 5 do -- visuals.number_gradient: relative numbers fade with distance
		set("StatusColumnFade" .. step, { fg = mix(primary, palette.background, 0.25 + step * 0.09) })
	end
	set("MivnGitAdd", { fg = palette.success })
	set("MivnGitChange", { fg = palette.warning })
	set("MivnGitDelete", { fg = palette.error })
	-- Number column of an inactive window (visuals.dim_inactive): quiet grey numbers,
	-- the cursor line's one barely tinted, no pill.
	set("StatusColumnDim", { fg = palette.muted })
	set("StatusColumnDimCurrent", { fg = mix(primary, palette.muted, 0.55) })
	set("StatusColumnFold", { fg = secondary, bold = true })
	set("StatusColumnFoldOpen", { fg = t.rule })
	set("TabLineFill", { bg = bar_bg })
	set("MIVNTabFill", { bg = bar_bg })
	set("MIVNTabActive", { fg = palette.text, bg = t.tint(primary, 0.78), bold = true })
	set("MIVNTabCorner", { fg = t.tint(primary, 0.78), bg = bar_bg })
	set("MIVNTabInactive", { fg = palette.muted, bg = bar_bg })
	set("MIVNTabModified", { fg = palette.warning, bg = bar_bg })
	set("MIVNTabModifiedActive", { fg = palette.warning, bg = t.tint(primary, 0.78) })
	set("MIVNTabSeparator", { fg = t.rule, bg = bar_bg })
	set("MIVNTabCount", { fg = palette.muted, bg = bar_bg, italic = true })

	-- ─── Flash (jump labels) ───────────────────────────────────────────────
	set("FlashLabel", t.chip(primary))
	set("FlashMatch", { fg = secondary, bg = selection })
	set("FlashCurrent", { fg = palette.text, bg = selection, bold = true })
	set("FlashBackdrop", { fg = palette.muted })

	-- ─── Telescope ─────────────────────────────────────────────────────────
	-- Filled search bar (border in the bar color reads as one solid block).
	surface("Telescope")
	surface("TelescopeResults")
	surface("TelescopePreview", secondary)
	set("TelescopeBorder", { fg = frame, bg = float_background })
	set("TelescopeResultsBorder", { fg = visuals.panel_frames and t.frame_active or frame, bg = float_background })
	set("TelescopePromptNormal", { fg = palette.text, bg = bar })
	set("TelescopePromptBorder", { fg = bar, bg = bar })
	set("TelescopePromptPrefix", { fg = primary, bg = bar, bold = true })
	set("TelescopePromptCounter", { fg = palette.muted, bg = bar, italic = true })
	set("TelescopePromptTitle", t.pill(primary))
	set("TelescopeResultsTitle", t.pill(palette.muted))
	set("TelescopeSelection", { fg = palette.text, bg = selection, bold = true })
	set("TelescopeSelectionCaret", { fg = primary, bg = selection, bold = true })
	set("TelescopeMultiSelection", { fg = primary, italic = true })
	set("TelescopeMultiIcon", { fg = secondary, bold = true })
	set("TelescopeMatching", { fg = secondary, bold = true })
	set("TelescopeResultsComment", { fg = palette.muted, italic = true }) -- folder part of paths
	set("TelescopeResultsLineNr", { fg = palette.muted })
	set("TelescopePreviewLine", { bg = selection })
	set("TelescopePreviewMatch", { fg = palette.background, bg = secondary })

	-- ─── which-key ─────────────────────────────────────────────────────────
	surface("WhichKey")
	set("WhichKeyFloat", { bg = float_background })
	set("WhichKey", { fg = secondary, bold = true })
	set("WhichKeyGroup", { fg = primary, bold = true })
	set("WhichKeyDesc", { fg = palette.text })
	set("WhichKeySeparator", { fg = frame })
	set("WhichKeyValue", { fg = palette.muted, italic = true })
	for name, color in pairs({ Azure = palette.info, Blue = palette.info, Cyan = secondary, Green = palette.success,
		Grey = palette.muted, Orange = palette.visual, Purple = primary, Red = palette.error, Yellow = palette.warning }) do
		set("WhichKeyIcon" .. name, { fg = color })
	end

	-- ─── Oil ───────────────────────────────────────────────────────────────
	set("OilNormalFloat", { fg = palette.text, bg = float_background })
	set("OilFloatBorder", { fg = frame, bg = float_background })
	-- No background: Oil retitles the window on every folder change, and a filled title
	-- can leave stale colored cells when the path gets shorter.
	set("OilFloatTitle", { fg = primary, bg = float_background, bold = true })
	set("OilTitle", { fg = primary, bold = true })
	set("OilCursorLine", { bg = selection, bold = true })
	set("OilDir", { fg = primary, bold = true })
	set("OilDirIcon", { fg = primary })
	set("OilFile", { fg = palette.text })
	set("OilHidden", { fg = palette.muted, italic = true })
	set("OilLink", { fg = palette.info })
	set("OilLinkTarget", { fg = palette.muted, italic = true })
	set("OilSize", { fg = palette.muted })
	set("OilMtime", { fg = palette.muted, italic = true })
	set("OilPermissionNone", { fg = frame })
	set("OilPermissionRead", { fg = palette.warning })
	set("OilPermissionWrite", { fg = palette.error })
	set("OilPermissionExecute", { fg = palette.success })
	set("OilCreate", { fg = palette.success, bold = true })
	set("OilDelete", { fg = palette.error, bold = true })
	set("OilMove", { fg = palette.warning, bold = true })
	set("OilCopy", { fg = palette.warning, bold = true })
	set("OilChange", { fg = secondary, bold = true })

	-- ─── Noice (command line = filled bar, like the Telescope prompt) ──────
	set("NoiceCmdlinePopup", { fg = palette.text, bg = bar })
	set("NoiceCmdlinePopupBorder", { fg = bar, bg = bar })
	set("NoiceCmdlinePopupTitle", t.pill(primary))
	set("NoiceCmdlineIcon", { fg = primary, bg = bar, bold = true })
	set("NoiceCmdlinePopupBorderSearch", { fg = bar, bg = bar })
	set("NoiceCmdlinePopupTitleSearch", t.pill(secondary))
	set("NoiceCmdlineIconSearch", { fg = secondary, bg = bar, bold = true })
	for _, mode in ipairs({ "Lua", "Help", "Filter", "Input", "Calculator" }) do
		set("NoiceCmdlinePopupBorder" .. mode, { link = "NoiceCmdlinePopupBorder" })
		set("NoiceCmdlinePopupTitle" .. mode, { link = "NoiceCmdlinePopupTitle" })
		set("NoiceCmdlineIcon" .. mode, { link = "NoiceCmdlineIcon" })
	end
	set("NoicePopup", { fg = palette.text, bg = float_background })
	set("NoicePopupBorder", { fg = frame, bg = float_background })
	set("NoicePopupmenu", { fg = palette.text, bg = float_background })
	set("NoicePopupmenuBorder", { fg = frame, bg = float_background })
	set("NoicePopupmenuSelected", { fg = palette.text, bg = selection, bold = true })
	set("NoicePopupmenuMatch", { fg = secondary, bold = true })
	set("NoiceCompletionItemKindDefault", { fg = palette.muted })

	-- ─── ToggleTerm ────────────────────────────────────────────────────────
	-- opaque = true: solid palette background. Otherwise follows transparent_floats
	-- (see-through to the terminal emulator; with winblend 0 the code behind stays hidden).
	local term_options = config.plugin_options.toggleterm
	local term_background = term_options.opaque ~= false and palette.background or float_background
	set("ToggleTermNormalFloat", { fg = palette.text, bg = term_background })
	set("ToggleTermFloatBorder", { fg = frame, bg = term_background })
	set("ToggleTermTitle", t.pill(secondary))

	-- ─── Completion (nvim-cmp): Telescope-like list, kind labels as tinted chips ──
	set("CmpNormal", { fg = palette.text, bg = float_background })
	set("CmpBorder", { fg = frame, bg = float_background })
	set("CmpDocBorder", { fg = frame, bg = float_background })
	set("CmpSel", { fg = palette.text, bg = selection, bold = true })
	set("CmpItemAbbr", { fg = palette.text })
	set("CmpItemAbbrDeprecated", { fg = palette.muted, strikethrough = true })
	set("CmpItemAbbrMatch", { fg = secondary, bold = true })
	set("CmpItemAbbrMatchFuzzy", { fg = secondary })
	set("CmpItemMenu", { fg = palette.muted, italic = true })
	local kinds = {
		Function = primary, Method = primary, Constructor = primary,
		Variable = palette.info, Field = palette.info, Property = palette.info, Value = palette.info,
		Class = palette.warning, Struct = palette.warning, Interface = palette.warning, Enum = palette.warning, TypeParameter = palette.warning,
		Module = palette.visual, Keyword = palette.error, Snippet = secondary, Text = palette.muted,
		Constant = palette.visual, EnumMember = palette.visual, File = palette.text, Folder = primary,
	}
	local chips = config.styles.completion == "chips"
	set("CmpItemKind", { fg = palette.muted, bg = chips and t.tint(palette.muted, 0.85) or "NONE" })
	for kind, color in pairs(kinds) do
		set("CmpItemKind" .. kind, { fg = color, bg = chips and t.tint(color, 0.85) or "NONE" })
	end

	-- ─── Dashboard ─────────────────────────────────────────────────────────
	set("DashboardTitle", { fg = primary, bold = true })
	set("DashboardTitleGlowWide", { fg = mix(primary, palette.background, 0.55), bold = true })
	set("DashboardTitleGlowSoft", { fg = mix(primary, "#FFFFFF", 0.08), bold = true })
	set("DashboardTitleGlowCore", { fg = mix(primary, "#FFFFFF", 0.22), bold = true })
	set("DashboardFooter", { fg = palette.muted, italic = true })
	for line = 1, 6 do -- static logo gradient, primary → secondary
		set("DashboardLogo" .. line, { fg = mix(primary, secondary, (line - 1) / 5), bold = true })
	end
	for step = 1, 12 do -- logo wave: primary → secondary → primary
		local amount = (1 - math.cos(2 * math.pi * (step - 1) / 12)) / 2
		set("DashboardWave" .. step, { fg = mix(primary, secondary, amount), bold = true })
	end
	-- Meters and graphs. dashboard.meter_colors: "theme" = secondary → primary (no
	-- alarm colors), "heat" = green → yellow → red with the load.
	local heat_colors = config.dashboard.meter_colors == "heat"
	for step = 1, 8 do
		local hot = step <= 4 and mix(palette.success, palette.warning, (step - 1) / 3)
			or mix(palette.warning, palette.error, (step - 4) / 4)
		if not heat_colors then
			hot = mix(secondary, primary, (step - 1) / 7)
		end
		set("DashboardHeat" .. step, { fg = hot })
		set("DashboardCool" .. step, { fg = mix(palette.info, primary, (step - 1) / 7) })
	end
	for step = 1, 4 do -- light sweeping across the separator
		set("DashboardComet" .. step, { fg = step == 4 and mix(primary, "#FFFFFF", 0.4) or mix(frame, primary, step / 3), bold = step >= 3 })
	end
	set("DashboardText", { fg = palette.text })
	set("DashboardValue", { fg = palette.text, bold = true })
	set("DashboardLabel", { fg = palette.muted })
	set("DashboardMuted", { fg = t.subtle })
	set("DashboardDim", { fg = t.rule })
	set("DashboardAccent", { fg = secondary })
	set("DashboardClock", { fg = primary, bold = true })
	set("DashboardPulse", { fg = palette.success })
	set("DashboardPulseDim", { fg = t.tint(palette.success, 0.65) })
	set("DashboardDate", { fg = palette.muted, italic = true })
	set("DashboardKey", { fg = secondary, bold = true })
	set("DashboardKeyPill", { fg = secondary, bg = t.tint(secondary), bold = true })
	set("DashboardFrame", { fg = frame })
	set("DashboardFrameActive", { fg = mix(primary, palette.background, 0.35) })
	set("DashboardBoxTitle", { fg = primary, bold = true })
	set("DashboardBoxIcon", { fg = secondary })
	set("DashboardBoxLabel", { fg = palette.muted, bold = true })
	set("DashboardSelected", { fg = primary, bg = selection, bold = true })
	set("DashboardSelectedBar", { fg = primary, bg = selection })
	set("DashboardSelectedPill", t.chip(primary))
	set("DashboardGitBranch", { fg = secondary, bold = true })
	set("DashboardGitAdded", { fg = palette.success })
	set("DashboardGitChanged", { fg = palette.warning })
	set("DashboardGitUntracked", { fg = palette.info })
	set("DashboardIcon", { fg = primary })
	for name, color in pairs({ Blue = palette.info, Purple = primary, Green = palette.success,
		Orange = palette.visual, Yellow = palette.warning, Red = palette.error }) do
		set("DashboardIcon" .. name, { fg = color })
	end

	-- ─── MIVN panels: leaderboard, settings, dialogs, debug legend ─────────
	-- Same look as the dashboard: active frame, two-tone title (brand chip + name),
	-- keys as pills, selected row = primary bar ▌ on a primary tint.
	surface("MivnLeaderboard", nil, nil, visuals.panel_frames and t.frame_active or frame)
	set("MivnLeaderboardTitle", { fg = primary, bg = float_background, bold = true })
	set("MivnLeaderboardBrand", t.pill(primary))
	set("MivnLeaderboardText", { fg = palette.text })
	set("MivnLeaderboardMuted", { fg = palette.muted })
	set("MivnLeaderboardSubtle", { fg = palette.muted, italic = true })
	set("MivnLeaderboardRule", { fg = t.rule })
	set("MivnLeaderboardAccent", { fg = primary })
	set("MivnLeaderboardKey", { fg = secondary, bg = visuals.key_pills and t.tint(secondary) or "NONE", bold = true })
	set("MivnLeaderboardMarker", { fg = primary, bold = true })
	set("MivnLeaderboardName", { fg = palette.text })
	set("MivnLeaderboardNameSelected", { fg = primary, bold = true })
	set("MivnLeaderboardGod", { fg = secondary, bold = true })
	set("MivnLeaderboardRank1", { fg = palette.warning, bold = true })
	set("MivnLeaderboardRank2", { fg = palette.text, bold = true })
	set("MivnLeaderboardRank3", { fg = palette.visual, bold = true })
	set("MivnLeaderboardRankN", { fg = palette.muted, bold = true })
	set("MivnLeaderboardHover", { bg = t.tint(primary, 0.9) })
	set("MivnLeaderboardSelected", { bg = selection })
	set("MivnLeaderboardReveal", { fg = palette.text })
	set("MivnLeaderboardCursor", { blend = 100, nocombine = true })
	set("MivnLeaderboardCursorChar", { fg = secondary, bold = true })
	for _, name in ipairs({ "Normal", "Border", "Title", "Brand", "Muted", "Subtle", "Rule", "Key", "Marker", "Hover", "CursorChar" }) do
		set("MivnPanel" .. name, { link = "MivnLeaderboard" .. name })
	end
	set("MivnPanelSection", { fg = palette.text, bold = true })
	set("MivnPanelKeyActive", visuals.key_pills and t.chip(primary) or { fg = primary, bold = true })
	set("MivnPanelSectionOpen", { fg = primary, bold = true })
	set("MivnPanelLabel", { fg = palette.text })
	set("MivnPanelValue", { fg = secondary })
	set("MivnPanelOn", { fg = palette.success, bold = true })
	set("MivnPanelOff", { fg = palette.muted })
	set("MivnPanelRestart", { fg = palette.warning })
	set("MivnPanelFeedback", { fg = primary, bg = t.tint(primary, 0.85), bold = true })

	-- ─── Undo history (ui/undotree.lua) ─────────────────────────────────────
	set("MivnUndoBranch", { fg = t.rule }) -- branch lines
	set("MivnUndoPath", { fg = primary }) -- the branch leading to the state shown
	set("MivnUndoNode", { fg = palette.muted })
	set("MivnUndoNodePath", { fg = primary, bold = true })
	set("MivnUndoCurrent", { fg = secondary, bold = true }) -- the state shown
	set("MivnUndoSeq", { fg = palette.muted })
	set("MivnUndoTime", { fg = palette.text })
	set("MivnUndoAddedText", { fg = palette.success })
	set("MivnUndoRemovedText", { fg = palette.error })
	set("MivnUndoHunk", { fg = palette.muted, italic = true })
	set("MivnUndoChipStart", { fg = primary, bg = t.tint(primary, 0.82), bold = true })
	set("MivnUndoChipSaved", { fg = palette.info, bg = t.tint(palette.info, 0.82), bold = true })
	set("MivnUndoAdded", { bg = t.tint(palette.success, 0.86) }) -- in the file
	set("MivnUndoRemoved", { fg = palette.error, bg = t.tint(palette.error, 0.9), strikethrough = true })

	-- ─── Python debugger (ui/debugger.lua) ──────────────────────────────────
	set("MivnDebugNormal", { fg = palette.text, bg = float_background })
	set("MivnDebugCursorLine", { bg = selection })
	set("MivnDebugBar", { fg = palette.text, bg = transparent and "NONE" or palette.background })
	set("MivnDebugBarText", { fg = palette.text, bold = true })
	set("MivnDebugBarMuted", { fg = t.subtle })
	set("MivnDebugKey", { fg = secondary, bg = t.tint(secondary, 0.85), bold = true })
	set("MivnDebugHint", { fg = t.subtle })
	set("MivnDebugText", { fg = palette.text })
	set("MivnDebugMuted", { fg = palette.muted, italic = true })
	set("MivnDebugRule", { fg = t.rule })
	set("MivnDebugSection", { fg = primary, bold = true })
	set("MivnDebugSectionClosed", { fg = palette.muted, bold = true })
	set("MivnDebugArrow", { fg = primary })
	set("MivnDebugScope", { fg = palette.info, bold = true })
	set("MivnDebugName", { fg = palette.text })
	set("MivnDebugValue", { fg = secondary })
	set("MivnDebugNumber", { fg = palette.visual })
	set("MivnDebugString", { fg = palette.success })
	set("MivnDebugConst", { fg = palette.info, italic = true })
	set("MivnDebugType", { fg = palette.muted, italic = true })
	set("MivnDebugFile", { fg = palette.info, bold = true })
	set("MivnDebugLine", { fg = secondary, bold = true })
	set("MivnDebugTrail", { fg = palette.muted })
	set("MivnDebugChanged", { fg = palette.warning, bold = true })
	set("MivnDebugAdded", { fg = palette.success, bold = true })
	set("MivnDebugOld", { fg = palette.muted, strikethrough = true })
	set("MivnDebugCurrent", { fg = secondary, bold = true })
	set("MivnDebugError", { fg = palette.error, bold = true })
	set("MivnDebugBreakpoint", { fg = palette.error })
	set("MivnDebugBreakpointCondition", { fg = palette.warning })
	set("MivnDebugLogPoint", { fg = palette.info })
	set("MivnDebugBreakpointRejected", { fg = palette.muted })
	set("MivnDebugStopped", { fg = secondary, bold = true })
	set("MivnDebugStoppedLine", { bg = t.tint(secondary, 0.86) })
	set("MivnDebugInputBorder", { fg = palette.warning, bg = float_background })
	set("MivnDebugExceptionLine", { bg = t.tint(palette.error, 0.82) })
	for name, color in pairs({ Paused = primary, Running = palette.info, Exception = palette.error,
		Ended = palette.muted, Starting = palette.warning, Console = palette.info, Title = primary }) do
		set("MivnDebugStatus" .. name, t.chip(color))
		set("MivnDebugStatus" .. name .. "Cap", { fg = color })
	end
	-- nvim-dap-virtual-text: values next to the code.
	set("NvimDapVirtualText", { fg = t.subtle, bg = t.tint(primary, 0.9), italic = true })
	set("NvimDapVirtualTextChanged", { fg = palette.warning, bg = t.tint(palette.warning, 0.88), bold = true })
	set("NvimDapVirtualTextError", { fg = palette.error, bg = t.tint(palette.error, 0.88), italic = true })
	set("NvimDapVirtualTextInfo", { fg = palette.info, italic = true })

	-- Terminal ANSI colors (0–7 normal, 8–15 bright) from the palette.
	local ansi = {
		mix(palette.surface, palette.muted, 0.3), palette.error, secondary, palette.warning,
		palette.info, primary, mix(palette.info, palette.success, 0.5), mix(palette.text, palette.muted, 0.25),
	}
	for index, color in ipairs(ansi) do
		vim.g["terminal_color_" .. (index - 1)] = color
		vim.g["terminal_color_" .. (index + 7)] = index == 1 and palette.muted or index == 8 and palette.text or color
	end
end

M.mix = mix

function M.setup_colorscheme()
	local config = settings()
	local ok, catppuccin = pcall(require, "catppuccin")
	if not ok then
		M.apply()
		return false
	end

	local palette = config.theme.colors
	local options = {
		flavour = config.theme.flavour,
		transparent_background = config.theme.transparent_background,
		term_colors = true,
		integrations = { which_key = false },
		color_overrides = {
			mocha = { text = palette.text, base = palette.background },
			macchiato = { text = palette.text, base = palette.background },
			frappe = { text = palette.text, base = palette.background },
			latte = { text = palette.text, base = palette.background },
		},
		highlight_overrides = {
			all = function(colors)
				return { Comment = { fg = colors.lavender, style = { "italic" } } }
			end,
		},
		styles = {
			comments = { "italic" },
			conditionals = { "italic" },
			loops = {},
			functions = { "italic", "bold" },
			keywords = {},
			strings = {},
			variables = {},
			numbers = {},
			booleans = {},
			properties = {},
			types = {},
			operators = {},
		},
		lsp_styles = {
			virtual_text = {
				errors = { "italic" }, hints = { "italic" }, warnings = { "italic" },
				information = { "italic" }, ok = { "italic" },
			},
			underlines = {
				errors = { "underline" }, hints = { "underline" }, warnings = { "underline" },
				information = { "underline" }, ok = { "underline" },
			},
			inlay_hints = { background = true },
		},
	}
	options = vim.tbl_deep_extend("force", options, config.plugin_options.catppuccin or {})
	options.flavour = config.theme.flavour
	options.transparent_background = config.theme.transparent_background
	catppuccin.setup(options)
	vim.cmd.colorscheme("catppuccin") -- the ColorScheme autocmd below applies the MIVN groups
	return true
end

-- Any color scheme (Catppuccin or one loaded by hand) gets the MIVN groups on top.
vim.api.nvim_create_autocmd("ColorScheme", {
	group = vim.api.nvim_create_augroup("MivnTheme", { clear = true }),
	callback = function()
		M.apply()
	end,
})

return M
