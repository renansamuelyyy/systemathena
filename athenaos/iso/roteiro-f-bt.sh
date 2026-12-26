#!/bin/bash
# parear e receber arquivos por Bluetooth (SOMENTE TESTE)
A=$(dirname "$(realpath "$0")"); . "$A/f-camada.sh"
MEM=5120 exec "$A/ao-vivo.sh" "$1" "$A/roteiro-f-bt.py" "$2"
