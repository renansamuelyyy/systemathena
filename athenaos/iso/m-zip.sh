#!/bin/bash
# o pacote dos testes de travada: o medidor e um zip de 1 GB com milhares de arquivos, num disco à parte (/tmp/extra.img) (SOMENTE TESTE)
A=$(dirname "$(realpath "$0")")
DEBIAN_FRONTEND=noninteractive apt-get install -y -q --no-install-recommends gcc libc6-dev libsystemd-dev pkgconf e2fsprogs >/dev/null 2>&1
mkdir -p /tmp/extra; gcc -O2 -o /tmp/extra/travadas "$A/travadas.c" $(pkg-config --cflags --libs libsystemd) -lpthread || echo "FALHA: travadas nao compilou"
python3 - <<'PY'
import os, random, zipfile
random.seed(7); z = zipfile.ZipFile("/tmp/extra/projeto.zip", "w", zipfile.ZIP_STORED); t = n = 0
while t < 1000_000_000:
    k = random.choice((6, 14, 40, 90, 180, 400, 900, 2500)) * 1024; k = int(k * random.uniform(.6, 1.4)); z.writestr(f"projeto/pasta{n % 60:02d}/arquivo-{n:05d}.bin", os.urandom(k)); t += k; n += 1
z.close(); print("zip:", n, "arquivos,", t // 1000000, "MB")
# e um menor, que cabe na memória no modo ao vivo
z = zipfile.ZipFile("/tmp/extra/pequeno.zip", "w", zipfile.ZIP_STORED); t = n = 0
while t < 300_000_000:
    k = int(random.choice((14, 90, 400, 2500)) * 1024 * random.uniform(.6, 1.4)); z.writestr(f"pequeno/pasta{n % 20:02d}/arquivo-{n:05d}.bin", os.urandom(k)); t += k; n += 1
z.close()
PY
[ -d "$A/../sistema/disco" ] && cp -r "$A/../sistema/disco" /tmp/extra/ && cp "$A/../sistema/athena-compactados" /tmp/extra/
cp "$A/baixar-devagar.py" "$A/na-memoria.sh" /tmp/extra/
mke2fs -q -t ext4 -L EXTRA -m 0 -d /tmp/extra /tmp/extra.img 1900M
