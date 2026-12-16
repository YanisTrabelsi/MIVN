# MIVN code map

For using MIVN, see the [main README](../../README.md). This page is for changing it.

## Where things live

| I want to… | Go to |
|---|---|
| Change a setting, turn a plugin on/off | `user_config.lua` (or the settings panel, `<Space>os`) |
| Change a default value or what values are allowed | `settings/defaults.lua`, `settings/schema.lua` |
| Show a setting in the settings panel | `ui/settings_panel.lua`, `sections` table (`heading(label)` adds a group title, not selectable) |
| Let users hide an element on screen | a `visuals.<name>` switch read at render time; list it in the panel's Interface section under its area, and in `BARS` |
| Add a style choice | `ui/style.lua` `choices`, read it with `style.get(name)`; default in `settings/defaults.lua`, comment in `settings/user_config_template.lua` |
| Change a color or highlight group | `theme.lua`: palette roles from `theme.colors`, shared tokens (frame, bar, selection, pill) in `M.tokens` |
| Open a MIVN-styled window | `ui/float.lua` (`open`, `hints`, `center`, `close`) |
| Add or change a global keymap | `keymaps.lua` |
| Change a plugin's keymap or setup | `../plugins/<plugin>.lua` |
| Add an LSP server, or change which language enables it | `lsp.lua`; options in `plugin_options.lsp.servers` |
| Change an editor option or the diagnostics display | `options.lua` |
| Add a user command | `commands.lua` |
| Add a contributor / a dashboard tip | `contributors.lua` / `tips.lua` |
| Add a snippet | `../snippets/<language>.lua` |

## Modules

| File | Purpose |
|---|---|
| `init.lua` | Boot order: options → theme (only without Catppuccin, which applies it itself) → autocmds → tabline → smooth scroll → keymaps → key history → commands → updates → plugins (lazy.nvim, with unused built-in plugins turned off). |
| `user_config.lua` | The settings the user edits. Not tracked by git (updates never change it); created on first start from `settings/user_config_template.lua`. |
| `settings/init.lua` | Loads `user_config.lua` over the defaults, live-reloads it on save. `get()` returns a copy, `current()` the shared table (hot paths, read only), `set(path, value)` writes one value into the file and reloads, `set_many(entries)` several in one write and one reload (profiles, "Turn all on/off"). |
| `settings/defaults.lua` | Default value of every setting. |
| `settings/schema.lua` | Validation: allowed choices, number ranges, colors, types. Invalid values fall back to their default. |
| `settings/file.lua` | Edits values in `user_config.lua` in place, keeping comments; a one-line `return { … }` is split first. The new text is run and each value read back before writing: a layout it cannot edit safely (several settings on one line) is refused, never corrupted. |
| `settings/profiles.lua` | `:MivnProfile`: built-in profiles (look and editor only), saved ones in `stdpath("data")/profiles/`, `custom` / `previous`, export and import. Plugins, languages, installs and updates are never part of a profile (switching them installs or deletes files). Panel in `ui/profiles.lua` (`<Space>op`). |
| `options.lua` | Vim options, filetypes, undo directory, diagnostics; `apply()` re-applies `editor`/`diagnostics` live. Also the per-window look (`apply_window`): file windows get the `editor` options, terminals and special buffers their own, re-applied on `BufEnter`/`WinEnter` and `FileType` (Oil sets its buffer type after `BufEnter`). |
| `theme.lua` | Every highlight group, built from the palette; Catppuccin setup. Re-applied on `ColorScheme` and on settings reload; plugins never need to call it. |
| `keymaps.lua` | Global keymaps and the arrow-key switch. |
| `commands.lua` | `:MivnSettings`, `:MivnSettingsFile`, `:MivnSettingsReload`, `:MivnContributors`, `:MivnUpdate`, `:MivnUndotree`, `:MivnProfile`, `:MivnHarpoon` / `:MivnHarpoonMark` (with `plugins.harpoon`), `:MivnFeedback`. |
| `feedback.lua` | `:MivnFeedback`: subject picker, message window, then sends it by mail to the maintainer through a Formspree form (`curl`, async; `M.form_id`). |
| `update.lua` | Update check (background, `updates.*`) and install (stash, fast-forward, restore edits). |
| `lsp.lua` | Known servers, language → server mapping, enable rules, and Mason installs/uninstalls (in the background, after startup). |
| `plugin_files.lua` | With `plugin_install.uninstall_disabled`: deletes the folders of disabled or unused plugins after startup (lazy.nvim keeps them by default and reinstalls missing enabled ones at start). |
| `key_history.lua` | Recent Normal-mode keys shown in the status line (text typed in Insert, Command-line or Terminal mode is not; a whole `:command` or `/search` counts as one entry). |
| `contributors.lua`, `tips.lua` | Leaderboard data, dashboard tips (one entry per tip: `en`, `fr`, and `needs`, a plugin or setting path, so a tip for a feature that is off is never shown). |
| `asm_indent.lua` | Assembly `indentexpr`. |
| `selection.lua` | `editor.incremental_selection`: Enter / Backspace grow and shrink the selection (Neovim's `an` / `in`, plus a per-buffer stack so Backspace retraces Enter exactly). Keys in `keymaps.lua`. |
| `harpoon.lua` | `plugins.harpoon`: marked files per project, stored in `stdpath("state")/mivn_harpoon.json` (re-read when another Neovim changed it; a save rewrites only the current project's list); panel in `ui/harpoon.lua`. |
| `long_lines.lua` | `formatting.python_long_lines`: Flake8's line limit (from its config) and the conform formatter that wraps longer Python lines (`ruff format --range` per line, comments split in Lua). |
| `debugger.lua` | Python debugger controller on nvim-dap: session tab, listeners, keys, actions, inspector, stdin window (views in `ui/debugger.lua`). `../python/debug/sitecustomize.py`, put on the program's `PYTHONPATH`, announces each stdin read with an OSC sequence caught by `TermRequest`. |
| `autocmds/` | `autosave`, `cursor` (themed cursor), `editing` (yank flash, restore position, trim spaces), `external_changes` (reload files changed on disk). |
| `ui/` | Everything MIVN draws itself: `style`, `float`, `statusline`, `statuscolumn`, `tabline`, `smooth_scroll`, `dashboard` (`init`: startup hook and `:Dashboard`; `hud`: panels, graphs, animations, loaded when shown), `leaderboard`, `settings_panel`, `undotree` (undo history panel: graph, live preview, diffs read from a hidden copy of the history), `arrow_shame`, `debugger` (debug panel, key bar, help), `winbar` (file path per window), `animate` (shared animation engine: transitions, loops, easing, the `animations` switches), `visuals/` (effects behind the `visuals` switches: `init` mode colors, dimmed windows, cursor word, trailing spaces, yank fade; `scrollbar`; `color_preview`; `git_signs`; `selection_hint`; `motion`: scan line, closing frame, focus sweep, typing glow, search pulse, save scan; `plugins`: frame glow, title and scan line for plugin windows, a horizontal deploy for which-key and the floating terminal, the preview sliding out from behind the search block for Telescope). `animate` runs every animation on one shared clock and holds the UX rules; `float.title_fx` animates titles (decode, shimmer). |
| `../plugins/*.lua` | One lazy.nvim spec per plugin, gated by its `plugins` switch and lazy-loaded where possible. |

## How settings flow

`user_config.lua` → `settings` (merge over defaults, validate) → read by modules and plugin specs. On save (or a change in the panel) the live parts re-apply and the `User MivnSettingsReloaded` event fires; modules that depend on settings listen to it. Plugin switches and `plugin_options` need a restart, and MIVN says so. A syntax error keeps the last valid settings.

LSP: a server runs if any of its `languages` is `true`, unless `plugin_options.lsp.servers.<name>.enabled` says otherwise. Extra servers run with `enabled = true` (add `ensure_installed = true` to install them with Mason; the Mason package is found from the server name). `M.tools` lists formatters Mason installs for a language, each while its `wanted(config)` is true (Prettier: `conform` on; Ruff: `conform` or `formatting.python_long_lines` on; Flake8 and selene: `lint` on). Mason itself loads only when needed: `plugins/lsp.lua` puts its `bin/` folder on `PATH` so installed servers start without it.

## Adding a plugin

1. Add a switch under `plugins` in `settings/defaults.lua` and `settings/user_config_template.lua`; add its options under `plugin_options` in the template (and in `settings/schema.lua` if some must be tables).
2. Create `../plugins/<name>.lua` with `enabled = require("mivn.settings").plugin_enabled("<name>")`, a lazy-loading trigger (`event`, `cmd`, `keys`, `ft`), and options from `settings.plugin_options("<name>")`.
3. Colors: add highlight groups in `theme.lua` from the palette roles (no need to re-apply the theme from the plugin: plugins define their groups as defaults). Leader group: add it in `../plugins/whichkey.lua`.
