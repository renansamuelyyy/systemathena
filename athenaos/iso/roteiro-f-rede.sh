#!/bin/bash
# senha do Wi-Fi errada, rede escondida, internet limitada e VPN (SOMENTE TESTE)
A=$(dirname "$(realpath "$0")"); . "$A/f-camada.sh"
MEM=5120 exec "$A/ao-vivo.sh" "$1" "$A/roteiro-f-rede.py" "$2"
