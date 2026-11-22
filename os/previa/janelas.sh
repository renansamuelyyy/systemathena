#!/usr/bin/env bash
# Prévia das janelas flutuantes (picom + Openbox + tema Athena) num Debian 13 sem tela: prints, vídeo e o log do picom.
set -u
AQUI="$(cd "$(dirname "$0")/../.." && pwd)"
SAIDA="${SAIDA:-$AQUI/previa}"; mkdir -p "$SAIDA"; chmod 777 "$SAIDA"
R="$AQUI/os/raiz"
cp -r "$R/usr/share/themes/Athena" "$R/usr/share/themes/Athena-Efeitos" /usr/share/themes/
cp -r "$R/etc/gtk-3.0" /etc/
mkdir -p /etc/xdg/xfce4/xfconf/xfce-perchannel-xml && cp "$R/etc/xdg/xfce4/xfconf/xfce-perchannel-xml/"*.xml /etc/xdg/xfce4/xfconf/xfce-perchannel-xml/
mkdir -p /usr/share/athena-os /usr/share/athena/web && cp "$R/usr/share/athena-os/"{thunar-uca.xml,picom.conf} /usr/share/athena-os/
cp -r "$AQUI/athena/web/fontes" /usr/share/athena/web/
cp "$R"/usr/local/bin/athena-* /usr/local/bin/; chmod +x /usr/local/bin/athena-*
mkdir -p /usr/share/gtksourceview-4/styles /usr/share/glib-2.0/schemas; cp "$R/usr/share/gtksourceview-4/styles/athena.xml" /usr/share/gtksourceview-4/styles/; cp "$R/usr/share/glib-2.0/schemas/90_athena.gschema.override" /usr/share/glib-2.0/schemas/
python3 /usr/local/bin/athena-apps-padrao; ls /usr/share/glib-2.0/schemas | grep -i mousepad; gsettings list-recursively org.xfce.mousepad.preferences.view 2>&1 | head -40
# o rc.xml do Openbox como o gancho da ISO monta (atalhos, regras da Athena, tema)
sed -n "/^python3 - <<'PY'/,/^PY$/p" "$AQUI/os/ganchos/0200-athena.hook.chroot" | sed '1d;$d' > /tmp/gancho_rc.py
python3 /tmp/gancho_rc.py || echo "AVISO: gancho do rc.xml falhou"
echo "== picom"; picom --version
useradd -m -s /bin/bash renan 2>/dev/null
cat > /tmp/sessao.sh <<'S'
set -u
cd "$HOME"; mkdir -p Downloads Documentos Imagens "Feitos pela Athena" .config/gtk-3.0
for i in 1 2 3; do convert -size 400x260 plasma:fractal "Downloads/foto $i.jpg"; done
printf 'Lista de ideias da Athena\n\n- janelas flutuantes\n- cantos redondos\n- animações a 144 Hz\n' > Downloads/ideias.txt
mkdir -p "Downloads/Projetos" "Downloads/Músicas"
export DISPLAY=:99 LANG=pt_BR.UTF-8 LC_ALL=pt_BR.UTF-8 NO_AT_BRIDGE=1
eval "$(dbus-launch --sh-syntax)"
F="$SAIDA"
# 1) o picom aceita a configuração? (diagnóstico com os dois modos)
for be in glx xrender; do echo "== diagnostico $be"; timeout 10 picom --config /usr/share/athena-os/picom.conf --backend $be --diagnostics 2>&1 | head -60; done
# 2) a sessão: Openbox + fundo da Athena (uma janela com a classe AthenaSystem, como o Chrome dela)
openbox >/dev/null 2>&1 & sleep 1.5
feh --class AthenaSystem -x -F "$FUNDO" >/dev/null 2>&1 & sleep 1.5
# 3) os efeitos. O OpenGL daqui é por software (sem placa): só confere se a configuração carrega sem erro;
#    o filme usa o modo simples (xrender), que é o mesmo desenho
picom --config /usr/share/athena-os/picom.conf --backend glx --log-level warn > "$F/picom-glx.log" 2>&1 & PG=$!; sleep 3
kill -0 $PG 2>/dev/null && echo "PICOM GLX OK (carregou)" || echo "PICOM GLX CAIU"; kill $PG 2>/dev/null; sleep 1
grep -v "vsync" "$F/picom-glx.log" | grep -E "ERROR|WARN" && echo "^ avisos da configuração" || echo "configuração sem avisos"
athena-efeitos liga; echo "estado: $(cat $HOME/.cache/athena-efeitos)"; tail -20 "$HOME/.cache/athena-efeitos.log"
# 4) o rc.xml do usuário pelo próprio código da Athena (janelas soltas, tema com efeitos, Super+setas)
cd "$ATHENA" && python3 -c "
import sys; sys.path[:0]=['ferramentas','nucleo','.']
import athena_os as A; A.aplicar_openbox(); print('rc ok')" ; cd "$HOME"
grep -o '<name>Athena[^<]*</name>' .config/openbox/rc.xml | head -2; grep -c 'athena-janelas' .config/openbox/rc.xml; grep -o "<margins>.*</margins>" .config/openbox/rc.xml; xprop -root _NET_WORKAREA; gsettings get org.xfce.mousepad.preferences.view color-scheme
sleep 1
# 5) o filme: abrir, segundo app, menu, minimizar para o dock, voltar, encaixar, fechar, maximizar
ffmpeg -loglevel error -f x11grab -framerate 30 -video_size 1366x768 -i :99 -t 17 -pix_fmt yuv420p -c:v libx264 -preset veryfast -crf 26 "$F/filme.mp4" &
FF=$!; sleep 1
thunar "$HOME/Downloads" >/dev/null 2>&1 & sleep 0.45; import -window root "$F/a1-abrindo.png"; sleep 2.3
import -window root "$F/a2-aberto.png"
mousepad "$HOME/Downloads/ideias.txt" >/dev/null 2>&1 & sleep 2.6
import -window root "$F/a3-duas.png"
T=$(xdotool search --class Thunar | tail -1); M=$(xdotool search --class Mousepad | tail -1)
xdotool windowactivate --sync "$T"; sleep .4
eval $(xdotool getwindowgeometry --shell "$T"); xdotool mousemove $((X+WIDTH/2)) $((Y+HEIGHT/2)) click 3; sleep 0.25; import -window root "$F/a4-menu.png"; sleep 0.8; xdotool key Escape; sleep .6
xdotool windowminimize "$M"; sleep 0.13; import -window root "$F/a5-minimizando.png"; sleep 1.4
wmctrl -i -a "$M"; sleep 1.6
xdotool windowactivate --sync "$T"; xdotool key super+Left; sleep .8; xdotool windowactivate --sync "$M"; xdotool key super+Right; sleep 1.2
import -window root "$F/a6-lado-a-lado.png"
xdotool windowactivate --sync "$M"; xdotool key ctrl+q; sleep .09; import -window root "$F/a7-fechando.png"; sleep 1.2
xdotool windowactivate --sync "$T"; xdotool key super+Up; sleep 1.2; import -window root "$F/a8-maximizado.png"
wait $FF
ls -la "$F"
S
chmod 755 /tmp/sessao.sh
Xvfb :99 -screen 0 1366x768x24 +extension GLX +extension Composite >/dev/null 2>&1 & sleep 2
runuser -u renan -- env SAIDA="$SAIDA" HOME=/home/renan FUNDO="$AQUI/os/previa/fundo-athena.png" ATHENA="$AQUI/athena" bash /tmp/sessao.sh
