# Prompt do Terminal como no desenho: usuário@máquina em verde, pasta em azul, ":" e "$" em cinza.
# Lido no fim do ~/.bashrc (o do Debian define o PS1 antes, este troca só as cores).
case "$TERM" in
  xterm*|*-256color|konsole*) PS1='${debian_chroot:+($debian_chroot)}\[\e[1;32m\]\u@\h\[\e[0;90m\]:\[\e[1;34m\]\w\[\e[0;90m\]\$\[\e[0m\] ' ;;
esac
