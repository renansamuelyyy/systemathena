#!/bin/bash
# O caso do Renan (25/12): Athena guardando num pendrive comum, 3,5 GB de memória, navegador aberto, e um zip de 1 GB descompactado no
# próprio pendrive. Mede quanto a tela para. O pendrive do teste tem a velocidade de um de verdade.   m-pendrive.sh <iso> <saida> <variante>
ISO=$1; OUT=$2; export VARIANTE=$3; A=$(dirname "$(realpath "$0")"); export PEN=/tmp/pen-m.img; rm -f "$PEN"
bash "$A/m-zip.sh"
SEM_GUARDAR=1 "$A/ao-vivo.sh" "$ISO" "$A/roteiro-guardar-1.py" "$OUT/1-criar"
export SENHA_PEN=pen/praça-2026 QEMU_EXTRA="-drive file=/tmp/extra.img,format=raw,if=virtio,readonly=on" ESPERA_SENHA=60
# variantes d e e: com o acerto de verdade (sistema/disco), instalado numa sessão e valendo depois de reiniciar
case "$VARIANTE" in d|e) SEM_GUARDAR= "$A/ao-vivo.sh" "$ISO" "$A/roteiro-m-pendrive-instalar.py" "$OUT/1b-instalar";; esac
export FREIO="${FREIO_PEN:-throttling.bps-total=14000000,throttling.iops-total=90}"
SEM_GUARDAR= "$A/ao-vivo.sh" "$ISO" "$A/roteiro-m-pendrive.py" "$OUT/2-usar"
rm -f "$PEN"
