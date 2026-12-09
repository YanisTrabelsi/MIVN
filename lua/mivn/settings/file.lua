-- Edits user_config.lua in place: only the value of one setting is replaced, so
-- the user's comments and layout are kept. Used by settings.set() (settings panel).
local M = {}

local function serialize(value)
	if type(value) == "string" then
		return string.format("%q", value)
	end
	return tostring(value)
end

-- Line number of `path` (e.g. { "editor", "wrap" }) in `lines`, found by tracking
-- `key = {` nesting. The outer `return {` is not part of any path.
-- With `header`, finds the `key = {` line that opens the table at `path` instead
-- ({} = the `return {` line).
function M.find_line(lines, path, header)
	if header and #path == 0 then
		for index, line in ipairs(lines) do
			if line:match("^%s*return%s*{") then
				return index
			end
		end
		return nil
	end
	local stack = {}
	for index, line in ipairs(lines) do
		local code = line:gsub('"[^"]*"', '""'):gsub("%-%-.*$", "")
		local opens = select(2, code:gsub("{", ""))
		local closes = select(2, code:gsub("}", ""))
		local key, rest = code:match("^%s*([%a_][%w_]*)%s*=%s*(.*)$")
		if key and #stack == #path - 1 and key == path[#path] and (rest:match("^{") ~= nil) == (header == true) then
			local match = true
			for depth, name in ipairs(stack) do
				match = match and name == path[depth]
			end
			if match then
				return index
			end
		end
		if opens > closes then
			stack[#stack + 1] = key or false -- false: `return {`
		elseif closes > opens then
			for _ = 1, closes - opens do
				stack[#stack] = nil
			end
		end
		if stack[1] == false then
			table.remove(stack, 1)
		end
	end
end

-- `line` with the value after `key =` replaced (strings, numbers, booleans).
function M.replace_value(line, key, value)
	local prefix, after = line:match("^(%s*" .. key .. "%s*=%s*)(.*)$")
	local length
	if after:sub(1, 1) == '"' then
		length = 2
		while length <= #after and after:sub(length, length) ~= '"' do
			length = length + (after:sub(length, length) == "\\" and 2 or 1)
		end
	else
		length = #(after:match("^[%w_.%-]+") or "")
	end
	return prefix .. serialize(value) .. after:sub(length + 1)
end

-- Adds a setting the file does not have yet (e.g. one introduced by an update):
-- the missing tables are created inside the deepest one that exists.
function M.insert(lines, path, value)
	for depth = #path - 1, 0, -1 do
		local parent = vim.list_slice(path, 1, depth)
		local index = M.find_line(lines, parent, true)
		if index then
			local indent = lines[index]:match("^(%s*)") .. "\t"
			local added = {}
			for level = depth + 1, #path - 1 do
				added[#added + 1] = indent .. string.rep("\t", level - depth - 1) .. path[level] .. " = {"
			end
			added[#added + 1] = indent .. string.rep("\t", #path - depth - 1) .. path[#path] .. " = " .. serialize(value) .. ","
			for level = #path - 1, depth + 1, -1 do
				added[#added + 1] = indent .. string.rep("\t", level - depth - 1) .. "},"
			end
			for offset, line in ipairs(added) do
				table.insert(lines, index + offset, line)
			end
			return true
		end
	end
	return false
end

-- Writes `value` at `path` in the file. Returns true, or false and a reason.
function M.write(file, path, value)
	local bufnr = vim.fn.bufnr(file)
	if bufnr ~= -1 and vim.bo[bufnr].modified then
		return false, "user_config.lua has unsaved edits; save them first."
	end
	local lines = vim.fn.readfile(file)
	local index = M.find_line(lines, path)
	if index then
		lines[index] = M.replace_value(lines[index], path[#path], value)
	elseif not M.insert(lines, path, value) then
		return false, "`" .. table.concat(path, ".") .. "` is missing from user_config.lua; add it there."
	end
	vim.fn.writefile(lines, file)
	if bufnr ~= -1 then
		vim.api.nvim_buf_call(bufnr, function() vim.cmd("silent! checktime") end)
	end
	return true
end

return M
