# zsh basics, for a ~/.zshrc that Plectrum made because there was none: history, keys and completion.

HISTFILE=${HISTFILE:-$HOME/.zsh_history}
HISTSIZE=50000
SAVEHIST=50000
setopt append_history share_history hist_ignore_dups hist_ignore_space hist_reduce_blanks
setopt auto_cd auto_pushd pushd_ignore_dups interactive_comments no_beep

bindkey -e
() {
    local -A want=(khome beginning-of-line kend end-of-line kdch1 delete-char kpp beginning-of-history knp end-of-history)
    local cap
    for cap in ${(k)want}; do [[ -n ${terminfo[$cap]} ]] && bindkey -- ${terminfo[$cap]} $want[$cap]; done
}
autoload -Uz up-line-or-beginning-search down-line-or-beginning-search
zle -N up-line-or-beginning-search
zle -N down-line-or-beginning-search
() {
    local -A keys=('^[[H' beginning-of-line '^[[F' end-of-line '^[[3~' delete-char '^[[1;5C' forward-word '^[[1;5D' backward-word
                   '^H' backward-kill-word '^[[A' up-line-or-beginning-search '^[OA' up-line-or-beginning-search
                   '^[[B' down-line-or-beginning-search '^[OB' down-line-or-beginning-search)
    local k
    for k in ${(k)keys}; do bindkey -- $k $keys[$k]; done
}

[[ -z $LS_COLORS ]] && (( $+commands[dircolors] )) && eval "$(dircolors -b)"
alias ls='ls --color=auto' ll='ls -lh' la='ls -lAh' grep='grep --color=auto' diff='diff --color=auto'

() {
    local cache=${XDG_CACHE_HOME:-$HOME/.cache}/zsh
    mkdir -p $cache
    autoload -Uz compinit
    compinit -d $cache/zcompdump-$ZSH_VERSION
    zstyle ':completion:*' matcher-list 'm:{a-z}={A-Za-z}' 'r:|[._-]=* r:|=*'
    zstyle ':completion:*' use-cache on
    zstyle ':completion:*' cache-path $cache
}

