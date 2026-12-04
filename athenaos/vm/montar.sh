#!/bin/bash
# Monta o sistema base (roda dentro de um contêiner debian:trixie, como root) e gera o disco virtual.
set -euo pipefail
AQUI=$(cd "$(dirname "$0")/.." && pwd)
SAIDA=${SAIDA:-/w/.vm}
mkdir -p "$SAIDA"
rm -rf "$SAIDA/raiz"

# ── tema da Athena (decoração em C++ e arquivos gerados) numa raiz à parte, copiada para o sistema
TEMA_RAIZ="$SAIDA/tema-raiz"; rm -rf "$TEMA_RAIZ" "$SAIDA/decoracao-build"; mkdir -p "$TEMA_RAIZ"
DEV=$(apt-cache --names-only search '^libkdecorations?3-dev$' | awk '{print $1}')
echo "pacote de desenvolvimento da decoração: $DEV"
DEBIAN_FRONTEND=noninteractive apt-get install -y -q --no-install-recommends cmake g++ make extra-cmake-modules qt6-base-dev libkf6coreaddons-dev $DEV python3-pil >/dev/null
cmake -S "$AQUI/tema/decoracao" -B "$SAIDA/decoracao-build" -DCMAKE_INSTALL_PREFIX=/usr -DCMAKE_BUILD_TYPE=Release -DBUILD_TESTING=OFF
cmake --build "$SAIDA/decoracao-build" -j"$(nproc)"
DESTDIR="$TEMA_RAIZ" cmake --install "$SAIDA/decoracao-build"
find "$TEMA_RAIZ" -name "org.athena.decoracao.so"
echo "deb http://deb.debian.org/debian trixie-backports main" > /etc/apt/sources.list.d/bp.list
apt-get update -q >/dev/null 2>&1 || true
echo "VERSOES_KWIN:"; apt-cache policy kwin-wayland libkdecorations3-dev | grep -E "^[a-z]|Candidate|[0-9]+:|[0-9]\.[0-9]" | head -12 || true
rm -f /etc/apt/sources.list.d/bp.list
python3 "$AQUI/tema/gerar.py" "$TEMA_RAIZ"
mkdir -p "$TEMA_RAIZ/etc/xdg" && cp "$AQUI"/tema/etc-xdg/* "$TEMA_RAIZ/etc/xdg/"
export TEMA_RAIZ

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
