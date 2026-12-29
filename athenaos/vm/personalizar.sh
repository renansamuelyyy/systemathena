#!/bin/bash
# Ajustes do sistema montado ($1 = raiz). O que é SOMENTE TESTE está marcado.
set -euo pipefail
R=$1
S=$(cd "$(dirname "$0")/../sistema" && pwd)

echo athena > "$R/etc/hostname"
printf '127.0.0.1 localhost\n127.0.1.1 athena\n' > "$R/etc/hosts"
echo '/dev/vda / ext4 defaults,noatime 0 1' > "$R/etc/fstab"

# idioma e fuso
# (as outras regiões aparecem em Configurações › Idioma e região: data, hora, dinheiro e medidas do jeito de cada uma)
printf '%s.UTF-8 UTF-8\n' pt_BR pt_PT en_US en_GB es_ES es_MX es_AR fr_FR de_DE it_IT ja_JP > "$R/etc/locale.gen"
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
if [ "$(tty)" = /dev/tty1 ]; then
  startplasma-wayland > "$HOME/.plasma.log" 2>&1
  { echo "ATHENA_PLASMA_SAIU codigo $?"; tail -n 120 "$HOME/.plasma.log"; journalctl --user -b --no-pager -n 120 2>&1; } > /dev/ttyS0
  sleep infinity
fi
X

# SOMENTE TESTE: a porta serial leva os resultados para fora da máquina virtual
ln -sf /dev/null "$R/etc/systemd/system/serial-getty@ttyS0.service"
echo 'KERNEL=="ttyS0", MODE="0666"' > "$R/etc/udev/rules.d/99-athena-teste.rules"

# SOMENTE TESTE: aos 150 s manda os avisos do sistema pela serial (para achar erros)
cat > "$R/etc/systemd/system/athena-diagnostico.service" <<'X'
[Unit]
Description=Athena teste: diagnóstico pela serial
[Service]
Type=simple
ExecStart=/bin/sh -c 'sleep 150; { echo ATHENA_DIAG_INICIO; journalctl -b -p warning --no-pager -n 150; echo ATHENA_DIAG_FIM; } > /dev/ttyS0'
[Install]
WantedBy=multi-user.target
X
ln -sf /etc/systemd/system/athena-diagnostico.service "$R/etc/systemd/system/multi-user.target.wants/athena-diagnostico.service"

# tema da Athena (decoração, ícones, papéis de parede, cores, fontes)
cp -a "${TEMA_RAIZ:-/w/.vm/tema-raiz}"/. "$R"/
# ícones novos no hicolor (Mensagens, Gráfico, Relógio, Gravador): o índice do tema precisa saber deles
[ -x "$R/usr/bin/gtk-update-icon-cache" ] && chroot "$R" gtk-update-icon-cache -f -q /usr/share/icons/hicolor || true
# botões da janela nos programas GTK do Debian (tema/glib)
for g in "$R"/usr/lib/*/glib-2.0/glib-compile-schemas; do [ -x "$g" ] && chroot "$R" "${g#"$R"}" /usr/share/glib-2.0/schemas 2>/dev/null; done; true

# medição
# nada de app rodando escondido ao entrar: lembretes da Agenda, aviso de atualizações da Loja, Notas e Akonadi
# só ligam quando o usuário abre o app (desviados com dpkg-divert, assim uma atualização não os traz de volta)
for f in "$R"/etc/xdg/autostart/*.desktop; do
  [ -e "$f" ] || continue
  case "$(basename "$f")" in
    *discover*|*merkuro*|*kalendarac*|*knotes*|*akonadi*|*elisa*|*kdeconnect*)
      b=/etc/xdg/autostart/$(basename "$f"); mkdir -p "$R/usr/share/athena/inicio-desligado"
      chroot "$R" dpkg-divert --quiet --local --rename --divert "/usr/share/athena/inicio-desligado/$(basename "$f")" --add "$b"
      echo "início automático desligado: $b" ;;
  esac
done
# sem tela de carregamento do KDE também na configuração do usuário (o tema do Plasma pode escrever a dele)
mkdir -p "$R/home/athena/.config"; printf '[KSplash]\nEngine=none\nTheme=None\n' > "$R/home/athena/.config/ksplashrc"
install -m 755 "$S/athena-medir" "$R/usr/local/bin/athena-medir"
# programas do Windows: dois cliques num .exe/.msi abrem pelo Wine (athena-windows prepara tudo na primeira vez)
install -D -m 755 "$S/athena-windows" "$R/usr/bin/athena-windows"
install -D -m 644 "$S/athena-windows.desktop" "$R/usr/share/applications/athena-windows.desktop"
mkdir -p "$R/etc/xdg"
{ [ -f "$R/etc/xdg/mimeapps.list" ] && grep -q '^\[Default Applications\]' "$R/etc/xdg/mimeapps.list" || echo '[Default Applications]'
  for m in application/x-ms-dos-executable application/x-msdownload application/vnd.microsoft.portable-executable application/x-msi application/x-ms-shortcut; do
    echo "$m=athena-windows.desktop"
  done; } >> "$R/etc/xdg/mimeapps.list"
# Uso de verdade: arquivos compactados (.zip .rar .7z .tar .iso) e programas baixados (.tar.*, .AppImage, .deb) abrem pelo Arquivos;
# PDF, texto e Office com dois cliques
install -D -m 755 "$S/athena-compactados" "$R/usr/bin/athena-compactados"
install -D -m 755 "$S/athena-programas" "$R/usr/bin/athena-programas"
install -D -m 755 "$S/athena-novo" "$R/usr/bin/athena-novo"
mkdir -p "$R/usr/share/athena/modelos"; install -m 644 "$S"/modelos/* "$R/usr/share/athena/modelos/"
# LibreOffice: sem a faixa azul de "primeira vez nesta versão" e sem a dica do dia
if [ -d "$R/usr/lib/libreoffice/share/registry" ]; then cat > "$R/usr/lib/libreoffice/share/registry/athena.xcd" <<'X'
<?xml version="1.0" encoding="UTF-8"?>
<oor:data xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" xmlns:oor="http://openoffice.org/2001/registry"><dependency file="main"/>
<oor:component-data oor:package="org.openoffice" oor:name="Setup"><node oor:name="Product"><prop oor:name="WhatsNew"><value>false</value></prop></node></oor:component-data>
<oor:component-data oor:package="org.openoffice.Office" oor:name="Common"><node oor:name="Misc"><prop oor:name="FirstRun"><value>false</value></prop><prop oor:name="ShowTipOfTheDay"><value>false</value></prop></node></oor:component-data>
</oor:data>
X
fi
install -D -m 755 "$S/athena-instalar-deb" "$R/usr/libexec/athena/athena-instalar-deb"
install -D -m 644 "$S/org.athena.programas.policy" "$R/usr/share/polkit-1/actions/org.athena.programas.policy"
install -D -m 644 "$S/athena-abrir-especial.desktop" "$R/usr/share/applications/athena-abrir-especial.desktop"
install -D -m 644 "$S/athena-java.desktop" "$R/usr/share/applications/athena-java.desktop"
{ for m in $(sed -n 's/^MimeType=//p' "$S/athena-abrir-especial.desktop" | tr ';' ' '); do echo "$m=athena-abrir-especial.desktop"; done
  for m in $(sed -n 's/^MimeType=//p' "$S/../apps/fotos/athena-fotos.desktop" | tr ';' ' '); do echo "$m=athena-fotos.desktop"; done
  # PDF, texto, música e calendário abrem nos apps da Athena (cada .desktop diz o que ele abre)
  for a in leitor editor musica calendario; do for m in $(sed -n 's/^MimeType=//p' "$S/../apps/$a/athena-$a.desktop" | tr ';' ' '); do echo "$m=athena-$a.desktop"; done; done
  for m in application/vnd.openxmlformats-officedocument.wordprocessingml.document application/msword application/rtf application/vnd.oasis.opendocument.text; do echo "$m=libreoffice-writer.desktop"; done
  for m in application/vnd.openxmlformats-officedocument.spreadsheetml.sheet application/vnd.ms-excel application/vnd.oasis.opendocument.spreadsheet; do echo "$m=libreoffice-calc.desktop"; done
  for m in application/vnd.openxmlformats-officedocument.presentationml.presentation application/vnd.ms-powerpoint application/vnd.oasis.opendocument.presentation; do echo "$m=libreoffice-impress.desktop"; done
  for m in x-scheme-handler/appstream x-scheme-handler/flatpak+https application/vnd.flatpak.ref; do echo "$m=athena-loja.desktop"; done
  echo "application/x-java-archive=athena-java.desktop"; echo "application/java-archive=athena-java.desktop"; } >> "$R/etc/xdg/mimeapps.list"
# lembranças do widget (Fotos): escolhidas uma vez por dia, com o computador folgado; nada fica rodando
install -D -m 644 "$S/athena-lembrancas.service" "$R/usr/lib/systemd/user/athena-lembrancas.service"
install -D -m 644 "$S/athena-lembrancas.timer" "$R/usr/lib/systemd/user/athena-lembrancas.timer"
mkdir -p "$R/usr/lib/systemd/user/timers.target.wants"; ln -sf ../athena-lembrancas.timer "$R/usr/lib/systemd/user/timers.target.wants/athena-lembrancas.timer"
# o fwupd só sobe quando a Loja pergunta por atualizações de firmware (não fica rodando parado)
chroot "$R" systemctl disable fwupd-refresh.timer >/dev/null 2>&1 || true
chroot "$R" update-desktop-database -q /usr/share/applications 2>/dev/null || true
# o próprio menu "Wine" do Debian (Bloco de notas, Configurar o Wine...) não aparece no menu de apps
for d in "$R"/usr/share/applications/wine*.desktop; do [ -f "$d" ] && { grep -q '^NoDisplay=' "$d" || sed -i '/^\[Desktop Entry\]/a NoDisplay=true' "$d"; }; done
# SOMENTE TESTE: foco do teste (vm/foco no repositório), para rodar só uma parte
if [ -f "$S/../vm/foco" ]; then cp "$S/../vm/foco" "$R/etc/athena-foco"; fi
# SOMENTE TESTE: arquivos de amostra do teste de uso real (zip, rar, pdf, música, programa baixado...)
rm -rf "$R/usr/local/share/athena-amostras"; cp -r "$S/../vm/amostras" "$R/usr/local/share/athena-amostras"
# nomes da Athena para os apps (e de novo depois de cada apt)
# área de trabalho com o motion de abrir pasta (a do Plasma + o motion; refeita depois de cada atualização)
mkdir -p "$R/usr/share/athena/area"
cp -r "$S/../shell/area/PastaMotion.qml" "$S/../shell/area/MenuAthena.qml" "$S/../shell/bloqueio/area/AvisosBloqueio.qml" "$S/../shell/area/athena-pasta" "$S/../shell/area/menu-icones" "$R/usr/share/athena/area/"
install -D -m 755 "$S/athena-area" "$R/usr/libexec/athena/athena-area"
chroot "$R" /usr/libexec/athena/athena-area
echo 'DPkg::Post-Invoke { "[ -x /usr/libexec/athena/athena-area ] && /usr/libexec/athena/athena-area || true"; };' > "$R/etc/apt/apt.conf.d/90athena-area"
install -D -m 755 "$S/athena-bloqueio" "$R/usr/libexec/athena/athena-bloqueio"
# teclas do notebook (desenho "Teclas de atalho"): print e câmera; o aviso de som e brilho é desenhado pela barra
T="$(dirname "$0")/../sistema/teclas"
install -D -m 755 "$T/athena-print" "$R/usr/bin/athena-print"
install -D -m 755 "$T/athena-camera" "$R/usr/bin/athena-camera"
install -D -m 755 "$T/athena-camera-driver" "$R/usr/libexec/athena/athena-camera-driver"
install -D -m 644 "$T/org.athena.camera.policy" "$R/usr/share/polkit-1/actions/org.athena.camera.policy"
install -D -m 644 "$T/athena-print.desktop" "$R/usr/share/applications/athena-print.desktop"
install -D -m 644 "$T/athena-camera.desktop" "$R/usr/share/applications/athena-camera.desktop"
install -D -m 644 "$T/athena-telas.desktop" "$R/usr/share/applications/athena-telas.desktop"
chroot "$R" /usr/libexec/athena/athena-bloqueio
echo 'DPkg::Post-Invoke { "[ -x /usr/libexec/athena/athena-bloqueio ] && /usr/libexec/athena/athena-bloqueio || true"; };' > "$R/etc/apt/apt.conf.d/90athena-bloqueio"
install -D -m 755 "$S/athena-nomes" "$R/usr/libexec/athena/athena-nomes"
echo 'DPkg::Post-Invoke { "[ -x /usr/libexec/athena/athena-nomes ] && /usr/libexec/athena/athena-nomes || true"; };' > "$R/etc/apt/apt.conf.d/90athena-nomes"
chroot "$R" /usr/libexec/athena/athena-nomes
# os textos de dentro dos apps também ("Bem-vindo ao KWrite" → "Bem-vindo ao Editor de texto")
install -D -m 755 "$S/athena-textos" "$R/usr/libexec/athena/athena-textos"
echo 'DPkg::Post-Invoke { "[ -x /usr/libexec/athena/athena-textos ] && /usr/libexec/athena/athena-textos >/dev/null 2>&1 || true"; };' > "$R/etc/apt/apt.conf.d/91athena-textos"
chroot "$R" /usr/libexec/athena/athena-textos
mkdir -p "$H/.config/autostart" "$H/.config/environment.d"
cp "$S/athena-medir.desktop" "$H/.config/autostart/"
# o KWin escreve no registro quando uma janela aparece (só para medir)
printf 'QT_LOGGING_RULES=kwin_scripting.debug=true\nQSG_INFO=1\nKWIN_EFFECTS_FORCE_ANIMATIONS=1\n' > "$H/.config/environment.d/athena-teste.conf"
# QSG_INFO: tipo de linha de desenho do Qt. KWIN_EFFECTS_FORCE_ANIMATIONS: sem placa de vídeo (máquina virtual) o KWin
# desliga os efeitos de animação; aqui eles são forçados só para testar e fotografar (no PC real ligam sozinhos).

# KWin em tempo real: com CAP_SYS_NICE o kwin_wayland passa a SCHED_RR (prioridade mínima de tempo real) e cria
# contextos de vídeo de alta prioridade; depois ele mesmo larga a permissão. A tela continua desenhando mesmo
# com o processador cheio (um app pesado abrindo). O pacote do Debian nem sempre traz isso.
if command -v setcap >/dev/null; then setcap cap_sys_nice+ep "$R/usr/bin/kwin_wayland" && echo "kwin_wayland: cap_sys_nice"; else echo "AVISO: setcap ausente"; fi
# prioridade de processador: a tela (KWin, Plasma) vem antes dos apps quando o processador está cheio, como
# quando um app está abrindo — as animações não travam esperando o app. Só vale quando há disputa.
mkdir -p "$R/etc/systemd/user/session.slice.d" "$R/etc/systemd/user/app.slice.d"
printf '[Slice]\nCPUWeight=1000\nIOWeight=1000\n' > "$R/etc/systemd/user/session.slice.d/athena.conf"
printf '[Slice]\nCPUWeight=100\nIOWeight=100\n' > "$R/etc/systemd/user/app.slice.d/athena.conf"

# ── enxugar: nada rodando por trás sem função (regra 9) ──
# relatório de travamentos e filtro de áudio sem uso
chroot "$R" systemctl --global mask drkonqi-coredump-pickup.service >/dev/null 2>&1 || true
chroot "$R" systemctl --global disable filter-chain.service >/dev/null 2>&1 || true
# módulos de fundo do KDE sem uso
for f in kded5rc kded6rc; do
  cat > "$R/etc/xdg/$f" <<'X'
[Module-donationmessage]
autoload=false
[Module-browserintegrationreminder]
autoload=false
[Module-remotenotifier]
autoload=false
[Module-wpad-detector]
autoload=false
[Module-smbwatcher]
autoload=false
[Module-baloosearchmodule]
autoload=false
[Module-kded_accounts]
autoload=false
[Module-printmanager]
autoload=false
[Module-plasma_accentcolor_service]
autoload=false
X
done
# acessibilidade do teclado (teclas de aderência etc.) e atalho do leitor de tela: no Wayland o kaccess só atende
# apps X11 e não há leitor de tela instalado. Não sobe no login (35 MB); as Configurações o ligam na hora em que
# um recurso de acessibilidade for ativado (o próprio painel do KDE chama o kaccess ao salvar).
chroot "$R" systemctl --global mask plasma-kaccess.service >/dev/null 2>&1 || true
# leitor de tela ligado nas Configurações: volta sozinho a cada entrada (antes só falava até desligar)
install -D -m 644 /dev/stdin "$R/etc/xdg/autostart/athena-leitor-de-tela.desktop" <<'X'
[Desktop Entry]
Type=Application
Name=Leitor de tela
Exec=orca
OnlyShowIn=KDE;
NoDisplay=true
X-KDE-autostart-condition=kaccessrc:ScreenReader:Enabled:false
X
# impressão: o serviço só sobe quando alguém imprime ou abre as impressoras (pelo soquete), não no boot
chroot "$R" systemctl disable cups.service cups-browsed.service >/dev/null 2>&1 || true
chroot "$R" systemctl enable cups.socket >/dev/null 2>&1 || true
# quem administra o computador (grupo sudo) adiciona e ajusta impressoras sem digitar a senha de novo
[ -f "$R/etc/cups/cups-files.conf" ] && sed -i 's/^SystemGroup .*/SystemGroup lpadmin sudo root/' "$R/etc/cups/cups-files.conf"
# achar impressoras na rede (avahi): só sobe quando alguém procura, e este computador não anuncia nada dele
chroot "$R" systemctl disable avahi-daemon.service >/dev/null 2>&1 || true
if [ -f "$R/usr/lib/systemd/system/avahi-daemon.socket" ]; then
  mkdir -p "$R/etc/systemd/system/sockets.target.wants"
  ln -sf /usr/lib/systemd/system/avahi-daemon.socket "$R/etc/systemd/system/sockets.target.wants/avahi-daemon.socket"
  ln -sf /usr/lib/systemd/system/avahi-daemon.service "$R/etc/systemd/system/dbus-org.freedesktop.Avahi.service"
  # (não dá para desligar tudo com disable-publishing: é pelo avahi que a impressora USB nova aparece, só para dentro)
  sed -i 's/^#\?publish-addresses=.*/publish-addresses=no/; s/^#\?publish-hinfo=.*/publish-hinfo=no/; s/^#\?publish-workstation=.*/publish-workstation=no/; s/^#\?publish-domain=.*/publish-domain=no/' "$R/etc/avahi/avahi-daemon.conf"
fi
# celular (KDE Connect): desligado até a pessoa ligar em Configurações › Compartilhamento. O D-Bus também não o acorda
# sozinho: o primeiro clique direito num ícone da área de trabalho chamava o serviço, congelava a área por 25 s esperando
# a resposta e deixava ele rodando (150 MB)
for b in "$R"/usr/share/dbus-1/services/org.kde.kdeconnect*.service; do
  [ -f "$b" ] || continue; mkdir -p "$R/usr/share/athena/inicio-desligado"
  chroot "$R" dpkg-divert --quiet --local --rename --divert "/usr/share/athena/inicio-desligado/$(basename "$b")" --add "/usr/share/dbus-1/services/$(basename "$b")"
done
# atalhos (Meta+Espaço, print, câmera...): o kglobalaccel só lê o arquivo da própria conta (não junta com /etc/xdg),
# então o arquivo vai para cada conta nova e para a conta da Athena
for d in "$R/etc/skel/.config" "$H/.config"; do
  install -D -m 644 "$(dirname "$0")/../tema/etc-xdg/kglobalshortcutsrc" "$d/kglobalshortcutsrc"
done
for d in "$R/etc/skel/.config/autostart" "$H/.config/autostart"; do
  mkdir -p "$d"
  [ -f "$R/etc/xdg/autostart/org.kde.kdeconnect.daemon.desktop" ] && { cp "$R/etc/xdg/autostart/org.kde.kdeconnect.daemon.desktop" "$d/"; printf 'Hidden=true\n' >> "$d/org.kde.kdeconnect.daemon.desktop"; }
done
# nome do sistema (a base continua sendo o Debian: ID=debian fica, para os pacotes)
sed -i 's/^PRETTY_NAME=.*/PRETTY_NAME="Athena OS"/' "$R/usr/lib/os-release" 2>/dev/null || true
# registro do sistema limitado
mkdir -p "$R/etc/systemd/journald.conf.d"
printf '[Journal]\nSystemMaxUse=64M\nRuntimeMaxUse=32M\nMaxRetentionSec=7day\nForwardToSyslog=no\n' > "$R/etc/systemd/journald.conf.d/athena.conf"
# memória comprimida (zram) no máximo: do tamanho da RAM inteira (com zstd cabe ~3x: num PC de 3,5 GB, uns 1,5 GB a
# mais de apps abertos), e o sistema usa ela cedo, antes de a RAM acabar e a tela travar (o zram é RAM, não disco:
# swappiness alto é o certo; page-cluster 0 = tira uma página de cada vez, sem atraso)
printf '[zram0]\nzram-size = ram\ncompression-algorithm = zstd\nswap-priority = 100\n' > "$R/etc/systemd/zram-generator.conf"
cat > "$R/etc/sysctl.d/90-athena-memoria.conf" <<'X'
vm.swappiness = 180
vm.page-cluster = 0
vm.watermark_boost_factor = 0
vm.watermark_scale_factor = 60
vm.min_free_kbytes = 24576
X
# as pastas da pessoa nascem antes da área de trabalho, com os nomes em português. Sem isso é uma corrida: às vezes a área de trabalho
# abria primeiro e criava "Desktop", e a pasta ficava com esse nome para sempre (visto na montagem 83)
install -D -m 644 "$S/athena-pastas.service" "$R/etc/systemd/user/athena-pastas.service"
mkdir -p "$R/etc/systemd/user/plasma-core.target.wants"; ln -sf ../athena-pastas.service "$R/etc/systemd/user/plasma-core.target.wants/athena-pastas.service"

# disco lento (pendrive, HD): a tela não espera quem está copiando, e o que falta usar dela já fica na memória
bash "$S/disco/instalar.sh" "$R"
# (a margem que o núcleo guardava parada passou de 260 MB para uns 110 MB: num PC de 3,5 GB é memória que volta para os apps)
# o kernel não fica "jogando fora e lendo de novo" o que está em uso quando a memória aperta (MGLRU, 1 s)
# (páginas de 2 MB só para quem pede: está na linha do núcleo, transparent_hugepage=madvise. Com "always", cada programa
# aberto arredondava a memória dele para cima; e se fosse ligado aqui, o núcleo subiria de novo o min_free_kbytes)
printf 'w- /sys/kernel/mm/lru_gen/min_ttl_ms - - - - 1000\n' > "$R/etc/tmpfiles.d/athena-memoria.conf"
# quando a memória acaba mesmo: fecha só a aba ou o documento mais pesado, em vez de congelar o PC inteiro
# (nunca a área de trabalho, o kwin ou os apps da Athena)
if chroot "$R" dpkg -s earlyoom >/dev/null 2>&1; then
  cat > "$R/etc/default/earlyoom" <<'X'
EARLYOOM_ARGS="-m 4 -s 8 -r 0 --prefer ^(Web.Content|Isolated.Web.Co|WebExtensions|chrome|discord|soffice\.bin)$ --avoid ^(plasmashell|kwin_wayland|Xwayland|ksmserver|kded6|systemd|athena-.*|sddm|pipewire|wireplumber)$"
X
  chroot "$R" systemctl enable earlyoom >/dev/null 2>&1 || true
fi
# programas parados à toa: o ajudante de atualização no desligar (Python, 20 MB, a Loja já atualiza)
chroot "$R" systemctl mask unattended-upgrades.service >/dev/null 2>&1 || true
# receber arquivos por Bluetooth (obex): só sobe em computador que tem Bluetooth, e quando a placa aparece. Sem o apelido
# "dbus-org.bluez.obex", o obexd subia em qualquer computador
if [ -f "$R/usr/lib/systemd/user/obex.service" ]; then
  mkdir -p "$R/etc/systemd/user/bluetooth.target.wants"       # (a condição e as peças que ele carrega: vm/janelas.sh)
  ln -sf /usr/lib/systemd/user/obex.service "$R/etc/systemd/user/dbus-org.bluez.obex.service"
  ln -sf /usr/lib/systemd/user/obex.service "$R/etc/systemd/user/bluetooth.target.wants/obex.service"
fi

# ── janelas do sistema da Athena no lugar das do KDE (busca, senha, desligar, app que não responde) ──
"$(dirname "$0")/janelas.sh" "$R"

# ── sessão sem X11: o Xwayland (40 MB) só liga quando um app X11 abre ──
SS="$S/sessao"
# o gerente de sessão do KDE (ksmserver, 42 MB, programa X11) dá lugar ao athena-sessao (1 MB)
install -D -m 644 /dev/stdin "$R/etc/systemd/user/plasma-ksmserver.service.d/athena.conf" <<'X'
[Service]
ExecStart=
ExecStart=/usr/libexec/athena/athena-sessao
X
# ajudantes de ícone de bandeja e de menu dos apps X11 antigos: a Athena não tem bandeja
chroot "$R" systemctl --global mask plasma-xembedsniproxy.service plasma-gmenudbusmenuproxy.service >/dev/null 2>&1 || true
# letras e cores dos apps X11: saem do login e entram com o primeiro app X11 (athena-x11-ajustes, chamado pelo Xwayland daqui)
install -D -m 755 "$SS/Xwayland" "$R/usr/local/bin/Xwayland"
install -D -m 755 "$SS/athena-x11-ajustes" "$R/usr/libexec/athena/athena-x11-ajustes"
install -D -m 755 "$SS/athena-kded" "$R/usr/libexec/athena/athena-kded"
install -D -m 644 /dev/stdin "$R/etc/systemd/user/plasma-kded6.service.d/athena.conf" <<'X'
[Service]
ExecStart=
ExecStart=/usr/libexec/athena/athena-kded
X
# o serviço de energia procura monitores por X11 ao entrar (biblioteca do brilho de monitor externo) e ligava o Xwayland à toa;
# sem o endereço do X11 ele acha os monitores pelo barramento deles, como sempre
install -D -m 644 /dev/stdin "$R/etc/systemd/user/plasma-powerdevil.service.d/athena.conf" <<'X'
[Service]
UnsetEnvironment=DISPLAY
X
mkdir -p "$R/usr/share/athena/inicio-desligado"
for m in kcm_fonts_init kcm_style_init; do
  for b in "$R"/usr/lib/*/qt6/plugins/plasma/kcminit/$m.so; do
    [ -e "$b" ] && chroot "$R" dpkg-divert --quiet --local --rename --divert "/usr/share/athena/inicio-desligado/$m.so" --add "${b#"$R"}"
  done
  ls "$R"/usr/lib/*/qt6/plugins/plasma/kcminit/ 2>/dev/null | grep -q "^$m.so$" && echo "AVISO: $m não foi desviado"
done
# VPN L2TP/IPsec: o serviço só sobe quando uma VPN dessas é ligada (o NetworkManager chama)
chroot "$R" systemctl disable strongswan-starter.service >/dev/null 2>&1 || true

# teclado ABNT2
cat > "$H/.config/kxkbrc" <<'X'
[Layout]
LayoutList=br
Use=true
X

# pasta Imagens com o ícone da pasta estampada (a pessoa da máquina de teste foi criada antes do tema)
mkdir -p "$H/Imagens"; cp "$R/etc/skel/Imagens/.directory" "$H/Imagens/.directory" 2>/dev/null || printf '[Desktop Entry]\nIcon=athena-pasta-fotos-estampada\n' > "$H/Imagens/.directory"
# Terminal: prompt com as cores do desenho (no fim do .bashrc, depois do PS1 do Debian)
for b in "$R/etc/skel/.bashrc" "$H/.bashrc"; do
  [ -f "$b" ] || cp "$R/etc/skel/.bashrc" "$b" 2>/dev/null || continue
  grep -q athena/prompt.sh "$b" || printf '\n[ -f /etc/athena/prompt.sh ] && . /etc/athena/prompt.sh\n' >> "$b"
done
# quem procura "o terminal do sistema" (programas do Debian, scripts) acha o da Athena
ln -sfn /usr/bin/athena-terminal "$R/usr/bin/x-terminal-emulator"
# Loja: Flathub ligado (o arquivo do repositório traz a chave de assinatura; sem ele a Loja só mostra o Debian)
mkdir -p "$R/etc/flatpak/remotes.d"
FH=https://dl.flathub.org/repo/flathub.flatpakrepo
if { command -v curl >/dev/null && curl -fsSL --retry 3 "$FH" -o "$R/etc/flatpak/remotes.d/flathub.flatpakrepo"; } \
   || python3 -c 'import sys,urllib.request; open(sys.argv[2],"wb").write(urllib.request.urlopen(sys.argv[1],timeout=60).read())' "$FH" "$R/etc/flatpak/remotes.d/flathub.flatpakrepo" \
   || chroot "$R" sh -c "command -v curl >/dev/null && curl -fsSL '$FH' -o /etc/flatpak/remotes.d/flathub.flatpakrepo"; then
  chroot "$R" flatpak remote-add --system --if-not-exists flathub /etc/flatpak/remotes.d/flathub.flatpakrepo && echo "Flathub ligado" || echo "remote-add falhou: o remotes.d liga o Flathub no primeiro uso"
else
  echo "AVISO: não baixou o flathub.flatpakrepo ($(command -v curl python3 | tr '\n' ' '))"; rm -f "$R/etc/flatpak/remotes.d/flathub.flatpakrepo"
fi
# a Loja: os dados do Flathub (nomes, ícones, páginas dos apps) já vêm baixados, para a página de um app abrir na primeira vez
chroot "$R" flatpak update --appstream -y 2>&1 | tail -3 || echo "AVISO: dados do Flathub não baixados"
ls -laL "$R/var/lib/flatpak/appstream/flathub/x86_64/active/" 2>&1 | head -8 || true
# Loja: os mais baixados e as notas já no sistema, e o catálogo pronto para abrir na hora, mesmo sem internet
# (o montar-iso faz o catálogo de novo no fim, com os apps do Debian; os dois se renovam sozinhos depois, com a Loja aberta)
python3 "$S/../loja/baixar-listas.py" "$R/usr/share/athena/loja" || echo "AVISO: listas da Loja não baixadas"
"$S/../loja/catalogo.sh" "$R" || true
# Cofre forte: o chip de segurança (TPM) é do grupo tss; a impressão do código de recuperação não fica guardada no spool
chroot "$R" usermod -aG tss athena 2>/dev/null || true
if [ -f "$R/etc/cups/cupsd.conf" ]; then
  sed -i '/^PreserveJobFiles/d;/^PreserveJobHistory/d' "$R/etc/cups/cupsd.conf"
  printf 'PreserveJobFiles No\nPreserveJobHistory No\n' >> "$R/etc/cups/cupsd.conf"
fi
# ── segurança (Configurações › Privacidade e segurança liga e desliga cada um) ──
S="$(dirname "$0")/../sistema/seguranca"
# firewall: nada entra sem pedir
install -m 644 "$S/nftables.conf" "$R/etc/nftables.conf"
chroot "$R" systemctl enable nftables.service >/dev/null 2>&1 || echo "AVISO: nftables não ligou"
# núcleo e rede endurecidos; sem despejo de memória de programas travados
install -m 644 "$S/sysctl.conf" "$R/etc/sysctl.d/90-athena-seguranca.conf"
mkdir -p "$R/etc/systemd/system.conf.d" "$R/etc/systemd/user.conf.d" "$R/etc/systemd/coredump.conf.d" "$R/etc/security/limits.d"
install -m 644 "$S/limites.conf" "$R/etc/systemd/system.conf.d/90-athena-sem-despejo.conf"
install -m 644 "$S/limites.conf" "$R/etc/systemd/user.conf.d/90-athena-sem-despejo.conf"
install -m 644 "$S/coredump.conf" "$R/etc/systemd/coredump.conf.d/athena.conf"
printf '* hard core 0\n* soft core 0\n' > "$R/etc/security/limits.d/90-athena-sem-despejo.conf"
# DNS protegido (DNS sobre TLS) pelo systemd-resolved; o NetworkManager entrega o DNS a ele
if [ -x "$R/usr/lib/systemd/systemd-resolved" ] || [ -x "$R/lib/systemd/systemd-resolved" ]; then
  mkdir -p "$R/etc/systemd/resolved.conf.d"
  install -m 644 "$S/resolved.conf" "$R/etc/systemd/resolved.conf.d/90-athena.conf"
  chroot "$R" systemctl enable systemd-resolved.service >/dev/null 2>&1 || true
  ln -sf ../run/systemd/resolve/stub-resolv.conf "$R/etc/resolv.conf"
else
  echo "AVISO: systemd-resolved ausente (sem DNS protegido)"
fi
# endereço Wi-Fi privado e sem o nome do computador no roteador
mkdir -p "$R/etc/NetworkManager/conf.d"
install -m 644 "$S/nm-privacidade.conf" "$R/etc/NetworkManager/conf.d/90-athena-privacidade.conf"
# correções de segurança do Debian entram sozinhas (só as de segurança)
rm -f "$R/etc/apt/sources.list"
install -m 644 "$S/debian.sources" "$R/etc/apt/sources.list.d/debian.sources"
mkdir -p "$R/etc/apt/apt.conf.d"
install -m 644 "$S/52athena-atualizacoes" "$R/etc/apt/apt.conf.d/52athena-atualizacoes"
# internet limitada: as correções automáticas esperam outra rede
install -D -m 755 "$S/athena-rede-livre" "$R/usr/libexec/athena/athena-rede-livre"
for u in apt-daily apt-daily-upgrade; do printf '[Service]\nExecCondition=/usr/libexec/athena/athena-rede-livre\n' | install -D -m 644 /dev/stdin "$R/etc/systemd/system/$u.service.d/athena-rede.conf"; done
install -m 644 "$S/20auto-upgrades" "$R/etc/apt/apt.conf.d/20auto-upgrades"
# limpar ao desligar: temporários, troca e cache de arquivos; memória zerada ao ser devolvida (linha do núcleo)
chroot "$R" systemctl enable athena-limpar-ao-desligar.service >/dev/null 2>&1 || echo "AVISO: limpar ao desligar não ligou"
mkdir -p "$R/etc/default/grub.d"
install -m 644 "$S/grub-athena.cfg" "$R/etc/default/grub.d/90-athena-seguranca.cfg"
# área de transferência: o histórico do Klipper não vai para o disco
for c in "$R/etc/xdg" "$H/.config"; do
  mkdir -p "$c"
  printf '[General]\nKeepClipboardContents=false\n' > "$c/klipperrc"
done
# pendrives e aparelhos USB: o que já está conectado ao ligar funciona; aparelho novo só depois de a pessoa liberar
# (teclado, mouse e hubs sempre). A pergunta "liberar?" aparece como aviso do sistema.
if [ -f "$R/etc/usbguard/usbguard-daemon.conf" ]; then
  printf '# Athena: teclado, mouse e hubs sempre; o resto só depois de a pessoa liberar\nallow with-interface one-of { 03:*:* }\nallow with-interface equals { 09:00:* }\n' > "$R/etc/usbguard/rules.conf"
  chmod 600 "$R/etc/usbguard/rules.conf"
  sed -i 's/^PresentDevicePolicy=.*/PresentDevicePolicy=allow/; s/^PresentControllerPolicy=.*/PresentControllerPolicy=allow/; s/^InsertedDevicePolicy=.*/InsertedDevicePolicy=apply-policy/; s/^ImplicitPolicyTarget=.*/ImplicitPolicyTarget=block/' "$R/etc/usbguard/usbguard-daemon.conf"
  chroot "$R" systemctl enable usbguard.service >/dev/null 2>&1 || true
else
  echo "AVISO: USBGuard ausente"
fi
# sem telemetria: a pesquisa de uso do KDE fica no nível zero (ela já vem desligada; aqui fica escrito)
for c in "$R/etc/xdg" "$H/.config"; do
  mkdir -p "$c"
  printf '[Global]\nFeedbackLevel=0\n[UserFeedback]\nEnabled=false\n' > "$c/PlasmaUserFeedback"
done

chroot "$R" chown -R athena:athena /home/athena
chroot "$R" apt-get clean
rm -rf "$R"/var/lib/apt/lists/*
