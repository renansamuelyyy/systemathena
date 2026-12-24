#!/bin/bash
A=$(dirname "$(realpath "$0")")
MEM=9000 exec "$A/ao-vivo.sh" "$1" "$A/roteiro-m-pilha.py" "$2"
