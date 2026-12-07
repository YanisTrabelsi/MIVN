-- Python debugger (nvim-dap + dap-ui). <leader>dp picks a file; while stopped,
-- single keys (c n i o x b e u) drive the session in the debugged buffer and a
-- legend lists them. Loaded on the first <leader>d… key. Switch: plugins.python_debug.
return {
	"mfussenegger/nvim-dap",
	enabled = require("mivn.settings").plugin_enabled("python_debug"),
	keys = {
		{ "<leader>dp", desc = "Python debug: choose a file" },
		{ "<leader>db", desc = "Python debug: toggle breakpoint" },
		{ "<leader>dB", desc = "Python debug: conditional breakpoint" },
		{ "<leader>du", desc = "Python debug: toggle visual panels" },
		{ "<leader>de", desc = "Python debug: inspect value" },
	},
	dependencies = {
		"mfussenegger/nvim-dap-python",
		"rcarriga/nvim-dap-ui",
		"nvim-neotest/nvim-nio",
		"theHamsta/nvim-dap-virtual-text",
		"jay-babu/mason-nvim-dap.nvim",
		"williamboman/mason.nvim",
	},
	config = function()
		require("lazy").load({ plugins = { "nvim-nio" } })
		local dap = require("dap")
		local dapui = require("dapui")
		local legend_win, legend_buf
		local debug_buf
		local bound_buf
		local protected_buffers = {}
		local debug_keys = { "c", "n", "i", "o", "x", "b", "e", "u" }
		local function clear_debug_keys()
			if bound_buf and vim.api.nvim_buf_is_valid(bound_buf) then
				for _, mode in ipairs({ "n", "i" }) do
					for _, key in ipairs(debug_keys) do pcall(vim.keymap.del, mode, key, { buffer = bound_buf }) end
				end
			end
			bound_buf = nil
		end
		local function protect_buffer(buf)
			if not buf or buf < 0 or not vim.api.nvim_buf_is_valid(buf) then return end
			if protected_buffers[buf] == nil then protected_buffers[buf] = vim.bo[buf].modifiable end
			vim.bo[buf].modifiable = false
		end
		local function restore_buffers()
			clear_debug_keys()
			for buf, was_modifiable in pairs(protected_buffers) do
				if vim.api.nvim_buf_is_valid(buf) then vim.bo[buf].modifiable = was_modifiable end
			end
			protected_buffers = {}
			debug_buf = nil
		end
		local function bind_debug_keys()
			local session = dap.session()
			local frame = session and session.current_frame
			local path = frame and frame.source and frame.source.path
			local buf = path and vim.fn.bufnr(path) or debug_buf
			if buf < 0 and path then buf = vim.fn.bufadd(path) end
			if not buf or buf < 0 or buf == bound_buf then return end
			clear_debug_keys()
			bound_buf = buf
			debug_buf = buf
			protect_buffer(buf)
			local mappings = {
				c = { dap.continue, "Continuer l’exécution" },
				n = { dap.step_over, "Avancer à la ligne suivante" },
				i = { dap.step_into, "Entrer dans la fonction" },
				o = { dap.step_out, "Sortir de la fonction" },
				x = { dap.terminate, "Arrêter le débogueur" },
				b = { dap.toggle_breakpoint, "Basculer un point d’arrêt" },
				e = { function() dapui.eval(nil, { enter = true }) end, "Inspecter la valeur sous le curseur" },
				u = { dapui.toggle, "Afficher ou masquer les panneaux" },
			}
			for key, mapping in pairs(mappings) do
				vim.keymap.set("n", key, mapping[1], { buffer = buf, silent = true, nowait = true, desc = mapping[2] })
				vim.keymap.set("i", key, function()
					pcall(vim.cmd.stopinsert)
					mapping[1]()
				end, { buffer = buf, silent = true, nowait = true, desc = mapping[2] })
			end
		end
		local function close_legend()
			require("mivn.ui.float").close(legend_win)
			require("mivn.ui.float").wipe(legend_buf)
			legend_win, legend_buf = nil, nil
		end
		local function open_legend()
			close_legend()
			local float = require("mivn.ui.float")
			legend_buf = float.buffer()
			local lines = {
				"  c  Continuer     n  Ligne suivante     i  Entrer     o  Sortir     x  Arrêter",
				"  b  Point d’arrêt     e  Inspecter     u  Panneaux",
			}
			vim.api.nvim_buf_set_lines(legend_buf, 0, -1, false, lines)
			vim.bo[legend_buf].modifiable = false
			-- Color each single-letter key.
			local namespace = vim.api.nvim_create_namespace("MivnDebugLegend")
			for row, line in ipairs(lines) do
				for position in line:gmatch("()%f[%w]%l%f[%W]  ") do
					local col = tonumber(position) - 1
					vim.hl.range(legend_buf, namespace, "MivnDebugLegendKey", { row - 1, col }, { row - 1, col + 1 })
				end
			end
			legend_win = float.open(legend_buf, {
				layout = { relative = "editor", row = 1, col = 2, width = math.min(vim.o.columns - 4, 104), height = 2 },
				title = "MIVN · Python debug", enter = false, focusable = false, zindex = 60,
			})
		end
		require("mason-nvim-dap").setup({
			ensure_installed = { "python" },
			automatic_installation = true,
		})
		local debugpy_python = vim.fn.stdpath("data") .. "/mason/packages/debugpy"
			.. (vim.fn.has("win32") == 1 and "/venv/Scripts/python.exe" or "/venv/bin/python")
		require("dap-python").setup(debugpy_python)
		require("nvim-dap-virtual-text").setup({
			enabled = true,
			highlight_changed_variables = true,
			show_stop_reason = true,
			virt_text_pos = "eol",
		})
		dapui.setup({
			icons = { expanded = "▾", collapsed = "▸", current_frame = "▸" },
			layouts = {
				{ elements = { { id = "scopes", size = 0.45 }, { id = "watches", size = 0.25 }, { id = "stacks", size = 0.30 } }, size = 40, position = "left" },
				{ elements = { { id = "repl", size = 0.55 }, { id = "console", size = 0.45 } }, size = 12, position = "bottom" },
			},
		})
		dap.listeners.after.event_initialized["mivn-dapui"] = function() dapui.open() end
		dap.listeners.after.event_initialized["mivn-dap-legend"] = open_legend
		dap.listeners.after.event_stopped["mivn-dap-keys"] = bind_debug_keys
		dap.listeners.before.event_terminated["mivn-dapui"] = function() dapui.close() end
		dap.listeners.before.event_exited["mivn-dapui"] = function() dapui.close() end
		dap.listeners.before.event_terminated["mivn-dap-legend"] = close_legend
		dap.listeners.before.event_exited["mivn-dap-legend"] = close_legend
		dap.listeners.before.event_terminated["mivn-dap-keys"] = restore_buffers
		dap.listeners.before.event_exited["mivn-dap-keys"] = restore_buffers

		local function map(lhs, rhs, desc)
			vim.keymap.set("n", lhs, rhs, { desc = desc, silent = true })
		end
		-- Opens `filename`, protects it from edits and starts debugging it.
		local function launch(filename)
			vim.cmd.edit(vim.fn.fnameescape(filename))
			vim.cmd.update()
			debug_buf = vim.api.nvim_get_current_buf()
			protect_buffer(debug_buf)
			local ok, err = pcall(dap.run, {
				type = "python", request = "launch", name = "MIVN · Déboguer le fichier",
				program = filename, console = "integratedTerminal", stopOnEntry = true,
				justMyCode = false,
			})
			if not ok then
				restore_buffers()
				vim.notify("MIVN Python Debug: " .. tostring(err), vim.log.levels.ERROR)
			end
		end

		map("<leader>dp", function()
			-- Without Telescope or ripgrep: debug the current Python file.
			if not require("mivn.settings").plugin_enabled("telescope") or vim.fn.executable("rg") == 0 then
				if vim.bo.filetype ~= "python" then
					vim.notify("MIVN Python Debug: open a Python file first.", vim.log.levels.WARN)
					return
				end
				launch(vim.fn.expand("%:p"))
				return
			end
			local pickers = require("telescope.pickers")
			local finders = require("telescope.finders")
			local conf = require("telescope.config").values
			local actions = require("telescope.actions")
			local action_state = require("telescope.actions.state")
			local cwd = vim.fn.getcwd()
			pickers.new({}, {
				prompt_title = "MIVN · Python Debugger",
				finder = finders.new_oneshot_job({ "rg", "--files", "-g", "*.py" }, {
					cwd = cwd,
					entry_maker = function(path)
						return {
							value = vim.fs.joinpath(cwd, path),
							display = path,
							ordinal = path,
							filename = vim.fs.joinpath(cwd, path),
						}
					end,
				}),
				sorter = conf.generic_sorter({}),
				previewer = conf.file_previewer({}),
				attach_mappings = function(prompt_bufnr)
					actions.select_default:replace(function()
						local entry = action_state.get_selected_entry()
						if not entry then return end
						local filename = vim.fn.fnamemodify(entry.value, ":p")
						actions.close(prompt_bufnr)
						vim.schedule(function() launch(filename) end)
					end)
					return true
				end,
			}):find()
		end, "Python debug: choose a file")
		map("<leader>db", dap.toggle_breakpoint, "Python debug: toggle breakpoint")
		map("<leader>dB", function() dap.set_breakpoint(vim.fn.input("Breakpoint condition: ")) end, "Python debug: conditional breakpoint")
		map("<leader>du", dapui.toggle, "Python debug: toggle visual panels")
		map("<leader>de", function() dapui.eval(nil, { enter = true }) end, "Python debug: inspect value")
	end,
}
