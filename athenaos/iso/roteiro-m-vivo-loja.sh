#!/bin/bash
A=$(dirname "$(realpath "$0")"); . "$A/f-camada.sh"
SEM_GUARDAR=1 exec "$A/ao-vivo.sh" "$1" "$A/roteiro-m-vivo-loja.py" "$2"
