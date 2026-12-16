-- MIVN entry point. Everything else starts from lua/mivn/init.lua.
-- Settings you are meant to edit live in lua/mivn/user_config.lua (:MivnSettings).
vim.g.mapleader = " "

-- Bootstrap lazy.nvim
local lazypath = vim.fn.stdpath("data") .. "/lazy/lazy.nvim"
if not vim.uv.fs_stat(lazypath) then
	local cloned, output = pcall(vim.fn.system, {
		"git",
		"clone",
		"--filter=blob:none",
		"https://github.com/folke/lazy.nvim.git",
		"--branch=stable",
		lazypath,
	})
	if not cloned or vim.v.shell_error ~= 0 then
		-- First start without network (or git): say so instead of a "module not found".
		vim.api.nvim_echo({
			{ "MIVN: could not download lazy.nvim (plugin manager). Check git and your connection, then restart.\n", "ErrorMsg" },
			{ tostring(output), "WarningMsg" },
		}, true, {})
		vim.fn.delete(lazypath, "rf")
		return
	end
end
vim.opt.rtp:prepend(lazypath)

require("mivn").setup()
