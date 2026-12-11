# dotfileForServer

Terminal setup for Linux servers without root: zsh (oh-my-zsh, autosuggestions,
syntax-highlighting, fzf-tab, starship, vi mode), tmux, yazi (`yy`), lazygit,
Neovim (LazyVim), fancy-cat, and the kitty graphics protocol through tmux.

## Install

```sh
git clone https://github.com/tianbaiting/dotfileForServer.git ~/dotfileForServer
cd ~/dotfileForServer
./install.sh            # tools zsh link shell yazi nvim
```

Run single steps with `./install.sh <step>...`:

| step  | what it does |
|-------|--------------|
| tools | static binaries into `~/.local/bin` (versions in `versions.env`); builds tmux, and tree-sitter with cargo if the prebuilt one needs a newer glibc |
| zsh   | clones oh-my-zsh and the zsh plugins |
| link  | symlinks `home/*` and `config/*`; existing files are moved to `*.bak.<time>` |
| shell | interactive bash logins `exec zsh` (no `chsh`); scp/sftp/sshfs/batch stay in bash |
| yazi  | `ya pkg install` (plugins pinned in `config/yazi/package.toml`) |
| nvim  | headless LazyVim plugin sync and treesitter parsers |

`JOBS` sets build parallelism (default 1: login nodes often cap processes).
Host-specific settings go in `~/.zshrc.local` and `~/.tmux.local.conf`.

## fancy-cat

Build a static binary on a desktop with zig 0.15.2 and copy it over:

```sh
scripts/build-fancy-cat.sh --scp <host>
```

## Kitty graphics

Use one tmux layer: open a new kitty window, `kitten ssh <host>`, then `tmux` on the server.
Without ImageMagick on the server, snacks.image shows PNG only.
