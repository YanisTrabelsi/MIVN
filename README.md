# MIVN

**MIVN Is Very Nice**: a ready-to-use Neovim setup. It starts in about 35 ms, keeps one look across every window, and updates itself. Every common option is in a settings panel (`Space` `o` `s`), in English or French, so you never have to write Lua.

This page is the full manual. New here? Read [Install](#install), then [First steps](#first-steps). The rest is there to look things up.

## Contents

- **Start:** [Install](#install) · [First steps](#first-steps) · [Update](#update) · [Uninstall](#uninstall)
- **Use:** [Keys](#keys) · [Search](#search) · [File explorer](#file-explorer) · [Marked files](#marked-files) · [Jump and select](#jump-and-select) · [Saving and undo](#saving-and-undo) · [Completion and snippets](#completion-and-snippets) · [Languages](#languages) · [Python debugger](#python-debugger) · [Terminal](#terminal) · [Sessions](#sessions) · [Start screen](#start-screen)
- **Customize:** [Settings](#settings) · [Profiles](#profiles) · [Recipes](#recipes) · [Plugins](#plugins) · [Settings reference](#settings-reference)
- **Help:** [Commands](#commands) · [Files and folders](#files-and-folders) · [Troubleshooting](#troubleshooting) · [Report a bug](#report-a-bug) · [For contributors](#for-contributors)

| I want to… | Go to |
|---|---|
| find a shortcut | press `Space` and wait, or see [Keys](#keys) |
| change a color, a border or a bar | [Settings](#settings), sections Appearance, Styles and Interface |
| get a calmer screen | [Profiles](#profiles): `zen`, `focus` or `minimal` |
| turn off formatting on save | [Recipes](#recipes) |
| add a programming language | [Recipes](#recipes) |
| know why something does not work | [Troubleshooting](#troubleshooting) |

**How keys are written:** `Space` `f` `g` means press the three keys one after the other. `Ctrl-D` means hold Ctrl and press D.

---

## Install

### Requirements

| Program | Needed for |
|---|---|
| **[Neovim](https://neovim.io/) 0.12** or newer | everything |
| **git** and **curl** | downloading MIVN and its plugins, updates |
| A **[Nerd Font](https://www.nerdfonts.com/)**, selected in your terminal | icons and rounded bars |
| **[ripgrep](https://github.com/BurntSushi/ripgrep)** (`rg`) | searching text in files |
| **[tree-sitter CLI](https://github.com/tree-sitter/tree-sitter/blob/master/crates/cli/README.md)** 0.26.1 or newer, and a C compiler | syntax highlighting (each language's parser is compiled on your machine) |
| **Node.js** (`npm`) | Python, Bash, JavaScript, TypeScript, HTML and CSS support, and Prettier |
| **Python 3** | Flake8 and the Python debugger |
| *Optional:* `asm-lsp` | Assembly completion and docs |

On macOS with [Homebrew](https://brew.sh/):

```bash
xcode-select --install   # C compiler, if you do not have it yet
brew install neovim git ripgrep tree-sitter-cli node python
brew install --cask font-jetbrains-mono-nerd-font
```

Language servers, formatters and linters need no manual install: [Mason](#languages) downloads them in the background the first time you open a file. Only `asm-lsp` is up to you (`brew install asm-lsp` or `cargo install asm-lsp`).

### macOS and Linux

```bash
curl -fsSL https://raw.githubusercontent.com/YanisTrabelsi/MIVN/main/install.sh | bash
nvim
```

The script installs MIVN in `~/.config/nvim`. If you already have a config there, it is moved to `~/.config/nvim.bak.<date>`.

To do it by hand, move your current `~/.config/nvim` away, then:

```bash
git clone https://github.com/YanisTrabelsi/MIVN.git ~/.config/nvim
nvim
```

### Windows

In PowerShell:

```powershell
irm https://raw.githubusercontent.com/YanisTrabelsi/MIVN/main/install.ps1 | iex
nvim
```

MIVN goes to `%LOCALAPPDATA%\nvim`; an existing config is moved to `nvim.bak.<date>` next to it. Use Windows Terminal for colors and icons, and get ripgrep with `winget install BurntSushi.ripgrep.MSVC`. In WSL, follow the macOS and Linux steps.

### First launch

The first start downloads the plugins, which takes about a minute. Let it finish, then restart Neovim.

### Try MIVN next to your own config

Nothing of your current setup is touched:

```bash
git clone https://github.com/YanisTrabelsi/MIVN.git ~/.config/mivn
NVIM_APPNAME=mivn nvim
```

[↑ Contents](#contents)

---

## First steps

MIVN's shortcuts start with **Space**, the leader key. Press it and wait a moment: a popup lists what you can type next.

| Keys | What it does |
|---|---|
| `Space` `Space` | find a file in the project |
| `Space` `f` `g` | search text in every file |
| `Space` `f` `r` | reopen a recent file |
| `Space` `o` `f` | file explorer |
| `Space` `o` `t` | terminal |
| `Space` `u` | undo history |
| `Space` `l` `a` | quick fixes for the current line |
| `Space` `o` `s` | **settings panel** |
| `Space` `o` `p` | **profiles**: change the whole look at once |
| `Space` `q` `q` | quit |

Three things that may surprise you:

- **Files save themselves** a moment after each change, except while you are typing in Insert mode. See [Saving and undo](#saving-and-undo).
- **Code is formatted when a file is saved**, automatic saves included. See [Languages](#languages).
- **The arrow keys do nothing.** MIVN wants you to learn `h` `j` `k` `l`. You can turn them back on in settings → Editing, but MIVN makes you type a confession first.

New to Vim itself? Neovim has a 30-minute lesson: `nvim --clean +Tutor`.

[↑ Contents](#contents)

---

## Update

MIVN looks for a new version in the background, at most once a day. When there is one, a window lists what changed:

| Key | Action |
|---|---|
| `Enter` | install it, then `Enter` again to restart Neovim |
| `l` | ask again later |
| `s` | skip this version |

`:MivnUpdate` checks right away. To check less often or never, see settings → Advanced.

Your work is safe:

- **Your settings are never touched.** They live in `user_config.lua`, which is not part of the repository. A copy is also [saved](#files-and-folders) before each update.
- **Your edits to MIVN's files are kept.** If the update changes the same file, your version stays.
- **If your copy has its own commits**, MIVN changes nothing and asks you to run `git pull` yourself.

**Installed without git?** MIVN cannot update itself. Install git and run the install script again. The script moves the old folder away with your settings in it, so copy them back:

```bash
cp ~/.config/nvim.bak.<date>/lua/mivn/user_config.lua ~/.config/nvim/lua/mivn/
```

### Uninstall

```bash
rm -rf ~/.config/nvim                          # MIVN and your MIVN settings
mv ~/.config/nvim.bak.<date> ~/.config/nvim    # your previous config, if there was one
```

Plugins, language servers, sessions and undo history stay in the folders listed in [Files and folders](#files-and-folders). Delete those too for a complete removal.

[↑ Contents](#contents)

---

## Keys

Shortcuts of a disabled plugin disappear with it.

### Find and open

| Keys | Action |
|---|---|
| `Space` `Space` or `Space` `f` `f` | find a file |
| `Space` `f` `g` | search text in files |
| `Space` `f` `r` | recent files |
| `Space` `f` `b` | open buffers |
| `Space` `f` `h` | Neovim help |
| `Space` `o` `f` | file explorer |
| `Space` `o` `t` | terminal |
| `Space` `o` `d` | start screen |
| `Space` `o` `s` | settings panel |
| `Space` `o` `p` | settings profiles |
| `Space` `o` `c` | open MIVN's `init.lua` |
| `Space` `a` | mark or unmark this file |
| `Space` `1` … `5` | go to a marked file |
| `Space` `h` | list of marked files |

### Code

| Keys | Action |
|---|---|
| `Space` `l` `g` | go to definition |
| `Space` `l` `R` | find references |
| `Space` `l` `i` | go to implementation |
| `Space` `l` `t` | go to type definition |
| `Space` `l` `h` | documentation of the word under the cursor |
| `Space` `l` `r` | rename everywhere |
| `Space` `l` `a` | quick fixes |
| `Space` `l` `f` | format the file |
| `Space` `l` `d` | list the errors of the file |
| `Space` `l` `n` / `Space` `l` `p` | next / previous error |
| `Space` `u` | undo history |

### Git

| Keys | Action |
|---|---|
| `Space` `g` `f` | files tracked by Git |
| `Space` `g` `s` | changed files |
| `Space` `g` `c` | commits |

### Windows, tabs and buffers

| Keys | Action |
|---|---|
| `Space` `w` `v` / `Space` `w` `s` | split side by side / one above the other |
| `Space` `w` `h` `j` `k` `l` | go to the window on the left, below, above, right |
| `Space` `w` `H` `J` `K` `L` | move the window to that side |
| `Space` `w` `+` `-` `>` `<` | taller, shorter, wider, narrower |
| `Space` `w` `=` | make all windows the same size |
| `Space` `w` `q` | close the window |
| `Space` `w` `w` | save the file |
| `Space` `t` `o` / `Space` `t` `c` | new tab / close the tab |
| `Space` `t` `n` / `Space` `t` `p` | next / previous tab |
| `Space` `t` `f` / `Space` `t` `l` | first / last tab |
| `Space` `t` `>` / `Space` `t` `<` | move the tab right / left |
| `Space` `b` `b` | choose a buffer (an open file) |
| `Space` `b` `n` / `Space` `b` `p` | next / previous buffer |
| `Space` `b` `d` | close the buffer |
| `Space` `q` `q` | quit Neovim |

In the window rows, only the last key changes: `Space` `w` `h`, `Space` `w` `j`…

### Save and restore sessions

| Keys | Action |
|---|---|
| `Space` `s` `s` | save the session |
| `Space` `s` `r` | restore the session of this folder |
| `Space` `s` `f` | choose a session |

### Debug (Python)

| Keys | Action |
|---|---|
| `Space` `d` `d` | debug this file, or continue |
| `Space` `d` `p` | choose the file to debug |
| `Space` `d` `a` | debug with arguments |
| `Space` `d` `b` / `Space` `d` `B` | breakpoint / breakpoint with a condition |
| `Space` `d` `C` | remove every breakpoint |
| `Space` `d` `r` / `Space` `d` `q` | restart / quit |
| `Space` `d` `u` | show or hide the panel |
| `Space` `d` `e` | inspect the value under the cursor |
| `Space` `d` `w` | watch an expression |
| `Space` `d` `?` | list the debugger's keys |

### Without Space

| Keys | Where | Action |
|---|---|---|
| `s` + 1 or 2 letters | code | [jump](#jump-and-select) anywhere on screen |
| `Enter` / `Backspace` | code | [select](#jump-and-select) wider / narrower |
| `Ctrl-D` / `Ctrl-U` | code | scroll half a page down / up |
| `Ctrl-F` / `Ctrl-B` | code | scroll one page down / up |
| `Tab` / `Shift-Tab` | Insert mode | next / previous suggestion or snippet field |
| `Enter` | Insert mode | accept the suggestion |
| `Ctrl-Space` | Insert mode | open the completion menu |
| `Ctrl-Space` | terminal | stop typing, to scroll the output (`i` to type again) |
| `K` | Assembly | documentation of the instruction |
| `Ctrl-K` | Assembly, Insert mode | help on the operands |

[↑ Contents](#contents)

---

## Search

Search windows (Telescope) have the text you type on top, results below and a preview on the right. Hidden files are included; `.git`, `node_modules` and `__pycache__` are skipped.

| Key | Action |
|---|---|
| `Ctrl-J` / `Ctrl-K` | next / previous result |
| `Enter` | open |
| `Ctrl-V` / `Ctrl-S` / `Ctrl-T` | open side by side / below / in a tab |
| `Tab` | select several results |
| `Ctrl-Q` | send the results to the quickfix list |
| `Ctrl-D` / `Ctrl-U` | scroll the preview |
| `Esc` | close |

## File explorer

`Space` `o` `f` shows a folder as text (Oil). **You edit the text, then save with `:w` to apply the changes to the files:**

- rename: change the name on its line;
- delete: remove the line with `dd` (files go to the trash);
- create: add a line with the new name, ending with `/` for a folder.

| Key | Action |
|---|---|
| `Enter` | open the file or folder |
| `-` | parent folder |
| `Ctrl-S` / `Ctrl-H` / `Ctrl-T` | open side by side / below / in a tab |
| `Ctrl-P` | preview |
| `g` `.` | show or hide hidden files |
| `g` `d` | show sizes, dates and permissions |
| `g` `s` | change the sort order |
| `g` `x` | open with the system's app |
| `g` `?` | every key |
| `q` | close; if you have changes, MIVN asks whether to apply them, drop them or stay |

## Marked files

Mark the few files you keep going back to, and reach each one with a single number. Marks are kept per project.

`Space` `a` marks or unmarks the file, `Space` `1` to `Space` `5` open the marked files, and `Space` `h` lists them. In the list: `Enter` or a number opens, `a` marks the file you came from, `d` removes, `J` / `K` reorder, `q` closes.

You can have up to 9 marks: set `plugin_options.harpoon.max` in the [settings file](#the-settings-file).

## Jump and select

**Jump:** press `s`, type the first one or two letters of the place you are looking at, then the label that appears next to it. It also works after an operator: `d` `s` … deletes up to that place. This replaces Vim's own `s`.

**Select code:** `Enter` selects the word or expression under the cursor. Press it again to select what surrounds it: the statement, the block, the function. `Backspace` goes back one step. Turn it off with settings → Editor → Select with Enter.

## Saving and undo

- **Auto-save:** changes are saved 0.2 s after you make them. While you type in Insert mode nothing is saved until you leave it. Settings → Editing changes the delay or turns it off.
- **Files changed by another program** are reloaded. If you have unsaved changes, Neovim asks first.
- **Undo history:** `Space` `u` opens every past state of the file as a graph on the right, with the time and the lines added or removed. `j` / `k` show each state in the file, `Enter` or `q` keeps the one shown, `Esc` puts everything back.
- **Undo after closing a file** is off by default: turn on settings → Editor → Persistent undo.

## Completion and snippets

Suggestions appear as you type. `Tab` / `Shift-Tab` move through them, `Enter` accepts.

A snippet is a short word that turns into a block of code: type it, then press `Tab`. `Tab` also moves to the next blank to fill in. Try `main`, `class`, `pytest` or `dataclass` in Python, `html5` in HTML, `flex` in CSS, `syscall` in Assembly. MIVN has 150 of its own in [`lua/snippets/`](lua/snippets), on top of the community collection friendly-snippets.

## Languages

Open a file and its language server starts on its own. It brings completion, errors, documentation and "go to definition". Turn languages on or off in settings → Languages.

| Language | Server | Formatted on save by | Extra checks |
|---|---|---|---|
| Python | Pyright | Ruff | Flake8 |
| JavaScript, TypeScript, JSX, TSX | `ts_ls` | Prettier | |
| HTML | `html`, Emmet | Prettier | |
| CSS, SCSS | `cssls`, Emmet | Prettier | |
| C, C++ | clangd | the server | |
| Lua | `lua_ls` | the server | selene |
| Bash | `bashls` | the server, if it can | |
| Assembly | `asm-lsp` (installed by you) | the server, if it can | |

- **Installs:** Mason installs all of these, except `asm-lsp`. `:Mason` shows what is installed.
- **Emmet:** abbreviations such as `ul>li*3` are in the completion menu.
- **Prettier:** the version and the `.prettierrc` of your project are used when there are some.
- **Indentation:** web files use 2 spaces, whatever your tab settings.
- **selene:** without a `selene.toml` in your project, MIVN's own rules for Neovim Lua apply.

### Wrap long Python lines

Off by default: settings → Languages → **Python: wrap long lines**. On save, lines longer than Flake8 allows are wrapped. The limit is 79 characters, or `max-line-length` in the `.flake8`, `setup.cfg` or `tox.ini` of the folder Neovim runs in. Nothing is wrapped if that file ignores E501.

- Code is wrapped by Ruff, and only the statement that holds the long line changes.
- Comments alone on their line are split between words.
- Long strings, docstrings and tool comments (`# noqa`, `# pylint: …`) stay as they are.
- If many lines are too long, one save may not wrap them all: save again.

### Assembly target

Tell `asm-lsp` which processor you write for in a `.asm-lsp.toml` at the root of your project:

```toml
[default_config]
assembler = "gas"
instruction_set = "arm64"
```

## Python debugger

`Space` `d` `d` debugs the current file. The session opens in its own tab: your code with a key bar on top, the program's output below, and a panel on the right with:

- the **state**: paused, running, exception or finished;
- the **changes** since the last step, such as `total  0 → 1`;
- the **variables**, **watches**, **call stack** and **breakpoints**.

Without a breakpoint, the program stops on its first line. While it is stopped, the code is read-only and single keys drive it:

| Key | Action |
|---|---|
| `n` | next line |
| `i` / `o` | go into / out of a function |
| `c` | continue to the next breakpoint |
| `Enter` | run to the cursor line |
| `b` / `B` / `L` | breakpoint / with a condition / log a message instead of stopping |
| `e` or `K` | inspect the value under the cursor, or the selection |
| `a` | watch an expression |
| `p` / `r` / `x` | pause / restart / stop |
| `Tab` / `t` | go to the panel / the output |
| `u` | show or hide the panel |
| `?` | every key |

In the panel, `Enter` / `l` / `h` open and fold, `s` edits a value, `y` copies it, `d` deletes a watch or a breakpoint.

- **Programs that ask for input:** a small window opens. `Enter` sends the line, `Ctrl-D` ends the input, `Esc` hides the window and `t` brings it back.
- **At the end,** the panel keeps the last state and the exit code. Fix the code and rerun with `Space` `d` `r`, or close with `Space` `d` `q`.
- **Virtual environments:** the program runs with `$VIRTUAL_ENV`, or the project's `.venv` or `venv`.

## Terminal

`Space` `o` `t` opens the terminal, and hides it from inside too. What runs in it keeps running while it is hidden. `Ctrl-D` closes the shell for good. Choose a floating window, a split or a tab in settings → Styles → Terminal.

## Sessions

The files you have open are saved per folder when you quit. Open Neovim in that folder and press `Space` `s` `r` to get them back.

Sessions are not saved in `~`, `~/Projects`, `~/Downloads` and `/`. To change that list, or to restore automatically, see [Plugin options](#plugin-options) (`auto_session`).

## Start screen

It shows the menu, your recent files, a tip, and live panels: processor, memory, system and project. Panels that do not fit in the window are left out.

| Key | Action |
|---|---|
| `f` / `r` / `g` | find a file / recent files / search text |
| `c` | open MIVN's `init.lua` |
| `s` | settings |
| `l` | contributors |
| `1` … `7` | open a recent file |
| `j` / `k`, `Enter` | move, open |
| `q` | quit |

Settings → Dashboard changes its title, language, panels and animations.

[↑ Contents](#contents)

---

## Settings

There are two ways to change a setting, and they stay in step: the **panel** for almost everything, and the **settings file** for plugin options.

### The panel

Open it with `Space` `o` `s`, `s` on the start screen, or `:MivnSettings`. Changes apply at once; the panel tells you when one needs a restart.

| Key | Action |
|---|---|
| `j` / `k` | move |
| `Enter` | open a section, switch a setting on or off, or type a value |
| `h` / `l` | previous / next value |
| `1` … `9`, `a`, `b`, `c` | open a section |
| `Tab` / `Shift-Tab` | next / previous section |
| `/` | search a setting by name, in English or French (`Esc` clears) |
| `e` | open the settings file |
| `m` | report a bug or suggest a feature |
| `q` | close |

| Key | Section | What you find there |
|---|---|---|
| `1` | Appearance | colors, transparency, cursor line |
| `2` | Styles | shape of borders, bars, menus, terminal… |
| `3` | Interface | what is on screen: bars, line numbers, Git signs, guides |
| `4` | Effects | small visual effects in the editor and in MIVN's windows |
| `5` | Animations | everything that moves |
| `6` | Dashboard | the start screen |
| `7` | Editing | auto-save, key history, arrow keys |
| `8` | Editor | tabs, wrapping, clipboard, mouse, search, undo, spelling |
| `9` | Diagnostics | how errors are shown |
| `a` | Languages | language servers, long Python lines |
| `b` | Plugins | each plugin on or off (restart needed) |
| `c` | Advanced | profiles, updates, settings file |

Interface, Effects and Animations end with **Turn all on** and **Turn all off**.

### The settings file

Everything is stored in `lua/mivn/user_config.lua`, inside MIVN's folder. Open it with `:MivnSettingsFile`, or `e` in the panel. It is created on the first start from [a commented template](lua/mivn/settings/user_config_template.lua), and it belongs to you: updates never change it.

It looks like this, with every setting explained in a comment:

```lua
return {
	theme = {
		flavour = "mocha",
		colors = { primary = "#CBA6F7" },
	},
	editor = {
		tab_width = 4,
	},
}
```

- **Save it to apply it.** Plugin switches and plugin options need a restart.
- **You can delete what you do not change.** A missing setting takes its default.
- **Mistakes are harmless.** A wrong value falls back to its default. With a syntax error, MIVN keeps the last valid settings and tells you.

Names such as `editor.tab_width` in this manual mean `tab_width` inside `editor = { … }`.

### Look and styles

Eleven colors make up the whole look. Change one in settings → Appearance and every window follows.

| Color | Default | Used for |
|---|---|---|
| `primary` | `#CBA6F7` | titles, borders, current line number |
| `secondary` | `#A6F7B2` | cursor, keys, active items |
| `text` | `#CDD6F4` | normal text |
| `muted` | `#6C7086` | hints, secondary labels |
| `background` | `#1E1E2E` | editor background, when transparency is off |
| `surface` | `#313244` | popup background, when transparency is off |
| `error` | `#F38BA8` | errors |
| `warning` | `#F9E2AF` | warnings |
| `success` | `#A6E3A1` | success |
| `info` | `#89B4FA` | information |
| `visual` | `#FAB387` | Visual mode |

The shape of each part is chosen in settings → Styles. The first choice is the default.

| Part | Setting | Choices |
|---|---|---|
| Window borders | `styles.borders` | `rounded` · `single` · `double` · `bold` · `solid` · `brackets` (corners only) |
| Window titles | `styles.titles` | `pill` · `text` |
| Status bar | `styles.statusline` | `pills` · `powerline` · `blocks` · `minimal` |
| Tab bar | `styles.tabline` | `pills` · `powerline` · `blocks` · `minimal` |
| Search | `styles.telescope` | `modern` · `dropdown` · `ivy` (bottom) · `vertical` |
| Completion menu | `styles.completion` | `chips` · `icons` · `plain` |
| Errors in the code | `styles.diagnostics` | `tinted` · `plain` · `icons` |
| Terminal | `styles.terminal` | `float` · `horizontal` · `vertical` · `tab` |
| File explorer | `styles.oil` | `float` · `sidebar` · `fullscreen` |
| Shortcut popup ⟳ | `styles.which_key` | `modern` · `classic` · `helix` |
| Command line ⟳ | `styles.cmdline` | `bottom` · `center` · `top` · `classic` |
| Indent guides ⟳ | `styles.indent` | `line` · `thin` · `dashed` · `dotted` |

⟳ = restart Neovim to see the change.

[↑ Contents](#contents)

---

## Profiles

A profile changes many settings in one go. `Space` `o` `p` lists them: `Enter` switches to the one under the cursor, and the list stays open so you can try several.

From the quietest to the busiest:

| Profile | What you get |
|---|---|
| `zen` | only the text; errors are underlined, nothing else |
| `writing` | `zen` for prose: spell check, the file name at the bottom, no error marks |
| `focus` | code only: line numbers, errors, the current block framed, other windows dimmed |
| `minimal` | plain bars, Git, line numbers and errors; no effects or motion |
| `perf` | your own look without what costs time: motion, live effects, live panels |
| `present` | for screen sharing: the keys you press are shown, normal line numbers, file paths, no motion |
| `classic` | plain Vim: simple borders and bars, no icons |
| `demo` | everything on, with slower motion |
| `default` | MIVN's defaults, colors included |

**To get your own settings back, switch to `custom`.** MIVN saves them under that name the first time you leave them for a built-in profile. `previous` undoes the last switch.

In the list:

| Key | Action |
|---|---|
| `Enter` | switch |
| `s` | save the current settings as a new profile |
| `x` / `i` | export to a file / import from a file |
| `d` | delete one of your profiles |
| `q` | close |

The same with commands:

```vim
:MivnProfile apply focus
:MivnProfile save work
:MivnProfile export work ~/work.lua
:MivnProfile import ~/work.lua
:MivnProfile apply previous
```

`:MivnProfile export current <file>` exports your settings as they are now. `delete` and `list` exist too.

- Profiles never change plugins, languages, installs or updates, because switching those downloads or deletes files. Plugin options are not included either.
- Built-in profiles start from your `custom` settings, so going from `zen` to `focus` does not leave `zen`'s hidden bars behind.
- Importing a profile from someone else is safe: only known settings are kept, and the file has no access to Neovim or to your files.

[↑ Contents](#contents)

---

## Recipes

Each example goes in the [settings file](#the-settings-file), in the block of the same name. That block already exists in the file, so add the line to it instead of pasting a second block. Restart Neovim afterwards when the example is about `plugin_options`.

### Use the system clipboard, spaces and another tab width

```lua
editor = {
	system_clipboard = true, -- y and p work with other apps
	expand_tabs = true,      -- spaces instead of tabs
	tab_width = 2,
},
```

### Put MIVN in French

```lua
dashboard = { language = "fr" }, -- start screen, settings panel, updates
```

### Get a solid background

```lua
theme = {
	transparent_background = false,
	transparent_floats = false,
},
```

### Stop formatting on save

```lua
plugin_options = {
	conform = { format_on_save = false }, -- Space l f still formats on demand
},
```

### Choose the formatter of a language

`formatters_by_ft` is a list per file type. `{}` removes MIVN's formatter; the language server then formats instead, unless you also set `lsp_format = "never"`.

```lua
plugin_options = {
	conform = {
		formatters_by_ft = {
			lua = { "stylua" }, -- install it with :MasonInstall stylua
			css = {},
		},
	},
},
```

### Add a language

Rust, for example. `servers` takes any name from [nvim-lspconfig](https://github.com/neovim/nvim-lspconfig/blob/master/doc/configs.md), and `parsers` is for highlighting. `parsers` replaces the whole list, so keep what is there and add your language at the end.

```lua
plugin_options = {
	lsp = {
		servers = {
			rust_analyzer = { enabled = true, ensure_installed = true },
		},
	},
	treesitter = {
		parsers = { "lua", "vim", "vimdoc", "bash", "python", "javascript", "typescript", "tsx", "html", "css", "scss", "json", "markdown", "asm", "rust" },
	},
},
```

### Pass options to a language server

```lua
plugin_options = {
	lsp = {
		servers = {
			pyright = { settings = { python = { analysis = { typeCheckingMode = "strict" } } } },
		},
	},
},
```

### Free disk space

```lua
language_servers = { uninstall_disabled = true }, -- removes the servers of disabled languages
plugin_install = { uninstall_disabled = true },   -- removes the files of disabled plugins
```

Turning a language or a plugin back on downloads it again.

[↑ Contents](#contents)

---

## Plugins

Turn each one on or off in settings → Plugins, or under `plugins` in the settings file, then restart. All are on by default, and most load only when you first use them.

| Switch | What it does | Made with |
|---|---|---|
| **Look** | | |
| `catppuccin` | color scheme | catppuccin/nvim |
| `dashboard` | [start screen](#start-screen) | MIVN |
| `noice` | floating command line | noice.nvim |
| `which_key` | popup that lists the shortcuts | which-key.nvim |
| `hlchunk` | indent guides, frame around the current block | hlchunk.nvim |
| `render_markdown` | formatted Markdown inside the editor | render-markdown.nvim |
| **Navigate** | | |
| `telescope` | [search](#search) | telescope.nvim |
| `oil` | [file explorer](#file-explorer) | oil.nvim |
| `harpoon` | [marked files](#marked-files) | MIVN |
| `flash` | [jump](#jump-and-select) with `s` | flash.nvim |
| `toggleterm` | [terminal](#terminal) | toggleterm.nvim |
| `undotree` | [undo history](#saving-and-undo) | MIVN |
| `auto_session` | [sessions](#sessions) | auto-session |
| **Code** | | |
| `treesitter` | syntax highlighting, indentation | nvim-treesitter |
| `lsp` | [language servers](#languages) | nvim-lspconfig, mason.nvim |
| `completion` | [completion menu](#completion-and-snippets) | nvim-cmp |
| `luasnip` | [snippets](#completion-and-snippets) | LuaSnip |
| `friendly_snippets` | community snippets | friendly-snippets |
| `autopairs` | closes brackets and quotes | nvim-autopairs |
| `conform` | formatting on save | conform.nvim |
| `lint` | extra checks: Flake8, selene | nvim-lint |
| `python_debug` | [Python debugger](#python-debugger) | nvim-dap, nvim-dap-python, nvim-dap-virtual-text, mason-nvim-dap |

A disabled plugin stays on disk unless you turn on **Uninstall when off**.

### Plugin options

Finer options are set under `plugin_options` in the settings file, with one block per plugin named like its switch. The [template](lua/mivn/settings/user_config_template.lua) lists them all with comments. Most blocks also accept `setup = { … }`, which is passed to the plugin as is and wins over MIVN's choices: any option from the plugin's own documentation works there.

Changes to `plugin_options` need a restart.

[↑ Contents](#contents)

---

## Settings reference

Every setting outside `plugins` and `plugin_options`, with its default. Click a title to open its table. Colors and styles are in [Look and styles](#look-and-styles).

### Theme

<details>
<summary><b>Show the 4 settings</b> (Appearance)</summary>

| Setting | Default | What it does |
|---|---|---|
| `theme.flavour` | `"mocha"` | Catppuccin variant: `mocha` · `macchiato` · `frappe` · `latte` |
| `theme.transparent_background` | `true` | your terminal's background shows through the editor |
| `theme.transparent_floats` | `true` | the same for popups |
| `theme.cursorline_style` | `"tint"` | cursor line: `tint` (soft background) · `underline` |

</details>

### Visual elements

<details>
<summary><b>Show the switches</b> (Interface and Effects)</summary>

All of them apply at once.

**Status bar**

| Setting | Default | What it does |
|---|---|---|
| `visuals.statusline` | `true` | the whole bar |
| `visuals.status_mode` | `true` | mode (NORMAL, INSERT…) |
| `visuals.mode_icons` | `true` | icon next to the mode |
| `visuals.status_file` | `true` | file icon, name, unsaved and read-only marks |
| `statusline.file_name` | `"name"` | `name` · `relative` (path in the project) · `full` |
| `visuals.path_tones` | `true` | folder in a quieter color than the file name |
| `visuals.git_branch` | `true` | Git branch |
| `visuals.git_diff` | `true` | lines added and removed since the last commit |
| `visuals.macro_indicator` | `true` | `● REC @q` while recording a macro |
| `visuals.search_count` | `true` | current match, such as 3/12 |
| `visuals.selection_count` | `true` | lines or characters selected |
| `visuals.status_diagnostics` | `true` | number of errors and warnings |
| `visuals.lsp_servers` | `true` | language servers in use |
| `visuals.file_type` | `true` | file type |
| `visuals.clock` | `true` | time |
| `statusline.show_position` | `true` | line and column |
| `visuals.scroll_gauge` | `true` | position in the file, as a gauge and a percentage |
| `visuals.status_segments` | `true` | rounded background behind each part |
| `key_history.enabled` | `true` | the last keys you pressed |
| `key_history.size` | `16` | how many keys are remembered (1 – 100) |

**Tab bar** (shown when several tabs are open)

| Setting | Default | What it does |
|---|---|---|
| `visuals.tabline` | `true` | the whole bar |
| `visuals.tab_icons` | `true` | file icon in each tab |
| `visuals.tab_counter` | `true` | tab number, such as 2/3 |

**Window bar** (top of each window)

| Setting | Default | What it does |
|---|---|---|
| `visuals.winbar` | `true` | the whole bar, with the file name |
| `visuals.winbar_path` | `true` | folders before the file name |
| `visuals.winbar_diagnostics` | `true` | number of errors and warnings |

**Line numbers**

| Setting | Default | What it does |
|---|---|---|
| `editor.line_numbers` | `true` | line numbers; off removes the relative ones too |
| `editor.relative_numbers` | `true` | count from the cursor line, handy for `5j` or `3k` |
| `editor.number_accent_every` | `5` | color every Nth number (0 = never, up to 20) |
| `visuals.git_signs` | `true` | marks next to added, changed and removed lines |
| `diagnostics.signs` | `true` | error and warning icons |
| `visuals.number_gradient` | `true` | numbers fade away from the cursor |
| `visuals.number_pill` | `true` | current number on a filled background |
| `visuals.number_rule` | `true` | thin line between numbers and text |
| `visuals.fold_icons` | `true` | arrows next to folds |

**Text area**

| Setting | Default | What it does |
|---|---|---|
| `visuals.indent_guides` | `true` | vertical line at each indent level |
| `visuals.block_frame` | `true` | frame around the current block |
| `visuals.scrollbar` | `true` | scrollbar with errors and warnings marked |
| `editor.cursorline` | `true` | highlight the cursor line |
| `editor.color_column` | `0` | vertical line at this column, such as 80 (0 = off, up to 200) |
| `editor.show_invisibles` | `false` | show tabs and trailing spaces |

**Effects**

| Setting | Default | What it does |
|---|---|---|
| `visuals.mode_colors` | `true` | cursor line and its number take the color of the mode |
| `visuals.dim_inactive` | `true` | windows you are not in step back; their code keeps its colors |
| `visuals.cursorline_active_only` | `true` | cursor line only in the current window |
| `visuals.cursor_word` | `true` | underline the other uses of the word under the cursor |
| `visuals.yank_fade` | `true` | copied text fades out |
| `visuals.selection_hint` | `true` | size of the selection next to the cursor |
| `visuals.color_preview` | `true` | `#RRGGBB` codes drawn in their own color |
| `visuals.trailing_whitespace` | `false` | highlight spaces at the end of lines |
| `visuals.panel_frames` | `true` | colored frame around MIVN's windows |
| `visuals.title_brand` | `true` | "MIVN" in front of window titles |
| `visuals.key_pills` | `true` | keys drawn as pills at the bottom of windows |
| `visuals.menu_icons` | `true` | colored icons in menus |

</details>

### Animations

<details>
<summary><b>Show the settings</b> (Animations)</summary>

Animations never delay what you type. The start screen has its own switch, in [Start screen settings](#start-screen-settings).

| Setting | Default | What it does |
|---|---|---|
| `animations.enabled` | `true` | **master switch** for everything below |
| `animations.window_open` | `"grow"` | how MIVN's windows open: `grow` · `fade` (needs solid popups) · `slide` · `off` |
| `animations.duration_ms` | `180` | length of each transition (60 – 800) |
| `animations.fps` | `60` | frames per second (20 – 120) |
| `animations.window_close` | `true` | the frame of a closed window folds up |
| `animations.title_shimmer` | `true` | light sweeping across window titles |
| `animations.text_decode` | `true` | window titles "decrypt" when they appear |
| `animations.panel_comet` | `true` | light running along the separators of windows |
| `animations.scanline` | `true` | line running down a window once it is open |
| `animations.mode_transition` | `true` | the mode lights up when it changes |
| `animations.jump_flash` | `true` | the line glows after a long jump |
| `animations.focus_sweep` | `true` | light along the cursor line when you change window |
| `animations.typing_glow` | `true` | each typed character glows, then cools down |
| `animations.search_pulse` | `true` | the match you land on pulses |
| `animations.save_scan` | `true` | green line down the window on `:w` (not on auto-save) |
| `animations.clock_blink` | `true` | the clock's colon blinks |
| `animations.lsp_spinner` | `true` | spinner while a language server works |
| `animations.plugin_toggleterm` | `true` | terminal opening and closing |
| `animations.plugin_oil` | `true` | file explorer frame, title and listing |
| `animations.plugin_which_key` | `true` | shortcut popup opening |
| `animations.plugin_telescope` | `true` | search window opening |
| `animations.plugin_noice` | `true` | command line frame |
| `animations.plugin_lazy` | `true` | Lazy and Mason windows |
| `animations.plugin_hlchunk` | `true` | the frame around the current block draws itself (restart needed) |

The Animations section also shows `visuals.yank_fade` and `editor.animated_scroll`.

</details>

### Start screen settings

<details>
<summary><b>Show the settings</b> (Dashboard)</summary>

| Setting | Default | What it does |
|---|---|---|
| `dashboard.title` | `"MIVN your editor"` | text under the logo |
| `dashboard.language` | `"en"` | `en` · `fr`: start screen, settings panel, updates, contributors |
| `dashboard.style` | `"hud"` | `hud` (live panels) · `minimal` (menu and recent files) |
| `dashboard.layout` | `"centered"` | `centered` · `top` · `compact` (no logo) |
| `dashboard.show_logo` | `true` | logo |
| `dashboard.panels.cpu` | `true` | processor panel |
| `dashboard.panels.memory` | `true` | memory panel |
| `dashboard.panels.system` | `true` | system, uptime and startup time |
| `dashboard.panels.project` | `true` | folder, Git branch and last commit |
| `dashboard.panels.recent_files` | `true` | recent files |
| `dashboard.tip` | `true` | a random tip |
| `dashboard.key_hints` | `true` | key reminder at the bottom |
| `dashboard.meter_colors` | `"theme"` | `theme` (calm) · `heat` (green to red with the load) |
| `dashboard.animation.enabled` | `true` | animations of the start screen |
| `dashboard.animation.effect` | `"wave"` | `wave` (all) · `glow` (no logo wave) · `off` |
| `dashboard.animation.fps` | `12` | frames per second (4 – 30) |
| `dashboard.animation.period_ms` | `9000` | time for the glow to cross the title (4000 – 30000) |
| `dashboard.animation.width` | `3` | letters lit on each side of the glow (1 – 8) |

</details>

### Editor settings

<details>
<summary><b>Show the settings</b> (Editing and Editor)</summary>

| Setting | Default | What it does |
|---|---|---|
| **Saving and keys** | | |
| `autosave.enabled` | `true` | save files automatically |
| `autosave.delay_ms` | `200` | wait before saving (50 – 2000) |
| `navigation.disable_arrow_keys` | `true` | arrow keys do nothing |
| `editor.timeout_ms` | `1000` | time to finish a key combination (100 – 3000) |
| `editor.update_time_ms` | `4000` | idle time before checks such as reloading changed files (100 – 10000) |
| **Text** | | |
| `editor.tab_width` | `4` | columns per indent level (1 – 16) |
| `editor.expand_tabs` | `false` | indent with spaces |
| `editor.wrap` | `true` | wrap long lines on screen |
| `editor.trim_whitespace` | `false` | remove trailing spaces on save |
| `editor.spell` | `false` | spell check |
| `editor.spell_language` | `"en"` | `en` · `fr` · `en,fr` (French downloads its dictionary once) |
| `editor.persistent_undo` | `false` | keep the undo history after closing a file |
| `editor.system_clipboard` | `false` | `y` and `p` use the system clipboard |
| `editor.highlight_yank` | `true` | flash the text you copy |
| `editor.incremental_selection` | `true` | [select code](#jump-and-select) with `Enter` |
| `editor.inlay_hints` | `false` | types and parameter names inside the code |
| **Moving around** | | |
| `editor.mouse` | `true` | use the mouse |
| `editor.scrolloff` | `0` | lines kept visible around the cursor (0 – 30) |
| `editor.animated_scroll` | `true` | `Ctrl-D`, `Ctrl-U`, `Ctrl-F` and `Ctrl-B` glide |
| `editor.smooth_scroll` | `false` | scroll wrapped lines one screen line at a time |
| `editor.restore_cursor` | `true` | reopen files where you left them |
| `editor.smart_case` | `false` | search ignores case unless you type a capital |
| `editor.search_highlight` | `true` | keep the matches highlighted |
| `editor.split_right` | `false` | `:vsplit` opens on the right |
| `editor.split_below` | `false` | `:split` opens below |

</details>

### Error display

<details>
<summary><b>Show the settings</b> (Diagnostics)</summary>

| Setting | Default | What it does |
|---|---|---|
| `diagnostics.virtual_text` | `true` | message at the end of the line |
| `diagnostics.virtual_lines` | `false` | full message under the line, replaces the one at the end |
| `diagnostics.underline` | `true` | underline the faulty code |
| `diagnostics.update_in_insert` | `false` | refresh while you type |
| `diagnostics.severity_sort` | `false` | errors drawn above warnings |
| `diagnostics.min_severity` | `"hint"` | hide what is below: `hint` · `info` · `warn` · `error` |

</details>

### Languages, installs and updates

<details>
<summary><b>Show the settings</b> (Languages, Plugins and Advanced)</summary>

| Setting | Default | What it does |
|---|---|---|
| `languages.python` | `true` | Pyright |
| `languages.c`, `languages.cpp` | `true` | clangd: either one turns it on |
| `languages.lua` | `true` | lua_ls |
| `languages.bash` | `true` | bashls |
| `languages.javascript`, `languages.typescript` | `true` | ts_ls: either one turns it on |
| `languages.html` | `true` | html and Emmet |
| `languages.css` | `true` | cssls and Emmet |
| `languages.assembly` | `true` | asm-lsp |
| `formatting.python_long_lines` | `false` | [wrap long Python lines](#wrap-long-python-lines) on save |
| `language_servers.uninstall_disabled` | `false` | uninstall the servers of disabled languages |
| `plugin_install.uninstall_disabled` | `false` | delete the files of disabled plugins |
| `updates.check` | `true` | look for new MIVN versions |
| `updates.interval_hours` | `24` | hours between two checks (1 – 720) |

</details>

[↑ Contents](#contents)

---

## Commands

| Command | Action |
|---|---|
| `:MivnSettings` | settings panel |
| `:MivnSettingsFile` | open the settings file |
| `:MivnSettingsReload` | read the settings file again |
| `:MivnProfile` | [profiles](#profiles) |
| `:MivnUpdate` | look for a new version now |
| `:MivnFeedback` | [report a bug](#report-a-bug) |
| `:MivnUndotree` | undo history |
| `:MivnHarpoon` / `:MivnHarpoonMark` | list the marked files / mark this file |
| `:MivnContributors` | contributors |
| `:Dashboard` | start screen |
| `:Lazy` | plugins: installed, updated, load times |
| `:Mason` | language servers and tools: install, remove |
| `:checkhealth` | check Neovim and its plugins |

## Files and folders

| What | macOS and Linux |
|---|---|
| MIVN | `~/.config/nvim/` |
| **Your settings** | `~/.config/nvim/lua/mivn/user_config.lua` |
| Copies of your settings, made before each update | `~/.local/state/nvim/mivn/backups/` |
| Profiles | `~/.local/share/nvim/profiles/` |
| Marked files | `~/.local/state/nvim/mivn_harpoon.json` |
| Sessions | `~/.local/share/nvim/sessions/` |
| Undo history (Persistent undo) | `~/.local/share/nvim/undodir/` |
| Plugins | `~/.local/share/nvim/lazy/` |
| Language servers and tools | `~/.local/share/nvim/mason/` |
| Syntax parsers | `~/.local/share/nvim/site/` |

On Windows, MIVN is in `%LOCALAPPDATA%\nvim\` and everything else in `%LOCALAPPDATA%\nvim-data\`. If you start Neovim with `NVIM_APPNAME=mivn`, replace `nvim` with `mivn` in these paths.

To move to another computer, install MIVN there and copy `user_config.lua`, plus the `profiles` folder if you saved some.

[↑ Contents](#contents)

---

## Troubleshooting

| Problem | What to do |
|---|---|
| Squares or `?` instead of icons | Select a Nerd Font in your terminal's settings. |
| `Space` `f` `g` finds nothing | Install ripgrep; `rg --version` must work in your terminal. |
| No syntax colors in some languages | Install the tree-sitter CLI and a C compiler, then restart. |
| No completion or errors in a file | Check that the language is on in settings → Languages, then that its server is installed in `:Mason`. If installs fail, check that Node.js is there (`npm --version`). `:checkhealth vim.lsp` gives details. |
| C or C++ on Linux ARM | Mason has no clangd for it: install it with your package manager, such as `sudo dnf install clang-tools-extra`. |
| My code changes when I save | That is the formatter. See [Stop formatting on save](#stop-formatting-on-save). |
| The arrow keys do nothing | On purpose: settings → Editing → Disable arrow keys. |
| My settings are ignored | `user_config.lua` has an error, shown when you save it. The last valid settings are used until you fix it. |
| I switched profile and want my settings back | `:MivnProfile apply custom` |
| "This copy was not installed with git" | See [Update](#update), "Installed without git?". |
| "Your copy has its own commits" | Run `git pull` in MIVN's folder. |
| A plugin misbehaves | Turn it off in settings → Plugins, restart, and [report it](#report-a-bug). |
| MIVN feels slow | Try the `perf` profile. |

### Report a bug

Run `:MivnFeedback`, or press `m` in the settings panel. Pick a subject, write your message, and press `Ctrl-S` to send it to the maintainer by mail. You need no account. The message goes through [Formspree](https://formspree.io/), with your MIVN, Neovim and system versions added at the end.

You can also [open an issue on GitHub](https://github.com/YanisTrabelsi/MIVN/issues).

[↑ Contents](#contents)

---

## For contributors

```
init.lua                 entry point: leader key, lazy.nvim, then lua/mivn
lua/mivn/                MIVN itself: settings, theme, keys, interface, updates
  user_config.lua        the user's settings (not in Git)
lua/plugins/             one file per plugin
lua/snippets/            one file per language
after/ftplugin/          options per file type
lint/selene/             default rules for checking Lua
python/debug/            helper for the Python debugger
```

[`lua/mivn/README.md`](lua/mivn/README.md) says what each file does and where to make each kind of change.

To work on MIVN without risking your own setup, use [a separate copy](#try-mivn-next-to-your-own-config). After a change, check that it still starts without errors:

```bash
NVIM_APPNAME=mivn nvim --headless +qa
```

[↑ Contents](#contents)
