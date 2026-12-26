#!/bin/bash
# Janelas do sistema da Athena no lugar das do KDE ($1 = raiz do sistema). As peças do KDE saem do lugar com dpkg-divert,
# assim uma atualização do Debian não as traz de volta. CAMADA=1 (SOMENTE TESTE): escreve por cima, sem o dpkg.
set -euo pipefail
R=$1; S=$(cd "$(dirname "$0")/../sistema" && pwd); L=/usr/lib/x86_64-linux-gnu/libexec; G=/usr/share/athena/inicio-desligado
tirar(){ # desvia um arquivo do KDE
  if [ -n "${CAMADA:-}" ]; then mkdir -p "$R$(dirname "$1")"; [ -e "$R$1" ] || mknod "$R$1" c 0 0; return; fi
  [ -e "$R$1" ] || { echo "AVISO: $1 não existe (nada a desviar)"; return; }
  mkdir -p "$R$G"; chroot "$R" dpkg-divert --quiet --local --rename --divert "$G/$(echo "$1" | sed 's|^/||; s|/|_|g')" --add "$1"
  [ -e "$R$1" ] && echo "AVISO: $1 não foi desviado" || true
}
por(){ mkdir -p "$(dirname "$R$1")"; [ -c "$R$1" ] && rm "$R$1"; cat > "$R$1"; }
# busca: a da barra (Alt+Espaço) responde no nome do KRunner
tirar /usr/bin/krunner
tirar /usr/share/applications/org.kde.krunner.desktop
tirar /usr/share/kglobalaccel/org.kde.krunner.desktop
tirar /usr/share/dbus-1/services/org.kde.krunner.service
mkdir -p "$R/etc/systemd/user"; ln -sf /dev/null "$R/etc/systemd/user/plasma-krunner.service"
# desligar, reiniciar e sair
tirar /usr/share/dbus-1/services/org.kde.LogoutPrompt.service
por /usr/share/dbus-1/services/org.kde.LogoutPrompt.service <<'X'
[D-BUS Service]
Name=org.kde.LogoutPrompt
Exec=/usr/libexec/athena/athena-dialogo desligar
X
# entrada: sem a tela de carregamento do KDE (o systemd da sessão a abria mesmo com "Engine=none" no ksplashrc)
tirar /usr/bin/ksplashqml
ln -sf /dev/null "$R/etc/systemd/user/plasma-ksplash.service"
# aviso de som e brilho: quem desenha é a barra (Indicador.qml); o do KDE, no meio da tela, fica vazio. O Plasma 6 lê o do
# pacote da "shell" (não o do tema), e esse pacote é a cópia que o athena-bloqueio faz em /usr/local a cada atualização
install -D -m 644 "$S/teclas/Osd.qml" "$R/usr/share/athena/bloqueio/Osd.qml"
if [ -n "${CAMADA:-}" ]; then install -D -m 644 "$S/teclas/Osd.qml" "$R/usr/local/share/plasma/shells/org.kde.plasma.desktop/contents/osd/Osd.qml"
else chroot "$R" /usr/libexec/athena/athena-bloqueio; fi
# app que parou de responder: o KWin chama por este nome
tirar $L/kwin_killer_helper
# (um atalho para o athena-dialogo confundia o KWin: ele dá as permissões pelo programa, e o kwin.killer.desktop, sem nenhuma,
# passava a valer também para a janela de compartilhar a tela, que ficava sem as janelas e sem as prévias)
rm -f "$R$L/kwin_killer_helper"; printf '#!/bin/sh\nexec /usr/libexec/athena/athena-dialogo "$@"\n' | install -D -m 755 /dev/stdin "$R$L/kwin_killer_helper"
# senha do Wi-Fi e das VPNs: quem o NetworkManager pergunta é a barra (shell/barra/senharede.h), não a janela do KDE
tirar /usr/lib/x86_64-linux-gnu/qt6/plugins/kf6/kded/networkmanagement.so
# parear Bluetooth e receber arquivos: a barra (shell/barra/parear.h e receber.h). O pacote do KDE já não vem mais (vm/pacotes.txt);
# numa ISO guardada, de antes, ele ainda está lá
[ -z "${CAMADA:-}" ] || { tirar /usr/lib/x86_64-linux-gnu/qt6/plugins/kf6/kded/bluedevil.so; tirar /usr/bin/bluedevil-wizard; tirar /usr/bin/bluedevil-sendfile; }
# o obexd carrega só o que recebe arquivos. Com todas as peças, a da agenda de contatos (Evolution) atrasa a partida e ele perde o aviso de
# que o Bluetooth já está no ar: nunca se registra, e o celular diz que não dá para mandar. De quebra, agenda, recados e pastas não ficam à vista
por /etc/systemd/user/obex.service.d/athena.conf <<'X'
[Unit]
ConditionPathExistsGlob=/sys/class/bluetooth/*
[Service]
ExecStart=
ExecStart=/usr/libexec/bluetooth/obexd -p bluetooth,opp,filesystem
X
# senha: o agente do polkit
install -D -m 644 "$S/agente/plasma-polkit-agent.service.d-athena.conf" "$R/etc/systemd/user/plasma-polkit-agent.service.d/athena.conf"
# cofre dos logins dos apps: nasce pronto, sem o assistente do KDE
install -D -m 755 "$S/carteira/athena-carteira" "$R/usr/libexec/athena/athena-carteira"
install -D -m 644 -t "$R/usr/share/athena/carteira" "$S/carteira/kdewallet.kwl" "$S/carteira/kdewallet.salt"
for n in 5 6; do
  tirar /usr/share/dbus-1/services/org.kde.kwalletd$n.service
  printf '[D-BUS Service]\nName=org.kde.kwalletd%s\nExec=/usr/libexec/athena/athena-carteira\n' $n | por /usr/share/dbus-1/services/org.kde.kwalletd$n.service
done
[ ! -e "$R/usr/share/dbus-1/services/org.freedesktop.secrets.service" ] || tirar /usr/share/dbus-1/services/org.freedesktop.secrets.service
printf '[D-BUS Service]\nName=org.freedesktop.secrets\nExec=/usr/libexec/athena/athena-carteira\n' | por /usr/share/dbus-1/services/org.freedesktop.secrets.service
# abrir e salvar: os apps do sistema também pedem pelo portal (os do Flathub e o Firefox já pedem)
por /etc/xdg/plasma-workspace/env/athena-portal.sh <<'X'
# abrir e salvar arquivos pelas janelas da Athena também nos apps do KDE e do GNOME
export PLASMA_INTEGRATION_USE_PORTAL=1 GTK_USE_PORTAL=1
X
