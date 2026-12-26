#!/bin/bash
# Liga a ISO num "pendrive" USB, com a memória do PC do Renan (3,5 GB), e roda um roteiro de uso (SOMENTE TESTE).
#   ao-vivo.sh <iso> <roteiro.py> <pasta de saída>     MEM=3584  PEN=<imagem do pendrive já pronta>  EXTRA="parâmetros do núcleo"
set -uo pipefail
ISO=$(realpath "$1"); ROT=$(realpath "$2"); mkdir -p "$3"; OUT=$(realpath "$3"); AQUI=$(dirname "$(realpath "$0")")
# CAMADA=<pasta>: mudanças postas por cima do sistema da ISO (o live-boot empilha todo .squashfs da pasta /live, em ordem):
# testa em minutos, sem montar a ISO de novo
if [ -n "${CAMADA:-}" ]; then
  apt-get install -y -q --no-install-recommends squashfs-tools e2fsprogs >/dev/null
  rm -f /tmp/zz-camada.squashfs; mksquashfs "$CAMADA" /tmp/zz-camada.squashfs -comp zstd -noappend -quiet >/dev/null
  # o pendrive do teste vira uma pasta /live com o sistema da ISO + a camada (o live-boot aceita ext4 do mesmo jeito)
  mkdir -p /tmp/med/live; xorriso -osirrox on -indev "$ISO" -extract /live /tmp/med/live >/dev/null 2>&1; mv /tmp/zz-camada.squashfs /tmp/med/live/; ls -la /tmp/med/live; df -h /tmp | tail -1
  PEN=/tmp/pen.img; mke2fs -q -t ext4 -L ATHENA_OS -m 0 -d /tmp/med "$PEN" 6G || echo "FALHA: pendrive com camada" | tee -a "$OUT/relatorio.txt"; rm -r /tmp/med
  echo "camada: $(cd "$CAMADA" && find . -type f | wc -l) arquivos" | tee -a "$OUT/relatorio.txt"
fi
VIDEO="-device virtio-vga,xres=1920,yres=1080 -display none"
# PLACA=1: o desenho sai do computador de teste para uma "placa de vídeo" (virgl), como no PC de verdade; sem isso o próprio
# processador desenha tudo (llvmpipe) e cada programa com janela carrega dezenas de MB que no PC do Renan não existem
if [ -n "${PLACA:-}" ] && [ ! -e /dev/dri/renderD128 ]; then echo "SEM PLACA: medindo com desenho pelo processador" | tee -a "$OUT/relatorio.txt"; PLACA=; fi
if [ -n "${PLACA:-}" ]; then
  apt-get install -y -q --no-install-recommends qemu-system-modules-opengl libgl1-mesa-dri libegl1 libegl-mesa0 libgbm1 libgles2 libgl1 libopengl0 libglx-mesa0 >/dev/null 2>&1
  VIDEO="-device virtio-vga-gl,xres=1920,yres=1080 -display egl-headless,rendernode=/dev/dri/renderD128"
fi
PEN=${PEN:-/tmp/pen.img}; [ -f "$PEN" ] || { truncate -s 24G "$PEN"; dd if="$ISO" of="$PEN" bs=4M conv=notrunc status=none; }
xorriso -osirrox on -indev "$ISO" -extract /live/vmlinuz /tmp/vmlinuz -extract /live/initrd.img /tmp/initrd.img -extract /boot/grub/grub.cfg /tmp/grub.cfg >/dev/null 2>&1
cp /usr/share/OVMF/OVMF_VARS_4M.fd /tmp/vars.fd; rm -f /tmp/ser /tmp/qmp /tmp/mon
# a mesma linha do menu do pendrive (inclui o tamanho da memória que os programas podem usar), mais a serial do teste
LINHA=$(awk '/linux \/live/{sub(/.*vmlinuz /,""); print; exit}' /tmp/grub.cfg)
[ -n "${SEM_GUARDAR-1}" ] && LINHA=$(sed -E 's/persistence[^ ]* ?//g' <<<"$LINHA")
echo "núcleo: $LINHA" | tee -a "$OUT/relatorio.txt"
qemu-system-x86_64 -enable-kvm -cpu host -smp 4 -m "${MEM:-3584}" -machine q35 \
  -drive if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.fd -drive if=pflash,format=raw,file=/tmp/vars.fd \
  -kernel /tmp/vmlinuz -initrd /tmp/initrd.img -append "$LINHA console=tty0 console=ttyS0,115200n8 plymouth.ignore-serial-consoles ${EXTRA:-}" \
  -device qemu-xhci,id=x -drive "if=none,id=pen,format=raw,file=$PEN${FREIO:+,$FREIO}" -device usb-storage,bus=x.0,drive=pen,removable=on \
  -device usb-tablet,bus=x.0 -device usb-kbd,bus=x.0 $VIDEO -nic user,model=virtio-net-pci ${QEMU_EXTRA:-} \
  -qmp unix:/tmp/qmp,server,nowait -monitor unix:/tmp/mon,server,nowait -chardev socket,id=s0,path=/tmp/ser,server=on,wait=off -serial chardev:s0 &
Q=$!; sleep 4
python3 "$AQUI/dirigir.py" /tmp/ser /tmp/qmp "$OUT" "$ROT" || echo "FALHA o roteiro parou" | tee -a "$OUT/relatorio.txt"
printf 'system_powerdown\n' | timeout 3 python3 -c 'import socket,sys;s=socket.socket(socket.AF_UNIX);s.connect("/tmp/mon");s.sendall(sys.stdin.buffer.read());import time;time.sleep(1)'
for i in $(seq 45); do kill -0 $Q 2>/dev/null || break; sleep 1; done; kill $Q 2>/dev/null; wait $Q 2>/dev/null; true
