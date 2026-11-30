# Profiler (activate with: touch ~/.zshrc.profiler)
if [[ -f "$HOME/.zshrc.profiler" ]]; then
    zmodload zsh/datetime
    setopt PROMPT_SUBST
    PS4='+$EPOCHREALTIME %N:%i> '
    zshrc_profiler_logfile=$TMPDIR/zshrc_profiler.$$.log
    echo "Profiling to $zshrc_profiler_logfile"
    exec 3>&2 2>$zshrc_profiler_logfile
    setopt XTRACE
fi

# Source functions early
source "$HOME/.zsh_functions"

########################################################
# Core Configuration
########################################################

# Homebrew completions (before compinit). HOMEBREW_PREFIX is exported by
# `brew shellenv` in .zprofile, eliminating a per-shell subprocess. Fall back to
# the well-known prefixes (arm64 then Intel) if the env var is somehow unset.
if type brew &>/dev/null; then
    _brew_prefix="${HOMEBREW_PREFIX:-/opt/homebrew}"
    [[ -d "$_brew_prefix" ]] || _brew_prefix="/usr/local"
    FPATH="$_brew_prefix/share/zsh/site-functions:${FPATH}"
    unset _brew_prefix
fi

# Plugin setup (before compinit for zsh-completions)
export ZPLUGDIR="${XDG_DATA_HOME:-$HOME/.local/share}/zsh/plugins"
[[ -d "$ZPLUGDIR" ]] || mkdir -p "$ZPLUGDIR"
typeset -A plugins
zfetch zsh-users/zsh-completions
[[ -d "$ZPLUGDIR/zsh-users/zsh-completions/src" ]] && FPATH="$ZPLUGDIR/zsh-users/zsh-completions/src:${FPATH}"

# Initialize autocomplete with 24h caching
autoload -U compinit add-zsh-hook
ZCOMPDUMP="${XDG_CACHE_HOME:-$HOME/.cache}/zsh/zcompdump"
[[ -d "${ZCOMPDUMP:h}" ]] || mkdir -p "${ZCOMPDUMP:h}"
# Rebuild fully if the dump is stale (>24h), otherwise use the cache (-C)
if [[ -n $ZCOMPDUMP(#qN.mh+24) ]]; then
    compinit -d "$ZCOMPDUMP"
else
    compinit -C -d "$ZCOMPDUMP"
fi

# Register completions for functions defined in .zsh_functions (compdef requires compinit)
compdef _c c
compdef _h h
compdef _srv srv

# PATH setup (consolidated)
[[ -d "/opt/homebrew/opt/coreutils/libexec/gnubin" ]] && export PATH="/opt/homebrew/opt/coreutils/libexec/gnubin:$PATH"
export PATH="/opt/homebrew/bin:$PATH"
[[ -d "/usr/local/opt/grep/libexec/gnubin" ]] && export PATH="/usr/local/opt/grep/libexec/gnubin:$PATH"
[[ -d "/usr/local/sbin" ]] && export PATH="/usr/local/sbin:$PATH"
export PATH="$DOTFILES/bin:$PATH"
export PATH="$HOME/bin:$PATH"
export PATH="/Applications/IntelliJ IDEA.app/Contents/MacOS:$PATH"
[[ -d "$HOME/.rd/bin" ]] && export PATH="$HOME/.rd/bin:$PATH" # Rancher Desktop's docker/kubectl/helm/nerdctl shims

# De-duplicate PATH
typeset -U path

# Core directories.
# CODE_DIR is machine-specific — override it in ~/.zshenv.local (sourced by
# .zshenv, before this file); this is only the fallback default.
export CODE_DIR="${CODE_DIR:-$HOME/Workspaces}"

# Resolve project dirs from anywhere: `cd <name>` (and bare `<name>` via AUTO_CD
# below) searches $CODE_DIR and $HOME, with native Tab completion.
cdpath=("$CODE_DIR" "$HOME")

# Shell behavior
export REPORTTIME=10
export KEYTIMEOUT=1

setopt NO_BG_NICE
setopt NO_HUP
setopt NO_LIST_BEEP
setopt PROMPT_SUBST
setopt COMPLETE_ALIASES
setopt AUTO_CD
# CORRECT: offer to fix a mistyped command name (e.g. "correct 'gti' to 'git'?")
setopt CORRECT
setopt COMPLETE_IN_WORD
setopt ALWAYS_TO_END
# IGNORE_EOF: a stray Ctrl-D won't close the shell; type `exit` instead
setopt IGNORE_EOF
setopt AUTO_PUSHD
setopt PUSHD_IGNORE_DUPS
setopt PUSHD_SILENT

# History settings
setopt EXTENDED_HISTORY
setopt HIST_REDUCE_BLANKS
setopt SHARE_HISTORY
setopt HIST_IGNORE_ALL_DUPS
setopt HIST_IGNORE_SPACE
setopt HIST_VERIFY
setopt INC_APPEND_HISTORY
setopt HIST_EXPIRE_DUPS_FIRST

########################################################
# Key Bindings
########################################################

# Navigation
bindkey "^[[1;5C" forward-word                    # Ctrl-right
bindkey "^[[1;5D" backward-word                   # Ctrl-left
bindkey '^[^[[C' forward-word                     # Ctrl-right (alt)
bindkey '^[^[[D' backward-word                    # Ctrl-left (alt)
bindkey '^[[1;3D' beginning-of-line               # Alt-left
bindkey '^[[1;3C' end-of-line                     # Alt-right
bindkey '^[[5D' beginning-of-line                 # Alt-left (alt)
bindkey '^[[5C' end-of-line                       # Alt-right (alt)
bindkey '^?' backward-delete-char                 # Backspace

# Delete key handling
if [[ "${terminfo[kdch1]}" != "" ]]; then
    bindkey "${terminfo[kdch1]}" delete-char
else
    bindkey "^[[3~" delete-char
    bindkey "^[3;5~" delete-char
    bindkey "\e[3~" delete-char
fi

# Vi-mode bindings
bindkey "^A" vi-beginning-of-line
bindkey -M viins "^F" vi-forward-word
bindkey -M viins "^E" vi-add-eol
bindkey "^J" history-beginning-search-forward
bindkey "^K" history-beginning-search-backward

########################################################
# Completion Settings
########################################################

zstyle ':completion:*' matcher-list 'm:{a-z}={A-Z}'
zstyle ':completion:*' insert-tab pending
zstyle ':completion:*' completer _expand _complete _files _correct _approximate
zstyle ':completion:*' verbose yes
zstyle ':completion:*:descriptions' format '%B%d%b'
zstyle ':completion:*:messages' format '%d'
zstyle ':completion:*:warnings' format 'No matches for: %d'
zstyle ':completion:*' group-name ''

########################################################
# Plugin Management
########################################################

# Load plugins
zfetch zsh-users/zsh-syntax-highlighting
zfetch zsh-users/zsh-autosuggestions
zfetch zsh-users/zsh-history-substring-search
zfetch MichaelAquilina/zsh-you-should-use you-should-use.plugin.zsh
zfetch Aloxaf/fzf-tab
# herdr: slow-command sidebar/notify + hsplit/htab/hagent/hworktree, active only inside
# a herdr pane. Plain zsh despite the name; completions come from brew, hreload needs OMZ.
zfetch robbyrussell/herdr-ohmyzsh herdr.plugin.zsh
# fzf-git: clone only, source manually (requires zle)
zfetch junegunn/fzf-git.sh __skip__
[[ -o zle ]] && [[ -f "$ZPLUGDIR/junegunn/fzf-git.sh/fzf-git.sh" ]] && source "$ZPLUGDIR/junegunn/fzf-git.sh/fzf-git.sh"

# History substring search bindings (must be after plugin load)
bindkey '^[[A' history-substring-search-up
bindkey '^[[B' history-substring-search-down

########################################################
# Tool Initialization
########################################################

# Node runtime via mise (reads .nvmrc/.node-version — opted in via config/mise/config.toml).
# Python is Homebrew's, not mise-managed.
if command -v mise &>/dev/null; then
    eval "$(mise activate zsh)"
fi

# PNPM
if [[ -x "$(command -v pnpm)" ]]; then
    export PNPM_HOME="$HOME/Library/pnpm"
    case ":$PATH:" in
        *":$PNPM_HOME:"*) ;;
        *) export PATH="$PNPM_HOME:$PATH" ;;
    esac
fi

# Directory Navigation
if [[ -x "$(command -v zoxide)" ]]; then
    eval "$(zoxide init zsh)"
fi

# Per-directory environment variables
if [[ -x "$(command -v direnv)" ]]; then
    eval "$(direnv hook zsh)"
fi

# FZF
if [[ -x "$(command -v fzf)" ]]; then
    export FZF_DEFAULT_COMMAND='fd --type f'
    export FZF_CTRL_T_COMMAND="$FZF_DEFAULT_COMMAND"
    export FZF_DEFAULT_OPTS="--color bg:-1,bg+:-1,fg:-1,fg+:#feffff,hl:#993f84,hl+:#d256b5,info:#676767,prompt:#676767,pointer:#676767"
    # Alt-C always fuzzy-picks a project dir under $CODE_DIR, from anywhere.
    export FZF_ALT_C_COMMAND="fd --type d --max-depth 2 . \"$CODE_DIR\""
    export FZF_ALT_C_OPTS="--preview 'eza --tree --level=1 --icons --color=always {} 2>/dev/null | head -100'"
    source <(fzf --zsh)
fi

# Keymap — fuzzy everything:
#   Ctrl-R  atuin (history)      Ctrl-T  fzf (files)      Alt-C  fzf (cd dir)
#   Ctrl-G  fzf-git (branches/commits/stashes/files — see fzf-git.sh)

########################################################
# atuin — searchable shell history
########################################################
# After fzf so atuin owns Ctrl-R; before SDKMAN/starship per ordering rules.
if [[ -x "$(command -v atuin)" ]]; then
    eval "$(atuin init zsh)"
fi

########################################################
# Visual Enhancements
########################################################

# Colored man pages
export LESS_TERMCAP_mb=$(tput bold; tput setaf 2)
export LESS_TERMCAP_md=$(tput bold; tput setaf 6)
export LESS_TERMCAP_me=$(tput sgr0)
export LESS_TERMCAP_so=$(tput bold; tput setaf 3; tput setab 4)
export LESS_TERMCAP_se=$(tput rmso; tput sgr0)
export LESS_TERMCAP_us=$(tput smul; tput bold; tput setaf 7)
export LESS_TERMCAP_ue=$(tput rmul; tput sgr0)
export LESS_TERMCAP_mr=$(tput rev)
export LESS_TERMCAP_mh=$(tput dim)

# LS colors
if ls --color > /dev/null 2>&1; then
    colorflag="--color"
else
    colorflag="-G"
fi

# Terminal info
[[ -e ~/.terminfo ]] && export TERMINFO_DIRS=~/.terminfo:/usr/share/terminfo

########################################################
# Load Custom Files
########################################################

# Secrets: values in the macOS Keychain, names registered by `dot secret` (#192).
# Exported here so every script started from a shell inherits them.
[[ -x "$DOTFILES/bin/dot-secret" && -f "$XDG_CONFIG_HOME/dotfiles/secrets" ]] &&
    eval "$("$DOTFILES/bin/dot-secret" env)"

# Load local configurations
[[ -f ~/.zshrc.local ]] && source ~/.zshrc.local
[[ -f ~/.localrc ]] && source ~/.localrc

# Load modular config files
for file in "$HOME/.zsh_aliases" "$HOME/.docker_aliases"; do
    [[ -f "$file" ]] && source "$file"
done

########################################################
# Tool-Specific Setup (Keep at End)
########################################################

# SDKMAN — lazy (must be at end). Candidate bins on PATH so java/gradle/mvn/kotlin/
# scala resolve immediately without paying SDKMAN's ~150-900ms init at startup.
export SDKMAN_DIR="$HOME/.sdkman"
if [[ -s "$SDKMAN_DIR/bin/sdkman-init.sh" ]]; then
    source "$DOTFILES/bin/lib/sdkman-lazy.sh"
    # current/ symlinks are followed live, so `sdk env`'s per-project switch still
    # takes effect through these PATH entries. (/N) = dirs-only, nullglob, no fork.
    for _sdk_bin in "$SDKMAN_DIR"/candidates/*/current/bin(/N); do
        path=("$_sdk_bin" $path)
    done
    unset _sdk_bin
    # Lazy stub: first `sdk` call sources the real init, then re-dispatches.
    sdk() {
        unset -f sdk
        source "$SDKMAN_DIR/bin/sdkman-init.sh"
        sdk "$@"
    }
    # .sdkmanrc-on-cd without SDKMAN's native hook (its hook isn't installed until
    # SDKMAN loads). Triggers the lazy load only when entering a .sdkmanrc project;
    # after the first load SDKMAN's own auto-env engages.
    _sdkman_lazy_autoenv() { _sdkman_has_rc && sdk env >/dev/null; }
    add-zsh-hook chpwd _sdkman_lazy_autoenv
fi

# Maven daemon completion
[[ -n "$MVND_HOME" && -f "$MVND_HOME/bin/mvnd-bash-completion.bash" ]] && source "$MVND_HOME/bin/mvnd-bash-completion.bash"

# Prompt (initialize last)
if [[ -x "$(command -v starship)" ]]; then
    export STARSHIP_CONFIG="$XDG_CONFIG_HOME/starship/starship.toml"
    eval "$(starship init zsh)"
fi

# Profiler stop
if [[ -f "$HOME/.zshrc.profiler" ]]; then
    unsetopt XTRACE
    exec 2>&3 3>&-
    echo ".zshrc profiling complete. View with: zshrc_profiler_view"
fi
