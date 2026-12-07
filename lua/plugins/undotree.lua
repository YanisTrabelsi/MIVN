-- Undotree: edit history as a tree (<leader>u). j/k move through the states and show
-- each one in the buffer at once; <CR> applies it, q closes. Loaded on first use.
-- Persistent history (editor.persistent_undo) is set in mivn/options.lua.
return {
	"mbbill/undotree",
	enabled = require("mivn.settings").plugin_enabled("undotree"),
	cmd = "UndotreeToggle",
	keys = { { "<leader>u", "<cmd>UndotreeToggle<cr>", desc = "Undo history (j/k previews states)" } },
	init = function()
		vim.g.undotree_WindowLayout = 2
		vim.g.undotree_SetFocusWhenToggle = 1
		vim.g.undotree_DiffAutoOpen = 1
		vim.g.undotree_DiffpanelHeight = 12
		vim.g.undotree_RelativeTimestamp = 1
		vim.g.undotree_ShortIndicators = 1
		vim.g.undotree_HelpLine = 1
		vim.cmd([[
			function! g:Undotree_CustomMap()
			  nmap <silent><buffer> j <Plug>UndotreeNextState<Plug>UndotreeEnter
			  nmap <silent><buffer> k <Plug>UndotreePreviousState<Plug>UndotreeEnter
			  nmap <silent><buffer> <Down> <Plug>UndotreeNextState<Plug>UndotreeEnter
			  nmap <silent><buffer> <Up> <Plug>UndotreePreviousState<Plug>UndotreeEnter
			  nmap <silent><buffer> <CR> <Plug>UndotreeEnter
			  nmap <silent><buffer> q <Plug>UndotreeClose
			endfunction
		]])
	end,
}
