# dotfiles

Reproducible zsh setup: oh-my-zsh + a small set of modern CLI tools, with a
modular config split across `~/.zshenv` and `~/.config/zsh/src/`.

## Usage

```sh
git clone <this-repo-url> ~/dotfiles
cd ~/dotfiles
./install.sh
exec zsh
```

`install.sh` is idempotent — re-running it skips anything already installed and
re-links any config that drifted.

## What `install.sh` does

1. `apt` base: `zsh`, `git`, `curl`, `ca-certificates`.
2. Installs **oh-my-zsh** unattended (`--unattended`, `RUNZSH=no CHSH=no
   KEEP_ZSHRC=yes`) so it never changes your shell, launches zsh, or overwrites
   `.zshrc` — this repo owns `.zshrc`.
3. Installs CLI tools via `apt`: `zoxide`, `eza`, `bat` (`batcat`), `fd-find`
   (`fdfind`), `ripgrep` (`rg`).
4. Installs **fnm** via its official script (`--skip-shell`; the shell hook lives
   in `zsh/src/exports`). Default install dir: `~/.local/share/fnm`.
5. Symlinks `bat`→`batcat` and `fd`→`fdfind` into `~/.local/bin`.
6. Symlinks the config files into place (backs up any existing real file to
   `<file>.bak-<timestamp>` first):

   | repo file | linked to |
   |---|---|
   | `zsh/.zshrc` | `~/.zshrc` |
   | `zsh/.zshenv` | `~/.zshenv` |
   | `zsh/src/aliases` | `~/.config/zsh/src/aliases` |
   | `zsh/src/exports` | `~/.config/zsh/src/exports` |
   | `zsh/src/functions` | `~/.config/zsh/src/functions` |

7. Sets `zsh` as the default login shell (`chsh`, may prompt for password).

Because configs are **symlinked**, editing a file in this repo changes the live
config immediately — no re-run needed.

## Config layout

- `~/.zshenv` — PATH and exported env (loaded by *every* zsh, including scripts).
  Kept minimal: no aliases/functions/evals. PATH is de-duplicated with
  `typeset -U`.
- `~/.zshrc` — interactive: oh-my-zsh, theme, then sources the modules below.
- `~/.config/zsh/src/exports` — interactive tool init (`fnm`).
- `~/.config/zsh/src/functions` — helper functions + `zoxide` init. zoxide is run
  with `--cmd cd`, so **`cd` itself becomes zoxide** (frecency jumps + normal cd).
  Do not add `alias cd="z"` — with `--cmd cd` there is no `z` command, only
  `cd`/`cdi`.
- `~/.config/zsh/src/aliases` — aliases, each guarded by `command -v` so a missing
  tool degrades to the builtin instead of erroring.

## Install sources (official)

Every install command is taken from the tool's official documentation:

- oh-my-zsh — <https://github.com/ohmyzsh/ohmyzsh>
- zoxide — <https://github.com/ajeetdsouza/zoxide>
- eza — <https://github.com/eza-community/eza/blob/main/INSTALL.md>
- bat — <https://github.com/sharkdp/bat>
- fd — <https://github.com/sharkdp/fd>
- ripgrep — <https://github.com/BurntSushi/ripgrep>
- fnm — <https://github.com/Schniz/fnm>

## Older distros

`eza` and `zoxide` are only in Ubuntu 24.04+ / recent Debian repositories. On
older releases, install them from upstream instead:

- eza — add the `deb.gierens.de` apt repository (see eza `INSTALL.md`).
- zoxide — `curl -sSfL https://raw.githubusercontent.com/ajeetdsouza/zoxide/main/install.sh | sh`
