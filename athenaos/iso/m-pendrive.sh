#!/bin/bash
# O caso do Renan (25/12): Athena guardando num pendrive comum, 3,5 GB de memória, navegador aberto, e um zip de 1 GB descompactado no
# próprio pendrive. Mede quanto a tela para. O pendrive do teste tem a velocidade de um de verdade.   m-pendrive.sh <iso> <saida> <variante>
ISO=$1; OUT=$2; export VARIANTE=$3; A=$(dirname "$(realpath "$0")"); export PEN=/tmp/pen-m.img; rm -f "$PEN"
DEBIAN_FRONTEND=noninteractive apt-get install -y -q --no-install-recommends gcc libc6-dev libsystemd-dev pkgconf e2fsprogs >/dev/null 2>&1
mkdir -p /tmp/extra; gcc -O2 -o /tmp/extra/travadas "$A/travadas.c" $(pkg-config --cflags --libs libsystemd) -lpthread || echo "FALHA: travadas nao compilou"
python3 - <<'PY'
import os, random, zipfile
random.seed(7); z = zipfile.ZipFile("/tmp/extra/projeto.zip", "w", zipfile.ZIP_STORED); t = n = 0
while t < 1000_000_000:
    k = random.choice((6, 14, 40, 90, 180, 400, 900, 2500)) * 1024; k = int(k * random.uniform(.6, 1.4)); z.writestr(f"projeto/pasta{n % 60:02d}/arquivo-{n:05d}.bin", os.urandom(k)); t += k; n += 1
z.close(); print("zip:", n, "arquivos,", t // 1000000, "MB")
PY
[ -d "$A/../sistema/disco" ] && cp -r "$A/../sistema/disco" /tmp/extra/ && cp "$A/../sistema/athena-compactados" /tmp/extra/
mke2fs -q -t ext4 -L EXTRA -m 0 -d /tmp/extra /tmp/extra.img 1500M
SEM_GUARDAR=1 "$A/ao-vivo.sh" "$ISO" "$A/roteiro-guardar-1.py" "$OUT/1-criar"
export SENHA_PEN=pen/praça-2026 QEMU_EXTRA="-drive file=/tmp/extra.img,format=raw,if=virtio,readonly=on" ESPERA_SENHA=60
# variantes d e e: com o acerto de verdade (sistema/disco), instalado numa sessão e valendo depois de reiniciar
case "$VARIANTE" in d|e) SEM_GUARDAR= "$A/ao-vivo.sh" "$ISO" "$A/roteiro-m-pendrive-instalar.py" "$OUT/1b-instalar";; esac
export FREIO="${FREIO_PEN:-throttling.bps-total=14000000,throttling.iops-total=90}"
SEM_GUARDAR= "$A/ao-vivo.sh" "$ISO" "$A/roteiro-m-pendrive.py" "$OUT/2-usar"
rm -f "$PEN"
