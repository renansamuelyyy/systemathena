#!/bin/bash
# A pergunta do Renan (26/12): o travamento também acontece no modo ao vivo, sem guardar? Ali tudo que se baixa fica na memória do PC (3,5 GB).
#   m-vivo.sh <iso> <saida> <antes|depois>     antes = a ISO como está; depois = com a camada do que mudou   (SOMENTE TESTE)
A=$(dirname "$(realpath "$0")"); export VARIANTE=$3
bash "$A/m-zip.sh"; [ "$3" = depois ] && . "$A/f-camada.sh"
export QEMU_EXTRA="-drive file=/tmp/extra.img,format=raw,if=virtio,readonly=on" FREIO="${FREIO_PEN:-throttling.bps-total=14000000,throttling.iops-total=400}"
SEM_GUARDAR=1 "$A/ao-vivo.sh" "$1" "$A/roteiro-m-vivo.py" "$2"
