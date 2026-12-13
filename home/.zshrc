# ~/.zshrc for servers (dotfileForServer).
# Mirrors the desktop setup: oh-my-zsh + autosuggestions + syntax-highlighting
# + fzf + fzf-tab, starship prompt, vi mode, yazi `yy`.
# Host-specific settings (module loads, project paths) go in ~/.zshrc.local.

typeset -U path PATH
path=("$HOME/.local/bin" "$HOME/bin" $path)

# Environment Modules / Lmod: login shells usually get `module` from /etc/profile;
# fall back to the zsh init script when it is missing.
if ! (( ${+functions[module]} )); then
  for _mod_init in /usr/share/Modules/init/zsh /usr/share/lmod/lmod/init/zsh; do
    [[ -r $_mod_init ]] && { source "$_mod_init"; break; }
  done
  unset _mod_init
fi

# ---------------------------------------------------------------- oh-my-zsh
export ZSH="$HOME/.oh-my-zsh"
ZSH_THEME="robbyrussell"   # starship replaces the prompt below
plugins=(git zsh-autosuggestions zsh-syntax-highlighting)
(( $+commands[fzf] )) && plugins+=(fzf fzf-tab)
if [[ -r $ZSH/oh-my-zsh.sh ]]; then
  source "$ZSH/oh-my-zsh.sh"
else
  autoload -Uz compinit && compinit
fi

export EDITOR='nvim'
export VISUAL='nvim'

(( $+commands[starship] )) && eval "$(starship init zsh)"

setopt auto_cd

# ---------------------------------------------------------------- vi mode
KEYTIMEOUT=40
bindkey -v

bindkey -r $'\e[1;2A'
bindkey -r $'\e[1;2B'
bindkey -r $'\e[1;2C'
bindkey -r $'\e[1;2D'

# Copy via OSC 52 so a yank on the server lands in the local clipboard (through tmux too).
function _zsh_osc52_copy() {
  local data="$1"
  local encoded
  encoded="$(printf '%s' "$data" | base64 | tr -d '\r\n')"

  if [[ -n "$TMUX" ]]; then
    printf '\033Ptmux;\033\033]52;c;%s\a\033\\' "$encoded"
  else
    printf '\033]52;c;%s\a' "$encoded"
  fi
}

function zle_visual_yank_to_clipboard() {
  zle vi-yank
  [[ -n "$CUTBUFFER" ]] && _zsh_osc52_copy "$CUTBUFFER"
}

function zle-keymap-select() {
  case "$KEYMAP" in
    vicmd|visual) printf '\e[2 q' ;;
    *) printf '\e[6 q' ;;
  esac
}

function zle-line-init() {
  zle -K viins
  printf '\e[6 q'
}

zle -N zle_visual_yank_to_clipboard
zle -N zle-keymap-select
zle -N zle-line-init
bindkey -M vicmd v visual-mode
bindkey -M vicmd V visual-line-mode
bindkey -M visual y zle_visual_yank_to_clipboard

# ---------------------------------------------------------------- fzf-tab
zstyle ':completion:*:git-checkout:*' sort false
zstyle ':completion:*' list-colors ${(s.:.)LS_COLORS}
zstyle ':fzf-tab:*' fzf-flags --height=40% --layout=reverse

# Preview: directory -> eza/ls; text -> bat/cat (skip binaries).
zstyle ':fzf-tab:complete:*:*' fzf-preview \
  'if [[ -d $realpath ]]; then
     if command -v eza > /dev/null; then
       eza -1 --color=always --icons $realpath
     else
       ls -1 --color=always $realpath
     fi
   elif [[ -f $realpath ]] && file --mime $realpath | grep -q "charset=binary"; then
     file -b $realpath
   elif command -v bat > /dev/null; then
     bat --color=always --style=numbers --line-range=:500 $realpath
   else
     head -n 500 $realpath
   fi'

zstyle ':fzf-tab:complete:((kill|ps):argument-rest)' fzf-preview \
  '[[ $group == "[process ID]" ]] && ps --pid=$word -o user,pid,pcpu,pmem,cmd --no-headers -w -w'

zstyle ':fzf-tab:complete:git-(checkout|switch|branch):*' fzf-preview \
  'git log --oneline --graph --date=short --color=always --pretty="format:%C(auto)%cd %h%d %s" $word'

zstyle ':fzf-tab:complete:tmux-attach-session:*' fzf-preview \
  'target=${word%%:*}
   [[ -z $target || $target == -* ]] && { print -r -- "$desc"; exit 0; }
   if ! command tmux has-session -t "$target" 2>/dev/null; then
     print -r -- "tmux session not found: $target"
     exit 0
   fi

   lines=${FZF_PREVIEW_LINES:-80}
   (( lines < 20 )) && lines=20
   (( lines > 200 )) && lines=200

   print -r -- "Session: $target"
   command tmux list-windows -t "$target" \
     -F "#{?window_active,>, } #I:#W#{window_flags} panes=#{window_panes} #{pane_current_command}" 2>/dev/null
   print -r -- ""
   command tmux capture-pane -e -p -J -S "-$lines" -t "$target" 2>/dev/null || \
     command tmux capture-pane -p -J -S "-$lines" -t "$target" 2>/dev/null'

# ---------------------------------------------------------------- yazi
# yy: open yazi and cd into the directory it was left in.
function yy() {
  local tmp="$(mktemp -t "yazi-cwd.XXXXXX")" cwd
  yazi "$@" --cwd-file="$tmp"
  if cwd="$(cat -- "$tmp")" && [ -n "$cwd" ] && [ "$cwd" != "$PWD" ]; then
    cd -- "$cwd"
  fi
  rm -f -- "$tmp"
}

# ---------------------------------------------------------------- kitty images
# kitten icat notices tmux only through $TMUX and wraps for one layer at most;
# kitty-tmux-depth also counts a local tmux seen through ssh ($TERM=tmux-*).
# --passthrough=tmux queries a tmux server, which this host lacks in that case:
# libexec/icat-no-tmux/tmux answers for it.
_dfs_icat_no_tmux="${${(%):-%N}:A:h:h}/libexec/icat-no-tmux"
function icat() {
  case "$(kitty-tmux-depth)" in
    0) kitten icat "$@" ;;
    1) if [[ -n $TMUX ]]; then
         kitten icat --passthrough=tmux "$@"
       else
         PATH="$_dfs_icat_no_tmux:$PATH" kitten icat --passthrough=tmux "$@"
       fi ;;
    *) print -u2 "icat: kitten icat cannot pass through nested tmux; PDFs work with fancy-cat"
       return 1 ;;
  esac
}

# Host-specific overrides last.
[[ -r "$HOME/.zshrc.local" ]] && source "$HOME/.zshrc.local"
