#!/bin/bash
# Liga a ISO numa máquina virtual, pelo BIOS antigo e pelo UEFI, e tira prints da área de trabalho.
# (Na máquina virtual não há placa de vídeo: o desenho é por software, mais lento que no PC.)
set -uo pipefail
ISO=$1; OUT=${OUT:-resultados}
mkdir -p "$OUT"
ligar(){ # $1 = bios|uefi
  local modo=$1 mon=/tmp/mon-$1 fw=()
  if [ "$modo" = uefi ]; then
    cp /usr/share/OVMF/OVMF_VARS_4M.fd /tmp/vars.fd
    fw=(-drive if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.fd -drive if=pflash,format=raw,file=/tmp/vars.fd)
  fi
  qemu-system-x86_64 -enable-kvm -cpu host -smp 4 -m 6144 -machine q35 "${fw[@]}" \
    -cdrom "$ISO" -boot d \
    -device virtio-vga,xres=1920,yres=1080 -display none \
    -device qemu-xhci -device usb-tablet -device usb-kbd \
    -monitor unix:$mon,server,nowait -serial file:"$OUT/serial-$modo.log" &
  local pid=$!
  monitor(){ printf '%s\n' "$1" | python3 -c 'import socket,sys; s=socket.socket(socket.AF_UNIX); s.connect(sys.argv[1]); s.sendall(sys.stdin.buffer.read()); import time; time.sleep(1)' "$mon" >/dev/null 2>&1; }
  sleep 3
  for t in 8 40 90 150 240; do
    sleep $(( t - ${ultimo:-0} )); ultimo=$t
    monitor "screendump $PWD/$OUT/iso-$modo-${t}s.png -f png"
    echo "print: $modo ${t}s"
  done
  unset ultimo
  monitor "quit"; sleep 2; kill $pid 2>/dev/null; wait $pid 2>/dev/null
}
ligar bios
ligar uefi
ls -l "$OUT"
