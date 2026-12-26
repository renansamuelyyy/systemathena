#!/bin/bash
# compartilhar a tela, mexer de longe e permissões, com apps de verdade (SOMENTE TESTE)
A=$(dirname "$(realpath "$0")"); . "$A/f-camada.sh"
MEM=6144 exec "$A/ao-vivo.sh" "$1" "$A/roteiro-f-tela.py" "$2"
