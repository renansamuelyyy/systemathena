#!/bin/bash
EXTRA="systemd.setenv=KWIN_EFFECTS_FORCE_ANIMATIONS=1" exec "$(dirname "$(realpath "$0")")/ao-vivo.sh" "$1" "$(dirname "$(realpath "$0")")/roteiro-e-cara.py" "$2"
