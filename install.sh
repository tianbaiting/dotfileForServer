#!/usr/bin/env bash
# Server dotfiles: user-space tools in ~/.local + symlinked configs. No root needed.
#
#   ./install.sh            # everything: tools zsh link shell yazi nvim
#   ./install.sh tools      # only some steps, in the given order
#
# Env: PREFIX (default ~/.local), JOBS (parallel build jobs, default 1:
#      login nodes often cap processes and parallel builds fail with EAGAIN).
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PREFIX="${PREFIX:-$HOME/.local}"
BIN="$PREFIX/bin"
SRC="$PREFIX/src"
JOBS="${JOBS:-1}"
TS="$(date +%Y%m%d%H%M%S)"
# shellcheck source=versions.env
source "$REPO/versions.env"
export PATH="$BIN:$PATH"

log()  { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33mWARN:\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[1;31mERROR:\033[0m %s\n' "$*" >&2; exit 1; }
need() { command -v "$1" >/dev/null 2>&1 || die "missing required command: $1"; }

fetch() { # <url> <dest>
    [[ -s "$2" ]] && return 0
    curl -fsSL --retry 3 --connect-timeout 20 -o "$2.part" "$1" && mv "$2.part" "$2"
}

# True if $BIN/<bin> runs and reports <version> (leading "v" ignored).
installed_ok() { # <bin> <version>
    local flag=--version
    [[ $1 == tmux ]] && flag=-V
    [[ -x "$BIN/$1" ]] && "$BIN/$1" "$flag" 2>/dev/null | grep -qF "${2#v}"
}

# Download a release asset and install the named executables from it.
# A non-archive asset is installed as the first executable name.
install_release() { # <version> <url> <bin>...
    local ver=$1 url=$2; shift 2
    if installed_ok "$1" "$ver"; then log "$1 $ver already installed"; return 0; fi
    log "installing $* $ver"
    local file="$SRC/$1-$ver-${url##*/}" tmp b found
    fetch "$url" "$file"
    tmp="$(mktemp -d "$SRC/.extract.XXXXXX")"
    case "$file" in
        *.tar.gz|*.tgz) tar xzf "$file" -C "$tmp" ;;
        *.zip)          unzip -q "$file" -d "$tmp" ;;
        *)              cp "$file" "$tmp/$1" ;;
    esac
    for b in "$@"; do
        found="$(find "$tmp" -type f -name "$b" | head -n1)"
        [[ -n "$found" ]] || die "$b not found in ${url##*/}"
        install -m 755 "$found" "$BIN/$b"
    done
    rm -rf "$tmp"
    installed_ok "$1" "$ver" || die "$1 $ver installed but does not run"
}

install_nvim() {
    local dir="$PREFIX/opt/nvim-linux-x86_64"
    if installed_ok nvim "$NVIM_VERSION"; then log "nvim $NVIM_VERSION already installed"; return 0; fi
    log "installing nvim $NVIM_VERSION (neovim-releases, old-glibc build)"
    local file="$SRC/nvim-$NVIM_VERSION-linux-x86_64.tar.gz"
    fetch "https://github.com/neovim/neovim-releases/releases/download/$NVIM_VERSION/nvim-linux-x86_64.tar.gz" "$file"
    rm -rf "$dir" && mkdir -p "$PREFIX/opt" && tar xzf "$file" -C "$PREFIX/opt"
    ln -sfn "$dir/bin/nvim" "$BIN/nvim"
    installed_ok nvim "$NVIM_VERSION" || die "nvim does not run"
}

install_tmux() {
    if installed_ok tmux "$TMUX_VERSION"; then log "tmux $TMUX_VERSION already installed"; return 0; fi
    need cc; need make; need pkg-config
    command -v yacc >/dev/null || command -v bison >/dev/null || die "tmux needs yacc or bison"
    local le="$PREFIX/opt/libevent-$LIBEVENT_VERSION" logs="$SRC/logs"
    mkdir -p "$logs"
    if [[ ! -f "$le/lib/libevent.a" ]]; then
        log "building libevent $LIBEVENT_VERSION (static) -> $le"
        fetch "https://github.com/libevent/libevent/releases/download/release-$LIBEVENT_VERSION/libevent-$LIBEVENT_VERSION.tar.gz" \
              "$SRC/libevent-$LIBEVENT_VERSION.tar.gz"
        (cd "$SRC" && rm -rf "libevent-$LIBEVENT_VERSION" && tar xzf "libevent-$LIBEVENT_VERSION.tar.gz" \
            && cd "libevent-$LIBEVENT_VERSION" \
            && ./configure --prefix="$le" --disable-shared --enable-static --disable-openssl --disable-samples \
            && make -j"$JOBS" && make install) > "$logs/libevent.log" 2>&1 \
            || die "libevent build failed, see $logs/libevent.log"
    fi
    log "building tmux $TMUX_VERSION"
    fetch "https://github.com/tmux/tmux/releases/download/$TMUX_VERSION/tmux-$TMUX_VERSION.tar.gz" "$SRC/tmux-$TMUX_VERSION.tar.gz"
    (cd "$SRC" && rm -rf "tmux-$TMUX_VERSION" && tar xzf "tmux-$TMUX_VERSION.tar.gz" && cd "tmux-$TMUX_VERSION" \
        && PKG_CONFIG_PATH="$le/lib/pkgconfig" ./configure --prefix="$PREFIX" CFLAGS="-I$le/include" LDFLAGS="-L$le/lib" \
        && make -j"$JOBS" && make install) > "$logs/tmux.log" 2>&1 \
        || die "tmux build failed, see $logs/tmux.log"
    installed_ok tmux "$TMUX_VERSION" || die "tmux does not run"
}

install_tree_sitter() {
    local ver="$TREE_SITTER_VERSION"
    if installed_ok tree-sitter "$ver"; then log "tree-sitter $ver already installed"; return 0; fi
    log "installing tree-sitter CLI $ver"
    local gz="$SRC/tree-sitter-$ver-linux-x64.gz" tmp="$SRC/.tree-sitter-$ver"
    fetch "https://github.com/tree-sitter/tree-sitter/releases/download/v$ver/tree-sitter-linux-x64.gz" "$gz"
    gunzip -c "$gz" > "$tmp" && chmod +x "$tmp"
    if "$tmp" --version >/dev/null 2>&1; then
        mv "$tmp" "$BIN/tree-sitter"
    else
        rm -f "$tmp"
        command -v cargo >/dev/null || { warn "prebuilt tree-sitter does not run (glibc) and cargo is missing; skipped"; return 0; }
        log "prebuilt binary needs a newer glibc; building with cargo (slow, -j $JOBS)"
        mkdir -p "$SRC/logs"
        CARGO_TARGET_DIR="$SRC/tree-sitter-target" cargo install tree-sitter-cli --version "$ver" --locked \
            -j "$JOBS" --root "$PREFIX" > "$SRC/logs/tree-sitter.log" 2>&1 \
            || { warn "cargo build failed (needs rustc >= 1.84), see $SRC/logs/tree-sitter.log"; return 0; }
    fi
    installed_ok tree-sitter "$ver" || warn "tree-sitter installed but does not report $ver"
}

install_fancy_cat() {
    if [[ -x "$BIN/fancy-cat" ]]; then log "fancy-cat present: $("$BIN/fancy-cat" --version 2>&1 | head -n1)"; return 0; fi
    if [[ -n "${FANCY_CAT_BIN:-}" && -f "$FANCY_CAT_BIN" ]]; then
        install -m 755 "$FANCY_CAT_BIN" "$BIN/fancy-cat"; log "fancy-cat installed from $FANCY_CAT_BIN"; return 0
    fi
    warn "fancy-cat not installed: build a static binary on a desktop with scripts/build-fancy-cat.sh --scp <host>"
}

step_tools() {
    need curl; need tar; need unzip
    mkdir -p "$BIN" "$SRC"
    local gh=https://github.com
    install_release "$RG_VERSION" "$gh/BurntSushi/ripgrep/releases/download/$RG_VERSION/ripgrep-$RG_VERSION-x86_64-unknown-linux-musl.tar.gz" rg
    install_release "$FD_VERSION" "$gh/sharkdp/fd/releases/download/$FD_VERSION/fd-$FD_VERSION-x86_64-unknown-linux-musl.tar.gz" fd
    install_release "$FZF_VERSION" "$gh/junegunn/fzf/releases/download/v$FZF_VERSION/fzf-$FZF_VERSION-linux_amd64.tar.gz" fzf
    install_release "$YAZI_VERSION" "$gh/sxyazi/yazi/releases/download/$YAZI_VERSION/yazi-x86_64-unknown-linux-musl.zip" yazi ya
    install_release "$LAZYGIT_VERSION" "$gh/jesseduffield/lazygit/releases/download/v$LAZYGIT_VERSION/lazygit_${LAZYGIT_VERSION}_Linux_x86_64.tar.gz" lazygit
    install_release "$STARSHIP_VERSION" "$gh/starship/starship/releases/download/$STARSHIP_VERSION/starship-x86_64-unknown-linux-musl.tar.gz" starship
    install_release "$DIFFT_VERSION" "$gh/Wilfred/difftastic/releases/download/$DIFFT_VERSION/difft-$DIFFT_VERSION-x86_64-unknown-linux-musl.tar.gz" difft
    install_release "$KITTEN_VERSION" "$gh/kovidgoyal/kitty/releases/download/$KITTEN_VERSION/kitten-linux-amd64" kitten
    install_nvim
    install_tmux
    install_tree_sitter
    install_fancy_cat
}

clone_if_missing() { # <url> <dir>
    if [[ -d "$2/.git" ]]; then log "${2##*/} present"; else git clone -q --depth 1 "$1" "$2"; log "cloned ${2##*/}"; fi
}

step_zsh() {
    need git; need zsh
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
}

# Make interactive bash logins switch to zsh (no chsh: server accounts are often managed centrally).
step_shell() {
    local f
    for f in "$HOME/.bash_profile" "$HOME/.bash_login" "$HOME/.profile"; do [[ -f "$f" ]] && break; done
    [[ -f "$f" ]] || f="$HOME/.bash_profile"
    if [[ -f "$f" ]] && grep -qE 'exec .*zsh' "$f"; then log "zsh switch already in $f"; return 0; fi
    [[ -f "$f" ]] && cp -p "$f" "$f.bak.$TS"
    cat >> "$f" <<'EOF'

# >>> dotfileForServer: interactive login -> zsh >>>
# Non-interactive sessions (scp/sftp/sshfs/ssh cmd, batch jobs) stay in bash.
if [[ $- == *i* && -t 0 && -z ${ZSH_VERSION:-} ]] && command -v zsh >/dev/null 2>&1; then
    exec "$(command -v zsh)" -l
fi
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
    mkdir -p "$SRC/logs"
    log "syncing LazyVim plugins (headless, log: $SRC/logs/nvim-sync.log)"
    nvim --headless "+Lazy! sync" +qa > "$SRC/logs/nvim-sync.log" 2>&1 \
        || warn "Lazy sync reported errors, see $SRC/logs/nvim-sync.log"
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
            tools|zsh|link|shell|yazi|nvim) "step_$s" ;;
            *) die "unknown step: $s (tools zsh link shell yazi nvim)" ;;
        esac
    done
    log "done: ${steps[*]}"
}

main "$@"
