#!/bin/bash
A=$(dirname "$(realpath "$0")"); bash "$A/m-camada.sh" 2; export PLACA=1 ; [ 2 = 0 ] || export CAMADA=/tmp/camada
exec "$A/ao-vivo.sh" "$1" "$A/roteiro-m-v.py" "$2"
