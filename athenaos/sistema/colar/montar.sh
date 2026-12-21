#!/bin/sh
# compila o athena-colar (C puro + wayland-client); o protocolo vem do plasma-wayland-protocols
set -e
D=$(cd "$(dirname "$0")" && pwd); S=${1:-$D/build}; mkdir -p "$S"
P=$(find /usr/share -name fake-input.xml 2>/dev/null | head -1)
[ -n "$P" ] || { echo "athena-colar: fake-input.xml não encontrado" >&2; exit 1; }
wayland-scanner client-header "$P" "$S/fake-input-client-protocol.h"
wayland-scanner private-code "$P" "$S/fake-input-protocol.c"
cc -O2 -Wall -I"$S" -o "$S/athena-colar" "$D/athena-colar.c" "$S/fake-input-protocol.c" $(pkg-config --cflags --libs wayland-client)
