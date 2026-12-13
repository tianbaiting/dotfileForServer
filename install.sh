#!/usr/bin/env bash
# Server dotfiles: user-space tools in ~/.local + symlinked configs. No root needed.
#
#   ./install.sh            # everything: tools zsh link shell yazi nvim
#   ./install.sh tools      # only some steps, in the given order
#   ./install.sh update     # upgrade the conda-forge env (not in the default run)
#
# Env: PREFIX (default ~/.local), JOBS (parallel treesitter parser builds, default 1:
#      login nodes often cap processes and parallel builds fail with EAGAIN).
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PREFIX="${PREFIX:-$HOME/.local}"
BIN="$PREFIX/bin"
ENV_DIR="$PREFIX/env"                 # conda-forge env from env.yml
export MAMBA_ROOT_PREFIX="$PREFIX/share/mamba"   # micromamba package cache
LOGS="$PREFIX/share/dotfile-server/logs"
JOBS="${JOBS:-1}"
TS="$(date +%Y%m%d%H%M%S)"
MICROMAMBA_VERSION=2.10.0-0
KITTEN_VERSION=0.41.1   # keep equal to the kitty version on the desktop
# Executables linked from the env into $BIN; the rest of env/bin stays off PATH.
ENV_BINS=(zsh tmux nvim tree-sitter rg fd fzf yazi ya lazygit starship difft)
export PATH="$BIN:$PATH"

log()  { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33mWARN:\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[1;31mERROR:\033[0m %s\n' "$*" >&2; exit 1; }
need() { command -v "$1" >/dev/null 2>&1 || die "missing required command: $1"; }

download() { # <url> <dest>: install an executable
    curl -fsSL --retry 3 --connect-timeout 20 -o "$2.part" "$1" && chmod 755 "$2.part" && mv "$2.part" "$2"
}

# Point $BIN/<name> at <target>; a different existing file is moved to $BIN/.bak.<time>/.
link_bin() { # <target> <name>
    local dst="$BIN/$2"
    [[ -L "$dst" && "$(readlink "$dst")" == "$1" ]] && return 0
    if [[ -e "$dst" || -L "$dst" ]]; then
        mkdir -p "$BIN/.bak.$TS" && mv "$dst" "$BIN/.bak.$TS/"
        log "moved old $dst to $BIN/.bak.$TS/"
    fi
    ln -s "$1" "$dst"
}

step_tools() {
    need curl
    mkdir -p "$BIN" "$LOGS"
    local mm="$BIN/micromamba"
    if [[ ! -x "$mm" ]] || ! "$mm" --version 2>/dev/null | grep -qF "${MICROMAMBA_VERSION%-*}"; then
        log "installing micromamba $MICROMAMBA_VERSION"
        download "https://github.com/mamba-org/micromamba-releases/releases/download/$MICROMAMBA_VERSION/micromamba-linux-64" "$mm"
    fi
    local action=create
    [[ -d "$ENV_DIR/conda-meta" ]] && action=install
    log "micromamba $action -p $ENV_DIR -f env.yml (log: $LOGS/micromamba.log)"
    "$mm" "$action" -y -q -p "$ENV_DIR" -f "$REPO/env.yml" > "$LOGS/micromamba.log" 2>&1 \
        || die "micromamba $action failed, see $LOGS/micromamba.log"
    "$mm" clean -a -y -q >/dev/null 2>&1 || true   # drop the package cache: ~120M, thousands of files
    local b
    for b in "${ENV_BINS[@]}"; do
        [[ -x "$ENV_DIR/bin/$b" ]] || { warn "$b not found in $ENV_DIR/bin"; continue; }
        link_bin "$ENV_DIR/bin/$b" "$b"
    done
    log "linked ${ENV_BINS[*]} into $BIN"

    # kitten is a static Go binary; conda-forge's kitty package pulls in the whole GUI app.
    if ! "$BIN/kitten" --version 2>/dev/null | grep -qF "$KITTEN_VERSION"; then
        log "installing kitten $KITTEN_VERSION"
        download "https://github.com/kovidgoyal/kitty/releases/download/v$KITTEN_VERSION/kitten-linux-amd64" "$BIN/kitten"
    fi
    if [[ ! -x "$BIN/fancy-cat" ]]; then
        warn "fancy-cat missing: build a static binary on a desktop with scripts/build-fancy-cat.sh --scp <host>"
    fi
}

# Upgrade every package in the env to the newest conda-forge build (not run by default).
step_update() {
    [[ -d "$ENV_DIR/conda-meta" ]] || die "no env at $ENV_DIR; run tools first"
    log "micromamba update --all -p $ENV_DIR"
    "$BIN/micromamba" update -y -q --all -p "$ENV_DIR"
    "$BIN/micromamba" clean -a -y -q >/dev/null 2>&1 || true
}

clone_if_missing() { # <url> <dir>
    if [[ -d "$2/.git" ]]; then log "${2##*/} present"; else git clone -q --depth 1 "$1" "$2"; log "cloned ${2##*/}"; fi
}

step_zsh() {
    need git; need zsh   # zsh comes from the tools step
    # Clone instead of running the oh-my-zsh installer, which would rewrite ~/.zshrc and call chsh.
    clone_if_missing https://github.com/ohmyzsh/ohmyzsh.git "$HOME/.oh-my-zsh"
    local p="$HOME/.oh-my-zsh/custom/plugins"
    clone_if_missing https://github.com/zsh-users/zsh-autosuggestions.git "$p/zsh-autosuggestions"
    clone_if_missing https://github.com/zsh-users/zsh-syntax-highlighting.git "$p/zsh-syntax-highlighting"
    clone_if_missing https://github.com/Aloxaf/fzf-tab.git "$p/fzf-tab"
}

link_one() { # <repo-relative src> <dest>
    local src="$REPO/$1" dst=$2
    if [[ -L "$dst" && "$(readlink "$dst")" == "$src" ]]; then return 0; fi
    if [[ -e "$dst" || -L "$dst" ]]; then mv "$dst" "$dst.bak.$TS"; log "backed up $dst -> $dst.bak.$TS"; fi
    mkdir -p "$(dirname "$dst")"
    ln -s "$src" "$dst"
    log "linked $dst"
}

step_link() {
    link_one home/.zshrc            "$HOME/.zshrc"
    link_one home/.zshenv           "$HOME/.zshenv"
    link_one home/.tmux.conf        "$HOME/.tmux.conf"
    link_one config/starship.toml   "$HOME/.config/starship.toml"
    link_one config/lazygit/config.yml "$HOME/.config/lazygit/config.yml"
    link_one config/yazi            "$HOME/.config/yazi"
    link_one config/nvim            "$HOME/.config/nvim"
    link_one bin/kitty-tmux-depth   "$BIN/kitty-tmux-depth"
}

# Make interactive bash logins switch to zsh (no chsh: server accounts are often managed centrally).
step_shell() {
    local f
    for f in "$HOME/.bash_profile" "$HOME/.bash_login" "$HOME/.profile"; do [[ -f "$f" ]] && break; done
    [[ -f "$f" ]] || f="$HOME/.bash_profile"
    if [[ -f "$f" ]] && grep -qE 'exec .*zsh' "$f"; then log "zsh switch already in $f"; return 0; fi
    [[ -f "$f" ]] && cp -p "$f" "$f.bak.$TS"
    # $BIN is expanded now: PATH in ~/.bash_profile may not contain it yet.
    cat >> "$f" <<EOF

# >>> dotfileForServer: interactive login -> zsh >>>
# Non-interactive sessions (scp/sftp/sshfs/ssh cmd, batch jobs) stay in bash.
_zsh="$BIN/zsh"; [[ -x \$_zsh ]] || _zsh="\$(command -v zsh)"
if [[ \$- == *i* && -t 0 && -z \${ZSH_VERSION:-} && -n \$_zsh ]]; then
    exec "\$_zsh" -l
fi
unset _zsh
# <<< dotfileForServer <<<
EOF
    log "added zsh switch to $f"
}

step_yazi() {
    command -v ya >/dev/null || { warn "ya not found; run tools first"; return 0; }
    log "installing yazi plugins from package.toml"
    ya pkg install
}

step_nvim() {
    command -v nvim >/dev/null || { warn "nvim not found; run tools first"; return 0; }
    mkdir -p "$LOGS"
    log "syncing LazyVim plugins (headless, log: $LOGS/nvim-sync.log)"
    nvim --headless "+Lazy! sync" +qa > "$LOGS/nvim-sync.log" 2>&1 \
        || warn "Lazy sync reported errors, see $LOGS/nvim-sync.log"
    if command -v tree-sitter >/dev/null; then
        log "installing treesitter parsers (max_jobs=$JOBS)"
        nvim --headless "+lua local l = LazyVim.opts('nvim-treesitter').ensure_installed; \
local ok = require('nvim-treesitter').install(l, { max_jobs = $JOBS }):wait(1800000); \
print(ok and 'parsers ok' or 'parser install failed')" +qa
    else
        warn "tree-sitter CLI missing; parsers not installed"
    fi
    echo
}

main() {
    local steps=("$@")
    (( ${#steps[@]} )) || steps=(tools zsh link shell yazi nvim)
    local s
    for s in "${steps[@]}"; do
        case "$s" in
            tools|update|zsh|link|shell|yazi|nvim) "step_$s" ;;
            *) die "unknown step: $s (tools update zsh link shell yazi nvim)" ;;
        esac
    done
    log "done: ${steps[*]}"
}

main "$@"
