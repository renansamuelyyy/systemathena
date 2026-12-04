#!/bin/bash
# Monta o sistema base (roda dentro de um contêiner debian:trixie, como root) e gera o disco virtual.
set -euo pipefail
AQUI=$(cd "$(dirname "$0")/.." && pwd)
SAIDA=${SAIDA:-/w/.vm}
mkdir -p "$SAIDA"
rm -rf "$SAIDA/raiz"

PACOTES=$(grep -v '^#' "$AQUI/vm/pacotes.txt" | tr -s ' \n' ',' | sed 's/^,//;s/,$//')

mmdebstrap \
  --variant=apt \
  --components=main,contrib,non-free-firmware \
  --aptopt='APT::Install-Recommends "false"' \
  --aptopt='APT::Install-Suggests "false"' \
  --include="$PACOTES" \
  --customize-hook="$AQUI/vm/personalizar.sh \"\$1\"" \
  trixie "$SAIDA/raiz" http://deb.debian.org/debian

echo "TAMANHO_RAIZ $(du -sh --apparent-size "$SAIDA/raiz" | cut -f1)"
echo "PACOTES_INSTALADOS $(chroot "$SAIDA/raiz" dpkg-query -f '.\n' -W | wc -l)"
chroot "$SAIDA/raiz" dpkg-query -W -f '${Installed-Size}\t${Package}\n' | sort -rn > "$SAIDA/maiores-pacotes.txt"
sed -i '26,$d' "$SAIDA/maiores-pacotes.txt"

cp "$SAIDA"/raiz/boot/vmlinuz-* "$SAIDA/vmlinuz"
cp "$SAIDA"/raiz/boot/initrd.img-* "$SAIDA/initrd"

rm -f "$SAIDA/disco.img"
truncate -s 12G "$SAIDA/disco.img"
mkfs.ext4 -q -L athena -d "$SAIDA/raiz" "$SAIDA/disco.img"
rm -rf "$SAIDA/raiz"
ls -lh "$SAIDA"
