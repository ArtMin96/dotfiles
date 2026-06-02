# dotfiles

My Ubuntu machine setup: a modular, reproducible bootstrap. Each topic (zsh, and
more to come) is a self-contained **module** that installs its packages and links
its config files into place.

## Usage

```sh
git clone <this-repo-url> ~/dotfiles
cd ~/dotfiles
./install.sh            # run every module
./install.sh zsh        # run only the named module(s)
./install.sh --list     # list available modules
exec zsh
```

Every module is idempotent — re-running skips anything already installed and
re-links any config that drifted.

## Layout

```text
dotfiles/
├── install.sh          # bootstrap dispatcher: ./install.sh [module ...]
├── lib/
│   └── common.sh       # shared helpers: log, apt_install, backup_then_link, link_home_tree
├── modules/
│   └── zsh/
│       ├── install.sh  # this module's installer (sources lib/common.sh)
│       └── home/       # mirrors $HOME; everything here is symlinked into your home dir
│           ├── .zshrc
│           ├── .zshenv
│           └── .config/zsh/src/{aliases,exports,functions}
└── README.md
```

## How config linking works

`link_home_tree` walks a module's `home/` folder and symlinks every file into
`$HOME` at the **same relative path** — so `modules/zsh/home/.config/zsh/src/aliases`
becomes `~/.config/zsh/src/aliases`. Any existing real file is moved to
`<file>.bak-<timestamp>` first. Because configs are symlinks, editing a file in
the repo changes the live config immediately.

## Adding a module

1. `mkdir -p modules/<name>` and write `modules/<name>/install.sh` (source
   `../../lib/common.sh`, then call `apt_install ...` and `link_home_tree "$MODULE_DIR"`).
2. Put any config files under `modules/<name>/home/`, mirroring their `$HOME` path.
3. That's it — `./install.sh` picks the module up automatically; nothing else changes.

## The `zsh` module

Installs oh-my-zsh + `zoxide`, `eza`, `bat`, `fd`, `ripgrep`, `fnm`, links the
configs, and sets zsh as the default login shell. Config details:

- `~/.zshenv` — PATH and exported env (loaded by *every* zsh, including scripts).
  Minimal: no aliases/functions/evals; PATH de-duplicated with `typeset -U`.
- `~/.zshrc` — interactive: oh-my-zsh, theme, then sources the modules below.
- `~/.config/zsh/src/exports` — interactive tool init (`fnm`).
- `~/.config/zsh/src/functions` — helpers + `zoxide` init. zoxide runs with
  `--cmd cd`, so **`cd` itself becomes zoxide** (frecency jumps + normal cd). Do
  not add `alias cd="z"` — with `--cmd cd` there is no `z`, only `cd`/`cdi`.
- `~/.config/zsh/src/aliases` — aliases, each guarded by `command -v` so a missing
  tool degrades to the builtin instead of erroring.

### Install sources (official)

Every install command is taken from the tool's official documentation:

- oh-my-zsh — <https://github.com/ohmyzsh/ohmyzsh>
- zoxide — <https://github.com/ajeetdsouza/zoxide>
- eza — <https://github.com/eza-community/eza/blob/main/INSTALL.md>
- bat — <https://github.com/sharkdp/bat>
- fd — <https://github.com/sharkdp/fd>
- ripgrep — <https://github.com/BurntSushi/ripgrep>
- fnm — <https://github.com/Schniz/fnm>

### Older distros

`eza` and `zoxide` are only in Ubuntu 24.04+ / recent Debian repositories. On
older releases install them from upstream instead:

- eza — add the `deb.gierens.de` apt repository (see eza `INSTALL.md`).
- zoxide — `curl -sSfL https://raw.githubusercontent.com/ajeetdsouza/zoxide/main/install.sh | sh`
