#!/bin/bash
# A tela de destrancar com os pacotes do Debian 13: cria um disco trancado com senha de teclado brasileiro, liga, digita e mostra (SOMENTE TESTE)
A=$(dirname "$(realpath "$0")")/..; export DEBIAN_FRONTEND=noninteractive LC_ALL=C.UTF-8; cd /tmp
apt-get update -q >/dev/null; apt-get install -y -q --no-install-recommends linux-image-amd64 initramfs-tools cryptsetup cryptsetup-initramfs plymouth plymouth-themes plymouth-label xkb-data libx11-data libdrm2 qemu-system-x86 ovmf python3-pil >/dev/null 2>&1
SENHA='praça/não?é;fim:2026'
truncate -s 40M disco.img; printf %s "$SENHA" | cryptsetup luksFormat -q --type luks2 --pbkdf pbkdf2 --pbkdf-force-iterations 1000 --luks2-metadata-size 16k --luks2-keyslots-size 256k disco.img - 2>/dev/null
echo "alvo UUID=$(cryptsetup luksUUID disco.img) none luks,initramfs" > /etc/crypttab; printf '[Daemon]\nTheme=spinner\nShowDelay=0\n' > /etc/plymouth/plymouthd.conf
printf 'XKBMODEL="pc105"\nXKBLAYOUT="br"\nXKBVARIANT=""\nXKBOPTIONS=""\n' > /etc/default/keyboard; install -m 755 "$A/iso/athena-teclado" /etc/initramfs-tools/hooks/
update-initramfs -c -k all 2>&1 | grep -v "Couldn't\|setupcon\|evice\|Command" | tail -3; lsinitramfs /boot/initrd.img-* | grep -c "X11/xkb"; mkdir -p un; unmkinitramfs /boot/initrd.img-* un; grep -rn "plymouthd" un/*/scripts/init-premount/plymouth un/scripts/init-premount/plymouth 2>/dev/null; ls un un/main 2>/dev/null | head -30; find un -name keyboard -path '*default*' -o -name vconsole.conf
cat > teclas.py <<'PY'
import socket, sys, time, base64, io
from PIL import Image
s = socket.socket(socket.AF_UNIX); s.connect("/tmp/mon")
def m(c, t=.2): s.sendall(c.encode() + b"\n"); time.sleep(t)
def foto(n):
    m("screendump /tmp/f.ppm", 1); i = Image.open("/tmp/f.ppm").convert("L"); i.thumbnail((800, 600)); b = io.BytesIO(); i.quantize(8).save(b, "PNG", optimize=True); print("FOTO", n, base64.b64encode(b.getvalue()).decode())
K = {"ç": ["semicolon"], "/": ["ro"], "?": ["shift-ro"], "-": ["minus"], ";": ["slash"], ":": ["shift-slash"], "ã": ["apostrophe", "a"], "é": ["bracket_left", "e"]}
time.sleep(float(sys.argv[2])); foto(sys.argv[3] + "-1")
for c in sys.argv[1]:
    for k in K.get(c, [c]): m("sendkey " + k)
time.sleep(1); foto(sys.argv[3] + "-2"); m("sendkey ret"); time.sleep(8); foto(sys.argv[3] + "-3"); m("quit")
PY
prova(){ rm -f /tmp/mon /tmp/serial; local n=$1; shift
  qemu-system-x86_64 -enable-kvm -cpu host -m 1024 "$@" -kernel /boot/vmlinuz-* -initrd /boot/initrd.img-* -append "root=/dev/mapper/alvo rw quiet splash plymouth.ignore-serial-consoles plymouth.debug=stream:/dev/ttyS0" -drive file=disco.img,format=raw,if=virtio,snapshot=on -device virtio-vga -display none -device qemu-xhci -device usb-kbd -monitor unix:/tmp/mon,server,nowait -serial file:/tmp/serial -nic none & sleep 1
  python3 teclas.py "$SENHA" 16 "$n"; wait; echo "── $n"; grep -aiE "found input device|Listening for keys|xkb|successfully|bad password" /tmp/serial | cut -c1-180 | head -20; }
prova bios
cp /usr/share/OVMF/OVMF_VARS_4M.fd v.fd; prova uefi -machine q35 -drive if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.fd -drive if=pflash,format=raw,file=v.fd
