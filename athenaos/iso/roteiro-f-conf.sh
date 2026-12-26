#!/bin/bash
# páginas das Configurações, Alt+Tab e impressora pela rede (SOMENTE TESTE)
A=$(dirname "$(realpath "$0")"); . "$A/f-camada.sh"
exec "$A/ao-vivo.sh" "$1" "$A/roteiro-f-conf.py" "$2"
