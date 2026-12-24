#!/bin/bash
A=$(dirname "$(realpath "$0")")
apt-get install -y -q --no-install-recommends gcc libc6-dev libsystemd-dev libxcb1-dev >/dev/null
gcc -O2 -o /tmp/athena-sessao "$A/../sistema/sessao/athena-sessao.c" -lsystemd && gcc -O2 -o /tmp/athena-fechar-x11 "$A/../sistema/sessao/athena-fechar-x11.c" -lsystemd -lxcb && strip /tmp/athena-sessao /tmp/athena-fechar-x11
exec "$A/ao-vivo.sh" "$1" "$A/roteiro-m-ram2.py" "$2"
