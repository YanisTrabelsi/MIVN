-- Completion menu (nvim-cmp) with LSP and snippet sources; <Tab>/<S-Tab> move
-- through items and snippet fields. Look: styles.completion (ui/style.lua),
-- colors: Cmp* in theme.lua. Options: plugin_options.completion.
local settings = require("mivn.settings")
local options = settings.plugin_options("completion")
local snippets_enabled = options.snippets ~= false and settings.plugin_enabled("luasnip")
local friendly_snippets_enabled = snippets_enabled
	and options.friendly_snippets ~= false
	and settings.plugin_enabled("friendly_snippets")
local dependencies = { "hrsh7th/cmp-nvim-lsp", "hrsh7th/cmp-cmdline" }
if snippets_enabled then
	dependencies[#dependencies + 1] = "L3MON4D3/LuaSnip"
	dependencies[#dependencies + 1] = "saadparwaiz1/cmp_luasnip"
	if friendly_snippets_enabled then
		dependencies[#dependencies + 1] = "rafamadriz/friendly-snippets"
	end
end

return {
	"hrsh7th/nvim-cmp",
	enabled = settings.plugin_enabled("completion"),
	event = { "InsertEnter", "CmdlineEnter" },
	dependencies = dependencies,
	config = function()
		local cmp = require("cmp")
		local luasnip
		if snippets_enabled then
			if friendly_snippets_enabled then
				require("luasnip.loaders.from_vscode").lazy_load()
			end
			luasnip = require("luasnip")
			luasnip.config.setup({ history = true, update_events = "TextChanged,TextChangedI" })
			require("snippets").register(luasnip, options.snippet_priority)
		end

		local sources = { { name = "nvim_lsp" } }
		if snippets_enabled then
			sources[#sources + 1] = { name = "luasnip" }
		end
		local mapping = cmp.mapping.preset.insert({
			["<Tab>"] = cmp.mapping(function(fallback)
				if luasnip and luasnip.expand_or_jumpable() then
					luasnip.expand_or_jump()
				elseif cmp.visible() then
					cmp.select_next_item()
				else
					fallback()
				end
			end, { "i", "s" }),
			["<S-Tab>"] = cmp.mapping(function(fallback)
				if luasnip and luasnip.jumpable(-1) then
					luasnip.jump(-1)
				elseif cmp.visible() then
					cmp.select_prev_item()
				else
					fallback()
				end
			end, { "i", "s" }),
			["<CR>"] = cmp.mapping.confirm({ select = options.select_first ~= false }),
			["<C-Space>"] = cmp.mapping.complete(),
		})

		local style = require("mivn.ui.style")
		local short = {
			Function = "fn", Method = "fn", Constructor = "new", Variable = "var", Field = "fld",
			Property = "prop", Class = "cls", Struct = "struct", Interface = "ifc", Enum = "enum",
			EnumMember = "enum", Module = "mod", Keyword = "kw", Snippet = "snip", Text = "txt",
			Constant = "const", Value = "val", File = "file", Folder = "dir", TypeParameter = "type",
			Unit = "unit", Color = "col", Reference = "ref", Event = "evt", Operator = "op",
		}
		local icons = { -- Nerd Font codicons
			Text = "\u{ea93}", Method = "\u{ea8c}", Function = "\u{ea8c}", Constructor = "\u{ea8c}",
			Field = "\u{eb5f}", Variable = "\u{ea88}", Class = "\u{eb5b}", Interface = "\u{eb61}",
			Module = "\u{ea8b}", Property = "\u{eb65}", Unit = "\u{ea96}", Value = "\u{ea95}",
			Enum = "\u{ea95}", Keyword = "\u{eb62}", Snippet = "\u{eb66}", Color = "\u{eb5c}",
			File = "\u{eb60}", Reference = "\u{eb36}", Folder = "\u{ea83}", EnumMember = "\u{eb5e}",
			Constant = "\u{eb5d}", Struct = "\u{ea91}", Event = "\u{ea86}", Operator = "\u{eb64}",
			TypeParameter = "\u{ea92}",
		}
		local sources_label = { nvim_lsp = "lsp", luasnip = "snippet", cmdline = "cmd" }
		-- styles.completion: chips (kind as a short tinted label first), icons, plain (kind on the right).
		local function formatting()
			local name = style.get("completion")
			return {
				fields = name == "plain" and { "abbr", "kind", "menu" } or { "kind", "abbr", "menu" },
				format = function(entry, item)
					local kind = item.kind or ""
					if name == "chips" then
						local label = short[kind] or "·"
						item.kind = " " .. label .. string.rep(" ", 6 - #label)
					elseif name == "icons" then
						item.kind = " " .. (icons[kind] or "\u{ea7b}") .. " "
					else
						item.kind = kind:lower()
					end
					item.menu = sources_label[entry.source.name] or ""
					if vim.fn.strdisplaywidth(item.abbr) > 40 then
						item.abbr = vim.fn.strcharpart(item.abbr, 0, 39) .. "…"
					end
					return item
				end,
			}
		end
		local function windows()
			return {
				completion = { border = style.border(), side_padding = 1, col_offset = style.get("completion") == "plain" and 0 or -4,
					winhighlight = "Normal:CmpNormal,FloatBorder:CmpBorder,CursorLine:CmpSel,Search:None" },
				documentation = { border = style.border(), max_width = 80, winhighlight = "Normal:CmpNormal,FloatBorder:CmpDocBorder" },
			}
		end

		local setup = {
			formatting = formatting(),
			snippet = {
				expand = function(args)
					if luasnip then
						luasnip.lsp_expand(args.body)
					else
						vim.snippet.expand(args.body)
					end
				end,
			},
			window = windows(),
			mapping = mapping,
			sources = sources,
		}
		setup = vim.tbl_deep_extend("force", setup, options.setup or {})
		cmp.setup(setup)
		-- Style changes apply to the next menu.
		vim.api.nvim_create_autocmd("User", {
			group = vim.api.nvim_create_augroup("MivnCompletionStyle", { clear = true }),
			pattern = "MivnSettingsReloaded",
			callback = function()
				local user = options.setup or {}
				cmp.setup({ formatting = user.formatting or formatting(), window = user.window or windows() })
			end,
		})

		cmp.setup.cmdline(":", { mapping = cmp.mapping.preset.cmdline(), sources = { { name = "cmdline" } } })
		-- Loaded by the first InsertEnter: letters typed while it loaded did not
		-- reach it. Ask once, if a word is already started.
		vim.defer_fn(function()
			if vim.api.nvim_get_mode().mode == "i" and not cmp.visible() then
				local before = vim.api.nvim_get_current_line():sub(1, vim.api.nvim_win_get_cursor(0)[2])
				if before:match("[%w_]$") then
					cmp.complete()
				end
			end
		end, 80)
	end,
}
