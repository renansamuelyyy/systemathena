# Prompt do Terminal como no desenho: usuário@máquina em verde, "em", a pasta em azul e a seta amarela.
# Lido no fim do ~/.bashrc (o do Debian define o PS1 antes).
case "$TERM" in
  xterm*|*-256color|konsole*)
    PS1='${debian_chroot:+($debian_chroot)}\[\e[32m\]\u@\h\[\e[90m\] em \[\e[34m\]\w\[\e[0m\] \[\e[33m\]❯\[\e[0m\] '
    # conta ao Terminal da Athena se o último comando deu certo (ele avisa quando um comando demorado acaba)
    if [ "$TERM_PROGRAM" = AthenaTerminal ]; then PROMPT_COMMAND='printf "\e]133;D;%s\e\\" "$?"'"${PROMPT_COMMAND:+; $PROMPT_COMMAND}"; fi ;;
esac
# pastas em azul e programas em verde, sem negrito nem fundo
command -v dircolors >/dev/null 2>&1 && eval "$(dircolors -b)" && LS_COLORS="$LS_COLORS:di=34:ex=32:ln=36:ow=34:tw=34:st=34:"
