#!/bin/bash
# Liga o disco na máquina virtual (1920 × 1080), tira os prints que o sistema pedir e junta os resultados.
set -uo pipefail
V=${V:-.vm}
OUT=${OUT:-resultados}
mkdir -p "$OUT"
ls -lh "$V" > "$OUT/disco.txt" 2>&1
MON=/tmp/athena-mon.sock
SER="$OUT/serial.log"
: > "$SER"

qemu-system-x86_64 \
  -enable-kvm -cpu host -smp 4 -m 4096 -machine q35 \
  -kernel "$V/vmlinuz" -initrd "$V/initrd" \
  -append "root=/dev/vda rw quiet console=ttyS0,115200 video=Virtual-1:1920x1080" \
  -drive file="$V/disco.img",if=virtio,format=raw,cache=unsafe \
  -device virtio-vga,xres=1920,yres=1080 \
  -display none \
  -monitor unix:$MON,server,nowait \
  -serial file:"$SER" 2> "$OUT/qemu.log" &
QEMU=$!

monitor(){ python3 - "$MON" "$1" <<'P'
import socket, sys, time
s = socket.socket(socket.AF_UNIX); s.connect(sys.argv[1]); s.recv(4096)
s.sendall((sys.argv[2] + "\n").encode()); time.sleep(1.5); s.close()
P
}

T0=$(date +%s); feitas=""
while kill -0 $QEMU 2>/dev/null; do
  for n in $(grep -ao 'ATHENA_FOTO [0-9a-z-]*' "$SER" | awk '{print $2}'); do
    case " $feitas " in *" $n "*) continue ;; esac
    monitor "screendump $PWD/$OUT/$n.png -f png" && feitas="$feitas $n" && echo "print: $n"
  done
  grep -aq ATHENA_FIM "$SER" && break
  grep -aq ATHENA_DIAG_FIM "$SER" && grep -aq ATHENA_PLASMA_SAIU "$SER" && { sleep 2; monitor "screendump $PWD/$OUT/98-plasma-saiu.png -f png"; break; }
  if [ $(( $(date +%s) - T0 )) -gt 900 ]; then
    echo "tempo esgotado: tirando um print de como está"; monitor "screendump $PWD/$OUT/99-tempo-esgotado.png -f png"; break
  fi
  # print de segurança aos 3 minutos, caso o Plasma não suba
  if [ $(( $(date +%s) - T0 )) -ge 180 ] && [ ! -f "$OUT/00-aos-3min.png" ]; then monitor "screendump $PWD/$OUT/00-aos-3min.png -f png"; fi
  sleep 1
done
kill $QEMU 2>/dev/null; wait $QEMU 2>/dev/null

# resumo
{
  echo "# Athena OS · Fase 1 · resultados da máquina virtual"
  echo
  echo "Máquina virtual: KVM, 4 núcleos, 4 GB de RAM, tela 1920 × 1080, vídeo por software (llvmpipe)."
  echo "No PC real o vídeo é pela placa de vídeo, então animações e abertura tendem a ser mais rápidas."
  echo
  echo '```'
  grep -a 'ATHENA_' "$SER" | grep -v ATHENA_FOTO | sed 's/\r//'
  echo '```'
  echo
  echo '## Serial completa (final)'
  echo '```'
  tail -c 20000 "$SER" | sed 's/\r//'
  echo '```'
} > "$OUT/RESULTADOS.md"
cat "$OUT/RESULTADOS.md"
