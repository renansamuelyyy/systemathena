#!/bin/bash
A=$(dirname "$(realpath "$0")"); bash "$A/m-camada.sh" 1; export PLACA=1 ; [ 1 = 0 ] || export CAMADA=/tmp/camada
exec "$A/ao-vivo.sh" "$1" "$A/roteiro-m-v.py" "$2"
