#!/usr/bin/env bash
# O que acontece ao abrir cada tipo de arquivo no gerenciador de arquivos (dois cliques), num Debian 13 como o do Athena System.
set -u
AQUI="$(cd "$(dirname "$0")/../.." && pwd)"
SAIDA="${SAIDA:-$AQUI/previa}"; mkdir -p "$SAIDA"; chmod 777 "$SAIDA"
R="$AQUI/os/raiz"
cp -r "$R/usr/share/themes/Athena" "$R/usr/share/themes/Athena-Efeitos" /usr/share/themes/
cp -r "$R/etc/gtk-3.0" "$R/etc/firefox-esr" "$R/etc/firefox" /etc/
mkdir -p /etc/xdg/xfce4/xfconf/xfce-perchannel-xml && cp "$R/etc/xdg/xfce4/xfconf/xfce-perchannel-xml/"*.xml /etc/xdg/xfce4/xfconf/xfce-perchannel-xml/
mkdir -p /usr/share/athena-os /usr/share/athena/web /usr/share/gtksourceview-4/styles /usr/share/glib-2.0/schemas /usr/share/applications
cp "$R/usr/share/athena-os/"* /usr/share/athena-os/ 2>/dev/null
cp "$R/usr/share/applications/"*.desktop /usr/share/applications/; mkdir -p /usr/share/thumbnailers; cp "$R/usr/share/thumbnailers/"* /usr/share/thumbnailers/
cp "$R/usr/share/gtksourceview-4/styles/athena.xml" /usr/share/gtksourceview-4/styles/; cp "$R/usr/share/glib-2.0/schemas/90_athena.gschema.override" /usr/share/glib-2.0/schemas/
cp -r "$AQUI/athena/web/fontes" /usr/share/athena/web/
cp "$R"/usr/local/bin/athena-* /usr/local/bin/; chmod +x /usr/local/bin/athena-*
python3 /usr/local/bin/athena-apps-padrao
echo "== mimeapps"; cat /etc/xdg/mimeapps.list | head -80
sed -n "/^python3 - <<'PY'/,/^PY$/p" "$AQUI/os/ganchos/0200-athena.hook.chroot" | sed '1d;$d' > /tmp/gancho_rc.py; python3 /tmp/gancho_rc.py >/dev/null 2>&1
useradd -m -s /bin/bash renan 2>/dev/null
cat > /tmp/sessao.sh <<'S'
set -u
cd "$HOME"; T="$HOME/Testes"; mkdir -p "$T" .config/gtk-3.0 .config/tumbler; cp /usr/share/athena-os/tumbler.rc .config/tumbler/
export DISPLAY=:99 LANG=pt_BR.UTF-8 LC_ALL=pt_BR.UTF-8 NO_AT_BRIDGE=1
eval "$(dbus-launch --sh-syntax)"
F="$SAIDA"
# ---------------- os arquivos de teste (de verdade quando dá)
convert -size 800x500 gradient:'#0b3a4a'-'#4fd8ff' -pointsize 40 -fill white -annotate +40+80 "Foto de teste" "$T/foto.jpg"
convert "$T/foto.jpg" "$T/imagem.png"; convert "$T/foto.jpg" "$T/animacao.gif"; convert "$T/foto.jpg" "$T/imagem.webp" 2>/dev/null || cp "$T/imagem.png" "$T/imagem.webp"
printf '<svg xmlns="http://www.w3.org/2000/svg" width="300" height="300"><circle cx="150" cy="150" r="120" fill="#4fd8ff"/></svg>' > "$T/desenho.svg"
convert -size 595x842 xc:white -fill black -pointsize 30 -annotate +60+120 "Relatório de teste" -annotate +60+180 "Página 1" "$T/documento.pdf" 2>/dev/null
[ -s "$T/documento.pdf" ] || python3 - "$T/documento.pdf" <<'P'
import sys
pdf=b"%PDF-1.4\n1 0 obj<</Type/Catalog/Pages 2 0 R>>endobj 2 0 obj<</Type/Pages/Kids[3 0 R]/Count 1>>endobj 3 0 obj<</Type/Page/Parent 2 0 R/MediaBox[0 0 300 400]/Contents 4 0 R/Resources<</Font<</F1 5 0 R>>>>>>endobj 4 0 obj<</Length 60>>stream\nBT /F1 24 Tf 40 300 Td (Relatorio) Tj ET\nendstream endobj 5 0 obj<</Type/Font/Subtype/Type1/BaseFont/Helvetica>>endobj\ntrailer<</Root 1 0 R>>\n%%EOF\n"
open(sys.argv[1],"wb").write(pdf)
P
ffmpeg -loglevel quiet -f lavfi -i testsrc=duration=30:size=640x360:rate=25 -f lavfi -i sine=frequency=440:duration=30 -shortest "$T/video.mp4"
ffmpeg -loglevel quiet -i "$T/video.mp4" "$T/video.mkv"
ffmpeg -loglevel quiet -f lavfi -i sine=frequency=440:duration=4 "$T/musica.mp3"
ffmpeg -loglevel quiet -f lavfi -i sine=frequency=330:duration=30 "$T/audio.wav"
printf 'Anotações do Senhor\n\nação, café, você\n' > "$T/notas.txt"
printf '# Título\n\nTexto em **markdown**.\n' > "$T/leia-me.md"
printf 'nome;idade\nRenan;20\nAthena;1\n' > "$T/planilha.csv"
printf '{"athena": true, "versao": 33}\n' > "$T/dados.json"
printf 'print("olá, Senhor")\n' > "$T/script.py"
printf '#!/bin/bash\necho oi\n' > "$T/script.sh"; chmod +x "$T/script.sh"
printf '<!doctype html><meta charset=utf-8><title>Página</title><h1>Página de teste</h1>' > "$T/pagina.html"
python3 - "$T" <<'P'
import zipfile,os,sys,struct
T=sys.argv[1]
def office(nome,tipo,parte):
    z=zipfile.ZipFile(os.path.join(T,nome),"w")
    z.writestr("[Content_Types].xml",f'<?xml version="1.0"?><Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Override PartName="/{parte}" ContentType="{tipo}"/></Types>')
    z.writestr(parte,"<x/>"*50); z.close()
office("texto.docx","application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml","word/document.xml")
office("tabela.xlsx","application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml","xl/workbook.xml")
office("slides.pptx","application/vnd.openxmlformats-officedocument.presentationml.presentation.main+xml","ppt/presentation.xml")
z=zipfile.ZipFile(os.path.join(T,"texto.odt"),"w"); z.writestr("mimetype","application/vnd.oasis.opendocument.text"); z.writestr("content.xml","<x/>"); z.close()
z=zipfile.ZipFile(os.path.join(T,"livro.epub"),"w"); z.writestr("mimetype","application/epub+zip"); z.writestr("META-INF/container.xml","<x/>"); z.close()
z=zipfile.ZipFile(os.path.join(T,"compactado.zip"),"w"); z.writestr("dentro.txt","oi"*100); z.close()
open(os.path.join(T,"programa.exe"),"wb").write(b"MZ"+b"\0"*510+b"PE\0\0"+b"\0"*1500)
open(os.path.join(T,"app.AppImage"),"wb").write(b"\x7fELF\x02\x01\x01\0"+b"\0"*8+struct.pack("<HH",2,62)+b"\0"*2000)
open(os.path.join(T,"filme.torrent"),"wb").write(b"d8:announce30:http://exemplo.com/announce4:infod4:name5:filmeee")
P
(cd /tmp && echo oi > a.txt && tar czf "$T/pacote.tar.gz" a.txt && 7z a -bso0 "$T/compactado.7z" a.txt 2>/dev/null)
mkdir -p /tmp/deb/DEBIAN && printf 'Package: athena-teste\nVersion: 1.0\nArchitecture: all\nMaintainer: Athena <athena@local>\nDescription: Programa de teste\n Um pacote de teste.\n' > /tmp/deb/DEBIAN/control && dpkg-deb -b /tmp/deb "$T/programa.deb" >/dev/null 2>&1
cp /usr/share/athena/web/fontes/Rajdhani-Bold.ttf "$T/fonte.ttf" 2>/dev/null
xorriso -as mkisofs -quiet -o "$T/disco.iso" /tmp/deb 2>/dev/null || dd if=/dev/zero of="$T/disco.iso" bs=1k count=64 2>/dev/null
# ---------------- a sessão
xsetroot -solid '#03070a'
openbox >/dev/null 2>&1 & sleep 1.5
/usr/lib/x86_64-linux-gnu/tumbler-1/tumblerd >/dev/null 2>&1 & thunar --daemon >/dev/null 2>&1 & sleep 2
thunar "$T" >/dev/null 2>&1 & sleep 9
TH=$(xdotool search --class Thunar | tail -1); xdotool windowsize "$TH" 1100 600 windowmove "$TH" 133 80; sleep 1
import -window root "$F/00-pasta.png"
RES="$F/resultado.txt"; : > "$RES"
for arq in $(ls "$T" | sort); do
  p="$T/$arq"
  mime=$(xdg-mime query filetype "$p" 2>/dev/null)
  padrao=$(xdg-mime query default "$mime" 2>/dev/null)
  antes=$(wmctrl -l | awk '{print $1}' | sort)
  # como dois cliques: o próprio Thunar abre o arquivo (programa padrão, ou ele pergunta). Pela barra de endereço dele.
  setsid gio open "$p" > /tmp/gio.err 2>&1 < /dev/null & sleep 0.6; ERRO="$(head -c 200 /tmp/gio.err | tr '\n' ' ')"
  case "$padrao" in firefox*) sleep 11 ;; *) sleep 5 ;; esac
  depois=$(wmctrl -lx | sort)
  novas=$(echo "$depois" | while read -r id d c h t; do echo "$antes" | grep -qx "$id" || echo "$id|$c|$t"; done)
  nome="$(echo "$arq" | tr ' .' '__')"
  import -window root "$F/t-$nome.png"
  echo "$arq | $mime | padrão: ${padrao:-NENHUM} | abriu: $(echo "$novas" | cut -d'|' -f2,3 | tr '\n' ';') ${ERRO:+| erro: $ERRO}" | tee -a "$RES"
  for id in $(echo "$novas" | cut -d'|' -f1); do wmctrl -ic "$id" 2>/dev/null; done
  sleep 1.2
  for id in $(echo "$novas" | cut -d'|' -f1); do xdotool windowkill "$id" 2>/dev/null; done
  pkill -x mpv 2>/dev/null; pkill -x ristretto 2>/dev/null; pkill -x xarchiver 2>/dev/null; pkill -f gdebi 2>/dev/null; pkill -x mousepad 2>/dev/null
  sleep 0.6
done
echo "== RESULTADO"; cat "$RES"
S
chmod 755 /tmp/sessao.sh
Xvfb :99 -screen 0 1366x768x24 >/dev/null 2>&1 & sleep 2
runuser -u renan -- env SAIDA="$SAIDA" HOME=/home/renan bash /tmp/sessao.sh
