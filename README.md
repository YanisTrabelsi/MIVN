# MIVN

**MIVN Is Very Nice**: a ready-to-use Neovim setup. It starts in about 35 ms and keeps one look across every window. It has a settings panel, so nothing has to be configured in Lua, and it updates itself.

- **Find anything**: files, text, buffers and Git history with Telescope; folders you edit like text with Oil.
- **Code**: language servers for Python, C/C++, Lua, Bash and Assembly; completion, 150+ snippets, formatting, linting and a Python debugger.
- **Comfort**: auto-save, smooth scrolling, a floating terminal, sessions per folder, undo history as a tree.
- **Your way**: every option, color and style is in a settings panel (`Space` `o` `s`), in English or French.

---

**Contents:** [Install](#install) · [Update](#update) · [First steps](#first-steps) · [Settings](#settings) · [Look and styles](#look-and-styles) · [Keys](#keys) · [Features](#features) · [Plugins](#plugins) · [Commands](#commands) · [Troubleshooting](#troubleshooting) · [For contributors](#for-contributors)

---

## Install

### Requirements

| Needed | Why |
|---|---|
| **Neovim 0.12** or newer | MIVN uses its newest APIs |
| **git** | installs the plugins, and lets MIVN update itself |
| A **[Nerd Font](https://www.nerdfonts.com/)** in your terminal | icons, rounded status bar |
| **[ripgrep](https://github.com/BurntSushi/ripgrep)** (`rg`) | text search in files |
| *Optional:* Ruff, Flake8 | Python formatting and warnings |
| *Optional:* **Node.js** (`npm`) | JavaScript, TypeScript, HTML and CSS servers and Prettier (Mason installs them with npm) |
| *Optional:* `asm-lsp` (`brew install asm-lsp` or `cargo install asm-lsp`) | Assembly completion and docs |

Language servers (Pyright, clangd, Lua, Bash, TypeScript/JavaScript, HTML, CSS, Emmet) and Prettier are installed for you by Mason on first use.

### macOS / Linux

```bash
curl -fsSL https://raw.githubusercontent.com/YanisTrabelsi/MIVN/main/install.sh | bash
nvim
```

The script installs MIVN in `~/.config/nvim` and moves any existing config to `~/.config/nvim.bak.<date>`. When git is available it clones the repository, so MIVN can update itself later.

Or clone it yourself:

```bash
git clone https://github.com/YanisTrabelsi/MIVN.git ~/.config/nvim
nvim
```

### Windows

In PowerShell (config goes to `%LOCALAPPDATA%\nvim`):

```powershell
irm https://raw.githubusercontent.com/YanisTrabelsi/MIVN/main/install.ps1 | iex
nvim
```

If PowerShell blocks the script, run `Set-ExecutionPolicy -Scope CurrentUser RemoteSigned` once. Use Windows Terminal for colors and icons, and install ripgrep with `winget install BurntSushi.ripgrep.MSVC`. In WSL or Git Bash, follow the macOS / Linux steps.

### First launch

The first start downloads the plugins (about a minute). Let it finish, then restart Neovim.

> **Try MIVN next to your own config:** clone it to `~/.config/mivn` and start it with `NVIM_APPNAME=mivn nvim`.

## Update

MIVN looks for a new version in the background, at most once a day. When there is one, a window lists what changed:

| Key | Action |
|---|---|
| `Enter` | install it, then `Enter` again to restart Neovim |
| `l` | ask again later |
| `s` | skip this version |

Run `:MivnUpdate` to check right away. To turn the check off or change its interval, go to the settings panel → **Advanced**, or set `updates` in `user_config.lua`.

Found a bug or have an idea? Open the settings panel and choose **Report a bug or suggest a feature** (key `m`): pick a subject, write your message, and MIVN mails it to the maintainer (needs `curl` and internet).

Your work is safe during an update:

- **Your settings are never touched**: `user_config.lua` is yours and is not part of the repository, so an update cannot change it (it is still copied to `~/.local/state/nvim/mivn/backups/` first).
- **Your edits are kept**: if you changed a file that the update also changes, your version stays.
- **Your own commits**: if your copy has commits of its own, MIVN does not touch it and asks you to run `git pull` yourself.

Automatic updates need a git install. If MIVN was installed without git, run the install script again to update.

## First steps

The leader key is **Space**. Press it and wait: a popup lists every shortcut.

| Keys | What it does |
|---|---|
| `Space` `Space` | find a file in the project |
| `Space` `f` `g` | search text in every file |
| `Space` `f` `r` | reopen a recent file |
| `Space` `o` `f` | file explorer (edit the list to rename, delete with `dd`, save to apply) |
| `Space` `o` `t` | terminal (`Ctrl-D` closes it) |
| `Space` `o` `s` | **settings panel** |
| `Space` `u` | undo history |
| `Space` `l` `a` | quick fixes for the current line |
| `Space` `q` `q` | quit |

The start screen offers the same entries, and shows a tip each time it opens.

## Settings

Open the panel with `Space` `o` `s`, `s` on the start screen, or `:MivnSettings`.

| In the panel | Key |
|---|---|
| Move | `j` / `k` (`Tab` jumps to the next section) |
| Open a section | `Enter`, or its number `1`–`9` |
| Change a value | `Enter` (toggle, next choice, or type a value), `h` / `l` to step |
| Open the settings file | `e` |
| Close | `q` |

The panel has nine sections:

| # | Section | What you set there |
|---|---|---|
| 1 | Appearance | Catppuccin flavour, transparency, cursor line, the 11 palette colors |
| 2 | Styles | the look of each part (see [Look and styles](#look-and-styles)) |
| 3 | Dashboard | title, language (en/fr), style, layout, logo, animations (effect, frame rate, title glow) |
| 4 | Editing | auto-save, recent keys in the status bar, arrow keys |
| 5 | Editor | numbers, wrap, scrolling, tabs, clipboard, mouse, search, splits, undo, spell check, inlay hints, delays, yank flash… |
| 6 | Diagnostics & status bar | how errors are shown, file name in the status bar |
| 7 | Languages | which language servers run; "Uninstall when off" also removes a disabled language's server from Mason (reinstalled when turned back on) |
| 8 | Plugins | turn each plugin on or off (restart needed) |
| 9 | Advanced | updates, opening the settings file |

- **Changes apply at once.** Plugin switches and a few styles need a restart, and the panel says so.
- **One file holds everything.** It is `lua/mivn/user_config.lua`, created on the first start from [the template](lua/mivn/settings/user_config_template.lua), commented section by section, and the panel writes into it without touching your comments. Plugin options (Telescope layout, LSP servers, formatters…) are set only in this file: open it with `e` in the panel or `:MivnSettingsFile`.
- **Mistakes are harmless.** A wrong value falls back to its default. If the file has a syntax error, MIVN keeps the last valid settings and tells you.
- **Arrow keys are off on purpose.** To turn them back on, MIVN asks you to type an exact confession.

## Look and styles

Every window shares one design: quiet frames, colored title pills, one selection color, filled input bars. All colors come from the 11-color palette (settings → Appearance), so changing one color restyles the whole editor.

| Role | Default | Used for |
|---|---|---|
| Primary | `#CBA6F7` | titles, accents, current line number |
| Secondary | `#A6F7B2` | cursor, keys, matches, active items |
| Text / Muted | `#CDD6F4` / `#6C7086` | text / hints and secondary labels |
| Background / Surface | `#1E1E2E` / `#313244` | used when transparency is off |
| Error · Warning · Success · Info · Visual | `#F38BA8` · `#F9E2AF` · `#A6E3A1` · `#89B4FA` · `#FAB387` | diagnostics, states, Visual mode |

Each part has several looks (settings → **Styles**). The first value is the default; *restart* means the change applies after restarting Neovim.

| Part | Choices |
|---|---|
| Window borders | `rounded` · `single` · `double` · `bold` · `solid` |
| Window titles | `pill` · `text` |
| Status bar | `pills` · `powerline` · `blocks` · `minimal` |
| Tab bar | `pills` · `powerline` · `blocks` · `minimal` |
| Start screen | `hud` (live cpu, memory, system and git panels, like btop) · `minimal` (menu and recent files) |
| Search (Telescope) | `modern` · `dropdown` · `ivy` · `vertical` |
| Completion menu | `chips` · `icons` · `plain` |
| Inline errors | `tinted` · `plain` · `icons` |
| Terminal | `float` · `horizontal` · `vertical` · `tab` |
| File explorer | `float` · `sidebar` · `fullscreen` |
| Shortcut popup | `modern` · `classic` · `helix` (restart) |
| Command line | `bottom` · `center` · `top` · `classic` (restart) |
| Indent guides | `line` · `thin` · `dashed` · `dotted` (restart) |

## Keys

Leader: **Space**. Shortcuts of a disabled plugin disappear with it.

| Group | Keys |
|---|---|
| **Find** | `Space Space` / `ff` files · `fr` recent · `fg` text · `fb` buffers · `fh` help |
| **Git** | `gf` tracked files · `gs` status · `gc` commits |
| **Open** | `os` settings · `of` explorer · `ot` terminal · `od` start screen · `oc` `init.lua` |
| **Language** | `lg` definition · `lR` references · `li` implementation · `lt` type · `lh` docs · `lr` rename · `la` quick fix · `lf` format · `ld` list errors · `ln` / `lp` next / previous error |
| **Buffers** | `bb` choose · `bd` close · `bn` / `bp` next / previous |
| **Windows** | `wv` / `ws` split · `wq` close · `wh` `wj` `wk` `wl` focus · `wH` `wJ` `wK` `wL` move · `w+` `w-` `w>` `w<` resize · `w=` equalize · `ww` save |
| **Tabs** | `to` new · `tc` close · `tn` / `tp` next / previous · `tf` / `tl` first / last · `t>` / `t<` move |
| **Sessions** | `ss` save · `sr` restore · `sf` find |
| **Debug (Python)** | `dd` debug this file / continue · `dp` choose a file · `da` with arguments · `db` breakpoint · `dB` conditional breakpoint · `dC` clear breakpoints · `dr` restart · `dq` quit · `du` panel · `de` inspect · `dw` watch · `d?` keys |
| **Other** | `u` undo history · `qq` quit |

Without the leader:

| Keys | Where | Action |
|---|---|---|
| `Ctrl-D` / `Ctrl-U` / `Ctrl-F` / `Ctrl-B` | everywhere | scroll, animated (Editor → Animated scrolling) |
| `Tab` / `Shift-Tab` | Insert mode | next / previous completion item or snippet field |
| `Ctrl-Space` | Insert mode | open the completion menu |
| `Ctrl-Space` | terminal | leave typing to scroll the output; `i` to type again |
| `K` / `Ctrl-K` | Assembly | instruction docs / operand help |

## Features

**Search (Telescope).** The search bar is on top, results below, preview on the right. Hidden files are included (`.git` is skipped).

| Key | Action |
|---|---|
| `Ctrl-J` / `Ctrl-K` | move |
| `Tab` | select several items |
| `Ctrl-Q` | send to the quickfix list |
| `Ctrl-V` / `Ctrl-S` / `Ctrl-T` | open in a vertical split / split / tab |
| `Ctrl-D` / `Ctrl-U` | scroll the preview |
| `Esc` | close |

**File explorer (Oil).** A folder is a text buffer: rename by editing a line, delete with `dd`, create by typing a name, then save (`:w`) to apply.

| Key | Action |
|---|---|
| `Enter` | open |
| `-` | parent folder |
| `g.` | show or hide hidden files |
| `gd` | sizes, dates and permissions |
| `Ctrl-P` | preview |
| `q` | close |

Deleted files go to the trash.

**Editing.**

- **Auto-save**: changes are saved a moment after you stop editing outside Insert mode.
- **Files changed outside Neovim** are reloaded. If you have unsaved edits, Neovim asks before reloading.
- **Undo history** can be kept across sessions (Editor → Persistent undo). `Space` `u` browses it as a tree: `j`/`k` preview each state, `Enter` applies it.
- **Snippets**: type a trigger, then `Tab`. Examples: `main`, `class`, `pytest`, `dataclass`, `html5`, `flex`, `syscall`. There are over 150 across 12 languages, defined in `lua/snippets/`.

**Languages.** Servers start on their own for Python (Pyright), C/C++ (clangd), Lua, Bash, JavaScript/TypeScript (`ts_ls`, also JSX/TSX), HTML (`html` + Emmet), CSS (`cssls` + Emmet) and Assembly (`asm-lsp`, when installed). Turn them on or off under settings → Languages.

- **Python**: formatted with Ruff on save (switch `conform`), checked with Flake8 (switch `lint`).
- **JavaScript, TypeScript, HTML, CSS/SCSS**: formatted with Prettier on save (switch `conform`; a project's own Prettier and `.prettierrc` are used when present), indented with 2 spaces. Emmet expands abbreviations such as `ul>li*3` from the completion menu. Change formatters per filetype in `plugin_options.conform.formatters_by_ft` (`{}` turns one off).
- **Assembly**: labels and directives stay at column 0. Set the target (for example ARM64) in a project `.asm-lsp.toml`:

  ```toml
  [default_config]
  assembler = "gas"
  instruction_set = "arm64"
  ```

**Python debugger.** `Space` `d` `d` debugs the current file (`Space` `d` `p` picks one, `Space` `d` `a` asks for arguments). The session opens in its own tab: the code with a key bar on top, the program's console below and a live panel on the right. When the program reads its input (`input()`, `sys.stdin`), a small window opens with its prompt: `Enter` sends the line, `Ctrl-d` ends the input, `Esc` hides it (`t` brings it back).

The panel shows:

- **state**: paused / running / exception / finished, step counter and the trail of the last lines visited;
- **changes** since the previous step (`total  0 → 1`, new variables), also highlighted in the variables;
- **variables** (locals, filtered globals), **watches**, **call stack** (`Enter` selects a frame) and **breakpoints**.

Without any breakpoint it stops on the first line. While stopped, single keys drive it (the code is read-only meanwhile; `?` shows them all):

| Key | Action |
|---|---|
| `n` | next line |
| `i` / `o` | step into / out of a function |
| `c` | continue to the next breakpoint |
| `Enter` | run to the cursor line |
| `b` / `B` / `L` | breakpoint / conditional / log point |
| `e` or `K` | inspect the value under the cursor (or the selection) |
| `a` | watch an expression |
| `p` / `r` / `x` | pause / restart / stop |
| `Tab` / `t` | go to the panel / the console |

In the panel: `Enter` / `l` / `h` open and fold, `s` edits a value, `y` copies it, `d` deletes a watch or breakpoint. When the program ends, the panel keeps the last state and the exit code; fix the code, then `Space` `d` `r` reruns it, `Space` `d` `q` closes the tab. debugpy is installed by Mason; a project `.venv`/`venv` (or `$VIRTUAL_ENV`) is used to run the program.

**Terminal.** `Space` `o` `t` opens it in the chosen layout. Its colors follow the palette.

**Sessions.** Open files are saved per folder when you quit. Restore them with `Space` `s` `r`.

**Start screen.**

- **Content** (style `hud`): live panels in the spirit of btop: cpu (usage graph, per-core bars, load), memory (meter, graph, Neovim's own use), system (OS, uptime, session time, plugins, startup time), project (folder, git branch, changes, last commit), menu and recent files; the clock and a random tip from [`lua/mivn/tips.lua`](lua/mivn/tips.lua). Style `minimal` keeps the menu and recent files. Panels that do not fit the window are dropped.
- **Animations**: logo color wave, title glow, a light sweeping the separator, gliding meters and a boot scan when it opens (settings → Dashboard). They slow down when Neovim loses focus and stop when the start screen is hidden.
- **Keys**: `j` / `k` (or `Tab`) to move, `Enter` or double-click to open, `f` `r` `g` `c` `s` `l` `q` for the menu, `1`–`7` for recent files.
- **Contributors**: press `l` for the leaderboard (data in [`lua/mivn/contributors.lua`](lua/mivn/contributors.lua)).

## Plugins

Each plugin can be turned off in settings → Plugins (or `plugins` in `user_config.lua`). Most load only when first needed.

| Switch | Plugin | Role |
|---|---|---|
| `catppuccin` | catppuccin/nvim | color scheme, tuned to the MIVN palette |
| `dashboard` | built in (`mivn/ui/dashboard/`) | start screen: animated HUD with live system stats, git, menu and recent files |
| `which_key` | which-key.nvim | shortcut popup |
| `noice` | noice.nvim | floating command line |
| `telescope` | telescope.nvim | search |
| `oil` | oil.nvim | file explorer (replaces netrw) |
| `toggleterm` | toggleterm.nvim | terminal |
| `undotree` | undotree | undo history |
| `auto_session` | auto-session | sessions per folder |
| `treesitter` | nvim-treesitter | syntax highlighting, indentation |
| `lsp` | nvim-lspconfig, mason.nvim | language servers |
| `completion` | nvim-cmp | completion menu |
| `luasnip`, `friendly_snippets` | LuaSnip, friendly-snippets | snippets |
| `autopairs` | nvim-autopairs | closes brackets and quotes |
| `conform` | conform.nvim | formatting on save |
| `lint` | nvim-lint | linting |
| `hlchunk` | hlchunk.nvim | indent guides, current block |
| `render_markdown` | render-markdown.nvim | Markdown rendering |
| `python_debug` | nvim-dap, nvim-dap-python, nvim-dap-virtual-text, mason-nvim-dap | Python debugger (MIVN's own interface) |

## Commands

| Command | Action |
|---|---|
| `:MivnSettings` | settings panel |
| `:MivnSettingsFile` | open `user_config.lua` |
| `:MivnSettingsReload` | reload the settings file |
| `:MivnUpdate` | look for a new MIVN version now |
| `:MivnContributors` | contributors leaderboard |
| `:MivnFeedback` | pick a subject (bug, feature, …), write a message, send it by mail to the maintainer (also in the settings panel: **Report a bug or suggest a feature**, key `m`) |
| `:Lazy` / `:Mason` | plugins / installed tools |

## Troubleshooting

| Problem | Fix |
|---|---|
| Squares or `?` instead of icons | Set a Nerd Font in your terminal. |
| `Space` `f` `g` finds nothing | Install ripgrep (`rg`). |
| No completion or errors in a file | Is the language on (settings → Languages)? Run `:Mason` to check that its server is installed, and `:checkhealth vim.lsp`. |
| C/C++ on Linux ARM | Mason has no clangd for this platform: install it with your package manager (e.g. `sudo dnf install clang-tools-extra`). |
| Arrow keys do nothing | That is on purpose: settings → Editing → arrow keys. |
| Settings ignored | Fix the error MIVN reported in `user_config.lua`; until then the last valid settings are used. |
| Update says "not installed with git" | Run the install script again (with git installed). |
| A plugin misbehaves | Turn it off in settings → Plugins, restart, and open an issue. |

## For contributors

```
init.lua                 entry point: leader key, lazy.nvim, require("mivn").setup()
lua/mivn/                MIVN itself: settings, theme, keymaps, UI, updates
  user_config.lua        ← the user's settings (not in git, created from settings/user_config_template.lua)
lua/plugins/             one file per plugin
lua/snippets/            one file per language
after/ftplugin/          per-language buffer options
python/debug/            helper put on PYTHONPATH by the Python debugger
```

[`lua/mivn/README.md`](lua/mivn/README.md) maps every module and says where to make each kind of change. Run `.claude/check.sh` after a change: it runs a static check and a startup check.
