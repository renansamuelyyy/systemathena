#!/usr/bin/env bash
# Monta o athena-os.iso. Roda dentro de um Debian 13 (trixie) como root (o GitHub Actions faz isso sozinho).
set -euo pipefail
AQUI="$(cd "$(dirname "$0")/.." && pwd)"
OBRA="${OBRA:-/tmp/athena-os-obra}"
rm -rf "$OBRA"; mkdir -p "$OBRA"; cd "$OBRA"

lb config \
  --distribution trixie \
  --archive-areas "main contrib non-free non-free-firmware" \
  --mirror-bootstrap http://deb.debian.org/debian \
  --mirror-binary http://deb.debian.org/debian \
  --debian-installer none \
  --binary-images iso-hybrid \
  --firmware-binary true --firmware-chroot true \
  --chroot-squashfs-compression-type xz \
  --iso-volume "ATHENA_OS" --iso-application "Athena OS" --iso-publisher "Renan S. P" \
  --image-name athena-os \
  --bootappend-live "boot=live components quiet splash username=athena hostname=athena-os locales=pt_BR.UTF-8 keyboard-layouts=br timezone=America/Sao_Paulo"

# programas
grep -v '^\s*#' "$AQUI/os/pacotes.list" | tr ' ' '\n' | sed '/^\s*$/d' > config/package-lists/athena.list.chroot
echo "live-boot live-config live-config-systemd" | tr ' ' '\n' >> config/package-lists/athena.list.chroot

# arquivos do sistema + Athena (sem .env e sem memória: essas vêm do Senhor, nunca do GitHub)
mkdir -p config/includes.chroot/usr/share/athena config/includes.chroot/usr/share/athena-os
cp -a "$AQUI/os/raiz/." config/includes.chroot/
cp -a "$AQUI/athena/." config/includes.chroot/usr/share/athena/
cp -a "$AQUI/os/calamares" config/includes.chroot/usr/share/athena-os/
rm -rf config/includes.chroot/usr/share/athena/{.env,dados,.venv}
find config/includes.chroot -name '__pycache__' -prune -exec rm -rf {} +
if find config/includes.chroot -name '.env' | grep -q .; then echo "ERRO: .env no sistema"; exit 1; fi
chmod 440 config/includes.chroot/etc/sudoers.d/athena-ao-vivo

# ganchos
cp "$AQUI"/os/ganchos/*.hook.chroot config/hooks/live/

lb build 2>&1 | tee "$AQUI/build.log"
ISO="$(ls -1 "$OBRA"/*.iso | head -1)"
mv "$ISO" "$AQUI/athena-os.iso"
ls -lh "$AQUI/athena-os.iso"
sha256sum "$AQUI/athena-os.iso" | tee "$AQUI/athena-os.iso.sha256"
