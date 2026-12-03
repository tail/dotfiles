# Experimental Neovim profile

From this directory in the dotfiles checkout, run the launcher directly. It
also works from your PATH as `nvim-lab` when the dotfiles' `~/usr/bin` is installed.

```sh
../../usr/bin/nvim-lab
../../usr/bin/nvim-lab +42 "path/to/my file.py"
```

The first launch links `.config/nvim-lab` from this checkout into your XDG
config directory. `NVIM_APPNAME=nvim-lab` gives it its own plugins, tools,
cache, and editor history. Use plain `nvim` for your regular profile.

You'll need Neovim 0.12+, Bash, realpath, Git, ripgrep, Node.js with npm, curl,
tar, gzip, unzip, and internet access for the first install. Python development
also needs a Python interpreter, and Go development needs `go`. Neovim installs
the locked plugins on launch. Mason installs the configured language servers in
the background and attaches them to matching files when ready. Run `:Mason` for
installation status and `:checkhealth vim.lsp` to see which servers are
attached.

Python uses Pyright (navigation, completion, and import checks — defaulting to
`typeCheckingMode = "off"` unless the repo configures `pyrightconfig.json` or
`[tool.pyright]`, and automatically picking up `VIRTUAL_ENV`,
`UV_PROJECT_ENVIRONMENT`, or a project/workspace `.venv`) and Ruff (linting,
code actions, `:LspRuffOrganizeImports`, `:LspRuffFixAll`, and `:Format`). Go uses `gopls`. TypeScript/JavaScript uses native `tsc` (TypeScript
7 LSP), with `oxlint`, `oxfmt`, `biome`, and `eslint` attaching automatically
when a project has their corresponding config files. Search for `ruff` or `lsp`
in the command picker for server actions, or run `:LspCodeActions` at the
cursor. To add a language, extend the server list in [lsp.lua](lua/lab/lsp.lua).

Pause the text cursor on a warning or error line in normal mode for 300 ms
to read its diagnostics. Moving the cursor closes the popup. The current
line number is highlighted in the gutter.

One statusline spans all splits. The mode, Git branch, diagnostics, and file
path sit on the left. Git change counts, cursor position, and a 24-hour clock
sit on the right. The top strip shows tab names when two or more tabs are open.

| Keys | Action |
| --- | --- |
| Ctrl-P | Find Git-tracked files from the repository root, or files under the working directory outside Git. Tab switches between files and commands and keeps the search text. |
| Ctrl-j / Ctrl-k in Telescope | Move the selection down / up. Enter opens the file or selects the command. |
| Alt-B / Alt-F at the `:` prompt | Move back / forward one word, including within paths. Provided by [vim-husk](https://github.com/vim-utils/vim-husk). |
| Ctrl-Space | Pick an open buffer in normal mode, or open completion in insert mode. |
| F3 | Toggle Neo-tree in normal or insert mode. |
| `jk`, Ctrl-h/j/k/l | Leave insert mode and navigate splits. Ctrl-l also clears search highlighting. |
| `\z` | Zoom the current split. Press again to return to the same layout. |
| Alt-[ / Alt-], Alt-{ / Alt-} | Switch tabs or move the current tab left and right. |
| Visual `*` / `#` | Search forward or backward for the entire selection. Repeat with `n` or `N`. |
| `\rg`, `\ag`, `\*`, `gs` | Search with ripgrep, search the word under the cursor, or grep a motion or selection. Results go to quickfix. |
| `\x`, `\W` | Toggle comments in normal or visual mode, or strip trailing whitespace from the buffer. |
| `gd`, `grt`, `gri`, `grr`, `grn`, `K` | Definition, type definition, implementation, references, rename, and hover. |
| `\l`, `gra`, `:Format` | Toggle buffer diagnostics, choose a code action, or format the buffer with LSP (Ruff in Python). |
| Ctrl-n / Ctrl-p, Ctrl-y | Select and accept a completion. Try typing `deft` in Python for a function snippet, then Tab / Shift-Tab between placeholders. |
| `,u` | Reload the entire profile with Neovim's session-preserving `:restart`. Save edits first. |

The familiar `:W`, `:Q`, `:Wq`, `:WQ`, surround mappings, `:Git`, and
`:DiffviewOpen` are available. To update plugin revisions, run
`:lua vim.pack.update()`, review the changes, and use `:write` to apply them.

## Smoke test

Run `nvim-lab-smoke` if the dotfiles' `usr/bin` is on your PATH. From this
profile directory you can also run the script directly.

```sh
../../usr/bin/nvim-lab-smoke
```

The test launches a second Neovim in a temporary project. It checks profile
isolation, command-line word movement, Ctrl-P, F3, tab switching, and the
line-number highlight. In Python it follows a definition across files, reads a
Ruff warning on cursor pause, sorts imports, and edits snippet placeholders with
the configured keys. It copies installed plugins and language servers when
available and downloads missing dependencies into the temporary directory.
