-- which-key, MIVN style: pill title showing the keys typed so far, an icon per
-- leader group, quiet frame, key hints in the footer. Group labels live here;
-- the keymaps themselves live in mivn/keymaps.lua or their plugin spec.
-- Colors: WhichKey* groups in theme.lua. Options: plugin_options.which_key.
local settings = require("mivn.settings")

return {
	"folke/which-key.nvim",
	enabled = settings.plugin_enabled("which_key"),
	event = "VeryLazy",
	config = function()
		local options = settings.plugin_options("which_key")
		local function group(lhs, name, icon, color, plugin)
			if plugin and not settings.plugin_enabled(plugin) then
				return nil
			end
			return { lhs, group = name, icon = { icon = icon, color = color } }
		end
		-- Font Awesome glyphs: present in every Nerd Font.
		local spec = {}
		for _, entry in ipairs({
			{ "<leader>b", "Buffers", " ", "azure" },
			{ "<leader>d", "Debug (Python)", " ", "red", "python_debug" },
			{ "<leader>f", "Find", " ", "green", "telescope" },
			{ "<leader>g", "Git", " ", "orange", "telescope" },
			{ "<leader>l", "Language", " ", "purple" }, -- diagnostics work without LSP
			{ "<leader>o", "Open", " ", "yellow" },
			{ "<leader>q", "Quit", " ", "red" },
			{ "<leader>s", "Sessions", " ", "cyan", "auto_session" },
			{ "<leader>t", "Tabs", " ", "blue" },
			{ "<leader>w", "Windows", " ", "azure" },
		}) do
			spec[#spec + 1] = group(unpack(entry))
		end
		-- Marked files (mivn/harpoon.lua): <Space>1…N take one line, "1-N", not N.
		if settings.plugin_enabled("harpoon") then
			local last = require("mivn.harpoon").max()
			if last > 1 then
				spec[#spec + 1] = { "<leader>1", desc = ("Marked files 1-%d"):format(last) }
				for index = 2, last do
					spec[#spec + 1] = { "<leader>" .. index, hidden = true }
				end
			end
		end
		local show_icons = options.icons ~= false
		local setup = {
			delay = options.delay or 300,
			preset = options.preset or require("mivn.ui.style").get("which_key"),
			sort = { "local", "order", "group", "alphanum", "mod" },
			icons = {
				mappings = show_icons,
				breadcrumb = "›",
				separator = "  ",
				group = show_icons and "" or "+ ",
				ellipsis = "…",
			},
			layout = { spacing = options.spacing or 3, width = options.layout_width or { min = 20, max = 50 } },
			win = {
				border = options.border or require("mivn.ui.style").border(),
				padding = options.padding or { 1, 2 },
				title = true, -- shows the keys typed so far, e.g. " <Space>f "
				title_pos = "center",
				wo = {
					winblend = options.winblend or 0,
					winhighlight = "Normal:WhichKeyNormal,FloatBorder:WhichKeyBorder,FloatTitle:WhichKeyTitle,FloatFooter:WhichKeyBorder",
				},
			},
			show_help = true, -- footer: <Esc> close, <BS> back
			spec = spec,
		}
		setup = vim.tbl_deep_extend("force", setup, options.setup or {})
		require("which-key").setup(setup)

		-- which-key opens its popup with every event ignored: hook its window class
		-- so the popup gets MIVN's motion (animations.plugin_which_key).
		local ok, Win = pcall(require, "which-key.win")
		if ok and type(Win.show) == "function" and not Win.mivn_hooked then
			Win.mivn_hooked = true
			local show = Win.show
			-- Runs right after which-key places a window and before it draws it, so
			-- the opening's first frame is already on screen (ui/visuals/plugins.lua).
			Win.show = function(self, ...)
				local existed = self.win and vim.api.nvim_win_is_valid(self.win)
				local result = show(self, ...)
				local win = self.win
				if win and vim.api.nvim_win_is_valid(win) and require("mivn.ui.animate").on("plugin_which_key") then
					require("mivn.ui.visuals.plugins").which_key(win, not existed)
				end
				return result
			end
		end
	end,
}
