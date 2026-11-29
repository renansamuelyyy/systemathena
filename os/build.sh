#!/usr/bin/env bash
# Monta a ISO. Roda dentro de um Debian 13 (trixie) como root (o GitHub Actions faz isso sozinho).
# Dois sistemas saem do mesmo código (VARIANTE):
#   system → Athena System: a Athena clássica em tela cheia (sem a área de trabalho nova) — athena-system.iso
#   os     → Athena OS: a área de trabalho nova (barra, menu, central, widgets) com a Athena dentro — athena-os.iso
set -euo pipefail
VARIANTE="${VARIANTE:-os}"
case "$VARIANTE" in
  system) NOME="Athena System"; ARQ="athena-system"; VOL="ATHENA_SYSTEM" ;;
  os)     NOME="Athena OS";     ARQ="athena-os";     VOL="ATHENA_OS" ;;
  *) echo "VARIANTE inválida: $VARIANTE (system ou os)"; exit 1 ;;
esac
echo "=== montando $NOME ($ARQ.iso) ==="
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
  --iso-volume "$VOL" --iso-application "$NOME" --iso-publisher "Renan S. P" \
  --image-name "$ARQ" \
  --bootappend-live "boot=live components persistence persistence-media=removable-usb quiet splash loglevel=3 rd.udev.log_level=3 vt.global_cursor_default=0 username=athena hostname=athena-os locales=pt_BR.UTF-8 keyboard-layouts=br timezone=America/Sao_Paulo"

# programas
grep -v '^\s*#' "$AQUI/os/pacotes.list" | tr ' ' '\n' | sed '/^\s*$/d' > config/package-lists/athena.list.chroot
echo "live-boot live-config live-config-systemd" | tr ' ' '\n' >> config/package-lists/athena.list.chroot

# fontes de reserva (sem internet a Athena continua com as letras certas): Rajdhani e Share Tech Mono, licença OFL
FON="$AQUI/athena/web/fontes"; mkdir -p "$FON"; GF="https://raw.githubusercontent.com/google/fonts/main/ofl"
baixa() {   # curl ou, sem ele, o Python
  if command -v curl >/dev/null; then curl -fsSL --retry 3 -o "$2" "$1"
  else python3 -c 'import sys,urllib.request;open(sys.argv[2],"wb").write(urllib.request.urlopen(sys.argv[1],timeout=60).read())' "$1" "$2"; fi
}
baixa_fonte() { baixa "$GF/$1/$2" "$FON/$2" || { echo "aviso: fonte $2 não baixou"; rm -f "$FON/$2"; }; }
for p in Regular Medium SemiBold Bold; do baixa_fonte rajdhani "Rajdhani-$p.ttf"; done
baixa_fonte sharetechmono ShareTechMono-Regular.ttf
baixa "$GF/rajdhani/OFL.txt" "$FON/OFL-Rajdhani.txt" || true
{ for par in Regular:400 Medium:500 SemiBold:600 Bold:700; do n="${par%%:*}"; w="${par##*:}"
    [ -f "$FON/Rajdhani-$n.ttf" ] && echo "@font-face { font-family: 'Rajdhani'; font-style: normal; font-weight: $w; font-display: swap; src: url(/static/fontes/Rajdhani-$n.ttf) format('truetype'); }"
  done
  [ -f "$FON/ShareTechMono-Regular.ttf" ] && echo "@font-face { font-family: 'Share Tech Mono'; font-style: normal; font-weight: 400; font-display: swap; src: url(/static/fontes/ShareTechMono-Regular.ttf) format('truetype'); }"
  true
} > "$FON/fontes.css"
ls -l "$FON"

# arquivos do sistema + Athena (sem .env e sem memória: essas vêm do Senhor, nunca do GitHub)
mkdir -p config/includes.chroot/usr/share/athena config/includes.chroot/usr/share/athena-os
cp -a "$AQUI/os/raiz/." config/includes.chroot/
cp -a "$AQUI/athena/." config/includes.chroot/usr/share/athena/
cp -a "$AQUI/os/calamares" config/includes.chroot/usr/share/athena-os/
rm -rf config/includes.chroot/usr/share/athena/{.env,dados,.venv}
find config/includes.chroot -name '__pycache__' -prune -exec rm -rf {} +
if find config/includes.chroot -name '.env' | grep -q .; then echo "ERRO: .env no sistema"; exit 1; fi
chmod 440 config/includes.chroot/etc/sudoers.d/athena-ao-vivo config/includes.chroot/etc/sudoers.d/athena-apps config/includes.chroot/etc/sudoers.d/athena-pacotes
# ferramentas do Linux (instaladas uma a uma pelo gancho 0150, sem derrubar a montagem se faltar alguma)
grep -v '^\s*#' "$AQUI/os/pacotes-extras.list" | tr ' ' '\n' | sed '/^\s*$/d' > config/includes.chroot/usr/share/athena-os/pacotes-extras.list
# qual dos dois sistemas é este (fica fora da raiz/: as atualizações nunca trocam um pelo outro)
echo "$VARIANTE" > config/includes.chroot/etc/athena-variante
if [ "$VARIANTE" = system ]; then
  sed -i 's/Athena OS/Athena System/g' config/includes.chroot/etc/default/grub.d/athena.cfg \
    config/includes.chroot/usr/share/athena-os/calamares/branding/athena/branding.desc
fi
# versão (Configurações → Geral; o botão Atualizar compara com a última do GitHub)
echo "${VERSAO:-dev}" > config/includes.chroot/usr/share/athena-os/versao

# Firefox: a extensão da Athena (painel "lendo esta página" + tema escuro)
mkdir -p config/includes.chroot/usr/share/athena-os/firefox
( cd "$AQUI/os/firefox/extensao" && rm -f /tmp/athena.xpi && python3 -c "import zipfile,os;z=zipfile.ZipFile('/tmp/athena.xpi','w',zipfile.ZIP_DEFLATED);[z.write(f) for f in sorted(os.listdir('.'))];z.close()" )
cp /tmp/athena.xpi config/includes.chroot/usr/share/athena-os/firefox/athena.xpi

# ganchos
cp "$AQUI"/os/ganchos/*.hook.chroot config/hooks/live/

# ---------------------------------------------------------------- pacote de atualização (para quem já instalou no SSD)
# o athena-atualizar (root) baixa este pacote do GitHub, confere o sha256 e copia: athena/ → /usr/share/athena e raiz/ → /
PAC="$OBRA/pacote"; rm -rf "$PAC"; mkdir -p "$PAC"
cp -a "$AQUI/athena" "$PAC/athena"; rm -rf "$PAC/athena"/{.env,dados,.venv}
cp -a "$AQUI/os/raiz" "$PAC/raiz"
cp /tmp/athena.xpi "$PAC/athena.xpi"
grep -v '^\s*#' "$AQUI/os/pacotes.list" | tr ' ' '\n' | sed '/^\s*$/d' > "$PAC/pacotes.list"
grep -v '^\s*#' "$AQUI/os/pacotes-extras.list" | tr ' ' '\n' | sed '/^\s*$/d' > "$PAC/pacotes-extras.list"
echo "${VERSAO:-dev}" > "$PAC/versao"
find "$PAC" -name '__pycache__' -prune -exec rm -rf {} +
if find "$PAC" -name '.env' | grep -q .; then echo "ERRO: .env no pacote"; exit 1; fi
tar -czf "$AQUI/athena-atualizacao.tar.gz" -C "$PAC" .
sha256sum "$AQUI/athena-atualizacao.tar.gz" | sed 's#  .*/#  #' > "$AQUI/athena-atualizacao.tar.gz.sha256"
ls -lh "$AQUI/athena-atualizacao.tar.gz"

lb build 2>&1 | tee "$AQUI/build.log"
ISO="$(ls -1 "$OBRA"/*.iso | head -1)"

# ---------------------------------------------------------------- menu de boot do pendrive com a cara da Athena
# (troca os nomes "Live system"/"Debian" e o fundo, e encurta a espera; o resto do .iso fica idêntico)
FIX="$OBRA/fix"; rm -rf "$FIX"; mkdir -p "$FIX"
echo "--- arquivos de boot no .iso ---"
xorriso -indev "$ISO" -find /boot/grub /isolinux -maxdepth 1 -type f 2>/dev/null | grep -E "\.(cfg|png)'?$" || true
command -v xorriso >/dev/null || { echo "AVISO: sem xorriso, menu de boot padrão"; }
MAPAS=()
for DIR in /boot/grub /isolinux; do
  if xorriso -osirrox on -indev "$ISO" -extract "$DIR" "$FIX$DIR" >/dev/null 2>&1; then
    chmod -R u+w "$FIX$DIR"
    for f in "$FIX$DIR"/*.cfg; do
      [ -f "$f" ] || continue
      sed -i -E "s/Live system \(([a-z0-9]+)\)/$NOME/g; s/Live system/$NOME/g; s/Debian GNU\/Linux/$NOME/g; s/Debian Live/$NOME/g" "$f"
      sed -i -E 's/^(\s*set timeout=)[0-9]+/\13/; s/^(\s*timeout )[0-9]+/\130/' "$f"
    done
    [ -f "$FIX$DIR/splash.png" ] && { case "$DIR" in /isolinux) cp "$AQUI/os/boot/splash-isolinux.png" "$FIX$DIR/splash.png";; *) cp "$AQUI/os/boot/splash-grub.png" "$FIX$DIR/splash.png";; esac; }
    grep -h -E "menuentry|label|menu label|timeout" "$FIX$DIR"/*.cfg 2>/dev/null | head -20 || true
    MAPAS+=( -map "$FIX$DIR" "$DIR" )
  fi
done
if [ "${#MAPAS[@]}" -gt 0 ]; then
  xorriso -indev "$ISO" -outdev "$OBRA/$ARQ-fix.iso" -boot_image any replay "${MAPAS[@]}" -commit >/dev/null 2>&1 \
    && mv -f "$OBRA/$ARQ-fix.iso" "$ISO" && echo "menu de boot: $NOME" \
    || echo "AVISO: não consegui trocar o menu de boot (o .iso segue com o menu padrão)"
fi
mv "$ISO" "$AQUI/$ARQ.iso"
ls -lh "$AQUI/$ARQ.iso"
( cd "$AQUI" && sha256sum "$ARQ.iso" | tee "$ARQ.iso.sha256" )
