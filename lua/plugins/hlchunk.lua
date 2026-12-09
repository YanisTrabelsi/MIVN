-- Indent guides and a highlighted frame around the current block.
-- Guide character: styles.indent. Options: plugin_options.hlchunk. hlchunk skips
-- special buffers (dashboard, help, terminals, Oil…) by itself.
-- visuals.indent_guides / visuals.block_frame turn each part on or off live
-- (hlchunk's :EnableHL… / :DisableHL… commands).
return {
	"shellRaining/hlchunk.nvim",
	enabled = require("mivn.settings").plugin_enabled("hlchunk"),
	event = "BufReadPre",
	config = function()
		local options = require("mivn.settings").plugin_options("hlchunk")
		local colors = require("mivn.settings").current().theme.colors
		local setup = {
			chunk = {
				enable = options.chunk ~= false,
				style = {
					{ fg = colors.primary }, -- Active chunk.
					{ fg = options.error_color or colors.error }, -- Error.
				},
				chars = {
					horizontal_line = "─",
					vertical_line = "│",
					left_top = "╭",
					left_bottom = "╰",
					right_arrow = "─",
				},
				textobject = "",
				-- animations.plugin_hlchunk: the frame draws itself (delay 0 = instant).
				delay = require("mivn.ui.animate").on("plugin_hlchunk") and 300 or 0,
				duration = math.max(require("mivn.settings").current().animations.duration_ms, 100),
				max_file_size = options.max_file_size or (1024 * 1024),
				error_sign = false,
			},
			indent = {
				enable = options.indent ~= false,
				style = {
					{ fg = options.indent_colors and options.indent_colors[1] or colors.surface },
					{ fg = options.indent_colors and options.indent_colors[2] or colors.surface },
					{ fg = options.indent_colors and options.indent_colors[3] or colors.surface },
				},
				-- styles.indent
				chars = { ({ line = "│", thin = "▏", dashed = "┆", dotted = "┊" })[require("mivn.ui.style").get("indent")] or "│" },
			},
			line_num = {
				enable = options.line_num ~= false,
				style = colors.primary,
			},
			blank = {
				enable = options.blank == true,
			},
		}
		setup = vim.tbl_deep_extend("force", setup, options.setup or {})
		require("hlchunk").setup(setup)

		-- The parts allowed by plugin_options exist from the start; the visuals
		-- switches show or hide them.
		local function apply()
			local visuals = require("mivn.settings").current().visuals
			for command, shown in pairs({ Chunk = visuals.block_frame, LineNum = visuals.block_frame, Indent = visuals.indent_guides }) do
				local name = (shown and "EnableHL" or "DisableHL") .. command
				pcall(function() vim.cmd(name) end)
			end
		end
		apply()
		vim.api.nvim_create_autocmd("User", {
			group = vim.api.nvim_create_augroup("MivnHlchunk", { clear = true }),
			pattern = "MivnSettingsReloaded",
			callback = apply,
		})
	end,
}
