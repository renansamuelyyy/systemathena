#!/bin/bash
# A mesma medida do pendrive, com a Athena instalada num SSD comum (SATA: 400 MB/s, 20 mil operações), disco trancado, 3,5 GB de memória
A=$(dirname "$(realpath "$0")"); export OUT=$2 USO_SSD=1 MEM=3584 TRAVADAS_SSD=m-ssd.sh ESPERO_SSD=1 FREIO_SSD="throttling.bps-total=400000000,throttling.iops-total=20000"
DEBIAN_FRONTEND=noninteractive apt-get install -y -q --no-install-recommends gdisk ntfs-3g dosfstools grub-efi-amd64-bin systemd >/dev/null
bash "$A/m-zip.sh"; bash "$A/testar-instalacao.sh" "$1" inteiro
