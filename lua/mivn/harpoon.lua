-- Marks: a few files per project, one key each (<Space>1…). The list is kept per
-- project (git root, else working folder) in stdpath("state")/mivn_harpoon.json.
-- Panel: ui/harpoon.lua. Options: plugin_options.harpoon.max (default 5, 1–9).
local M = {}
local data -- { [project] = { path, … } }
local data_stamp -- the file's mtime when `data` was read: another Neovim may write it too

local function store()
	return vim.fn.stdpath("state") .. "/mivn_harpoon.json"
end

local function notify(message, level)
	vim.notify("MIVN: " .. message, level or vim.log.levels.INFO)
end

local function stamp()
	local stat = vim.uv.fs_stat(store())
	return stat and (stat.mtime.sec .. "." .. stat.mtime.nsec) or nil
end

local function all()
	local now = stamp()
	if data and now == data_stamp then
		return data
	end
	data, data_stamp = {}, now
	local ok, lines = pcall(vim.fn.readfile, store())
	if ok then
		local decoded_ok, decoded = pcall(vim.json.decode, table.concat(lines, "\n"))
		if decoded_ok and type(decoded) == "table" then
			data = decoded
		end
	end
	return data
end

-- Writes this project's list into the file as it is now on disk, so the other
-- projects' marks (maybe changed by another Neovim) are kept.
local function save()
	local root = M.root()
	local mine = data and data[root] or {}
	data = nil
	local lists = all()
	lists[root] = mine
	vim.fn.mkdir(vim.fn.stdpath("state"), "p")
	if not pcall(vim.fn.writefile, { vim.json.encode(lists) }, store()) then
		notify("could not save the marked files in " .. store(), vim.log.levels.WARN)
	end
	data, data_stamp = lists, stamp()
end

function M.max()
	local max = tonumber(require("mivn.settings").plugin_options("harpoon").max) or 5
	return math.max(1, math.min(math.floor(max), 9))
end

function M.root()
	local cwd = vim.uv.cwd() or "."
	return vim.fs.root(cwd, ".git") or cwd
end

-- Marked files of the current project, in order.
function M.list()
	local lists, root = all(), M.root()
	lists[root] = lists[root] or {}
	return lists[root]
end

function M.index_of(path)
	for index, marked in ipairs(M.list()) do
		if marked == path then
			return index
		end
	end
end

local function name_of(path)
	return vim.fn.fnamemodify(path, ":t")
end

-- Marks the file (the current one by default), or unmarks it when already marked.
function M.toggle(path)
	path = path or vim.api.nvim_buf_get_name(0)
	if path == "" or vim.bo.buftype ~= "" and path == vim.api.nvim_buf_get_name(0) then
		notify("this buffer is not a file", vim.log.levels.WARN)
		return
	end
	path = vim.fn.fnamemodify(path, ":p")
	local list = M.list()
	local index = M.index_of(path)
	if index then
		table.remove(list, index)
		notify(("%s unmarked"):format(name_of(path)))
	elseif #list >= M.max() then
		notify(("%d marks already (plugin_options.harpoon.max)"):format(M.max()), vim.log.levels.WARN)
		return
	else
		list[#list + 1] = path
		notify(("%s marked as %d"):format(name_of(path), #list))
	end
	save()
end

function M.remove(index)
	local list = M.list()
	if list[index] then
		table.remove(list, index)
		save()
	end
end

-- Swaps a mark with its neighbour; returns the new index.
function M.move(index, step)
	local list = M.list()
	local target = index + step
	if not list[index] or not list[target] then
		return index
	end
	list[index], list[target] = list[target], list[index]
	save()
	return target
end

function M.jump(index)
	local path = M.list()[index]
	if not path then
		notify(("no file marked as %d"):format(index), vim.log.levels.WARN)
		return
	end
	if vim.fn.filereadable(path) == 0 then
		notify(("%s no longer exists"):format(path), vim.log.levels.WARN)
		return
	end
	if vim.fn.fnamemodify(vim.api.nvim_buf_get_name(0), ":p") ~= path then
		vim.cmd.edit(vim.fn.fnameescape(path))
	end
end

return M
