#!/bin/bash
# ISO da Athena OS (pendrive que dá partida no PC). Roda dentro do contêiner debian:trixie, como root, depois do
# vm/montar.sh com ISO=1 (que deixa a raiz do sistema pronta em $SAIDA/raiz).
#
# O que esta ISO é: o sistema "ao vivo" no pendrive (tudo na memória; ao desligar, nada fica gravado).
# Ainda não tem: instalador no SSD, disco criptografado e pendrive com persistência (próximas etapas).
set -euo pipefail
AQUI=$(cd "$(dirname "$0")/.." && pwd)
SAIDA=${SAIDA:-/w/.vm}
R="$SAIDA/raiz"
ISO_DIR="$SAIDA/iso"
NOME=${NOME:-AthenaOS}
VERSAO=${VERSAO:-1.0}
t0=$(date +%s); marca(){ echo "TEMPO $1 $(( $(date +%s) - t0 ))s"; }
[ -d "$R/usr" ] || { echo "raiz não encontrada em $R (rode o vm/montar.sh com ISO=1 antes)"; exit 1; }

# ── 1. tirar tudo o que era só da máquina de teste ──
rm -f "$R/etc/systemd/system/getty@tty1.service.d/teste.conf" \
      "$R/etc/systemd/system/serial-getty@ttyS0.service" \
      "$R/etc/udev/rules.d/99-athena-teste.rules" \
      "$R/etc/systemd/system/athena-diagnostico.service" \
      "$R/etc/systemd/system/multi-user.target.wants/athena-diagnostico.service" \
      "$R/usr/local/bin/athena-medir" "$R/etc/athena-foco" \
      "$R/home/athena/.config/autostart/athena-medir.desktop" \
      "$R/home/athena/.config/environment.d/athena-teste.conf"
rm -rf "$R/usr/share/athena/teste-windows" "$R/usr/local/share/athena-amostras"
for f in "$R"/usr/share/applications/*componentes*.desktop "$R"/usr/bin/athena-teste-componentes; do [ -e "$f" ] && rm -f "$f"; done
grep -rl "ttyS0" "$R/etc/systemd" 2>/dev/null && { echo "ainda há algo de teste usando a serial"; exit 1; } || true

sed -i "s/^PRETTY_NAME=.*/PRETTY_NAME=\"Athena OS $VERSAO\"/" "$R/usr/lib/os-release"

# ── 2. sessão ao vivo: entra direto na Athena (sem senha; quem quiser põe uma depois) ──
# Sem senha: o desbloqueio da tela e o "sudo" aceitam só Enter (o PAM do Debian permite senha vazia).
# Nenhuma senha fica escrita na ISO.
chroot "$R" passwd -d athena >/dev/null
# a tela de bloqueio sabe que é a Athena ao vivo: mostra "aperte Enter" e aceita entrar sem senha
mkdir -p "$R/etc/athena"; echo "Athena ao vivo (pendrive)" > "$R/etc/athena/ao-vivo"
# ao vivo, quem está sentado no PC instala sem senha (a conta ao vivo não tem senha)
mkdir -p "$R/etc/polkit-1/rules.d"
install -m 644 "$AQUI/iso/ao-vivo.rules" "$R/etc/polkit-1/rules.d/49-athena-ao-vivo.rules"
# ao vivo a conta não tem senha: a tela não bloqueia sozinha (por tempo parado nem ao acordar). Se bloquear (Meta+L),
# a tela de bloqueio entra com Enter (LockScreen.qml confere /etc/athena/ao-vivo)
mkdir -p "$R/home/athena/.config"
printf '[Daemon]\nAutolock=false\nLockOnResume=false\n' > "$R/home/athena/.config/kscreenlockerrc"
chroot "$R" chown -R athena:athena /home/athena/.config
mkdir -p "$R/etc/systemd/system/getty@tty1.service.d"
cat > "$R/etc/systemd/system/getty@tty1.service.d/athena-ao-vivo.conf" <<'X'
[Service]
ExecStart=
ExecStart=-/sbin/agetty --autologin athena --noclear %I $TERM
X
cat > "$R/home/athena/.bash_profile" <<'X'
[ -f ~/.bashrc ] && . ~/.bashrc
# Athena ao vivo: no primeiro terminal (tty1) a área de trabalho abre sozinha
if [ "$(tty)" = /dev/tty1 ] && [ -z "${WAYLAND_DISPLAY:-}" ]; then
  exec startplasma-wayland > /dev/null 2>&1
fi
X
chroot "$R" chown athena:athena /home/athena/.bash_profile
# disco do sistema ao vivo: a raiz é montada pelo live-boot (não há /dev/vda)
printf '# a raiz da Athena ao vivo é montada pelo live-boot\n' > "$R/etc/fstab"
marca limpeza

# ── 3. o que um PC de verdade precisa e a máquina virtual não: partida pelo pendrive (live-boot),
#       firmware de placas de vídeo, Wi-Fi, som e rede, microcódigo do processador e Vulkan ──
RESOLV_ORIG=$(readlink "$R/etc/resolv.conf" || true)
rm -f "$R/etc/resolv.conf"; cp /etc/resolv.conf "$R/etc/resolv.conf"
for d in proc sys dev; do mount --bind "/$d" "$R/$d"; done
trap 'for d in dev sys proc; do umount -l "$R/$d" 2>/dev/null || true; done' EXIT
chroot "$R" apt-get update -q
# o rEFInd (menu da partida) é gravado no disco pelo instalador, não no pendrive
echo "refind refind/install_to_esp boolean false" | chroot "$R" debconf-set-selections
PC_REAL="live-boot live-boot-initramfs-tools
  firmware-linux-free firmware-misc-nonfree firmware-amd-graphics firmware-realtek firmware-iwlwifi
  firmware-atheros firmware-brcm80211 firmware-intel-sound firmware-sof-signed firmware-mediatek
  firmware-intel-graphics firmware-intel-misc firmware-cirrus firmware-ath9k-htc firmware-carl9170 firmware-zd1211 firmware-libertas firmware-ti-connectivity
  amd64-microcode intel-microcode mesa-vulkan-drivers mesa-va-drivers intel-media-va-driver i965-va-driver
  cryptsetup cryptsetup-initramfs refind efibootmgr gdisk dosfstools ntfs-3g squashfs-tools parted plymouth plymouth-label"
INSTALAR=""
for p in $PC_REAL; do
  if chroot "$R" apt-cache show "$p" >/dev/null 2>&1; then INSTALAR="$INSTALAR $p"; else echo "AVISO: pacote ausente no Debian: $p"; fi
done
chroot "$R" env DEBIAN_FRONTEND=noninteractive apt-get install -y -q --no-install-recommends $INSTALAR
# rEFInd: o programa do menu vem da versão do Debian 12 (0.13). A 0.14.2 do Debian 13 tem um defeito conhecido:
# ignora o "showtools" e mostra botões repetidos e o de informações embaixo do menu. Os ícones e o resto vêm da 0.14.
echo "deb http://deb.debian.org/debian bookworm main" > "$R/etc/apt/sources.list.d/athena-refind-antigo.list"
chroot "$R" apt-get update -q >/dev/null
rm -rf "$R/tmp/refind-antigo"; mkdir -p "$R/tmp/refind-antigo"
if chroot "$R" sh -c 'cd /tmp/refind-antigo && apt-get download -q refind/bookworm' && ls "$R"/tmp/refind-antigo/refind_*.deb >/dev/null 2>&1; then
  dpkg-deb -x "$R"/tmp/refind-antigo/refind_*.deb "$R/tmp/refind-antigo/x"
  mkdir -p "$R/usr/share/athena/partida/refind"
  cp "$R/tmp/refind-antigo/x/usr/share/refind/refind/refind_x64.efi" "$R/usr/share/athena/partida/refind/"
  cp -r "$R/tmp/refind-antigo/x/usr/share/refind/refind/drivers_x64" "$R/usr/share/athena/partida/refind/"
  echo "rEFInd do menu: $(basename "$R"/tmp/refind-antigo/refind_*.deb)"
else
  echo "AVISO: não baixei o rEFInd do Debian 12; o menu usa o 0.14.2 (com os botões extras)"
fi
rm -rf "$R/tmp/refind-antigo" "$R/etc/apt/sources.list.d/athena-refind-antigo.list"
chroot "$R" apt-get update -q >/dev/null
# partida com o tema da Athena (destrancar o disco); a fonte Inter vai junto para dentro do initramfs
mkdir -p "$R/etc/initramfs-tools/hooks"
cat > "$R/etc/initramfs-tools/hooks/athena-fontes" <<'X'
#!/bin/sh
PREREQ="plymouth"
prereqs() { echo "$PREREQ"; }
case "$1" in prereqs) prereqs; exit 0 ;; esac
. /usr/share/initramfs-tools/hook-functions
for f in Inter-Regular Inter-Medium Inter-SemiBold; do
  [ -f "/usr/share/fonts/opentype/inter/$f.otf" ] && copy_file font "/usr/share/fonts/opentype/inter/$f.otf"
done
exit 0
X
chmod 755 "$R/etc/initramfs-tools/hooks/athena-fontes"
# e o teclado: sem isto a tela de destrancar usa o americano, e uma senha com ç, /, ? ou acento não destranca
printf 'XKBMODEL="pc105"\nXKBLAYOUT="br"\nXKBVARIANT=""\nXKBOPTIONS=""\nBACKSPACE="guess"\n' > "$R/etc/default/keyboard"
install -m 755 "$AQUI/iso/athena-teclado" "$R/etc/initramfs-tools/hooks/athena-teclado"
# no pendrive, a tela de destrancar fala do pendrive (o que foi guardado nele)
if [ -f "$R/usr/share/plymouth/themes/athena/athena.script.modelo" ]; then
  sed -e "s|@TRANCADO@|Pendrive trancado · o que você guardou|" -e "s|@DICA@|Digite a senha do pendrive para ligar a Athena|" \
      -e "s|@RODAPE@|Para ligar sem guardar nada, reinicie e escolha “Athena OS (sem guardar)” no menu do pendrive|" \
      "$R/usr/share/plymouth/themes/athena/athena.script.modelo" > "$R/usr/share/plymouth/themes/athena/athena.script"
fi
# guardar no pendrive: a senha da conta ao vivo escolhida no "Guardar no pendrive" vale a partir da primeira partida que guarda
cat > "$R/usr/libexec/athena/athena-senha-ao-vivo" <<'X'
#!/bin/sh
for f in /run/live/persistence/*/.athena-senha-ao-vivo /.athena-senha-ao-vivo; do
  [ -s "$f" ] || continue
  h=$(head -1 "$f")
  case "$h" in '$6$'*) usermod -p "$h" athena && : > /etc/athena/ao-vivo-com-senha ;; esac
  rm -f "$f"
done
exit 0
X
chmod 755 "$R/usr/libexec/athena/athena-senha-ao-vivo"
cat > "$R/etc/systemd/system/athena-senha-ao-vivo.service" <<'X'
[Unit]
Description=Athena ao vivo: senha da conta escolhida ao guardar no pendrive
After=local-fs.target
Before=getty@tty1.service systemd-user-sessions.service
[Service]
Type=oneshot
ExecStart=/usr/libexec/athena/athena-senha-ao-vivo
[Install]
WantedBy=multi-user.target
X
chroot "$R" systemctl enable athena-senha-ao-vivo.service >/dev/null 2>&1
# senha errada na persistência: o live-boot do Debian parava numa pergunta em inglês ("Retry? [Y/n]") que a tela não mostrava, e só
# aceitava Y ou N. A senha certa, digitada ali, não fazia nada (e um "n" no meio dela ligava sem o que estava guardado). Agora pede de novo.
python3 "$AQUI/iso/athena-senha-de-novo.py" "$R" || exit 1
[ -d "$R/usr/share/plymouth/themes/athena" ] && chroot "$R" plymouth-set-default-theme athena
chroot "$R" update-initramfs -u -k all
# Loja: os pacotes de base que o Firefox e o Discord usam (o "runtime" do Freedesktop e as peças de vídeo) já vêm na ISO.
# São ~650 MB cada: baixados na hora, não cabem na memória de um PC de 4 GB, e a Loja parava com "espaço insuficiente".
# Com eles aqui, a Loja baixa só o app. A linguagem fica em português e inglês.
chroot "$R" flatpak config --system --set languages "pt;en" || true
BASES=$(for a in org.mozilla.firefox com.discordapp.Discord com.spotify.Client; do chroot "$R" flatpak remote-info --system --show-runtime flathub "$a" 2>/dev/null; done | sort -u)
echo "ATHENA_BASES $(echo $BASES)"
[ -n "$BASES" ] || { echo "não achei os pacotes de base da Loja"; exit 1; }
for b in $BASES; do chroot "$R" flatpak install --system -y --noninteractive flathub "runtime/$b" 2>&1 | tail -4; done
chroot "$R" flatpak list --system --runtime --columns=ref,size | sed 's/^/ATHENA_BASE /'
[ "$(chroot "$R" flatpak list --system --runtime --columns=ref | grep -c 'Platform/')" -ge "$(wc -w <<<"$BASES")" ] || { echo "faltou pacote de base da Loja"; exit 1; }
# a Loja exigia 500 MB livres sobrando; ao vivo, na memória, 80 MB bastam
C="$R/var/lib/flatpak/repo/config"; if grep -q '^min-free-space-size=' "$C"; then sed -i 's/^min-free-space-size=.*/min-free-space-size=80MB/' "$C"; else sed -i '/^\[core\]/a min-free-space-size=80MB' "$C"; fi
grep -A8 '^\[core\]' "$R/var/lib/flatpak/repo/config"
marca bases-da-loja
# Loja: o catálogo final, agora com os apps do Debian (nomes, ícones de 64) e a lista do que é de fábrica
chroot "$R" flatpak update --appstream -y 2>&1 | tail -3 || true      # aqui já há /proc: na montagem do sistema este comando falha calado
ls -L "$R/var/lib/flatpak/appstream/flathub/x86_64/active/" 2>&1 | head -5 || true
chroot "$R" env LC_ALL=C.UTF-8 appstreamcli refresh-cache --force >/dev/null 2>&1 || echo "AVISO: appstreamcli refresh-cache falhou"
{ ls "$R/var/lib/swcatalog/yaml"; for i in "$R"/var/lib/swcatalog/icons/*/*; do echo "$i $(ls "$i" | wc -l)"; done; } 2>&1 | cut -c1-160 || true
"$AQUI/loja/catalogo.sh" "$R"
[ "$(stat -c %s "$R/usr/share/athena/loja/catalogo.db" 2>/dev/null || echo 0)" -gt 5000000 ] || { echo "o catálogo da Loja não foi feito"; exit 1; }
find "$R/var/lib/swcatalog/icons" -type d -name 48x48 -prune -exec rm -r {} + 2>/dev/null || true
marca catalogo-da-loja
echo "ATUALIZACOES_PENDENTES $(chroot "$R" apt-get -s dist-upgrade 2>/dev/null | grep -c ^Inst)"
chroot "$R" apt-get clean
rm -rf "$R"/var/lib/apt/lists/*
for d in dev sys proc; do umount -l "$R/$d"; done
trap - EXIT
rm -f "$R/etc/resolv.conf"
[ -n "$RESOLV_ORIG" ] && ln -sf "$RESOLV_ORIG" "$R/etc/resolv.conf"
marca pc-real

# ── 4. limpeza final (nada de registro, histórico ou chave de máquina dentro da ISO) ──
rm -rf "$R"/var/log/*.log "$R"/var/log/apt/* "$R"/var/cache/debconf/*-old "$R"/tmp/* "$R"/var/tmp/* "$R"/root/.bash_history
: > "$R/etc/machine-id"; rm -f "$R/var/lib/dbus/machine-id"
find "$R" -name ".env" | grep . && { echo "arquivo .env dentro da ISO"; exit 1; } || true
echo "TAMANHO_RAIZ_ISO $(du -sh --apparent-size "$R" | cut -f1)"

# ── 5. sistema comprimido (squashfs) + núcleo e initrd ──
rm -rf "$ISO_DIR"; mkdir -p "$ISO_DIR/live" "$ISO_DIR/boot/grub"
cp "$R"/boot/vmlinuz-* "$ISO_DIR/live/vmlinuz"
cp "$R"/boot/initrd.img-* "$ISO_DIR/live/initrd.img"
# zstd nível 19: menor que o padrão e descompacta rápido (o sistema abre depressa do pendrive)
# o que veio com a Athena não pode ser desinstalado pelo menu de apps (o que a pessoa instalar depois, pode)
chroot "$R" dpkg-query -W -f '${Package}\n' | sort -u > "$R/usr/share/athena/pacotes-da-athena.txt"
ls "$R/usr/share/applications" | grep '\.desktop$' > "$R/usr/share/athena/apps-da-athena.txt"
mksquashfs "$R" "$ISO_DIR/live/filesystem.squashfs" -comp zstd -Xcompression-level 19 -b 1M -noappend -no-progress \
  -e boot/vmlinuz-* -e boot/initrd.img-*
echo "TAMANHO_SQUASHFS $(du -h "$ISO_DIR/live/filesystem.squashfs" | cut -f1)"
marca squashfs

# ── 6. partida (BIOS antigo e UEFI) pelo GRUB ──
# linha do núcleo com as proteções da Athena (as mesmas do sistema instalado)
SEG="init_on_free=1 page_alloc.shuffle=1 randomize_kstack_offset=on slab_nomerge transparent_hugepage=madvise"
cat > "$ISO_DIR/boot/grub/grub.cfg" <<X
set default=0
set timeout=5
insmod all_video
insmod gfxterm
terminal_output gfxterm
set menu_color_normal=white/black
set menu_color_highlight=black/light-gray

menuentry "Athena OS $VERSAO" {
  linux /live/vmlinuz boot=live persistence persistence-encryption=luks persistence-media=removable-usb overlay-size=85% quiet splash $SEG
  initrd /live/initrd.img
}
menuentry "Athena OS $VERSAO (sem guardar)" {
  linux /live/vmlinuz boot=live overlay-size=85% quiet splash $SEG
  initrd /live/initrd.img
}
menuentry "Athena OS $VERSAO (tudo na memória: pode tirar o pendrive depois de abrir)" {
  linux /live/vmlinuz boot=live toram quiet splash $SEG
  initrd /live/initrd.img
}
menuentry "Athena OS $VERSAO (modo seguro de vídeo)" {
  linux /live/vmlinuz boot=live nomodeset $SEG
  initrd /live/initrd.img
}
X
printf 'Athena OS %s (base Debian 13)\n' "$VERSAO" > "$ISO_DIR/ATHENA"
grub-mkrescue -o "$SAIDA/$NOME.iso" "$ISO_DIR" -- -volid "ATHENA_OS" 2>&1 | tail -5
marca iso
TAM=$(stat -c %s "$SAIDA/$NOME.iso")
echo "TAMANHO_ISO $TAM bytes ($(numfmt --to=iec "$TAM"))"
[ "$TAM" -le $((5 * 1000 * 1000 * 1000)) ] || { echo "ISO passou de 5 GB"; exit 1; }
( cd "$SAIDA" && sha256sum "$NOME.iso" > "$NOME.iso.sha256" && cat "$NOME.iso.sha256" )
rm -rf "$R" "$ISO_DIR"
