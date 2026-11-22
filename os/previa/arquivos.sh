#!/usr/bin/env bash
# Prévia do gerenciador de arquivos com o tema da Athena (roda no GitHub, num Debian 13 igual ao do sistema, sem tela).
set -u
AQUI="$(cd "$(dirname "$0")/../.." && pwd)"
SAIDA="${SAIDA:-$AQUI/previa}"; mkdir -p "$SAIDA"; chmod 777 "$SAIDA"
# o tema, os ícones, as fontes e os ajustes do sistema (os mesmos arquivos que vão na ISO)
cp -r "$AQUI/os/raiz/usr/share/themes/Athena" /usr/share/themes/
cp -r "$AQUI/os/raiz/etc/gtk-3.0" /etc/
mkdir -p /etc/xdg/xfce4/xfconf/xfce-perchannel-xml && cp "$AQUI/os/raiz/etc/xdg/xfce4/xfconf/xfce-perchannel-xml/"*.xml /etc/xdg/xfce4/xfconf/xfce-perchannel-xml/
mkdir -p /usr/share/athena-os /usr/share/athena/web && cp "$AQUI/os/raiz/usr/share/athena-os/thunar-uca.xml" /usr/share/athena-os/
cp -r "$AQUI/athena/web/fontes" /usr/share/athena/web/
mkdir -p /usr/share/icons/hicolor/scalable/apps && cp "$AQUI/os/raiz/usr/share/icons/hicolor/scalable/apps/athena-system.svg" /usr/share/icons/hicolor/scalable/apps/
cp "$AQUI"/os/raiz/usr/local/bin/athena-* /usr/local/bin/ 2>/dev/null; chmod +x /usr/local/bin/athena-*
python3 /usr/local/bin/athena-apps-padrao
cat /etc/gtk-3.0/settings.ini; fc-match Rajdhani
# Openbox como no sistema (tema, título com ícone, letra)
cp /etc/xdg/openbox/rc.xml /tmp/rc.xml
python3 - <<'PY'
import re
p="/tmp/rc.xml"; s=open(p).read()
s = re.sub(r"(<theme>\s*<name>)[^<]*(</name>)", r"\g<1>Athena\g<2>", s, count=1, flags=re.S)
s = re.sub(r"(<titleLayout>)[^<]*(</titleLayout>)", r"\g<1>NLIC\g<2>", s, count=1, flags=re.S)
s = re.sub(r"(<font place=\"ActiveWindow\">\s*<name>)[^<]*(</name>\s*<size>)[^<]*(</size>)", r"\g<1>Rajdhani\g<2>12\g<3>", s, count=1, flags=re.S)
s = re.sub(r"(<font place=\"InactiveWindow\">\s*<name>)[^<]*(</name>\s*<size>)[^<]*(</size>)", r"\g<1>Rajdhani\g<2>12\g<3>", s, count=1, flags=re.S)
open(p,"w").write(s)
PY
chmod 644 /tmp/rc.xml
# um usuário comum, com cada tipo de arquivo (como o Senhor teria)
useradd -m -s /bin/bash renan 2>/dev/null
cat > /tmp/sessao.sh <<'S'
set -u
cd "$HOME"; mkdir -p Downloads Documentos Imagens Música Vídeos Área\ de\ trabalho "Feitos pela Athena" .config/gtk-3.0 .local/share/Trash/files .local/share/Trash/info
D=Downloads
convert -size 640x400 gradient:'#0b3a4a'-'#4fd8ff' "$D/paisagem.png"
convert -size 400x400 plasma:fractal "$D/foto da praia.jpg"
convert -size 300x200 xc:'#071018' -fill '#4fd8ff' -draw 'circle 150,100 150,30' "Imagens/esfera.png"
ffmpeg -loglevel quiet -f lavfi -i testsrc=duration=2:size=320x240:rate=10 "$D/vídeo do celular.mp4"
ffmpeg -loglevel quiet -f lavfi -i sine=frequency=440:duration=2 "$D/música.mp3"
python3 - <<'P'
import zipfile,os
D="Downloads"
def office(nome, tipo):
    z=zipfile.ZipFile(os.path.join(D,nome),"w")
    z.writestr("[Content_Types].xml",'<?xml version="1.0"?><Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Override PartName="/x" ContentType="%s"/></Types>'%tipo)
    z.writestr("x","x"*500); z.close()
office("documento.docx","application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml")
office("planilha.xlsx","application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml")
office("apresentação.pptx","application/vnd.openxmlformats-officedocument.presentationml.presentation.main+xml")
open(os.path.join(D,"Discord.deb"),"wb").write(b"!<arch>\ndebian-binary   0           0     0     100644  4         `\n2.0\n"+b"\0"*4000)
open(os.path.join(D,"script.py"),"w").write("print('olá, Senhor')\n"*20)
open(os.path.join(D,"site.html"),"w").write("<!doctype html><h1>Athena</h1>"*10)
open(os.path.join(D,"notas.txt"),"w").write("lista de compras\n"*30)
pdf=b"%PDF-1.4\n1 0 obj<</Type/Catalog/Pages 2 0 R>>endobj 2 0 obj<</Type/Pages/Kids[3 0 R]/Count 1>>endobj 3 0 obj<</Type/Page/Parent 2 0 R/MediaBox[0 0 300 400]/Contents 4 0 R/Resources<</Font<</F1 5 0 R>>>>>>endobj 4 0 obj<</Length 60>>stream\nBT /F1 24 Tf 40 300 Td (Relatorio) Tj ET\nendstream endobj 5 0 obj<</Type/Font/Subtype/Type1/BaseFont/Helvetica>>endobj\ntrailer<</Root 1 0 R>>\n%%EOF\n"
open(os.path.join(D,"relatório.pdf"),"wb").write(pdf)
z=zipfile.ZipFile(os.path.join(D,"projeto.zip"),"w"); z.writestr("a.txt","x"*300); z.close()
P
mkdir -p "$D/Fotos da viagem" "$D/Trabalhos"; cp "$D/foto da praia.jpg" "$D/Fotos da viagem/"
cp Imagens/esfera.png "Feitos pela Athena/logo da Esquadro.png"; cp Downloads/notas.txt "Feitos pela Athena/roteiro.md"
: > .config/gtk-3.0/bookmarks
for d in Downloads Documentos Imagens Música Vídeos "Feitos pela Athena"; do printf 'file://%s %s\n' "$(python3 -c 'import sys,urllib.parse;print(urllib.parse.quote(sys.argv[1]))' "$HOME/$d")" "$d" >> .config/gtk-3.0/bookmarks; done
export DISPLAY=:99 LANG=pt_BR.UTF-8 LC_ALL=pt_BR.UTF-8 NO_AT_BRIDGE=1
eval "$(dbus-launch --sh-syntax)"
xsetroot -solid '#03070a'
openbox --config-file /tmp/rc.xml >/dev/null 2>&1 & sleep 1
/usr/lib/x86_64-linux-gnu/tumbler-1/tumblerd >/dev/null 2>&1 &
thunar --daemon >/dev/null 2>&1 & sleep 2
thunar "$HOME/Downloads" >/dev/null 2>&1 & sleep 8
W="$(xdotool search --class Thunar | tail -1)"
xdotool windowsize "$W" 1100 640 windowmove "$W" 133 60; sleep 3
F="$SAIDA"
shot() { sleep "${2:-1.2}"; import -window root "$F/$1.png"; }
shot 1-pasta 2
# o botão estranho ao lado da busca: qual é?
xdotool mousemove 1168 122; shot 2-botao-misterio 2.5
xdotool mousemove 700 600
# selecionar um arquivo (a seleção não pode apagar o ícone)
xdotool mousemove 692 205 click 1; shot 3-selecionado
# botão direito num arquivo comum (Perguntar à Athena)
xdotool mousemove 692 205 click 3; shot 4-botao-direito-arquivo; xdotool key Escape; sleep .4
# botão direito no .deb (Instalar programa)
xdotool mousemove 828 205 click 1 click 3; shot 5-botao-direito-deb; xdotool key Escape; sleep .4
# busca
xdotool key ctrl+f; sleep .5; xdotool type --delay 40 "Discord"; shot 6-busca 1.5
xdotool key Escape; sleep .5; xdotool key Escape; sleep .5
# o menu ☰
xdotool mousemove 160 122 click 1; shot 7-menu; xdotool key Escape; sleep .4
# lista de detalhes
xdotool key ctrl+2; shot 8-lista 1.5; xdotool key ctrl+1; sleep .5
# a pasta Feitos pela Athena
xdotool key ctrl+l; sleep .4; xdotool type --delay 20 "$HOME/Feitos pela Athena"; xdotool key Return; shot 9-feitos 2.5
# propriedades de um arquivo
xdotool key ctrl+l; sleep .4; xdotool type --delay 20 "$HOME/Downloads"; xdotool key Return; sleep 2
xdotool mousemove 692 205 click 1; sleep .4; xdotool key alt+Return; shot 10-propriedades 2; xdotool key Escape; sleep .6
# apagar de vez (Shift+Delete pergunta)
xdotool mousemove 692 205 click 1; sleep .3; xdotool key shift+Delete; shot 11-apagar 1.5; xdotool key Escape; sleep .5
# renomear (F2)
xdotool mousemove 692 205 click 1; sleep .3; xdotool key F2; shot 12-renomear 1.5; xdotool key Escape; sleep .5
# clique segurado (a área toda não pode ficar ciano) e janela sem foco (o ícone selecionado não pode escurecer)
xdotool mousemove 828 205 mousedown 1; shot 14-segurando .8; xdotool mouseup 1
xdotool mousemove 828 205 click 1; sleep .3; xsetroot -name x; xdotool mousemove 60 400 click 1; shot 15-sem-foco 1
xdotool search --class Thunar windowactivate 2>/dev/null; sleep .5
# a lixeira
xdotool mousemove 692 205 click 1; sleep .3; xdotool key Delete; sleep 1; xdotool mousemove 200 265 click 1; shot 13-lixeira 2
S
chmod 755 /tmp/sessao.sh
Xvfb :99 -screen 0 1366x768x24 >/dev/null 2>&1 & sleep 2
runuser -u renan -- env SAIDA="$SAIDA" HOME=/home/renan bash /tmp/sessao.sh
ls -la "$SAIDA"
