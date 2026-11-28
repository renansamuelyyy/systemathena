#!/usr/bin/env bash
# Prévia da área de trabalho nova (athena-shell + picom + Openbox + a tela da Athena no Chromium) num Debian 13 sem
# tela: prints e vídeo do sistema de verdade (barras transparentes, vidro, pop-ups, JARVIS, estilo macOS, tema escuro).
set -u
AQUI="$(cd "$(dirname "$0")/../.." && pwd)"
SAIDA="${SAIDA:-$AQUI/previa}"; mkdir -p "$SAIDA"; chmod 777 "$SAIDA"
R="$AQUI/os/raiz"
mkdir -p /usr/share/athena-os && cp "$R/usr/share/athena-os/picom.conf" /usr/share/athena-os/
cp "$R"/usr/local/bin/athena-* /usr/local/bin/; chmod +x /usr/local/bin/athena-*
sed -n "/^python3 - <<'PY'/,/^PY$/p" "$AQUI/os/ganchos/0200-athena.hook.chroot" | sed '1d;$d' > /tmp/gancho_rc.py
python3 /tmp/gancho_rc.py || echo "AVISO: gancho do rc.xml falhou"
useradd -m -s /bin/bash renan 2>/dev/null
cp -r "$AQUI/athena" /home/renan/athena && rm -f /home/renan/athena/.env && chown -R renan: /home/renan/athena
python3 -m venv /opt/athena-venv && /opt/athena-venv/bin/pip install -q -r /home/renan/athena/requirements.txt >/dev/null 2>&1
echo "== venv: $(/opt/athena-venv/bin/python -c 'import flask; print("flask ok")')"
cat > /tmp/sessao.sh <<'S'
set -u
export DISPLAY=:99 LANG=pt_BR.UTF-8 LC_ALL=pt_BR.UTF-8 NO_AT_BRIDGE=1 WEBKIT_DISABLE_DMABUF_RENDERER=1
eval "$(dbus-launch --sh-syntax)"
F="$SAIDA"; cd "$HOME"; mkdir -p .cache Downloads
echo 1 > .cache/athena-escala
openbox >/dev/null 2>&1 & sleep 1.5
picom --config /usr/share/athena-os/picom.conf --backend glx --log-level warn > "$F/picom.log" 2>&1 & sleep 2
pgrep -x picom >/dev/null && echo "PICOM OK" || echo "PICOM CAIU"
# a Athena (modo sistema de verdade: as janelas do X11 aparecem na barra)
( cd athena && ATHENA_SISTEMA=1 PORT=8080 WEATHER_CITY=Recife /opt/athena-venv/bin/python web_ui.py > "$F/athena.log" 2>&1 & )
for i in $(seq 1 80); do curl -fs -o /dev/null http://127.0.0.1:8080/api/os/vivo && break; sleep 0.5; done
curl -s -X POST -H 'Content-Type: application/json' -d '{"primeira_vez_ok":true}' http://127.0.0.1:8080/api/os/opcoes >/dev/null
chromium --app=http://127.0.0.1:8080/ --class=AthenaSystem --user-data-dir=$HOME/.config/athena-tela --window-position=0,0 --window-size=1366,768 \
  --no-first-run --no-default-browser-check --disable-gpu --no-sandbox >/dev/null 2>&1 &
sleep 8
wmctrl -x -r AthenaSystem -b add,below 2>/dev/null
# o shell novo
/usr/bin/python3 /usr/local/bin/athena-shell > "$F/athena-shell.log" 2>&1 & SH=$!
sleep 9
kill -0 $SH 2>/dev/null && echo "ATHENA-SHELL RODANDO" || { echo "ATHENA-SHELL CAIU"; cat "$F/athena-shell.log"; }
curl -s http://127.0.0.1:8080/api/os/shell/host; echo
xprop -root _NET_WORKAREA
cmd() { curl -s -X POST -H 'Content-Type: application/json' -d "{\"comando\":\"$1\"}" http://127.0.0.1:8080/api/os/shell/comando >/dev/null; }
prefs() { curl -s -X POST -H 'Content-Type: application/json' -d "$1" http://127.0.0.1:8080/api/os/shell/prefs >/dev/null; }
foto() { import -window root "$F/$1.png"; }
ffmpeg -loglevel error -f x11grab -framerate 30 -video_size 1366x768 -i :99 -t 75 -pix_fmt yuv420p -c:v libx264 -preset veryfast -crf 24 "$F/filme.mp4" &
sleep 1
foto s01-area-de-trabalho
thunar "$HOME/Downloads" >/dev/null 2>&1 & sleep 3
mousepad >/dev/null 2>&1 & sleep 3
foto s02-dois-apps
cmd central; sleep 0.12; foto s03a-central-abrindo; sleep 1.5; foto s03-central; cmd fechar; sleep 1
cmd menu_iniciar; sleep 1.8; foto s04-menu; xdotool type --delay 90 "terminal"; sleep 1.2; foto s05-busca; xdotool key Escape; sleep 1
cmd calendario; sleep 1.5; foto s06-calendario; cmd fechar; sleep 1
cmd alternador; sleep 1.2; foto s07-alt-tab; cmd fechar; sleep 1
cmd jarvis; sleep 1.8; foto s08-jarvis; xdotool key Escape; sleep 1.5; foto s09-de-volta
prefs '{"estilo":"mac"}'; sleep 5; foto s10-macos
D=$(xdotool search --class AthenaBarra 2>/dev/null | tail -1)
xdotool mousemove 683 740; sleep 0.3; xdotool mousemove 640 740; sleep 0.6; foto s11-doca-ampliando; xdotool mousemove 683 300; sleep 1
cmd central; sleep 1.6; foto s12-central-mac; cmd fechar; sleep 1
prefs '{"tema":"escuro"}'; sleep 4; foto s13-escuro
cmd menu_iniciar; sleep 1.8; foto s14-menu-escuro; xdotool key Escape; sleep 1
prefs '{"estilo":"athena","tema":"claro"}'; sleep 5; foto s15-athena-claro
wait
echo "== janelas"; wmctrl -lx
echo "== log do shell"; tail -40 "$F/athena-shell.log"
S
chmod +x /tmp/sessao.sh
Xvfb :99 -screen 0 1366x768x24 +extension GLX +extension RANDR >/dev/null 2>&1 & sleep 2
chown -R renan: "$SAIDA"
su renan -c "SAIDA=$SAIDA bash /tmp/sessao.sh" 2>&1 | tee "$SAIDA/sessao.log"
