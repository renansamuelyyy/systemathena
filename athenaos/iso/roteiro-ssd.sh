#!/bin/bash
# Instalada no SSD (disco trancado, conta com senha, 3,5 GB): na 1ª partida instala apps e grava coisas; na 2ª confere.
ISO=$1; A=$(dirname "$(realpath "$0")"); export OUT=$2 USO_SSD=1 MEM=3584
DEBIAN_FRONTEND=noninteractive apt-get install -y -q --no-install-recommends gdisk ntfs-3g dosfstools grub-efi-amd64-bin systemd >/dev/null
bash "$A/testar-instalacao.sh" "$ISO" inteiro
