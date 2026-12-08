-- Python debugger: nvim-dap + debugpy (installed by Mason) as the engine, MIVN's own
-- interface (mivn/debugger.lua, ui/debugger.lua). <leader>dd debugs the current
-- file; while stopped, single keys drive the session and `?` lists them.
-- Loaded on the first <leader>d… key. Switch: plugins.python_debug.
local function debugger()
	return require("mivn.debugger")
end

return {
	"mfussenegger/nvim-dap",
	enabled = require("mivn.settings").plugin_enabled("python_debug"),
	keys = {
		{ "<leader>dd", function() debugger().start() end, desc = "Debug: this file / continue" },
		{ "<leader>dp", function() debugger().pick() end, desc = "Debug: choose a file" },
		{ "<leader>da", function() debugger().start_with_args() end, desc = "Debug: with arguments" },
		{ "<leader>db", function() debugger().toggle_breakpoint() end, desc = "Debug: toggle breakpoint" },
		{ "<leader>dB", function() debugger().conditional_breakpoint() end, desc = "Debug: conditional breakpoint" },
		{ "<leader>dC", function() debugger().clear_breakpoints() end, desc = "Debug: clear breakpoints" },
		{ "<leader>dr", function() debugger().actions.restart() end, desc = "Debug: restart" },
		{ "<leader>dq", function() debugger().close() end, desc = "Debug: quit" },
		{ "<leader>du", function() debugger().actions.panel() end, desc = "Debug: toggle panel" },
		{ "<leader>de", function() debugger().inspect() end, mode = { "n", "x" }, desc = "Debug: inspect" },
		{ "<leader>dw", function() debugger().actions.watch() end, mode = { "n", "x" }, desc = "Debug: watch expression" },
		{ "<leader>d?", function() debugger().help() end, desc = "Debug: keys" },
	},
	dependencies = {
		{ "mfussenegger/nvim-dap-python", lazy = true }, -- its rockspec would load it at startup
		"theHamsta/nvim-dap-virtual-text",
		"jay-babu/mason-nvim-dap.nvim",
		"williamboman/mason.nvim",
	},
	config = function()
		require("mason-nvim-dap").setup({ ensure_installed = { "python" }, automatic_installation = true })
		require("dap-python").setup(debugger().debugpy_python())
		-- Values next to the code; changed ones stand out.
		require("nvim-dap-virtual-text").setup({
			enabled = true,
			highlight_changed_variables = true,
			highlight_new_as_changed = true,
			show_stop_reason = true,
			commented = false,
			virt_text_pos = "eol",
		})
		debugger().setup()
	end,
}
