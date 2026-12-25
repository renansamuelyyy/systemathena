#!/bin/bash
# O teclado na tela de destrancar o disco (antes do sistema abrir): o que o Debian 13 põe no arranque
A=$(dirname "$(realpath "$0")")/..; export DEBIAN_FRONTEND=noninteractive
sed -i 's/^Components: .*/Components: main contrib non-free-firmware/' /etc/apt/sources.list.d/debian.sources; dpkg --add-architecture i386; apt-get update -q >/dev/null
L=$(for p in $(grep -hv '^#' "$A"/vm/pacotes.txt "$A"/vm/modulos.txt "$A"/vm/apps.txt) cryptsetup cryptsetup-initramfs plymouth plymouth-label; do apt-cache show "$p" >/dev/null 2>&1 && echo "$p"; done)
apt-get install -s --no-install-recommends $L 2>/dev/null | awk '/^Inst /{print $2}' | sort -u > /tmp/entra
for p in keyboard-configuration console-setup kbd xkb-data libxkbcommon0 libevdev2 upower; do grep -qx $p /tmp/entra && echo "ENTRA $p" || echo "NAO ENTRA $p"; done
apt-get install -y -q --no-install-recommends linux-image-amd64 initramfs-tools cryptsetup cryptsetup-initramfs plymouth plymouth-label xkb-data libdrm2 >/dev/null 2>&1; dpkg -l plymouth | tail -1
echo "── gancho"; grep -n -i "xkb\|keyboard\|vconsole\|evdev\|locale\|compose" /usr/share/initramfs-tools/hooks/plymouth; ls -la /etc/default/keyboard
for f in /usr/lib/x86_64-linux-gnu/libply*.so* /usr/lib/x86_64-linux-gnu/plymouth/renderers/*.so; do [ -L $f ] || strings $f 2>/dev/null | grep -iE "vconsole|default/keyboard|xkb_|compose|evdev" | sed "s#^#$(basename $f): #"; done | sort -u | head -40
command -v strings >/dev/null || { apt-get install -y -q binutils >/dev/null 2>&1; for f in /usr/lib/x86_64-linux-gnu/libply*.so*; do [ -L $f ] || strings $f | grep -iE "vconsole|default/keyboard|xkb_|compose" | sed "s#^#$(basename $f): #"; done | sort -u | head -40; }
plymouth-set-default-theme spinner; echo "alvo /dev/null none luks,initramfs" > /etc/crypttab; printf 'XKBMODEL="pc105"\nXKBLAYOUT="br"\nXKBVARIANT=""\nXKBOPTIONS=""\n' > /etc/default/keyboard; update-initramfs -c -k all 2>&1 | tail -5
echo "── dentro do arranque"; for i in /boot/initrd.img-*; do lsinitramfs $i | grep -iE "xkb|keyboard|keymap|vconsole|evdev|Compose|plymouth/renderers" | head -30; done
