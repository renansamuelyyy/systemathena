#!/bin/bash
# confere num Debian limpo o cofre dos logins dos apps: abre sozinho, guarda pelas duas portas e continua depois de reiniciar o serviço
export DEBIAN_FRONTEND=noninteractive; A=$(cd "$(dirname "$0")" && pwd)
apt-get update -q >/dev/null; apt-get install -y -q --no-install-recommends dbus dbus-user-session systemd libsecret-tools libqca-qt6-plugins kwalletmanager >/dev/null 2>&1; dpkg -S kwalletd6 | head; dpkg -l | grep -iE "wallet|qca" | cut -c1-70
install -D -m 755 "$A/athena-carteira" /usr/libexec/athena/athena-carteira; install -D -m 644 -t /usr/share/athena/carteira "$A"/kdewallet.*; cp "$A/../../tema/etc-xdg/kwalletrc" /etc/xdg/
ls /usr/share/dbus-1/services | grep -iE "wallet|secret"; for n in org.kde.kwalletd5 org.kde.kwalletd6 org.freedesktop.secrets; do printf '[D-BUS Service]\nName=%s\nExec=/usr/libexec/athena/athena-carteira\n' $n > /usr/share/dbus-1/services/$n.service; done
useradd -m p; cat > /tmp/t.sh <<'T'
export QT_QPA_PLATFORM=offscreen; dbus-update-activation-environment QT_QPA_PLATFORM; K="busctl --user call org.kde.kwalletd6 /modules/kwalletd6 org.kde.KWallet"; export DBUS_SESSION_BUS_ADDRESS
printf segredo | timeout 20 secret-tool store --label=T app x; echo "porta nova, guardar=$?"
H=$(timeout 20 $K open sxs kdewallet 0 t | cut -d' ' -f2); echo "aberto: $H"; $K createFolder iss $H F t; $K writePassword issss $H F k outro t; sleep 8; pkill kwalletd6; sleep 2
timeout 20 secret-tool lookup app x; echo " <- porta nova depois de reiniciar"; H=$(timeout 20 $K open sxs kdewallet 0 t | cut -d' ' -f2); $K readPassword isss $H F k t; ls -la ~/.local/share/kwalletd
T
apt-get install -y -q procps >/dev/null 2>&1; mkdir -p /run/user/1000; chown p /run/user/1000; su p -c "XDG_RUNTIME_DIR=/run/user/1000 dbus-run-session -- bash /tmp/t.sh"
