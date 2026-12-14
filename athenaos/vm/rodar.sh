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

# SOMENTE TESTE: um pendrive (256 MB, FAT32) no USB, para o app Unidades
# (refeito se ficou sem sistema de arquivos — antes faltava o mkfs.vfat na máquina de testes)
if [ ! -f "$V/pendrive.img" ] || ! head -c 512 "$V/pendrive.img" | grep -aq FAT32; then
  rm -f "$V/pendrive.img"
  truncate -s 256M "$V/pendrive.img"
  command -v mkfs.vfat >/dev/null && mkfs.vfat -F 32 -n PENDRIVE "$V/pendrive.img" >/dev/null 2>&1
fi
# SOMENTE TESTE: dois discos vazios para o Apagamento seguro (um comum e um NVMe)
[ -f "$V/disco2.img" ] || truncate -s 96M "$V/disco2.img"
[ -f "$V/nvme.img" ] || truncate -s 96M "$V/nvme.img"
DISCOS_TESTE=(-drive file="$V/disco2.img",if=virtio,format=raw,cache=unsafe -drive file="$V/nvme.img",if=none,id=nv0,format=raw -device nvme,serial=ATHENA0001,drive=nv0)
# SOMENTE TESTE: chip de segurança (TPM 2.0) virtual, para o cofre forte
TPM_ARGS=()
if command -v swtpm >/dev/null; then
  # estado em /tmp (o AppArmor do swtpm no Ubuntu só deixa gravar em lugares conhecidos), chip "fabricado" antes
  TPM_DIR=/tmp/athena-tpm; TPM_SOCK=/tmp/athena-swtpm.sock
  rm -rf "$TPM_DIR" "$TPM_SOCK"; mkdir -p "$TPM_DIR"
  if command -v swtpm_setup >/dev/null; then
    swtpm_setup --tpm2 --tpmstate "$TPM_DIR" --overwrite >>"$OUT/qemu.log" 2>&1 || true
  fi
  swtpm socket --tpmstate dir="$TPM_DIR" --ctrl type=unixio,path="$TPM_SOCK" --tpm2 \
    --log file="$OUT/swtpm.log",level=5 --daemon 2>>"$OUT/qemu.log"
  for _ in $(seq 20); do [ -S "$TPM_SOCK" ] && break; sleep 0.25; done
  # confere se o chip responde antes de entregar à máquina; se não, a máquina sobe sem chip (o teste diz isso)
  if [ -S "$TPM_SOCK" ] && swtpm_ioctl --unix "$TPM_SOCK" -i >>"$OUT/qemu.log" 2>&1; then
    TPM_ARGS=(-chardev socket,id=chrtpm,path="$TPM_SOCK" -tpmdev emulator,id=tpm0,chardev=chrtpm -device tpm-tis,tpmdev=tpm0)
    echo "TPM virtual pronto" >>"$OUT/qemu.log"
  else
    echo "TPM virtual não respondeu; seguindo sem chip" >>"$OUT/qemu.log"; tail -20 "$OUT/swtpm.log" >>"$OUT/qemu.log" 2>/dev/null
  fi
fi
qemu-system-x86_64 "${TPM_ARGS[@]}" \
  -enable-kvm -cpu host -smp 4 -m 4096 -machine q35 \
  -kernel "$V/vmlinuz" -initrd "$V/initrd" \
  -append "root=/dev/vda rw quiet console=ttyS0,115200 init_on_free=1 page_alloc.shuffle=1 randomize_kstack_offset=on slab_nomerge video=Virtual-1:1920x1080" \
  -drive file="$V/disco.img",if=virtio,format=raw,cache=unsafe "${DISCOS_TESTE[@]}" \
  -device virtio-vga,xres=1920,yres=1080 \
  -display none \
  -device qemu-xhci -device usb-tablet \
  -drive if=none,id=pendrive,file="$V/pendrive.img",format=raw -device usb-storage,drive=pendrive,removable=on \
  -monitor unix:$MON,server,nowait \
  -qmp unix:$QMP,server,nowait \
  -qmp unix:/tmp/athena-qmp-video.sock,server,nowait \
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
segurar = int(sys.argv[5]) / 1000 if len(sys.argv) > 5 else 0.08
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
if acao == "DUPLO":
    for _ in range(2):
        time.sleep(0.07)
        cmd("input-send-event", {"events": [{"type": "btn", "data": {"down": True, "button": "left"}}]})
        time.sleep(0.05)
        cmd("input-send-event", {"events": [{"type": "btn", "data": {"down": False, "button": "left"}}]})
if acao == "SEGURA":
    time.sleep(0.15)
    cmd("input-send-event", {"events": [{"type": "btn", "data": {"down": True, "button": "left"}}]})
    time.sleep(segurar)
    cmd("input-send-event", {"events": [{"type": "btn", "data": {"down": False, "button": "left"}}]})
if acao in ("TOQUE", "DIREITO"):
    time.sleep(0.15)
    cmd("input-send-event", {"events": [{"type": "btn", "data": {"down": True, "button": botao}}]})
    time.sleep(0.08)
    cmd("input-send-event", {"events": [{"type": "btn", "data": {"down": False, "button": botao}}]})
s.close()
P
}

# vídeo: quando o sistema pede (ATHENA_GRAVAR_INICIO <nome>), gravar_tela.py pega a tela da máquina virtual
# pelo QMP (uma conexão só dele) e o ffmpeg grava a 60 quadros por segundo, até ATHENA_GRAVAR_FIM <nome>.
# Pode haver mais de um trecho (um arquivo por nome). Fora deles nada roda.
GRAVANDO=""; TRECHO=""; GRAVADOS=""
gravar_inicio(){
  command -v ffmpeg >/dev/null || { echo "vídeo: ffmpeg ausente"; GRAVADOS="$GRAVADOS $1"; return; }
  TRECHO=$1
  python3 "$(dirname "$0")/gravar_tela.py" /tmp/athena-qmp-video.sock "$OUT/video-$1.mkv" > "$OUT/gravar-$1.log" 2>&1 & GRAVANDO=$!
  echo "vídeo: gravando $1"
}
gravar_fim(){
  [ -n "$GRAVANDO" ] && { kill -TERM $GRAVANDO; wait $GRAVANDO 2>/dev/null; }
  GRAVADOS="$GRAVADOS $TRECHO"; echo "vídeo: fim $TRECHO"; cat "$OUT/gravar-$TRECHO.log"; GRAVANDO=""; TRECHO=""
}

T0=$(date +%s); feitas=""; acoes=""
while kill -0 $QEMU 2>/dev/null; do
  while read -r tipo n x y ms; do
    case " $acoes " in *" $n "*) continue ;; esac
    acoes="$acoes $n"
    if [ "$tipo" = ATHENA_TECLA ]; then monitor "sendkey $x${y:+ $y}"
    elif [ "$tipo" = ATHENA_SEGURA ]; then mouse SEGURA "$x" "$y" "$ms" &
    else mouse "${tipo#ATHENA_}" "$x" "$y"; fi
    echo "ação $n: $tipo $x $y"
  done < <(grep -aoE 'ATHENA_SEGURA [0-9]+ [0-9]+ [0-9]+ [0-9]+|ATHENA_(TOQUE|MOVE|DIREITO|DUPLO) [0-9]+ [0-9]+ [0-9]+|ATHENA_TECLA [0-9]+ [a-z0-9_-]+( [0-9]+)?' "$SER")
  for n in $(grep -ao 'ATHENA_FOTO [0-9a-z-]*' "$SER" | awk '{print $2}'); do
    case " $feitas " in *" $n "*) continue ;; esac
    monitor "screendump $PWD/$OUT/$n.png -f png" && feitas="$feitas $n" && echo "print: $n"
  done
  [ -n "$GRAVANDO" ] && grep -aq "ATHENA_GRAVAR_FIM $TRECHO" "$SER" && gravar_fim
  if [ -z "$GRAVANDO" ]; then
    for t in $(grep -ao 'ATHENA_GRAVAR_INICIO [a-z0-9-]*' "$SER" | awk '{print $2}'); do
      case " $GRAVADOS " in *" $t "*) continue ;; esac
      gravar_inicio "$t"; break
    done
  fi
  grep -aq ATHENA_FIM "$SER" && break
  grep -aq ATHENA_DIAG_FIM "$SER" && grep -aq ATHENA_PLASMA_SAIU "$SER" && { sleep 2; monitor "screendump $PWD/$OUT/98-plasma-saiu.png -f png"; break; }
  if [ $(( $(date +%s) - T0 )) -gt 1700 ]; then
    echo "tempo esgotado: tirando um print de como está"; monitor "screendump $PWD/$OUT/99-tempo-esgotado.png -f png"; break
  fi
  # print de segurança aos 3 minutos, caso o Plasma não suba
  if [ $(( $(date +%s) - T0 )) -ge 180 ] && [ ! -f "$OUT/00-aos-3min.png" ]; then monitor "screendump $PWD/$OUT/00-aos-3min.png -f png"; fi
  sleep 1
done
[ -n "$GRAVANDO" ] && gravar_fim
kill $QEMU 2>/dev/null; wait $QEMU 2>/dev/null
# vídeos finais: H.264 comum (abre em qualquer lugar), sem perder qualidade visível
for v in "$OUT"/video-*.mkv; do
  [ -s "$v" ] || continue
  ffmpeg -loglevel error -y -i "$v" -c:v libx264 -preset slow -crf 18 -pix_fmt yuv420p -movflags +faststart "${v%.mkv}.mp4" && rm -f "$v"
  ls -lh "${v%.mkv}.mp4"
done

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
