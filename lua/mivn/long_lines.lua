-- Python lines longer than Flake8 allows (E501), wrapped on save when
-- formatting.python_long_lines is on. Run by conform (plugins/conform.lua).
-- Code: `ruff format --range` on each long line, so only the statement holding it
-- is rewritten, never the rest of the file. Comments alone on their line: split
-- between words. Long strings, docstrings and pragma comments stay as they are.
local M = {}

-- Characters, as Flake8 counts them (Python's len()).
local function length(text)
	return #text - select(2, text:gsub("[\128-\191]", ""))
end

-- Options of the [flake8] section of an INI file; nil when it has none.
local function flake8_section(path)
	local file = io.open(path, "r")
	if not file then
		return nil
	end
	local options, section, key
	for line in file:lines() do
		local header = line:match("^%s*%[(.-)%]%s*$")
		if header then
			section, key = header, nil
			if header == "flake8" or header == "flake8:local-plugins" then
				options = options or {}
			end
		elseif section == "flake8" and not line:match("^%s*[#;]") then
			local name, value = line:match("^([%w_%-]+)%s*[=:]%s*(.-)%s*$")
			if name then
				key = name:gsub("_", "-")
				options[key] = value
			elseif key and line:match("^%s+%S") then
				options[key] = options[key] .. " " .. vim.trim(line)
			end
		end
	end
	file:close()
	return options
end

local function e501_code(code)
	return ("E501"):sub(1, #code) == code
end

-- Flake8's line limit, found the way Flake8 finds its config: the first
-- setup.cfg / tox.ini / .flake8 with a [flake8] section, from the working
-- directory (nvim-lint runs flake8 there) up to the home folder. 79 without one;
-- false when that file ignores E501.
function M.limit()
	local dir = vim.fs.normalize(vim.fn.getcwd())
	local home = vim.fs.normalize(vim.uv.os_homedir() or "")
	while true do
		for _, name in ipairs({ "setup.cfg", "tox.ini", ".flake8" }) do
			local options = flake8_section(dir .. "/" .. name)
			if options then
				for _, ignore in ipairs({ "ignore", "extend-ignore" }) do
					for code in (options[ignore] or ""):upper():gmatch("%u+%d*") do
						if e501_code(code) then
							return false
						end
					end
				end
				return tonumber(options["max-line-length"]) or 79
			end
		end
		local parent = vim.fs.dirname(dir)
		if parent == dir or parent == home then
			return 79
		end
		dir = parent
	end
end

-- Does Flake8 report E501 on this line?
local function too_long(line, max)
	local text = line:gsub("%s+$", "")
	if length(text) <= max then
		return false
	end
	local noqa = text:lower():match("#%s*noqa(.*)")
	if noqa then
		local codes = noqa:match("^:%s?(.*)")
		if not codes then
			return false
		end
		for code in codes:upper():gmatch("%u%d+") do
			if e501_code(code) then
				return false
			end
		end
	end
	-- Flake8 lets a comment made of one long word (a URL) through.
	local first, word, rest = text:match("^%s*(%S+)%s+(%S+)(.*)$")
	return not (first == "#" and rest == "" and length(text) - length(word) < max - 7)
end

-- Comments read by tools: splitting them would change what they mean.
local PRAGMAS = {
	pylint = true, type = true, fmt = true, isort = true, pragma = true, noqa = true, mypy = true,
	pyright = true, ruff = true, flake8 = true, nosec = true, yapf = true,
}

-- With Treesitter (a `#` inside a string is no comment): the rows of the comments
-- alone on their line, and the rows inside a string begun on an earlier row
-- (docstrings), which no tool can wrap.
local function syntax(lines)
	local comments, strings = {}, {}
	pcall(function()
		local source = table.concat(lines, "\n")
		local root = vim.treesitter.get_string_parser(source, "python"):parse()[1]:root()
		local query = vim.treesitter.query.parse("python", "(comment) @comment (string) @string")
		for id, node in query:iter_captures(root, source) do
			local start_row, start_col, end_row = node:range()
			if query.captures[id] == "string" then
				for row = start_row + 2, end_row + 1 do
					strings[row] = true
				end
			elseif lines[start_row + 1]:sub(1, start_col):match("^%s*$") then
				comments[#comments + 1] = start_row + 1
			end
		end
	end)
	return comments, strings
end

local function wrap_comment(line, max)
	local cr = line:match("\r$") or "" -- a CRLF file read as Unix keeps its endings
	local prefix, text = line:match("^(%s*#+%s*)(.-)%s*$")
	local tool = text and text:match("^([%w_%-]+):")
	if not prefix or (tool and PRAGMAS[tool:lower()]) or text:match("^!") or text:match("coding[:=]") then
		return nil
	end
	local width = max - length(prefix)
	if width < 20 then
		return nil
	end
	local wrapped, current = {}, nil
	for word in text:gmatch("%S+") do
		if current and length(current) + 1 + length(word) > width then
			wrapped[#wrapped + 1] = prefix .. current .. cr
			current = word
		else
			current = current and (current .. " " .. word) or word
		end
	end
	wrapped[#wrapped + 1] = prefix .. (current or "") .. cr
	return #wrapped > 1 and wrapped or nil
end

local function ruff_command()
	local path = vim.fn.exepath("ruff")
	if path ~= "" then
		return path
	end
	local mason = require("mivn.settings").plugin_options("lsp").mason
	local root = type(mason) == "table" and mason.install_root_dir or vim.fn.stdpath("data") .. "/mason"
	path = root .. "/bin/ruff"
	return vim.fn.executable(path) == 1 and path or nil
end

local warned = {}
local function warn_once(key, message)
	if not warned[key] then
		warned[key] = true
		vim.notify("MIVN: " .. message, vim.log.levels.WARN)
	end
end

-- conform Lua formatter: `callback(err, new_lines)`.
function M.format(ctx, lines, callback)
	local max = M.limit()
	if not max then
		return callback(nil, lines)
	end
	max = math.min(max, 320) -- Ruff's own ceiling
	-- conform drops every result once its timeout_ms is over: hand back what is done
	-- before that (the rest is wrapped at the next save).
	local budget = (tonumber(require("mivn.settings").plugin_options("conform").timeout_ms) or 500) - 150
	local deadline = vim.uv.hrtime() + math.max(budget, 100) * 1e6
	lines = vim.deepcopy(lines)
	local rows = syntax(lines)
	for index = #rows, 1, -1 do
		local row = rows[index]
		local wrapped = too_long(lines[row], max) and wrap_comment(lines[row], max)
		if wrapped then
			lines[row] = wrapped[1]
			for offset = 2, #wrapped do
				table.insert(lines, row + offset - 1, wrapped[offset])
			end
		end
	end

	local ruff = ruff_command()
	if not ruff then
		warn_once("ruff", "Ruff not found: long Python code lines are not wrapped (Mason installs it while the LSP plugin is on, or put ruff on PATH).")
		return callback(nil, lines)
	end
	local tabs = false
	for _, line in ipairs(lines) do
		if line:match("^\t") then
			tabs = true
			break
		end
	end
	-- Lines Ruff left too long (a string, a trailing comment), not tried again.
	local tried = {}
	local step
	step = function()
		local row
		local _, strings = syntax(lines)
		for index, line in ipairs(lines) do
			if not tried[line] and not strings[index] and not line:match("^%s*#") and too_long(line, max) then
				row = index
				break
			end
		end
		local left_ms = (deadline - vim.uv.hrtime()) / 1e6
		if not row or left_ms < 20 then
			return callback(nil, lines)
		end
		-- The whole line (`row-row` alone would be an empty range).
		local range = ("%d:1-%d:%d"):format(row, row, length(lines[row]) + 1)
		-- Quotes kept as written: only the line length is the point here.
		local command = { ruff, "format", "--line-length", tostring(max), "--range", range,
			"--config", 'format.quote-style = "preserve"' }
		-- Ruff rewrites the indentation of a block that does not use its style.
		if tabs then
			vim.list_extend(command, { "--config", 'format.indent-style = "tab"' })
		end
		vim.list_extend(command, { "--stdin-filename", ctx.filename ~= "" and ctx.filename or "stdin.py", "-" })
		vim.system(command, { stdin = table.concat(lines, "\n") .. "\n", cwd = ctx.dirname, text = true, timeout = math.floor(left_ms) },
			vim.schedule_wrap(function(result)
				local stderr = result.stderr or ""
				-- Out of time: what is done so far.
				if result.signal ~= 0 then
					return callback(nil, lines)
				end
				-- Code being typed (syntax error): left as is, without a message.
				if result.code ~= 0 and not stderr:find("Failed to parse", 1, true) then
					warn_once("ruff_error", "Ruff: " .. vim.trim(stderr:match("[^\n]*") or ""))
					return callback(nil, lines)
				end
				local formatted = vim.split(result.stdout:gsub("\n$", ""), "\n", { plain = true })
				if result.code ~= 0 or vim.deep_equal(formatted, lines) then
					tried[lines[row]] = true
				else
					lines = formatted
				end
				step()
			end))
	end
	step()
end

return M
