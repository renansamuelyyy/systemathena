#!/bin/bash
# Bloco 4: instala a Athena de verdade num disco virtual, pela ISO, e liga o PC instalado (SOMENTE TESTE).
#   testar-instalacao.sh <iso> <inteiro|aolado>
# 1. prepara o disco (vazio; ou com um "Windows" de mentira: partição EFI, MSR, NTFS com arquivos e a de recuperação)
# 2. liga a Athena ao vivo pela ISO (UEFI), abre o instalador com os discos de verdade e instala pelo athena-instalar
# 3. confere o disco por fora: partições, Windows intacto, disco trancado, código de recuperação, nada legível sem a senha
# 4. liga o PC instalado duas vezes: menu do rEFInd, tela de destrancar (senha errada e certa), área de trabalho
set -uo pipefail
ISO=$(realpath "$1"); MODO=$2; OUT=${OUT:-resultados-instalacao}/$MODO
mkdir -p "$OUT" /tmp/m; OUT=$(realpath "$OUT")
DISCO=/tmp/disco-$MODO.img
SENHA=praça/do-disco?2026       # ç, / e ? ficam noutro lugar no teclado americano: a tela de destrancar tem que usar o brasileiro
SENHA_CONTA=conta-2026
CODIGO=4K7Q-M2XD-9TBW-PH3R-C8VN-J6FA-2ZEY-TQ5L
diz(){ echo "== $*" | tee -a "$OUT/relatorio.txt"; }
ok(){ echo "OK   $*" | tee -a "$OUT/relatorio.txt"; }
falha(){ echo "FALHA $*" | tee -a "$OUT/relatorio.txt"; FALHAS=$((${FALHAS:-0} + 1)); }

# ── guardar no pendrive: a ISO gravada num "pendrive" USB de 16 GB, guardar, ligar de novo e conferir ──
if [ "$MODO" = pendrive ]; then
  PEN=/tmp/pendrive.img; SENHA_PEN=pen/praça-2026
  rm -f "$PEN"; truncate -s 16G "$PEN"; dd if="$ISO" of="$PEN" bs=4M conv=notrunc status=none
  mkdir -p /tmp/iso-pen && xorriso -osirrox on -indev "$ISO" -extract /live/vmlinuz /tmp/iso-pen/vmlinuz -extract /live/initrd.img /tmp/iso-pen/initrd.img >/dev/null 2>&1
  cp /usr/share/OVMF/OVMF_VARS_4M.fd /tmp/vars-pen.fd
  FW=(-drive if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.fd -drive if=pflash,format=raw,file=/tmp/vars-pen.fd)
  USB=(-device qemu-xhci,id=x -drive if=none,id=pen,format=raw,file="$PEN" -device usb-storage,bus=x.0,drive=pen,removable=on -device usb-tablet -device usb-kbd)
  MON=/tmp/mon-pen; SER=/tmp/ser-pen
  monitor(){ printf '%s\n' "$1" | python3 -c 'import socket,sys,time; s=socket.socket(socket.AF_UNIX); s.connect(sys.argv[1]); s.sendall(sys.stdin.buffer.read()); time.sleep(.6)' "$MON" >/dev/null 2>&1; }
  foto(){ monitor "screendump $OUT/$1.png -f png"; }
  digitar(){ local LC_ALL=C.UTF-8 t=$1 i c; for ((i = 0; i < ${#t}; i++)); do c=${t:i:1}; case "$c" in -) c=minus ;; /) c=ro ;; "?") c=shift-ro ;; ç) c=semicolon ;; esac; monitor "sendkey $c"; done; }
  # 1ª partida: ao vivo, sem guardar; cria o espaço trancado
  rm -f "$SER" "$MON"
  qemu-system-x86_64 -enable-kvm -cpu host -smp 4 -m "${MEM:-6144}" -machine q35 "${FW[@]}" -kernel /tmp/iso-pen/vmlinuz -initrd /tmp/iso-pen/initrd.img \
    -append "boot=live components console=tty0 console=ttyS0,115200n8 quiet splash" "${USB[@]}" \
    -device virtio-vga,xres=1920,yres=1080 -display none -monitor unix:$MON,server,nowait -chardev socket,id=s0,path=$SER,server=on,wait=off -serial chardev:s0 &
  Q=$!; sleep 5
  cat > /tmp/cmds-pen <<X
sleep 15; echo | sudo -S -p '' /usr/libexec/athena/athena-instalar pendrive | tr '\t' '|'
printf '\nTAMANHO=6000000000\nMESMA=1\nSENHA_PEN=$SENHA_PEN\nFIM\n' | sudo -S -p '' /usr/libexec/athena/athena-instalar persistencia 2>&1 | tr '\n' ' '; echo
echo | sudo -S -p '' /usr/libexec/athena/athena-instalar pendrive | tr '\t' '|'
X
  python3 "$(dirname "$0")/serial.py" "$SER" "$OUT/serial-pendrive.log" /tmp/cmds-pen "$MON" "$OUT" || falha "a conversa pela serial parou"
  grep -aq "PCT 100 FIM" "$OUT/serial-pendrive.log" && ok "espaço trancado criado no pendrive" || falha "não criou: $(grep -ao 'ERRO [^>]*' "$OUT/serial-pendrive.log" | head -1)"
  grep -ao "PEN|.*" "$OUT/serial-pendrive.log" | tr -d '\r' | tee -a "$OUT/relatorio.txt"
  grep -ao "PEN|.*" "$OUT/serial-pendrive.log" | tr -d '\r' | tail -1 | grep -q "|1$" && ok "o pendrive se reconhece como já guardando" || falha "não se reconhece guardando"
  monitor quit; sleep 2; kill $Q 2>/dev/null; wait $Q 2>/dev/null
  # conferir por fora
  L=$(losetup -fP --show "$PEN"); udevadm settle 2>/dev/null; sleep 1
  sfdisk -l "$L" | tail -5 | tee "$OUT/particoes.txt"
  P=""; for x in "$L"p*; do cryptsetup isLuks "$x" 2>/dev/null && P=$x; done
  [ -n "$P" ] && ok "partição trancada: $P" || falha "sem partição LUKS"
  mount -o ro "${L}p1" /tmp/m 2>/dev/null && { [ -f /tmp/m/live/filesystem.squashfs ] && ok "a Athena continua no pendrive" || falha "a Athena sumiu do pendrive"; umount /tmp/m; }
  printf '%s' "$SENHA_PEN" | cryptsetup open --key-file - "$P" teste-pen && {
    mount -o ro /dev/mapper/teste-pen /tmp/m
    [ "$(cat /tmp/m/persistence.conf)" = "/ union" ] && ok "persistence.conf: / union" || falha "persistence.conf errado"
    grep -q '^\$6\$' /tmp/m/.athena-senha-ao-vivo 2>/dev/null && ok "senha da conta ao vivo guardada como hash (não a senha)" || falha "sem a senha da conta"
    grep -aq "$SENHA_PEN" /tmp/m/.athena-senha-ao-vivo && falha "a senha está escrita no pendrive!" || true
    umount /tmp/m; cryptsetup close teste-pen; }
  dd if="$P" bs=4M count=64 status=none | grep -aq "union" && falha "texto legível no espaço trancado" || ok "nada legível no espaço trancado"
  losetup -d "$L"
  # 2ª partida: pelo menu do pendrive (GRUB), como no PC: pede a senha, abre e guarda
  rm -f "$MON"
  qemu-system-x86_64 -enable-kvm -cpu host -smp 4 -m "${MEM:-6144}" -machine q35 "${FW[@]}" "${USB[@]}" \
    -device virtio-vga,xres=1920,yres=1080 -display none -monitor unix:$MON,server,nowait -serial file:"$OUT/serial-pendrive-2.log" &
  Q=$!
  sleep 6; foto "20-pendrive-menu"
  sleep 34; foto "21-pendrive-destrancar"
  # errou duas vezes: a tela pede de novo (o live-boot do Debian parava numa pergunta em inglês, que só aceitava Y ou N)
  digitar "errada123"; monitor "sendkey ret"; sleep 9; foto "21b-pendrive-errada"; digitar "nao-e-esta"; monitor "sendkey ret"; sleep 9; foto "21c-pendrive-errada-de-novo"
  digitar "$SENHA_PEN"; monitor "sendkey ret"
  sleep 25; foto "22-pendrive-entrando"
  sleep 60; foto "23-pendrive-area-de-trabalho"
  monitor "sendkey meta_l-l"; sleep 4; foto "24-pendrive-bloqueio-com-senha"
  # e na tela de bloqueio: errar três vezes, apagar no meio, e a certa entra
  for i in 1 2 3; do digitar "nao$i"; monitor "sendkey ret"; sleep 5; foto "24b-bloqueio-errada-$i"; done
  digitar "pena"; monitor "sendkey esc"; sleep 1; foto "24c-bloqueio-esc"; for i in 1 2 3 4; do monitor "sendkey backspace"; done; digitar "$SENHA_PEN"; monitor "sendkey ret"; sleep 6; foto "24d-bloqueio-certa"
  monitor "system_powerdown"; sleep 40; monitor quit; sleep 2; kill $Q 2>/dev/null; wait $Q 2>/dev/null
  L=$(losetup -fP --show "$PEN"); udevadm settle 2>/dev/null; sleep 1
  P=""; for x in "$L"p*; do cryptsetup isLuks "$x" 2>/dev/null && P=$x; done
  printf '%s' "$SENHA_PEN" | cryptsetup open --key-file - "$P" teste-pen && {
    mount -o ro /dev/mapper/teste-pen /tmp/m
    ls -la /tmp/m | tee "$OUT/pendrive-raiz.txt"
    n=$(find /tmp/m -xdev -type f 2>/dev/null | wc -l)
    [ "$n" -gt 20 ] && ok "a 2ª partida guardou $n arquivos no pendrive" || falha "a 2ª partida guardou só $n arquivos"
    [ -e /tmp/m/.athena-senha-ao-vivo ] && falha "a senha da conta não foi aplicada" || ok "a senha da conta ao vivo foi aplicada (arquivo consumido)"
    s=$(find /tmp/m -xdev -path '*etc/shadow' | head -1); [ -n "$s" ] && grep -q '^athena:\$6\$' "$s" && ok "conta ao vivo com senha, guardada no pendrive" || falha "shadow da conta ao vivo não guardado"
    umount /tmp/m; cryptsetup close teste-pen; }
  losetup -d "$L"; rm -f "$PEN"
  diz "fim (pendrive): ${FALHAS:-0} falha(s)"
  exit 0
fi

# ── 1. o disco ──
rm -f "$DISCO"
if [ "$MODO" = inteiro ]; then
  truncate -s 64G "$DISCO"
else
  truncate -s 128G "$DISCO"
  sgdisk -n1:0:+260M -t1:ef00 -c1:"EFI system partition" -n2:0:+16M -t2:0c01 -c2:"Microsoft reserved partition" \
         -n3:0:-1G -t3:0700 -c3:"Basic data partition" -n4:0:0 -t4:2700 -c4:"Recovery" "$DISCO" >/dev/null
  L=$(losetup -fP --show "$DISCO"); udevadm settle 2>/dev/null; sleep 1
  mkfs.vfat -F32 -n SYSTEM "${L}p1" >/dev/null
  mkntfs -Q -L Windows "${L}p3" >/dev/null; mkntfs -Q -L Recovery "${L}p4" >/dev/null
  mkdir -p /tmp/m; mount "${L}p1" /tmp/m
  mkdir -p /tmp/m/EFI/Microsoft/Boot /tmp/m/EFI/Boot
  cp /usr/lib/grub/x86_64-efi/monolithic/grubx64.efi /tmp/m/EFI/Microsoft/Boot/bootmgfw.efi   # um programa EFI no lugar do Windows
  umount /tmp/m
  ntfs-3g "${L}p3" /tmp/m
  mkdir -p "/tmp/m/Users/Renan/Documents" /tmp/m/Windows/System32
  head -c 3G /dev/urandom > "/tmp/m/Users/Renan/Documents/fotos.bin"
  echo "arquivo importante do Windows" > "/tmp/m/Users/Renan/Documents/importante.txt"
  ( cd /tmp/m && find Users -type f -exec md5sum {} \; | sort ) > "$OUT/windows-antes.md5"
  umount /tmp/m
  sgdisk -i3 "$L" | grep "unique GUID" > "$OUT/windows-guid-antes.txt"
  losetup -d "$L"
  diz "Windows de mentira: $(cat "$OUT/windows-guid-antes.txt"), $(wc -l < "$OUT/windows-antes.md5") arquivos"
fi

# ── 2. Athena ao vivo pela ISO ──
mkdir -p /tmp/iso-$MODO && xorriso -osirrox on -indev "$ISO" -extract /live/vmlinuz /tmp/iso-$MODO/vmlinuz -extract /live/initrd.img /tmp/iso-$MODO/initrd.img >/dev/null 2>&1
cp /usr/share/OVMF/OVMF_VARS_4M.fd /tmp/vars-$MODO.fd
FW=(-drive if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.fd -drive if=pflash,format=raw,file=/tmp/vars-$MODO.fd)
if [ "$MODO" = inteiro ]; then DEV=(-drive "if=none,id=d0,format=raw,file=$DISCO,discard=unmap${FREIO_SSD:+,$FREIO_SSD}" -device nvme,drive=d0,serial=ATHENA0001)
else DEV=(-drive if=virtio,format=raw,file="$DISCO",discard=unmap); fi
MON=/tmp/mon-$MODO; SER=/tmp/ser-$MODO
monitor(){ printf '%s\n' "$1" | python3 -c 'import socket,sys,time; s=socket.socket(socket.AF_UNIX); s.connect(sys.argv[1]); s.sendall(sys.stdin.buffer.read()); time.sleep(.6)' "$MON" >/dev/null 2>&1; }
foto(){ monitor "screendump $OUT/$1.png -f png"; echo "print: $1"; }
digitar(){ # as teclas de um teclado ABNT2: ç, / e ? ficam noutro lugar no americano
  local LC_ALL=C.UTF-8 t=$1 i c
  for ((i = 0; i < ${#t}; i++)); do
    c=${t:i:1}; case "$c" in -) c=minus ;; ' ') c=spc ;; /) c=ro ;; '?') c=shift-ro ;; ç) c=semicolon ;; esac
    monitor "sendkey $c"
  done
}

rm -f "$SER" "$MON"
qemu-system-x86_64 -enable-kvm -cpu host -smp 4 -m "${MEM:-6144}" -machine q35 "${FW[@]}" \
  -kernel /tmp/iso-$MODO/vmlinuz -initrd /tmp/iso-$MODO/initrd.img \
  -append "boot=live components console=tty0 console=ttyS0,115200n8 quiet splash" \
  -cdrom "$ISO" "${DEV[@]}" \
  -device virtio-vga,xres=1920,yres=1080 -display none -device qemu-xhci -device usb-tablet -device usb-kbd \
  -monitor unix:$MON,server,nowait -chardev socket,id=s0,path=$SER,server=on,wait=off -serial chardev:s0 &
QEMU=$!
sleep 5
if [ "$MODO" = inteiro ]; then ALVO=/dev/nvme0n1; else ALVO=/dev/vda; fi
# (no disco inteiro, a "janela" do instalador morre logo depois das primeiras linhas: a instalação tem que seguir sozinha até o fim)
MOTOR="/usr/libexec/athena/athena-instalar instalar 2>&1"; [ "$MODO" = inteiro ] && MOTOR="$MOTOR | head -8"
cat > /tmp/cmds-$MODO <<X
sleep 20; export XDG_RUNTIME_DIR=/run/user/1000 WAYLAND_DISPLAY=wayland-0
echo | sudo -S -p '' /usr/libexec/athena/athena-instalar discos | tr '\t' '|'
( athena-instalador > /tmp/inst.log 2>&1 & ); sleep 12
#foto 01-ao-vivo-instalador-discos-de-verdade
pkill -f athena-instalador; true
printf '\nDISCO=$ALVO\nMODELO=Disco de teste\nMODO=$MODO\nATHENA_BYTES=60000000000\nNOME=Renan\nUSUARIO=renan\nCOMPUTADOR=athena-renan\nENTRAR_DIRETO=1\nTECLADO=br\nFUSO=America/Sao_Paulo\nSENHA_DISCO=$SENHA\nSENHA_CONTA=$SENHA_CONTA\nCODIGO=$CODIGO\nFIM\n' | sudo -S -p '' sh -c '$MOTOR' | tr '\n' ' '; echo
echo | sudo -S -p '' journalctl -t athena-instalar --no-pager | tail -20
X
python3 "$(dirname "$0")/serial.py" "$SER" "$OUT/serial-ao-vivo.log" /tmp/cmds-$MODO "$MON" "$OUT" || falha "a conversa pela serial com a Athena ao vivo parou"
sleep 2; foto "02-ao-vivo-depois-de-instalar"
if [ "$MODO" = inteiro ]; then ! grep -aq "PCT 100 FIM" "$OUT/serial-ao-vivo.log" && grep -aqE "athena-instalar[^ ]*: terminou" "$OUT/serial-ao-vivo.log" && ok "com a janela morta no meio, a instalação seguiu até o fim" || falha "a janela morreu e a instalação não terminou"
else grep -aq "PCT 100 FIM" "$OUT/serial-ao-vivo.log" && ok "instalação terminou (FIM)" || falha "instalação não terminou: $(grep -ao 'ERRO [^>]*' "$OUT/serial-ao-vivo.log" | head -1)"; fi
grep -a "DISCO|" "$OUT/serial-ao-vivo.log" | head -3 | tee -a "$OUT/relatorio.txt"
monitor "quit"; sleep 2; kill $QEMU 2>/dev/null; wait $QEMU 2>/dev/null

# ── 3. conferir o disco por fora ──
L=$(losetup -fP --show "$DISCO"); udevadm settle 2>/dev/null; sleep 1
sgdisk -p "$L" | tee "$OUT/particoes.txt" | tail -8
if [ "$MODO" = aolado ]; then
  sgdisk -i3 "$L" | grep "unique GUID" > "$OUT/windows-guid-depois.txt"
  cmp -s "$OUT/windows-guid-antes.txt" "$OUT/windows-guid-depois.txt" && ok "identificador da partição do Windows não mudou" || falha "identificador do Windows mudou"
  if ntfs-3g -o ro "${L}p3" /tmp/m; then
    ( cd /tmp/m && find Users -type f -exec md5sum {} \; | sort ) > "$OUT/windows-depois.md5"
    df -h /tmp/m | tail -1 | tee -a "$OUT/relatorio.txt"; umount /tmp/m
    cmp -s "$OUT/windows-antes.md5" "$OUT/windows-depois.md5" && ok "arquivos do Windows intactos (md5 iguais)" || falha "arquivos do Windows mudaram"
  else falha "o NTFS do Windows não abre"; fi
  mount -o ro "${L}p1" /tmp/m && { [ -f /tmp/m/EFI/Microsoft/Boot/bootmgfw.efi ] && ok "Windows continua na partição EFI" || falha "sumiu o Windows da EFI"
                                    [ -f /tmp/m/EFI/athena/refind_x64.efi ] && ok "rEFInd na partição EFI" || falha "sem rEFInd"; umount /tmp/m; }
  RAIZ=$(sgdisk -p "$L" | awk '$6=="8309"{print $1}'); RAIZ=${L}p$RAIZ
else
  mount -o ro "${L}p1" /tmp/m && { [ -f /tmp/m/EFI/athena/refind_x64.efi ] && [ -f /tmp/m/EFI/BOOT/BOOTX64.EFI ] && ok "rEFInd na partição EFI (e no caminho padrão)" || falha "sem rEFInd"; ls -R /tmp/m/EFI | head -30 > "$OUT/efi.txt"; umount /tmp/m; }
  RAIZ=${L}p3
fi
cryptsetup luksDump "$RAIZ" | grep -E "Version|Cipher|PBKDF|Keyslots|^  [0-9]: luks2" | tee "$OUT/luks.txt"
grep -q "aes-xts-plain64" "$OUT/luks.txt" && grep -q argon2id "$OUT/luks.txt" && ok "disco trancado: LUKS2, AES-XTS, Argon2id" || falha "criptografia diferente do esperado"
printf '%s' "$CODIGO" | cryptsetup open --test-passphrase --key-file - "$RAIZ" && ok "código de recuperação destranca" || falha "código de recuperação não destranca"
printf '%s' "errada-123" | cryptsetup open --test-passphrase --key-file - "$RAIZ" 2>/dev/null && falha "senha errada destrancou!" || ok "senha errada não destranca"
# nada legível sem a senha: procura no disco cru palavras que estão aos milhares dentro do sistema
for p in plasmashell "Athena OS" "Renan" "/home/renan"; do
  if dd if="$RAIZ" bs=16M count=256 status=none | grep -aq -- "$p"; then falha "achei \"$p\" no disco trancado"; else ok "\"$p\" não aparece no disco trancado (primeiros 4 GB)"; fi
done
printf '%s' "$SENHA" | cryptsetup open --key-file - "$RAIZ" teste-raiz && {
  mount -o ro /dev/mapper/teste-raiz /tmp/m
  [ -d /tmp/m/home/renan ] && ok "conta renan criada" || falha "sem a pasta da conta"
  [ -e /tmp/m/home/athena ] && falha "a conta do pendrive ficou" || ok "a conta do pendrive saiu"
  [ -e /tmp/m/etc/athena/ao-vivo ] && falha "ficou a marca de ao vivo" || ok "sem a marca de ao vivo"
  cat /tmp/m/etc/crypttab /tmp/m/etc/fstab > "$OUT/crypttab-fstab.txt"
  readlink /tmp/m/etc/localtime | tee -a "$OUT/relatorio.txt"
  grep -c "^renan:" /tmp/m/etc/shadow | grep -q 1 && ok "senha da conta gravada" || falha "sem senha da conta"
  umount /tmp/m
  if [ -n "${USO_SSD:-}" ]; then   # uso de verdade no sistema instalado: um roteiro que roda na sessão da pessoa
    mount /dev/mapper/teste-raiz /tmp/m
    [ -n "${TRAVADAS_SSD:-}" ] && { cp /tmp/extra/projeto.zip /tmp/m/home/renan/.projeto.zip; install -m 755 /tmp/extra/travadas /tmp/m/home/renan/.travadas; mkdir -p /tmp/m/home/renan/Downloads; chown "$(stat -c %u:%g /tmp/m/home/renan)" /tmp/m/home/renan/{.projeto.zip,.travadas,Downloads}; }
    install -m 755 "$(dirname "$0")/${TRAVADAS_SSD:-uso-ssd.sh}" /tmp/m/home/renan/.uso-ssd.sh; install -m 755 "$(dirname "$0")/bloco4.sh" /tmp/m/home/renan/.bloco4.sh; install -m 755 "$(dirname "$0")/celular-falso.py" /tmp/m/home/renan/.celular-falso.py; mkdir -p /tmp/m/home/renan/.config/autostart
    printf '[Desktop Entry]\nType=Application\nName=uso\nExec=/home/renan/.uso-ssd.sh\n' > /tmp/m/home/renan/.config/autostart/uso.desktop
    chown -R "$(stat -c %u:%g /tmp/m/home/renan)" /tmp/m/home/renan/.uso-ssd.sh /tmp/m/home/renan/.bloco4.sh /tmp/m/home/renan/.celular-falso.py /tmp/m/home/renan/.config; umount /tmp/m
  fi
  cryptsetup close teste-raiz; }
losetup -d "$L"

# ── 4. ligar o PC instalado (duas vezes) ──
ligar(){ # $1 = 1|2
  local v=$1
  rm -f "$MON"
  qemu-system-x86_64 -enable-kvm -cpu host -smp 4 -m "${MEM:-6144}" -machine q35 "${FW[@]}" "${DEV[@]}" \
    -device virtio-vga,xres=1920,yres=1080 -display none -device qemu-xhci -device usb-tablet -device usb-kbd \
    -monitor unix:$MON,server,nowait -serial file:"$OUT/serial-instalado-$v.log" &
  local q=$!
  sleep 4; foto "1$v-a-menu-ao-ligar"
  sleep 3; foto "1$v-b-menu-ao-ligar"
  sleep 25; foto "1$v-c-destrancar"
  if [ "$v" = 1 ]; then
    digitar "errada123"; sleep 1; foto "1$v-d-digitando"; monitor "sendkey ret"; sleep 12; foto "1$v-e-senha-errada"
    for i in 2 3 4; do digitar "errada$i"; monitor "sendkey ret"; sleep 9; done; foto "1$v-e4-quarta-errada"        # (o padrão do Debian desistia na terceira)
  fi
  digitar "$SENHA"; monitor "sendkey ret"
  sleep 20; foto "1$v-f-entrando"
  sleep 70; foto "1$v-g-area-de-trabalho"
  [ -n "${USO_SSD:-}" ] && { sleep $([ "$v" = 1 ] && echo 240 || echo 100); foto "1$v-h-depois-de-usar"; }
  # tela de bloqueio, com a senha da conta: vazia, errada e a certa digitada logo em seguida, sem esperar
  if [ "$v" = 1 ]; then monitor "sendkey meta_l-l"; sleep 6; monitor "sendkey ret"; digitar "nao"; monitor "sendkey ret"; foto "1$v-i-bloqueio-errada"; sleep 3; monitor "sendkey caps_lock"; digitar "ab"; foto "1$v-i2-bloqueio-caps"; monitor "sendkey caps_lock"; monitor "sendkey esc"; digitar "$SENHA_CONTA"; monitor "sendkey ret"; sleep 7; foto "1$v-j-bloqueio-certa"; fi
  monitor "system_powerdown"; sleep 40; monitor "quit"; sleep 2; kill $q 2>/dev/null; wait $q 2>/dev/null
}
ligar 1
[ -n "${TRAVADAS_SSD:-}" ] || ligar 2
# depois das duas partidas: o registro do sistema guardou as duas (o que foi gravado no disco ficou)
L=$(losetup -fP --show "$DISCO"); udevadm settle 2>/dev/null; sleep 1
printf '%s' "$SENHA" | cryptsetup open --key-file - "$RAIZ" teste-raiz && {
  mount -o ro /dev/mapper/teste-raiz /tmp/m
  journalctl -D /tmp/m/var/log/journal --list-boots --no-pager 2>/dev/null | tee "$OUT/partidas.txt"
  n=$(grep -c . "$OUT/partidas.txt" 2>/dev/null); n=$((n > 0 ? n - 1 : 0))
  [ "$n" -ge "$([ -n "${TRAVADAS_SSD:-}" ] && echo 1 || echo 2)" ] && ok "o sistema instalado ligou $n vezes e guardou tudo entre elas" || falha "partidas guardadas: $n"
  journalctl -D /tmp/m/var/log/journal --no-pager -b -1 2>/dev/null | grep -aiE "plasmashell|kwin_wayland" | head -3 | tee -a "$OUT/relatorio.txt"
  if [ -n "${USO_SSD:-}" ]; then
    cat /tmp/m/home/renan/uso-ssd.txt | tee -a "$OUT/relatorio.txt"; tail -5 /tmp/m/home/renan/uso-ssd-flatpak.txt >> "$OUT/relatorio.txt"
    FALHAS=$((${FALHAS:-0} + $(grep -c ^FALHA /tmp/m/home/renan/uso-ssd.txt))); [ "$(grep -c "^OK\|^FALHA" /tmp/m/home/renan/uso-ssd.txt)" = "${ESPERO_SSD:-58}" ] || falha "o roteiro no SSD não foi até o fim"
  fi
  umount /tmp/m; cryptsetup close teste-raiz; }
losetup -d "$L"
diz "fim ($MODO): ${FALHAS:-0} falha(s)"
