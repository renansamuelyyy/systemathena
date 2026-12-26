#!/bin/bash
# o mesmo teste do modo ao vivo, com o desenho feito por uma placa de vídeo (como no PC de verdade) (SOMENTE TESTE)
export PLACA=1; exec bash "$(dirname "$(realpath "$0")")/m-vivo.sh" "$1" "$2" depois
