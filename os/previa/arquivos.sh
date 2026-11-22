#!/usr/bin/env bash
# Prévia do gerenciador de arquivos com o tema da Athena (roda no GitHub, num Debian 13 igual ao do sistema, sem tela).
set -u
AQUI="$(cd "$(dirname "$0")/../.." && pwd)"
SAIDA="${SAIDA:-$AQUI/previa}"; mkdir -p "$SAIDA"
export HOME=/root LANG=pt_BR.UTF-8 LC_ALL=pt_BR.UTF-8
# o tema, os ícones, as fontes e os ajustes do sistema (os mesmos arquivos que vão na ISO)
cp -r "$AQUI/os/raiz/usr/share/themes/Athena" /usr/share/themes/
cp -r "$AQUI/os/raiz/etc/gtk-3.0" /etc/ 2>/dev/null || true
mkdir -p /etc/xdg/xfce4/xfconf/xfce-perchannel-xml && cp "$AQUI/os/raiz/etc/xdg/xfce4/xfconf/xfce-perchannel-xml/"*.xml /etc/xdg/xfce4/xfconf/xfce-perchannel-xml/
mkdir -p /usr/share/athena-os && cp "$AQUI/os/raiz/usr/share/athena-os/thunar-uca.xml" /usr/share/athena-os/
mkdir -p /usr/share/icons/hicolor/scalable/apps && cp "$AQUI/os/raiz/usr/share/icons/hicolor/scalable/apps/athena.svg" /usr/share/icons/hicolor/scalable/apps/
for f in "$AQUI"/os/raiz/usr/local/bin/athena-apps-padrao; do cp "$f" /usr/local/bin/; done
mkdir -p /usr/share/fonts/truetype/athena && cp "$AQUI"/athena/web/fontes/*.ttf /usr/share/fonts/truetype/athena/ 2>/dev/null; fc-cache -f >/dev/null 2>&1
[ -d "$AQUI/os/raiz/usr/share/fonts" ] && cp -r "$AQUI/os/raiz/usr/share/fonts/." /usr/share/fonts/ && fc-cache -f >/dev/null 2>&1
python3 /usr/local/bin/athena-apps-padrao
# uma pasta pessoal de exemplo, com cada tipo de arquivo
cd "$HOME"; LANG=pt_BR.UTF-8 xdg-user-dirs-update --force 2>/dev/null || true
mkdir -p Downloads Documentos Imagens Música Vídeos "Feitos pela Athena" .config/gtk-3.0
D=Downloads
convert -size 640x400 gradient:'#0b3a4a'-'#4fd8ff' "$D/paisagem.png" 2>/dev/null
convert -size 400x400 plasma:fractal "$D/foto da praia.jpg" 2>/dev/null
convert -size 595x842 xc:white -pointsize 28 -annotate +60+120 "Relatório de vendas" "$D/relatório.pdf" 2>/dev/null
ffmpeg -loglevel quiet -f lavfi -i testsrc=duration=2:size=320x240:rate=10 "$D/vídeo do celular.mp4" 2>/dev/null
ffmpeg -loglevel quiet -f lavfi -i sine=frequency=440:duration=2 "$D/música.mp3" 2>/dev/null
: > "$D/Discord.deb"; printf 'print("olá")\n' > "$D/script.py"; printf '<h1>oi</h1>' > "$D/site.html"; printf 'notas\n' > "$D/notas.txt"
(cd /tmp && echo x > a.txt && zip -q "$HOME/$D/projeto.zip" a.txt); : > "$D/planilha.xlsx"; : > "$D/apresentação.pptx"; : > "$D/documento.docx"
mkdir -p "$D/Fotos da viagem" "$D/Trabalhos"
for d in Downloads Documentos Imagens Música Vídeos "Feitos pela Athena"; do printf 'file://%s %s\n' "$(python3 -c 'import sys,urllib.parse;print(urllib.parse.quote(sys.argv[1]))' "$HOME/$d")" "$d" >> .config/gtk-3.0/bookmarks; done
# tela de mentira, o Openbox com o tema Athena e o Thunar
Xvfb :99 -screen 0 1366x768x24 >/dev/null 2>&1 & sleep 2
export DISPLAY=:99
eval "$(dbus-launch --sh-syntax)"
xsetroot -solid '#03070a'
mkdir -p .config/openbox && cp /etc/xdg/openbox/rc.xml .config/openbox/rc.xml 2>/dev/null
sed -i 's#<name>[^<]*</name>#<name>Athena</name>#' .config/openbox/rc.xml 2>/dev/null
cp -r "$AQUI/os/raiz/usr/share/themes/Athena/openbox-3" /usr/share/themes/Athena/ 2>/dev/null
openbox --config-file .config/openbox/rc.xml >/dev/null 2>&1 & sleep 1
thunar "$HOME/Downloads" >/dev/null 2>&1 & sleep 7
W="$(xdotool search --class Thunar | tail -1)"
xdotool windowsize "$W" 1100 640 windowmove "$W" 133 64 2>/dev/null; sleep 2
import -window root "$SAIDA/1-pasta.png"
# botão direito num arquivo
xdotool mousemove 420 260 click 3; sleep 1.5; import -window root "$SAIDA/2-botao-direito.png"; xdotool key Escape; sleep .5
# passar o mouse e selecionar
xdotool mousemove 560 260 click 1; sleep .8; import -window root "$SAIDA/3-selecionado.png"
# a lista de detalhes
xdotool key ctrl+2; sleep 1.5; import -window root "$SAIDA/4-lista.png"; xdotool key ctrl+1; sleep .5
# a pasta pessoal
xdotool key alt+Home; sleep 2; import -window root "$SAIDA/5-inicio.png"
ls -la "$SAIDA"
