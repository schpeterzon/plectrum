# Plectrum for zsh: a prompt in the colours of your osu! skin, with a combo counter.
#   A command that works is a 300 and adds to your combo. One that fails is a miss and breaks it,
#   with the skin's combo-break sound once the combo was 10 or more. Stopping one with Ctrl+C is neither.
#   When you change skins, open shells pick up the new colours at their next prompt.
# ~/.zshrc sources this file. To keep your own prompt and only take the colours, set PLECTRUM_PROMPT=0 before that line.
# The slanted edges are on in kitty, which draws them itself. PLECTRUM_SLANTS=1 or 0 forces them on or off.
# The sounds follow `shell_sounds` in ~/.config/plectrum/band.conf.

[[ -o interactive ]] || return 0
zmodload zsh/datetime 2>/dev/null
zmodload -F zsh/stat b:zstat 2>/dev/null
autoload -Uz add-zsh-hook vcs_info

typeset -g _pl_file=${XDG_DATA_HOME:-$HOME/.local/share}/plectrum/terminal/colours.zsh
typeset -g _pl_seen= _pl_judge= _pl_code= _pl_took=0 _pl_start=
typeset -gi _pl_combo=0 _pl_turn=0 _pl_ran=0 _pl_sounds=1 _pl_slant=0
typeset -ga _pl_txt
# the built-in look, until colours.zsh is read
typeset -g _pl_accent='#ff66ab' _pl_on_accent='#15121c' _pl_text='#ffffff' _pl_dim='#c4b8d6' _pl_faint='#6e6680' _pl_bg='#1f1a29'
typeset -ga _pl_menu=('#6644cc' '#eeaa00' '#a5cc00' '#0086c9' '#ee3399') _pl_on=('#ffffff' '#15121c' '#15121c' '#ffffff' '#ffffff')
typeset -ga _pl_ink=('#b3a1f0' '#ffd480' '#dcf27a' '#80cff7' '#f79cca') _pl_hits=('#ff66ab' '#66ccff' '#b3ff66' '#ffcc22')
typeset -g _pl_great='#66ccff' _pl_ok='#b3ff66' _pl_meh='#ffcc22' _pl_miss='#ff4060'

if [[ -n $PLECTRUM_SLANTS ]]; then _pl_slant=$PLECTRUM_SLANTS
elif [[ $TERM == xterm-kitty ]]; then _pl_slant=1; fi
[[ $COLORTERM == (truecolor|24bit) || $TERM == xterm-kitty ]] || zmodload zsh/nearcolor 2>/dev/null

() {
    setopt localoptions extendedglob
    local f=${XDG_CONFIG_HOME:-$HOME/.config}/plectrum/band.conf line
    [[ -r $f ]] || return 0
    for line in "${(@f)$(<$f)}"; do
        [[ $line == [[:space:]]#shell_sounds[[:space:]]#=[[:space:]]#(no|off|false|0)(|[[:space:]#]*) ]] && _pl_sounds=0
    done
    return 0
}

_pl_rgb() { local h=${1#\#}; REPLY="$((16#${h[1,2]}));$((16#${h[3,4]}));$((16#${h[5,6]}))"; }

# completion menu and command-line colours (zsh-syntax-highlighting and zsh-autosuggestions use them if you have them)
_pl_style() {
    local a o
    _pl_rgb $_pl_accent; a=$REPLY
    _pl_rgb $_pl_on_accent; o=$REPLY
    zstyle ':completion:*' menu select
    zstyle ':completion:*' group-name ''
    zstyle ':completion:*:descriptions' format "%F{$_pl_accent}%B%d%b%f"
    zstyle ':completion:*:messages' format "%F{$_pl_dim}%d%f"
    zstyle ':completion:*:warnings' format "%F{$_pl_miss}nothing matches%f"
    zstyle ':completion:*:default' list-colors ${(s.:.)LS_COLORS} "ma=48;2;$a;38;2;$o;1"
    typeset -gA ZSH_HIGHLIGHT_STYLES
    ZSH_HIGHLIGHT_STYLES+=(
        command "fg=$_pl_ink[3]" builtin "fg=$_pl_ink[3]" alias "fg=$_pl_ink[3]" function "fg=$_pl_ink[3]"
        hashed-command "fg=$_pl_ink[3]" suffix-alias "fg=$_pl_ink[3]" precommand "fg=$_pl_ink[3],underline"
        reserved-word "fg=$_pl_ink[2]" unknown-token "fg=$_pl_miss,bold" path underline globbing "fg=$_pl_ink[1]"
        single-hyphen-option "fg=$_pl_ink[4]" double-hyphen-option "fg=$_pl_ink[4]"
        single-quoted-argument "fg=$_pl_ink[5]" double-quoted-argument "fg=$_pl_ink[5]" dollar-quoted-argument "fg=$_pl_ink[5]"
        commandseparator "fg=$_pl_accent" redirection "fg=$_pl_accent" comment "fg=$_pl_faint"
    )
    typeset -g ZSH_AUTOSUGGEST_HIGHLIGHT_STYLE="fg=$_pl_faint"
}

# read the skin's colours again when Plectrum has written new ones
_pl_load() {
    local -a t
    zstat -A t +mtime -- $_pl_file 2>/dev/null || return 0
    [[ $t[1] == $_pl_seen ]] && return 0
    _pl_seen=$t[1]
    source $_pl_file
    _pl_style
}

_pl_sound() { busctl --user call org.plectrum.Band /org/plectrum/Band org.plectrum.Band Sound si $1 0 &>/dev/null &! }
# the day's hits and misses, for the results screen (Plectrum reads this file)
typeset -g _pl_log=${XDG_RUNTIME_DIR:-/run/user/$UID}/plectrum/shell
_pl_note() { [[ -d ${_pl_log:h} ]] && print -r -- "$*" >>$_pl_log 2>/dev/null; }
_pl_preexec() { _pl_ran=1; _pl_start=$EPOCHREALTIME; }

# judge the command that just finished; this has to run first, while $? is still its exit code
_pl_status() {
    local code=$?
    _pl_load
    if (( ! _pl_ran )); then _pl_judge=; return 0; fi      # Enter on an empty line: nothing to judge
    _pl_ran=0
    _pl_took=$(( ${EPOCHREALTIME:-0} - ${_pl_start:-0} ))
    if (( code == 0 )); then
        (( ++_pl_combo ))
        _pl_judge=great
        _pl_note h $_pl_combo
        (( _pl_sounds && _pl_combo % 50 == 0 )) && _pl_sound streak
    elif (( code == 130 || code == 148 )); then             # Ctrl+C or Ctrl+Z: you stopped it, that is no miss
        _pl_judge=
    else
        (( _pl_sounds && _pl_combo >= 10 )) && _pl_sound snap
        _pl_combo=0 _pl_judge=miss _pl_code=$code
        _pl_note m
    fi
    (( ++_pl_turn ))
    return 0
}

_pl_prompt() {
    [[ ${precmd_functions[1]} == _pl_status ]] || precmd_functions=(_pl_status ${precmd_functions:#_pl_status})
    [[ ${PLECTRUM_PROMPT:-1} == 0 ]] && return 0
    vcs_info 2>/dev/null
    # segments as (colour number, text). Text from outside (branch names, folders) goes through $_pl_txt,
    # so the prompt only refers to it and never runs or expands what is in it.
    local -a seg
    _pl_txt=()
    [[ -n $SSH_CONNECTION ]] && seg+=(4 '%n@%m')
    seg+=(1 '%(4~|…/%3~|%~)')
    if [[ -n $vcs_info_msg_0_ ]]; then _pl_txt+=("${vcs_info_msg_0_//\%/%%}"); seg+=(2 "\${_pl_txt[$#_pl_txt]}"); fi
    if [[ -n $VIRTUAL_ENV ]]; then _pl_txt+=("${${VIRTUAL_ENV:t}//\%/%%}"); seg+=(3 "\${_pl_txt[$#_pl_txt]}"); fi
    local p= prev= c i
    for (( i = 1; i < $#seg; i += 2 )); do
        c=$seg[i]
        if (( _pl_slant )); then
            if [[ -n $prev ]]; then p+="%F{$_pl_menu[$prev]}%K{$_pl_menu[$c]}"$''
            else p+="%F{$_pl_menu[$c]}"$''; fi
        fi
        p+="%K{$_pl_menu[$c]}%F{$_pl_on[$c]}%B ${seg[i+1]} %b"
        prev=$c
    done
    p+="%k"
    (( _pl_slant )) && p+="%F{$_pl_menu[$prev]}"$''
    p+="%f"
    # the second line starts with a hit circle in the next combo colour, or a red cross after a miss
    local dot="%F{${_pl_hits[$(( _pl_turn % $#_pl_hits + 1 ))]}}●%f"
    [[ $_pl_judge == miss ]] && dot="%F{$_pl_miss}%B✗%b%f"
    PROMPT="$p"$'\n'"$dot "
    PROMPT2="%F{$_pl_faint}… %f"
    # on the right, like the corner of osu!'s screen: how long it took, the judgement and the combo
    local r= took
    if [[ -n $_pl_judge ]] && (( _pl_took >= 2 )); then printf -v took %.1f $_pl_took; r+="%F{$_pl_faint}${took}s%f  "; fi
    case $_pl_judge in
        great) r+="%F{$_pl_great}%B300%b%f  " ;;
        miss) r+="%F{$_pl_miss}%Bmiss%b%f %F{$_pl_faint}$_pl_code%f  " ;;
    esac
    if (( _pl_combo )); then r+="%F{$_pl_text}%B${_pl_combo}x%b%f"; else r+="%F{$_pl_faint}0x%f"; fi
    RPROMPT=$r
}

zstyle ':vcs_info:*' enable git
zstyle ':vcs_info:git:*' check-for-changes true
zstyle ':vcs_info:git:*' unstagedstr '*'
zstyle ':vcs_info:git:*' stagedstr '+'
zstyle ':vcs_info:git:*' formats '%b%u%c'
zstyle ':vcs_info:git:*' actionformats '%b %a%u%c'

if [[ ${PLECTRUM_PROMPT:-1} != 0 ]]; then
    (( $+functions[prompt_powerlevel9k_teardown] )) && prompt_powerlevel9k_teardown     # one prompt at a time
    setopt prompt_subst
fi
precmd_functions=(_pl_status ${precmd_functions:#_pl_status})
add-zsh-hook precmd _pl_prompt
add-zsh-hook preexec _pl_preexec
_pl_load
_pl_style

# suggestions from your history and colours on the command line, if they are installed and not loaded yet (install.sh --terminal adds them)
() {
    local f
    local -a nix=(/etc/profiles/per-user/$USER/share /run/current-system/sw/share ~/.nix-profile/share)     # NixOS
    (( $+functions[_zsh_autosuggest_start] )) || for f in /usr/share/zsh/plugins/zsh-autosuggestions/zsh-autosuggestions.zsh /usr/share/zsh-autosuggestions/zsh-autosuggestions.zsh $^nix/zsh-autosuggestions/zsh-autosuggestions.zsh; do
        [[ -r $f ]] && { source $f; break; }
    done
    (( $+functions[_zsh_highlight] )) || for f in /usr/share/zsh/plugins/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh /usr/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh $^nix/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh; do
        [[ -r $f ]] && { source $f; break; }
    done
    return 0
}
