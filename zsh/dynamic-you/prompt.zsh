# Point Starship at the stable preset path so theme changes reach open prompts.
if [[ -r $_dy_config/active-theme/starship.toml ]]; then
    export STARSHIP_CONFIG="$_dy_config/active-theme/starship.toml"
fi
if [[ -r $_dy_config/kitty/dynamic-you/selected.conf && ( $TERM == xterm-kitty || -n ${KITTY_WINDOW_ID-} ) ]]; then
    typeset -g _dy_prompt_root="$_dy_modules/prompts"
    _dy_prompt_width() {
        [[ -z ${_dy_last_prompt-} || $STARSHIP_CONFIG == "$_dy_last_prompt" ]] || return 0
        local layout=studio
        (( COLUMNS > 0 && COLUMNS < 64 )) && layout=compact
        export STARSHIP_CONFIG="$_dy_prompt_root/$layout.toml"
        typeset -g _dy_last_prompt=$STARSHIP_CONFIG
    }
    _dy_prompt_width
    add-zsh-hook precmd _dy_prompt_width
fi
(( $+commands[starship] )) && eval "$(starship init zsh)"
(( $+commands[direnv] )) && eval "$(direnv hook zsh)"
(( $+commands[zoxide] )) && eval "$(zoxide init zsh)"

if [[ $TERM_PROGRAM != kitty && $TERM == foot* ]]; then
    _foot_prompt_mark() { printf '\033]133;A\033\\'; }
    add-zsh-hook precmd _foot_prompt_mark
fi
TRAPUSR1() { zle reset-prompt 2>/dev/null || true; }
