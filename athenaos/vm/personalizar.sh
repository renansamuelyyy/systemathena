#!/bin/bash
# Ajustes do sistema montado ($1 = raiz). O que é SOMENTE TESTE está marcado.
set -euo pipefail
R=$1
S=$(cd "$(dirname "$0")/../sistema" && pwd)

echo athena > "$R/etc/hostname"
printf '127.0.0.1 localhost\n127.0.1.1 athena\n' > "$R/etc/hosts"
echo '/dev/vda / ext4 defaults,noatime 0 1' > "$R/etc/fstab"

# idioma e fuso
echo 'pt_BR.UTF-8 UTF-8' > "$R/etc/locale.gen"
chroot "$R" locale-gen
echo 'LANG=pt_BR.UTF-8' > "$R/etc/default/locale"
ln -sf /usr/share/zoneinfo/America/Sao_Paulo "$R/etc/localtime"
echo America/Sao_Paulo > "$R/etc/timezone"

# usuário
chroot "$R" useradd -m -s /bin/bash -G sudo,video,render,input,audio athena
echo 'athena:athena' | chroot "$R" chpasswd
H=$R/home/athena

# SOMENTE TESTE: entrar sozinho no tty1 e abrir o Plasma (o sistema real pede senha)
mkdir -p "$R/etc/systemd/system/getty@tty1.service.d"
cat > "$R/etc/systemd/system/getty@tty1.service.d/teste.conf" <<'X'
[Service]
ExecStart=
ExecStart=-/sbin/agetty --autologin athena --noclear %I $TERM
X
cat >> "$H/.bash_profile" <<'X'
if [ "$(tty)" = /dev/tty1 ]; then exec startplasma-wayland > "$HOME/.plasma.log" 2>&1; fi
X

# SOMENTE TESTE: a porta serial leva os resultados para fora da máquina virtual
ln -sf /dev/null "$R/etc/systemd/system/serial-getty@ttyS0.service"
echo 'KERNEL=="ttyS0", MODE="0666"' > "$R/etc/udev/rules.d/99-athena-teste.rules"

# medição
install -m 755 "$S/athena-medir" "$R/usr/local/bin/athena-medir"
mkdir -p "$H/.config/autostart" "$H/.config/environment.d"
cp "$S/athena-medir.desktop" "$H/.config/autostart/"
# o KWin escreve no registro quando uma janela aparece (só para medir)
echo 'QT_LOGGING_RULES=kwin_scripting.debug=true' > "$H/.config/environment.d/athena-teste.conf"

# teclado ABNT2
cat > "$H/.config/kxkbrc" <<'X'
[Layout]
LayoutList=br
Use=true
X

chroot "$R" chown -R athena:athena /home/athena
chroot "$R" apt-get clean
rm -rf "$R"/var/lib/apt/lists/*
