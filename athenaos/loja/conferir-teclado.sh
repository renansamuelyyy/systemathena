#!/bin/bash
# A tela de destrancar o disco com um teclado brasileiro de verdade: cria um disco trancado com uma senha cheia de ç, / ? ; e acentos,
# liga numa máquina virtual, digita as teclas do ABNT2 e vê se destranca. Primeiro como era, depois com o gancho athena-teclado.
A=$(dirname "$(realpath "$0")")/..; export DEBIAN_FRONTEND=noninteractive; cd /tmp
apt-get update -q >/dev/null; apt-get install -y -q --no-install-recommends linux-image-amd64 initramfs-tools cryptsetup cryptsetup-initramfs plymouth plymouth-themes plymouth-label xkb-data libx11-data libdrm2 qemu-system-x86 busybox-static python3 e2fsprogs >/dev/null 2>&1
SENHA='praça/não?é;fim:2026'
mkdir -p r/bin r/sbin r/dev r/proc r/sys r/run r/etc r/tmp; cp /bin/busybox r/bin/; ln -s /bin/busybox r/bin/sh; printf '#!/bin/sh\n/bin/busybox mount -t devtmpfs d /dev 2>/dev/null\necho ATHENA_DESTRANCOU > /dev/ttyS0\n/bin/busybox sleep 2\n/bin/busybox poweroff -f\n' > r/sbin/init; chmod +x r/sbin/init
truncate -s 200M disco.img; printf %s "$SENHA" | cryptsetup luksFormat -q --type luks2 --pbkdf pbkdf2 --pbkdf-force-iterations 1000 disco.img -; U=$(cryptsetup luksUUID disco.img)
mknod /dev/loop77 b 7 77 2>/dev/null; losetup /dev/loop77 disco.img; printf %s "$SENHA" | cryptsetup open --key-file=- /dev/loop77 alvox && mke2fs -q -t ext4 -d r /dev/mapper/alvox; cryptsetup close alvox; losetup -d /dev/loop77
echo "alvo UUID=$U none luks,initramfs" > /etc/crypttab; ls /usr/share/plymouth/themes | tr '\n' ' '; plymouth-set-default-theme bgrt 2>/dev/null || plymouth-set-default-theme spinner
cat > teclas.py <<'PY'
import socket, sys, time
s = socket.socket(socket.AF_UNIX); s.connect("/tmp/mon"); s.settimeout(1)
def m(c):
    s.sendall(c.encode() + b"\n"); time.sleep(.12)
K = {"ç": ["semicolon"], "/": ["ro"], "?": ["shift-ro"], ";": ["slash"], ":": ["shift-slash"], "ã": ["apostrophe", "a"], "é": ["bracket_left", "e"]}
time.sleep(float(sys.argv[2])); m("screendump /tmp/antes.ppm")
for c in sys.argv[1]:
    for k in K.get(c, [c]): m("sendkey " + k)
time.sleep(1); m("screendump /tmp/depois.ppm"); m("sendkey ret"); time.sleep(9); m("quit")
PY
prova(){ rm -f /tmp/mon /tmp/serial; cp disco.img d.img
  qemu-system-x86_64 -enable-kvm -cpu host -m 1024 -kernel /boot/vmlinuz-* -initrd /boot/initrd.img-* -append "root=/dev/mapper/alvo rw quiet splash console=ttyS0 console=tty0 plymouth.ignore-serial-consoles $3" -drive file=d.img,format=raw,if=virtio -device virtio-vga -display none -device qemu-xhci -device usb-kbd -monitor unix:/tmp/mon,server,nowait -serial file:/tmp/serial -nic none & sleep 1
  python3 teclas.py "$2" 14; wait; grep -q ATHENA_DESTRANCOU /tmp/serial && echo "RESULTADO $1: destrancou" || { echo "RESULTADO $1: NAO destrancou"; tail -c 600 /tmp/serial; }; }
printf 'XKBMODEL="pc105"\nXKBLAYOUT="br"\nXKBVARIANT=""\nXKBOPTIONS=""\n' > /tmp/teclado
rm -f /etc/default/keyboard; update-initramfs -c -k all >/dev/null 2>&1; ls -la /boot/initrd.img-*; prova "como era" "$SENHA"
cp /tmp/teclado /etc/default/keyboard; install -m 755 "$A/iso/athena-teclado" /etc/initramfs-tools/hooks/; update-initramfs -u -k all 2>&1 | grep -v "Couldn't\|setupcon" | tail -3; ls -la /boot/initrd.img-*; lsinitramfs /boot/initrd.img-* | grep -c "X11/xkb"; prova "com o gancho" "$SENHA" plymouth.debug
