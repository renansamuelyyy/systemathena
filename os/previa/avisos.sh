#!/usr/bin/env bash
# Prévia da fase 6 num Debian 13 sem tela: as notificações dos apps (dunst com a cara da Athena, picom),
# e os ajudantes de root de verdade (desinstalar, correções de segurança, tampa) + o código Python da Athena.
set -u
AQUI="$(cd "$(dirname "$0")/../.." && pwd)"
SAIDA="${SAIDA:-$AQUI/previa}"; mkdir -p "$SAIDA"; chmod 777 "$SAIDA"
R="$AQUI/os/raiz"; F="$SAIDA"
mkdir -p /usr/share/athena-os /usr/share/fonts/truetype/athena
cp "$R/usr/share/athena-os/"{picom.conf,dunstrc} /usr/share/athena-os/
cp "$AQUI/athena/web/fontes/"*.ttf /usr/share/fonts/truetype/athena/ 2>/dev/null; fc-cache -f >/dev/null 2>&1
cp "$R"/usr/local/bin/athena-* /usr/local/bin/; chmod +x /usr/local/bin/athena-*
echo "== fontes"; fc-list | grep -i rajdhani | head -3
echo "== dunst"; dunst --version

# ---------------------------------------------------------------- 1) os ajudantes de root (como o sudo chamaria)
echo; echo "================ athena-desinstalar"
dpkg-query -W -f='${db:Status-Abbrev} ${Package}\n' | awk '$1 ~ /^i/ {print $2}' | sed 's/:.*//' | sort -u > /usr/share/athena-os/pacotes-base.list
echo "base: $(wc -l < /usr/share/athena-os/pacotes-base.list) pacotes"
DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends cowsay sl >/dev/null && echo "instalei cowsay e sl (programas do Senhor)"
echo "-- tirar cowsay (deve sair):"; athena-desinstalar cowsay; echo "rc=$?"; dpkg -s cowsay >/dev/null 2>&1 && echo "FALHOU: cowsay ainda está" || echo "OK: cowsay saiu"
echo "-- tirar openbox (deve recusar):"; athena-desinstalar openbox; echo "rc=$?"; dpkg -s openbox >/dev/null 2>&1 && echo "OK: openbox continua" || echo "FALHOU: openbox saiu!"
echo "-- tirar libc6 (deve recusar):"; athena-desinstalar libc6; echo "rc=$?"
echo "-- nome malicioso (deve recusar):"; athena-desinstalar 'sl;rm -rf /'; echo "rc=$?"
echo "-- sem a lista (deve recusar):"; mv /usr/share/athena-os/pacotes-base.list /tmp/b; athena-desinstalar sl; echo "rc=$?"; mv /tmp/b /usr/share/athena-os/pacotes-base.list
echo; echo "================ athena-seguranca"
athena-seguranca auto off; grep Unattended-Upgrade\ /etc/apt/apt.conf.d/21athena-seguranca; athena-seguranca auto on; grep 'Periodic::Unattended' /etc/apt/apt.conf.d/21athena-seguranca
apt-config dump | grep -E 'Periodic::Unattended-Upgrade|Origins-Pattern' | head -8
echo "-- agora:"; timeout 600 athena-seguranca agora; echo "rc=$?"; cat /var/lib/athena-os/seguranca.json 2>/dev/null
echo "-- modo errado:"; athena-seguranca 'agora; id'; echo "rc=$?"
echo; echo "================ athena-energia"
athena-energia tampa bloquear; cat /etc/systemd/logind.conf.d/50-athena-tampa.conf; athena-energia tampa xx; echo "rc=$?"

# ---------------------------------------------------------------- 2) a sessão com os avisos
useradd -m -s /bin/bash renan 2>/dev/null
cat > /tmp/sessao.sh <<'S'
set -u
export DISPLAY=:99 LANG=pt_BR.UTF-8 LC_ALL=pt_BR.UTF-8 NO_AT_BRIDGE=1
eval "$(dbus-launch --sh-syntax)"
cd "$HOME"; mkdir -p .config/dunst; cp /usr/share/athena-os/dunstrc .config/dunst/dunstrc
openbox >/dev/null 2>&1 & sleep 1.2
feh --class AthenaSystem -x -F "$FUNDO" >/dev/null 2>&1 & sleep 1.2
picom --config /usr/share/athena-os/picom.conf --backend xrender --log-level warn > "$F/picom.log" 2>&1 & sleep 1.5
dunst > "$F/dunst.log" 2>&1 & sleep 1.2
ffmpeg -loglevel error -f x11grab -framerate 30 -video_size 1366x768 -i :99 -t 14 -pix_fmt yuv420p -c:v libx264 -preset veryfast -crf 24 "$F/filme.mp4" & FF=$!
sleep 0.8
notify-send -a Discord -i discord "Morlsara" "bora jogar hoje? a Cassandra já entrou"; sleep 0.12; import -window root "$F/b0-entrando.png"; sleep 1.4
notify-send -a Telegram -i telegram "Grupo da família" "📷 Foto"; sleep 1.2
notify-send -a Firefox -i firefox -h int:value:62 "Baixando relatorio.pdf" "62% · 3,1 MB de 5 MB"; sleep 1.6
import -window root "$F/b1-tres.png"
notify-send -u critical -a "Athena System" -i dialog-warning "Bateria em 5%" "Ligue o carregador agora."; sleep 1.6
import -window root "$F/b2-critico.png"
# o código da Athena lendo o histórico (painel rápido) e o "não perturbe"
cd "$ATHENA" && python3 -c "
import sys, json; sys.path[:0]=['ferramentas','nucleo','.']
import servicos_os as S
n = S.notificacoes(); print('historico:', len(n['lista']), 'avisos; pausado =', n['pausado'])
for x in n['lista']: print('  -', x['app'], '|', x['titulo'], '|', x['texto'][:40], '|', x['urgencia'])
print('nao perturbe on:', S.nao_perturbe(True))
" ; cd "$HOME"
notify-send -a Discord -i discord "Morlsara" "(este não pode aparecer: não perturbe)"; sleep 1.2
import -window root "$F/b3-nao-perturbe.png"
cd "$ATHENA" && python3 -c "
import sys; sys.path[:0]=['ferramentas','nucleo','.']
import servicos_os as S
print('nao perturbe off:', S.nao_perturbe(False))
print('bluetooth (sem adaptador aqui):', S.bluetooth())
t = S.tarefas(); import time; time.sleep(1.2); t = S.tarefas()
print('tarefas: cpu', t['cpu'], '% · ram', t['ram_usada'], 'de', t['ram_total'], 'GB')
for g in t['grupos'][:8]: print('  -', g['nome'], g['cpu'], '%', g['mb'], 'MB', 'processos', g['processos'], 'sistema' if g['sistema'] else '', 'janela' if g['janela'] else '')
print('energia:', S.energia())
" ; cd "$HOME"
sleep 1.4; import -window root "$F/b4-depois.png"
xdotool mousemove 1180 110 click 1; sleep 0.6; import -window root "$F/b5-clique.png"
wait $FF
dunstctl history | head -c 600; echo
S
chmod 755 /tmp/sessao.sh
Xvfb :99 -screen 0 1366x768x24 >/dev/null 2>&1 & sleep 2
su renan -c "SAIDA='$SAIDA' F='$F' FUNDO='$AQUI/os/previa/fundo-athena.png' ATHENA='$AQUI/athena' bash /tmp/sessao.sh" 2>&1 | tail -60
ls -la "$F"
