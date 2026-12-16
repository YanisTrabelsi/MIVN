vim.opt_local.expandtab = true
vim.opt_local.tabstop = 4
vim.opt_local.shiftwidth = 4
vim.opt_local.softtabstop = 4
vim.opt_local.autoindent = true
vim.opt_local.smartindent = false
vim.opt_local.indentexpr = "v:lua.require'mivn.asm_indent'.get_indent()"

-- asm-lsp when it runs; otherwise the keys keep Vim's meaning (K: keywordprg, C-k: digraph).
local function has_server(method)
	return #vim.lsp.get_clients({ bufnr = 0, method = method }) > 0
end
vim.keymap.set("n", "K", function()
	if has_server("textDocument/hover") then
		vim.lsp.buf.hover()
	else
		vim.cmd.normal({ vim.v.count1 .. "K", bang = true })
	end
end, { buffer = true, desc = "Show ASM instruction documentation" })
vim.keymap.set("i", "<C-k>", function()
	if has_server("textDocument/signatureHelp") then
		vim.schedule(vim.lsp.buf.signature_help) -- not inside the expr (textlock)
		return ""
	end
	return "<C-k>"
end, { buffer = true, expr = true, desc = "Show ASM operand help" })
