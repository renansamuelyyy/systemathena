#!/bin/bash
# a máquina de teste não tem placa de vídeo e o KWin desliga as animações: aqui elas são forçadas, para ver a janela minimizando
EXTRA="systemd.setenv=KWIN_EFFECTS_FORCE_ANIMATIONS=1" exec "$(dirname "$(realpath "$0")")/ao-vivo.sh" "$1" "$(dirname "$(realpath "$0")")/roteiro-e-doca.py" "$2"
