#!/bin/bash
# usar errando: cliques e toques fora, segurar, tocar duas vezes, sair do meio (SOMENTE TESTE). Com uma tela de toque de mentira.
A=$(dirname "$(realpath "$0")"); . "$A/f-camada.sh"
QEMU_EXTRA="-device virtio-multitouch-pci" MEM=5120 exec "$A/ao-vivo.sh" "$1" "$A/roteiro-k-erros.py" "$2"
