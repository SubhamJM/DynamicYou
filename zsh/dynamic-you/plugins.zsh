for plugin in zsh-autosuggestions zsh-syntax-highlighting; do
    [[ -r /usr/share/zsh/plugins/$plugin/$plugin.zsh ]] && source "/usr/share/zsh/plugins/$plugin/$plugin.zsh"
done
unset plugin
