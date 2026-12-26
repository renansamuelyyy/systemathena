#!/bin/bash
# Fotos: mapa, e-mail, menu; e o nome da pasta da área de trabalho (SOMENTE TESTE)
A=$(dirname "$(realpath "$0")"); . "$A/f-camada.sh"
exec "$A/ao-vivo.sh" "$1" "$A/roteiro-f-fotos.py" "$2"
