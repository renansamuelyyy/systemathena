#!/bin/bash
# o que o Diretor cobrou, na ISO de verdade (SOMENTE TESTE)
A=$(dirname "$(realpath "$0")"); . "$A/f-camada.sh"
MEM=4096 exec "$A/ao-vivo.sh" "$1" "$A/roteiro-j-diretor.py" "$2"
