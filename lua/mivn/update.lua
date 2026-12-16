-- MIVN updates. When MIVN was installed with git, looks in the background (at most
-- every `updates.interval_hours`) for new commits on the branch it tracks, and
-- offers to install them. :MivnUpdate checks right away.
--
-- Installing never loses your work:
--   * user_config.lua is copied to stdpath("state")/mivn/backups first;
--   * local edits are stashed, the update is fast-forwarded, then the edits are put
--     back; when an edit clashes with the update, your version of that file is kept;
--   * a copy with its own commits (diverged) is never touched: update it by hand.
local M = {}

M.dir = vim.fn.stdpath("config") -- repository to update (tests point it elsewhere)

local state_file = vim.fn.stdpath("state") .. "/mivn/update.json"
local checking = false

local text = {
	title = { en = "MIVN · Update", fr = "MIVN · Mise à jour" },
	available = { en = "%d new change%s for MIVN:", fr = "%d nouveauté%s pour MIVN :" },
	more = { en = "… and %d more", fr = "… et %d autre%s" },
	local_edits = { en = "Your local edits are kept.", fr = "Tes modifications locales sont conservées." },
	install = { en = "install", fr = "installer" },
	later = { en = "later", fr = "plus tard" },
	skip = { en = "skip this version", fr = "ignorer cette version" },
	installing = { en = "Installing…", fr = "Installation…" },
	done = { en = "MIVN is up to date. Restart Neovim to use the new version.", fr = "MIVN est à jour. Redémarre Neovim pour utiliser la nouvelle version." },
	kept = { en = "Kept your version of: %s", fr = "Ta version est conservée pour : %s" },
	stashed = { en = "Your local edits are saved in `git stash` (git stash pop).", fr = "Tes modifications locales sont dans `git stash` (git stash pop)." },
	restart = { en = "restart now", fr = "redémarrer" },
	close = { en = "close", fr = "fermer" },
	up_to_date = { en = "MIVN is up to date.", fr = "MIVN est à jour." },
	checking = { en = "MIVN: looking for updates…", fr = "MIVN : recherche de mises à jour…" },
	no_git = {
		en = "MIVN: this copy was not installed with git, so it cannot update itself. Run the install script again to get the latest version.",
		fr = "MIVN : cette copie n'a pas été installée avec git, elle ne peut pas se mettre à jour seule. Relance le script d'installation pour la dernière version.",
	},
	no_upstream = { en = "MIVN: the current branch follows no remote branch.", fr = "MIVN : la branche actuelle ne suit aucune branche distante." },
	offline = { en = "MIVN: could not reach the MIVN repository: %s", fr = "MIVN : impossible de joindre le dépôt MIVN : %s" },
	diverged = {
		en = "MIVN: your copy has its own commits; update it by hand (git pull).",
		fr = "MIVN : ta copie contient ses propres commits ; mets-la à jour à la main (git pull).",
	},
	failed = { en = "MIVN: the update failed, nothing was changed: %s", fr = "MIVN : la mise à jour a échoué, rien n'a été modifié : %s" },
}

local function tr(entry, ...)
	local language = require("mivn.settings").current().dashboard.language
	local value = entry[language] or entry.en
	return select("#", ...) > 0 and value:format(...) or value
end

local function notify(message, level)
	vim.notify(message, level or vim.log.levels.INFO)
end

-- ─── Git ────────────────────────────────────────────────────────────────────

-- Never prompt for a password or an SSH passphrase in the background.
local function environment()
	return {
		GIT_TERMINAL_PROMPT = "0",
		GIT_SSH_COMMAND = vim.env.GIT_SSH_COMMAND or "ssh -o BatchMode=yes -o ConnectTimeout=8",
	}
end

local function command(args)
	return vim.list_extend({ "git", "-C", M.dir }, args)
end

-- Runs git synchronously (local operations only). Returns ok, stdout, stderr.
local function git(args)
	local result = vim.system(command(args), { text = true, env = environment() }):wait(15000)
	return result.code == 0, vim.trim(result.stdout or ""), vim.trim(result.stderr or "")
end

function M.is_git()
	return vim.fn.executable("git") == 1 and vim.uv.fs_stat(M.dir .. "/.git") ~= nil
end

-- Where the local branch stands against the one it tracks (after a fetch).
function M.status()
	local ok, upstream = git({ "rev-parse", "--abbrev-ref", "--symbolic-full-name", "@{u}" })
	if not ok then
		return nil
	end
	local _, behind = git({ "rev-list", "--count", "HEAD..@{u}" })
	local _, ahead = git({ "rev-list", "--count", "@{u}..HEAD" })
	local _, target = git({ "rev-parse", "@{u}" })
	local _, log = git({ "log", "--format=%s", "-n", "6", "HEAD..@{u}" })
	return {
		upstream = upstream,
		behind = tonumber(behind) or 0,
		ahead = tonumber(ahead) or 0,
		target = target,
		commits = log == "" and {} or vim.split(log, "\n"),
	}
end

-- ─── Remembering the last check ─────────────────────────────────────────────

local function read_state()
	local file = io.open(state_file, "r")
	if not file then
		return {}
	end
	local ok, decoded = pcall(vim.json.decode, file:read("*a"))
	file:close()
	return ok and type(decoded) == "table" and decoded or {}
end

local function write_state(state)
	vim.fn.mkdir(vim.fn.fnamemodify(state_file, ":h"), "p")
	local file = io.open(state_file, "w")
	if file then
		file:write(vim.json.encode(state))
		file:close()
	end
end

-- ─── Installing ─────────────────────────────────────────────────────────────

local function backup_user_config()
	local source = M.dir .. "/lua/mivn/user_config.lua"
	if vim.fn.filereadable(source) == 0 then
		return
	end
	local folder = vim.fn.stdpath("state") .. "/mivn/backups"
	vim.fn.mkdir(folder, "p")
	vim.fn.writefile(vim.fn.readfile(source, "b"), folder .. "/user_config-" .. os.date("%Y%m%d-%H%M%S") .. ".lua", "b")
end

-- Fast-forwards to the tracked branch, keeping local edits. Returns ok, message,
-- and the files whose local version was kept over the update.
function M.install()
	local info = M.status()
	if not info then
		return false, tr(text.no_upstream)
	end
	if info.ahead > 0 then
		return false, tr(text.diverged)
	end
	backup_user_config()

	local _, changes = git({ "status", "--porcelain", "--untracked-files=no" })
	local stashed = false
	if changes ~= "" then
		-- `stash push` succeeds without stashing when only submodules or file modes
		-- differ: compare the stash before and after, or `pop` would bring back an
		-- older, unrelated stash of the user's.
		local _, before = git({ "rev-parse", "-q", "--verify", "refs/stash" })
		local ok, _, err = git({ "stash", "push", "--quiet", "-m", "MIVN update" })
		if not ok then
			return false, tr(text.failed, err)
		end
		local _, after = git({ "rev-parse", "-q", "--verify", "refs/stash" })
		stashed = after ~= "" and after ~= before
	end

	local merged, _, merge_error = git({ "merge", "--ff-only", "--quiet", "@{u}" })
	if not merged then
		if stashed then
			git({ "stash", "pop", "--quiet" })
		end
		return false, tr(text.failed, merge_error)
	end

	local kept = {}
	if stashed and not git({ "stash", "pop", "--quiet" }) then
		local _, conflicted = git({ "diff", "--name-only", "--diff-filter=U" })
		if conflicted == "" then
			-- Not a clash we can settle: leave the edits safely in the stash.
			return true, tr(text.done) .. "\n" .. tr(text.stashed), kept
		end
		-- A local edit clashes with the update: keep the user's version of those files.
		for _, path in ipairs(vim.split(conflicted, "\n")) do
			git({ "checkout", "--theirs", "--", path })
			kept[#kept + 1] = path
		end
		git({ "reset", "--quiet" })
		git({ "stash", "drop", "--quiet" })
	end
	return true, tr(text.done), kept
end

-- ─── Prompt ─────────────────────────────────────────────────────────────────

local function prompt(info)
	local float = require("mivn.ui.float")
	local namespace = vim.api.nvim_create_namespace("MivnUpdate")
	local buf = float.buffer("mivn_update")
	local width = math.min(64, vim.o.columns - 4)
	local win
	local mapped = {}

	-- Redraws the window with `lines` ({ text, group }) and `keys` ({ key, label, fn }).
	local function show(lines, keys)
		vim.bo[buf].modifiable = true
		vim.api.nvim_buf_set_lines(buf, 0, -1, false, vim.tbl_map(function(line) return "  " .. line[1] end, lines))
		vim.bo[buf].modifiable = false
		vim.api.nvim_buf_clear_namespace(buf, namespace, 0, -1)
		for row, line in ipairs(lines) do
			if line[2] then
				vim.hl.range(buf, namespace, line[2], { row - 1, 0 }, { row - 1, -1 })
			end
		end
		local layout = float.center(width, #lines)
		local footer = vim.tbl_map(function(key) return { key[1], key[2] } end, keys)
		for _, lhs in ipairs(mapped) do
			pcall(vim.keymap.del, "n", lhs, { buffer = buf })
		end
		mapped = {}
		if win and vim.api.nvim_win_is_valid(win) then
			local chunks = float.hints(footer, width)
			vim.api.nvim_win_set_config(win, vim.tbl_extend("force", layout, {
				footer = #chunks > 0 and chunks or { { " … ", "MivnPanelMuted" } }, footer_pos = "center",
			}))
		else
			win = float.open(buf, { layout = layout, title = tr(text.title), footer = footer, zindex = 70 })
		end
		for _, key in ipairs(keys) do
			for _, lhs in ipairs(type(key[3]) == "table" and key[3] or { key[1] }) do
				vim.keymap.set("n", lhs, key[4], { buffer = buf, nowait = true, silent = true })
				mapped[#mapped + 1] = lhs
			end
		end
	end
	local function close()
		float.close(win)
		float.wipe(buf)
	end

	local plural = info.behind > 1 and "s" or ""
	local lines = { { "" }, { tr(text.available, info.behind, plural), "MivnPanelSectionOpen" }, { "" } }
	for _, subject in ipairs(info.commits) do
		lines[#lines + 1] = { "• " .. vim.fn.strcharpart(subject, 0, width - 8), "MivnPanelLabel" }
	end
	if info.behind > #info.commits then
		local rest = info.behind - #info.commits
		lines[#lines + 1] = { tr(text.more, rest, rest > 1 and "s" or ""), "MivnPanelSubtle" }
	end
	vim.list_extend(lines, { { "" }, { tr(text.local_edits), "MivnPanelSubtle" }, { "" } })

	local function install()
		show({ { "" }, { tr(text.installing), "MivnPanelSubtle" }, { "" } }, {})
		vim.cmd.redraw()
		local ran, ok, message, kept = pcall(M.install)
		if not ran or not ok then
			close()
			notify(ran and message or tr(text.failed, tostring(ok)), vim.log.levels.ERROR)
			return
		end
		local done = { { "" } }
		for _, line in ipairs(vim.split(message, "\n")) do
			done[#done + 1] = { line, "MivnPanelOn" }
		end
		if kept and #kept > 0 then
			done[#done + 1] = { tr(text.kept, table.concat(kept, ", ")), "MivnPanelRestart" }
		end
		done[#done + 1] = { "" }
		local keys = { { "q", tr(text.close), { "q", "<Esc>" }, close } }
		if vim.fn.exists(":restart") == 2 then
			table.insert(keys, 1, { "⏎", tr(text.restart), { "<CR>" }, function()
				close()
				vim.cmd("silent! wall")
				vim.cmd("restart")
			end })
		end
		show(done, keys)
	end

	show(lines, {
		{ "⏎", tr(text.install), { "<CR>" }, install },
		{ "l", tr(text.later), { "l", "q", "<Esc>" }, close },
		{ "s", tr(text.skip), { "s" }, function()
			local state = read_state()
			state.skipped = info.target
			write_state(state)
			close()
		end },
	})
end

-- ─── Checking ───────────────────────────────────────────────────────────────

-- opts.manual: check now (ignores the interval and skipped versions) and report
-- every outcome, including "up to date".
function M.check(opts)
	local manual = opts and opts.manual
	if checking then
		return
	end
	if not M.is_git() then
		if manual then
			notify(tr(text.no_git), vim.log.levels.WARN)
		end
		return
	end
	local settings = require("mivn.settings").current().updates
	local state = read_state()
	if not manual and (not settings.check or os.time() - (state.last_check or 0) < settings.interval_hours * 3600) then
		return
	end

	checking = true
	if manual then
		notify(tr(text.checking))
	end
	vim.system(command({ "fetch", "--quiet" }), { text = true, env = environment(), timeout = 30000 }, function(result)
		vim.schedule(function()
			checking = false
			if result.code ~= 0 then
				if manual then
					notify(tr(text.offline, vim.trim(result.stderr or "")), vim.log.levels.WARN)
				end
				return
			end
			state.last_check = os.time()
			write_state(state)
			local info = M.status()
			if not info then
				if manual then
					notify(tr(text.no_upstream), vim.log.levels.WARN)
				end
			elseif info.behind == 0 then
				if manual then
					notify(tr(text.up_to_date))
				end
			elseif manual or state.skipped ~= info.target then
				prompt(info)
			end
		end)
	end)
end

-- Background check a few seconds after startup, only with a UI.
function M.setup()
	vim.api.nvim_create_autocmd("VimEnter", {
		group = vim.api.nvim_create_augroup("MivnUpdate", { clear = true }),
		once = true,
		callback = function()
			vim.defer_fn(function()
				if #vim.api.nvim_list_uis() > 0 then
					M.check()
				end
			end, 3000)
		end,
	})
end

return M
