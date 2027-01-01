HISTFILE="$HOME/.zsh_history"
HISTSIZE=100000
SAVEHIST=100000
setopt EXTENDED_HISTORY SHARE_HISTORY HIST_IGNORE_SPACE INTERACTIVE_COMMENTS

[[ -d "${XDG_CONFIG_HOME:-$HOME/.config}/zsh/completions" ]] &&
    fpath=("${XDG_CONFIG_HOME:-$HOME/.config}/zsh/completions" $fpath)
autoload -Uz compinit add-zsh-hook
compinit
bindkey -e
history-search-to-buffer-end() {
    local -i cursor=$CURSOR mark=$MARK
    # Keep using the original search position while browsing history.
    if [[ $LASTWIDGET == history-beginning-search-*-end ]]; then
        CURSOR=$MARK
    else
        MARK=$CURSOR
    fi

    if zle .${WIDGET%-end}; then
        CURSOR=${#BUFFER}
    else
        CURSOR=$cursor
        MARK=$mark
        return 1
    fi
}
zle -N history-beginning-search-backward-end history-search-to-buffer-end
zle -N history-beginning-search-forward-end history-search-to-buffer-end
bindkey '^[[A' history-beginning-search-backward-end
bindkey '^[OA' history-beginning-search-backward-end
bindkey '^[[B' history-beginning-search-forward-end
bindkey '^[OB' history-beginning-search-forward-end
