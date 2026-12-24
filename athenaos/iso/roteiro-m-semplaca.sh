#!/bin/bash
# a mesma medida, com o processador desenhando (para comparar com as medidas antigas)
A=$(dirname "$(realpath "$0")")
exec "$A/ao-vivo.sh" "$1" "$A/roteiro-m-v.py" "$2"
