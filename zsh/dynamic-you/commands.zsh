export EZA_CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/eza"
(( $+commands[eza] )) && alias ls='eza --icons --group-directories-first -1'
alias lg=lazygit
alias gd='git diff'
alias ga='git add .'
alias gc='git commit -am'
alias gl='git log'
alias gs='git status'
alias gst='git stash'
alias gsp='git stash pop'
alias gp='git push'
alias gpl='git pull'
alias gsw='git switch'
alias gsm='git switch main'
alias gb='git branch'
alias gbd='git branch -d'
alias gco='git checkout'
alias gsh='git show'
alias l=ls
alias ll='ls -l'
alias la='ls -a'
alias lla='ls -la'
alias lt='eza --tree --level=2 --icons'
alias tree='eza --tree --icons'
alias update='sudo pacman -Syu'
alias install='sudo pacman -S'
alias remove='sudo pacman -Rns'
alias search='pacman -Ss'
alias clean='sudo pacman -Sc'

yy() {
    local tmp cwd
    tmp=$(mktemp -t yazi-cwd.XXXXXX) || return
    {
        yazi "$@" --cwd-file="$tmp"
        cwd=$(<"$tmp")
        [[ -n "$cwd" && "$cwd" != "$PWD" ]] && builtin cd -- "$cwd"
    } always {
        rm -f -- "$tmp"
    }
}
