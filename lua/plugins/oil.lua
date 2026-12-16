-- Oil, MIVN style: the folder is a buffer you edit (rename = edit the line,
-- delete = delete the line, save to apply). In the floating view (<leader>of):
-- folder name as title, key hints in the footer, leaderboard-style cursor line.
-- Colors: Oil* groups in theme.lua. Options: plugin_options.oil.
local settings = require("mivn.settings")

-- Columns shown with `gd` (details on/off).
local detail_columns = { "icon", { "permissions", highlight = "OilPermissionNone" }, { "size", highlight = "OilSize" }, { "mtime", highlight = "OilMtime", format = "%d %b %H:%M" } }
local details = false

local function footer()
	return require("mivn.ui.float").hints({ { "⏎", "open" }, { "-", "up" }, { "g.", "hidden" }, { "gd", "details" }, { "C-p", "preview" }, { "q", "close" } })
end

return {
	"stevearc/oil.nvim",
	enabled = settings.plugin_enabled("oil"),
	dependencies = { "nvim-tree/nvim-web-devicons" },
	-- Load at startup so Neovim can open directly into a directory.
	lazy = false,
	config = function()
		local options = settings.plugin_options("oil")
		local float_options = type(options.float) == "table" and options.float or {}
		local setup = {
			default_file_explorer = true, -- replaces netrw
			columns = { "icon" },
			constrain_cursor = "name",
			view_options = {
				show_hidden = options.show_hidden ~= false,
				natural_order = options.natural_order ~= false,
				-- Never list these, even with hidden files shown.
				is_always_hidden = function(name) return name == ".." or name == ".git" or name == ".DS_Store" end,
			},
			delete_to_trash = options.delete_to_trash ~= false,
			skip_confirm_for_simple_edits = options.skip_confirm_for_simple_edits ~= false,
			win_options = {
				wrap = false,
				cursorline = true,
				signcolumn = "no",
				-- Applied to every Oil window, floating ones included (it overrides float.win_options),
				-- so it must carry the float colors too.
				winhighlight = "Normal:OilNormalFloat,FloatBorder:OilFloatBorder,FloatTitle:OilFloatTitle,CursorLine:OilCursorLine",
			},
			float = {
				padding = float_options.padding or 2,
				max_width = float_options.max_width or 90,
				max_height = float_options.max_height or 30,
				border = float_options.border or require("mivn.ui.style").border(),
				win_options = {
					winblend = 0,
					winhighlight = "Normal:OilNormalFloat,FloatBorder:OilFloatBorder,FloatTitle:OilFloatTitle,CursorLine:OilCursorLine",
				},
				-- " MIVN · ~/folder ", colored text (see OilFloatTitle in theme.lua).
				get_win_title = function(winid)
					local buf = vim.api.nvim_win_get_buf(winid)
					local dir = require("oil").get_current_dir(buf)
					return " MIVN · " .. (dir and vim.fn.fnamemodify(dir, ":~") or vim.api.nvim_buf_get_name(buf)) .. " "
				end,
			},
			preview_win = { update_on_cursor_moved = true },
			confirmation = { border = require("mivn.ui.style").border() },
			progress = { border = require("mivn.ui.style").border() },
			keymaps = {
				["g?"] = "actions.show_help",
				["<CR>"] = "actions.select",
				["<C-s>"] = { "actions.select", opts = { vertical = true } },
				["<C-h>"] = { "actions.select", opts = { horizontal = true } },
				["<C-t>"] = { "actions.select", opts = { tab = true } },
				["<C-p>"] = "actions.preview",
				["<C-c>"] = "actions.close",
				-- Close: the window if there are others (float, sidebar), else go back to the file.
				-- With pending edits (new, renamed, deleted files), ask first: apply, drop or stay.
				["q"] = {
					desc = "Close",
					callback = function()
						local oil = require("oil")
						local function close()
							local normal = vim.tbl_filter(function(win)
								return vim.api.nvim_win_get_config(win).relative == ""
							end, vim.api.nvim_tabpage_list_wins(0))
							if vim.api.nvim_win_get_config(0).relative ~= "" or #normal > 1 then
								vim.cmd.close()
							else
								oil.close()
							end
						end
						if not vim.bo.modified then
							return close()
						end
						local choice = vim.fn.confirm("Apply the changes to your files?", "&Yes\n&No\n&Cancel", 1)
						if choice == 1 then
							oil.save(nil, function(err)
								if not err then
									close()
								end
							end)
						elseif choice == 2 then
							oil.discard_all_changes()
							close()
						end
					end,
				},
				["<C-r>"] = "actions.refresh",
				["-"] = "actions.parent",
				["_"] = "actions.open_cwd",
				["`"] = "actions.cd",
				["~"] = { "actions.cd", opts = { scope = "tab" } },
				["gs"] = "actions.change_sort",
				["gx"] = "actions.open_external",
				["g."] = "actions.toggle_hidden",
				["g\\"] = "actions.toggle_trash",
				["gd"] = {
					desc = "Toggle file details",
					callback = function()
						details = not details
						require("oil").set_columns(details and detail_columns or { "icon" })
					end,
				},
			},
		}
		setup = vim.tbl_deep_extend("force", setup, options.setup or {})
		require("oil").setup(setup)

		-- Key hints in the footer of the floating view.
		vim.api.nvim_create_autocmd("BufWinEnter", {
			group = vim.api.nvim_create_augroup("MivnOilFooter", { clear = true }),
			callback = function(event)
				if vim.bo[event.buf].filetype ~= "oil" then
					return
				end
				local win = vim.api.nvim_get_current_win()
				if vim.api.nvim_win_get_config(win).relative ~= "" then
					pcall(vim.api.nvim_win_set_config, win, {
						border = float_options.border or require("mivn.ui.style").border(),
						footer = footer(), footer_pos = "center",
					})
					-- Opening motion now, before the first redraw (ui/visuals/plugins.lua).
					require("mivn.ui.visuals.plugins").attach(win, "oil")
					-- Oil changes the title right after this event: redraw the whole window
					-- once it has, so no piece of the previous title stays on screen.
					vim.schedule(function()
						if vim.api.nvim_win_is_valid(win) then
							pcall(vim.api.nvim__redraw, { win = win, valid = false, flush = true })
						end
					end)
				end
			end,
		})
	end,
}
