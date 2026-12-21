# dotfiles

Setup for my macOS and Omarchy machines. One command detects the system, installs what
is missing, and links or merges the config into place. Every step is idempotent, so a
re-run only fixes what has drifted.

## Usage

```sh
git clone https://github.com/ArtMin96/dotfiles.git ~/dotfiles
cd ~/dotfiles
./install.sh              # run every module, in order
./install.sh zsh claude   # run only these modules (still in the standard order)
./install.sh --list       # list modules in run order
exec zsh
```

Each run prints one line per step (`✓` done, `•` already in place, `!` needs attention)
and ends with a summary of everything that needs attention. Full command output goes to
`~/.cache/dotfiles/install-<timestamp>.log`.

## Supported systems

| System  | Detected by                                 | Packages via                    |
|---------|---------------------------------------------|---------------------------------|
| macOS   | `uname` is `Darwin`                         | Homebrew (installed if missing) |
| Omarchy | Linux with `pacman` and `~/.local/share/omarchy` | `pacman` (and `yay` for AUR) |

Any other system stops before changing anything. The scripts run under macOS's stock
`/bin/bash` 3.2.

## Modules

Modules run in this order: `core`, `zsh`, `claude`.

| Module   | What it does |
|----------|--------------|
| `core`   | Xcode Command Line Tools and Homebrew (macOS); `git`, `curl`, `jq`; `mise` and Node.js (plus `npm` on Omarchy). |
| `zsh`    | zsh, oh-my-zsh and its plugins, `eza` `bat` `fd` `ripgrep` `zoxide` `direnv` (and `pkgfile` on Omarchy), the zsh config, and zsh as the login shell. |
| `claude` | Claude Code, its settings, the status bar, plugins with their language servers, and the codegraph MCP server. |

## Layout

```text
dotfiles/
├── install.sh                 # dispatcher: platform check, module order, summary
├── lib/common.sh              # output, platform detection, packages, linking, managed blocks
└── modules/
    ├── core/install.sh
    ├── zsh/
    │   ├── install.sh
    │   └── home/.config/zsh/  # linked into ~/.config/zsh/
    │       ├── zshenv zprofile zshrc
    │       └── src/{path,exports,functions,aliases}
    └── claude/
        ├── install.sh
        ├── settings.json      # merged into ~/.claude/settings.json
        ├── plugins            # plugin list: name, marketplace, marketplace repo
        └── statusline.conf    # linked into the Claude config folder
```

A module is a folder with an `install.sh`. Files under its `home/` folder are symlinked
into `$HOME` at the same relative path, and an existing file is first moved to
`<file>.bak-<timestamp>`. Editing a linked file in the repo changes the live config.

## How config reaches the machine

Three kinds of file, handled three ways:

- **Linked.** `~/.config/zsh/*` and `statusline.conf` in the Claude config folder are
  symlinks into the repo.
- **Managed block.** `~/.zshenv`, `~/.zprofile` and `~/.zshrc` stay real files. Each holds
  one block between `# >>> dotfiles >>>` and `# <<< dotfiles <<<` that sources the linked
  file of the same name. Installers such as rustup, bun, OrbStack or a project bootstrap
  append their lines outside the block, so they never write into this repo. A
  hand-written `~/.zshrc` without the block is backed up once, because it would load
  oh-my-zsh a second time. Blocks other tools manage there between `# >>> name >>>` and
  `# <<< name <<<` markers are carried over into the new file.
- **Merged.** `~/.claude/settings.json` is also written by Claude Code, plugins and other
  tools, so it is never linked. Keys in `modules/claude/settings.json` win, every other key
  stays, and `permissions.allow` is unioned. The previous file is kept as
  `settings.json.bak-<timestamp>` whenever the merge changes it.

## The `zsh` module

- `zshenv` — PATH and exported env for every zsh, including scripts.
- `zprofile` — re-applies the PATH order in login shells, because macOS `path_helper`
  moves system directories to the front after `~/.zshenv` runs.
- `zshrc` — oh-my-zsh (`agnoster` theme; plugins `git node npm yarn history
  command-not-found zsh-autosuggestions zsh-syntax-highlighting`), then the files below.
- `src/path` — one PATH list for both systems. Only directories that exist are added, in
  this order: herd-lite, lerd, `~/.local/bin`, Omarchy, fnm, bun, pixi, cargo, Composer,
  Go, Flutter, and JetBrains Toolbox at the end.
- `src/exports` — `mise` (or `fnm` where mise is absent), `direnv`, bun completions.
- `src/functions` — helpers, plus `zoxide` with `--cmd cd`, so **`cd` itself is zoxide**.
  Do not add `alias cd="z"`: with `--cmd cd` there is no `z`, only `cd` and `cdi`.
- `src/aliases` — aliases, each guarded by `command -v`, so a missing tool falls back to the
  builtin. The replacement aliases (`ls`, `cat`, `grep`, `find`) and the `-i` safety
  aliases are skipped inside Claude Code's shell (`$CLAUDECODE`), where they break agent
  commands.

Machine-only shell lines belong in `~/.zshrc` below the managed block.

## The `claude` module

Steps, in order:

1. Claude Code, from the official native installer when `claude` is missing.
2. [claude-code-status-bar](https://github.com/briansmith80/claude-code-status-bar), from
   its official installer, which also updates it. Its layout lives in `statusline.conf`.
3. `settings.json` merged as described above.
4. The plugins in `modules/claude/plugins`. A plugin counts as installed when an enabled
   plugin of the same name exists from any marketplace, so a machine never runs two
   servers for one language. `typescript-lsp` stays disabled because
   `typescript-native-lsp` replaces it.
5. The language server binaries those plugins start:

   | Plugin                  | Binary                        | Installed by |
   |-------------------------|-------------------------------|--------------|
   | `php-lsp`               | `intelephense`                | npm, into `~/.local` |
   | `typescript-native-lsp` | `typescript-language-server`  | npm, into `~/.local` (TS 7 projects use their own `typescript`) |
   | `laravel-lsp`           | `laravel-lsp`                 | `composer global require laravel/lsp`, when Composer exists |
   | `kotlin-lsp`            | `kotlin-lsp`                  | Homebrew `JetBrains/utils/kotlin-lsp`; AUR `kotlin-lsp-bin` |
   | `swift-lsp`             | `sourcekit-lsp`               | not installed: comes with Xcode or the Swift toolchain |

6. codegraph: the CLI from its official installer, then `codegraph install --target claude
   --location global` to register its MCP server for Claude Code only.

The module writes to `$CLAUDE_CONFIG_DIR` when it is set, and to `~/.claude` (with
`~/.claude.json`) otherwise, matching where Claude Code itself looks.

The tracked `settings.json` holds only portable keys. Machine-specific values stay in the
local file: hooks that other apps install, project MCP approvals, the theme,
`autoMode` notes, and absolute paths such as `TYPESCRIPT_NATIVE_LSP_TSDK`.

## Adding a module

1. Create `modules/<name>/install.sh`. Start it the way the others do: `set -euo pipefail`,
   then source `../../lib/common.sh`.
2. Use the helpers: `step` for a section, `pkg_install <command>:<package>` for packages,
   `run <label> <cmd>` for quiet commands, `link_home_tree "$MODULE_DIR"` for config files.
   Branch on `$DOTFILES_PLATFORM` (`macos` or `omarchy`) where the systems differ.
3. Put config files under `modules/<name>/home/`, mirroring their `$HOME` path.
4. Add the name to `MODULES` in `install.sh` at the right point in the order.
