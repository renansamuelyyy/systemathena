#!/bin/bash
# Liga o disco na máquina virtual (1920 × 1080), tira os prints que o sistema pedir e junta os resultados.
set -uo pipefail
V=${V:-.vm}
OUT=${OUT:-resultados}
mkdir -p "$OUT"
ls -lh "$V" > "$OUT/disco.txt" 2>&1
MON=/tmp/athena-mon.sock
QMP=/tmp/athena-qmp.sock
SER="$OUT/serial.log"
: > "$SER"

qemu-system-x86_64 \
  -enable-kvm -cpu host -smp 4 -m 4096 -machine q35 \
  -kernel "$V/vmlinuz" -initrd "$V/initrd" \
  -append "root=/dev/vda rw quiet console=ttyS0,115200 video=Virtual-1:1920x1080" \
  -drive file="$V/disco.img",if=virtio,format=raw,cache=unsafe \
  -device virtio-vga,xres=1920,yres=1080 \
  -display none -vnc 127.0.0.1:0 \
  -device qemu-xhci -device usb-tablet \
  -monitor unix:$MON,server,nowait \
  -qmp unix:$QMP,server,nowait \
  -serial file:"$SER" 2> "$OUT/qemu.log" &
QEMU=$!

monitor(){ python3 - "$MON" "$1" <<'P'
import socket, sys, time
s = socket.socket(socket.AF_UNIX); s.connect(sys.argv[1]); s.recv(4096)
s.sendall((sys.argv[2] + "\n").encode()); time.sleep(1.5); s.close()
P
}

# mouse de verdade (tablet USB, posição absoluta): o sistema pede "ATHENA_TOQUE n x y" (clique) ou "ATHENA_MOVE n x y"
mouse(){ python3 - "$QMP" "$@" <<'P'
import json, socket, sys, time
sock, acao, x, y = sys.argv[1], sys.argv[2], int(sys.argv[3]), int(sys.argv[4])
botao = "right" if acao == "DIREITO" else "left"
s = socket.socket(socket.AF_UNIX); s.connect(sock); f = s.makefile("rw")
f.readline()
def cmd(c, a=None):
    f.write(json.dumps({"execute": c, **({"arguments": a} if a else {})}) + "\n"); f.flush()
    while True:
        r = json.loads(f.readline())
        if "return" in r or "error" in r: return r
cmd("qmp_capabilities")
ax = lambda v, t: round((v + 0.5) * 32767 / t)
cmd("input-send-event", {"events": [{"type": "abs", "data": {"axis": "x", "value": ax(x, 1920)}},
                                    {"type": "abs", "data": {"axis": "y", "value": ax(y, 1080)}}]})
if acao in ("TOQUE", "DIREITO"):
    time.sleep(0.15)
    cmd("input-send-event", {"events": [{"type": "btn", "data": {"down": True, "button": botao}}]})
    time.sleep(0.08)
    cmd("input-send-event", {"events": [{"type": "btn", "data": {"down": False, "button": botao}}]})
s.close()
P
}

# vídeo: quando o sistema pede (ATHENA_GRAVAR_INICIO), um visor VNC abre a tela da máquina virtual numa tela
# virtual do X e o ffmpeg grava essa tela a 30 quadros por segundo, até ATHENA_GRAVAR_FIM. Fora disso nada roda.
GRAVANDO=""; GRAVOU=""
gravar_inicio(){
  command -v ffmpeg >/dev/null && command -v Xvfb >/dev/null || { echo "vídeo: ffmpeg/Xvfb ausentes"; GRAVOU=sim; return; }
  Xvfb :99 -screen 0 1920x1080x24 -nolisten tcp >/dev/null 2>&1 & XVFB=$!
  sleep 1
  # tela cheia: sem barras de rolagem nem borda, a tela da máquina virtual ocupa a tela virtual inteira
  DISPLAY=:99 xtigervncviewer -FullScreen=1 -FullScreenMode=Current -DotWhenNoCursor=0 -RemoteResize=0 -AutoSelect=0 \
    -PreferredEncoding=raw 127.0.0.1:0 > "$OUT/vnc.log" 2>&1 & VISOR=$!
  sleep 3
  ffmpeg -loglevel error -y -f x11grab -video_size 1920x1080 -i :99 -frames:v 1 "$OUT/video-conferencia.png" 2>/dev/null
  ffmpeg -loglevel error -y -f x11grab -draw_mouse 0 -framerate 30 -video_size 1920x1080 -i :99 \
    -c:v libx264 -preset ultrafast -crf 14 "$OUT/video-bruto.mkv" < /dev/null > "$OUT/ffmpeg.log" 2>&1 & GRAVANDO=$!
  echo "vídeo: gravando"
}
gravar_fim(){
  [ -n "$GRAVANDO" ] && { kill -INT $GRAVANDO; wait $GRAVANDO 2>/dev/null; }
  kill ${VISOR:-} ${XVFB:-} 2>/dev/null
  GRAVANDO=""; GRAVOU=sim; echo "vídeo: fim"
}

T0=$(date +%s); feitas=""; acoes=""
while kill -0 $QEMU 2>/dev/null; do
  for n in $(grep -ao 'ATHENA_FOTO [0-9a-z-]*' "$SER" | awk '{print $2}'); do
    case " $feitas " in *" $n "*) continue ;; esac
    monitor "screendump $PWD/$OUT/$n.png -f png" && feitas="$feitas $n" && echo "print: $n"
  done
  while read -r tipo n x y; do
    case " $acoes " in *" $n "*) continue ;; esac
    acoes="$acoes $n"
    if [ "$tipo" = ATHENA_TECLA ]; then monitor "sendkey $x"; else mouse "${tipo#ATHENA_}" "$x" "$y"; fi
    echo "ação $n: $tipo $x $y"
  done < <(grep -aoE 'ATHENA_(TOQUE|MOVE|DIREITO) [0-9]+ [0-9]+ [0-9]+|ATHENA_TECLA [0-9]+ [a-z0-9_-]+' "$SER")
  [ -z "$GRAVANDO$GRAVOU" ] && grep -aq ATHENA_GRAVAR_INICIO "$SER" && gravar_inicio
  [ -n "$GRAVANDO" ] && grep -aq ATHENA_GRAVAR_FIM "$SER" && gravar_fim
  grep -aq ATHENA_FIM "$SER" && break
  grep -aq ATHENA_DIAG_FIM "$SER" && grep -aq ATHENA_PLASMA_SAIU "$SER" && { sleep 2; monitor "screendump $PWD/$OUT/98-plasma-saiu.png -f png"; break; }
  if [ $(( $(date +%s) - T0 )) -gt 900 ]; then
    echo "tempo esgotado: tirando um print de como está"; monitor "screendump $PWD/$OUT/99-tempo-esgotado.png -f png"; break
  fi
  # print de segurança aos 3 minutos, caso o Plasma não suba
  if [ $(( $(date +%s) - T0 )) -ge 180 ] && [ ! -f "$OUT/00-aos-3min.png" ]; then monitor "screendump $PWD/$OUT/00-aos-3min.png -f png"; fi
  sleep 1
done
[ -n "$GRAVANDO" ] && gravar_fim
kill $QEMU 2>/dev/null; wait $QEMU 2>/dev/null
# vídeo final: H.264 comum (abre em qualquer lugar), sem perder qualidade visível
if [ -s "$OUT/video-bruto.mkv" ]; then
  ffmpeg -loglevel error -y -i "$OUT/video-bruto.mkv" -c:v libx264 -preset slow -crf 18 -pix_fmt yuv420p -movflags +faststart \
    "$OUT/athena-motions-na-doca.mp4" && rm -f "$OUT/video-bruto.mkv"
  ls -lh "$OUT"/athena-motions-na-doca.mp4 2>/dev/null
fi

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
