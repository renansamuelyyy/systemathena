#!/usr/bin/env bash
# =====================================================================================================
#  ATHENA SYSTEM · Fase 1 — transforma um Debian 13 mínimo (instalado no pendrive) no sistema da Athena.
#
#  Como usar (depois de instalar o Debian no pendrive, já logado nele, com internet):
#      sudo mount -L ATHENA /mnt && sudo bash /mnt/instalar.sh
#  (ATHENA é o nome que o Senhor deu ao pendrive pequeno no Rufus; o passo a passo está no LEIA-ME.md)
#
#  O que ele faz, nesta ordem:
#   1. confere se está tudo certo (Debian, internet, usuário)
#   2. liga os repositórios contrib + non-free-firmware (Tor Browser e drivers de Wi-Fi)
#   3. instala o que a Athena precisa: tela (Xorg + Openbox), Google Chrome, Firefox, Tor, som, rede, fontes
#   4. acha a Athena: ao lado deste script OU no disco do Windows (só LENDO, nunca escreve no Windows)
#   5. copia a Athena para /home/<usuário>/athena (com a memória e o .env; sem a .venv do Windows)
#   6. prepara o Python da Athena (.venv nova, para Linux)
#   7. sessão automática: liga → entra sozinho → Athena em tela cheia (e o servidor dela reinicia se cair)
#   8. atalhos de teclado, Firefox como navegador, pasta de arquivos
#   9. protege o boot: o GRUB fica SÓ no pendrive; sem o pendrive, o PC liga no Windows como sempre
#  10. cuidados com o pendrive: menos escrita (noatime, zram, log limitado)
#
#  Pode rodar de novo quando quiser: ele não estraga o que já está feito (e oferece atualizar a Athena).
#  Registro completo: /var/log/athena-system-instalar.log
# =====================================================================================================
set -Eeuo pipefail

VERSAO="1.0 (fase 1)"
LOG=/var/log/athena-system-instalar.log
DIR_SCRIPT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MONTADOS=()

# ------------------------------------------------------------------------------------------- aparência
if [ -t 1 ]; then C="\033[38;5;45m"; V="\033[38;5;85m"; A="\033[38;5;221m"; R="\033[38;5;203m"; N="\033[1m"; Z="\033[0m"; else C=""; V=""; A=""; R=""; N=""; Z=""; fi
titulo() { printf "\n${C}${N}━━ %s${Z}\n" "$*"; }
ok()     { printf "  ${V}✔${Z} %s\n" "$*"; }
info()   { printf "  ${C}·${Z} %s\n" "$*"; }
aviso()  { printf "  ${A}!${Z} %s\n" "$*"; }
falha()  { printf "\n  ${R}${N}✖ %s${Z}\n\n" "$*"; desmonta; exit 1; }
pergunta() {  # pergunta "texto" padrão(s|n) → 0 se sim
  local r p="$2"; printf "  ${A}?${Z} %s [%s] " "$1" "$([ "$p" = s ] && echo "S/n" || echo "s/N")"
  read -r r </dev/tty || r=""; r="${r:-$p}"; [[ "$r" =~ ^[sSyY] ]]
}
desmonta() { local m; for m in "${MONTADOS[@]:-}"; do [ -n "$m" ] && umount "$m" 2>/dev/null && rmdir "$m" 2>/dev/null; done; MONTADOS=(); return 0; }
trap 'printf "\n  ${R}✖ parou na linha %s: %s${Z}\n  O registro completo está em %s. Pode rodar de novo depois de resolver.\n\n" "$LINENO" "$BASH_COMMAND" "$LOG"; desmonta' ERR
trap desmonta EXIT

# ------------------------------------------------------------------------------------------- 1. conferências
[ "${EUID:-$(id -u)}" -eq 0 ] || { echo "Rode com sudo:  sudo bash $0"; exit 1; }
mkdir -p "$(dirname "$LOG")"; exec > >(tee -a "$LOG") 2>&1

printf "${C}${N}"
cat <<'ARTE'

     █████╗ ████████╗██╗  ██╗███████╗███╗   ██╗ █████╗
    ██╔══██╗╚══██╔══╝██║  ██║██╔════╝████╗  ██║██╔══██╗
    ███████║   ██║   ███████║█████╗  ██╔██╗ ██║███████║
    ██╔══██║   ██║   ██╔══██║██╔══╝  ██║╚██╗██║██╔══██║
    ██║  ██║   ██║   ██║  ██║███████╗██║ ╚████║██║  ██║
    ╚═╝  ╚═╝   ╚═╝   ╚═╝  ╚═╝╚══════╝╚═╝  ╚═══╝╚═╝  ╚═╝   S Y S T E M
ARTE
printf "${Z}    instalador ${VERSAO} · $(date '+%d/%m/%Y %H:%M')\n"

titulo "1/10 · Conferindo"
. /etc/os-release
if [ "${ID:-}" != "debian" ]; then
  aviso "este sistema é ${PRETTY_NAME:-desconhecido}; o Athena System foi feito para o Debian 13."
  pergunta "Continuar mesmo assim?" n || exit 1
else
  ok "${PRETTY_NAME}"
fi
[ "$(uname -m)" = "x86_64" ] || aviso "processador $(uname -m): pensado para PCs comuns (x86_64); pode faltar algum pacote."

USUARIO="${SUDO_USER:-}"
if [ -z "$USUARIO" ] || [ "$USUARIO" = "root" ]; then
  USUARIO="$(getent passwd | awk -F: '$3>=1000 && $3<60000 {print $1; exit}')"
fi
[ -n "$USUARIO" ] || falha "não achei o usuário do Senhor (o que foi criado na instalação do Debian)."
CASA="$(getent passwd "$USUARIO" | cut -d: -f6)"
ok "usuário: $USUARIO ($CASA)"
como() { sudo -u "$USUARIO" -H "$@"; }
command -v sudo >/dev/null || falha "falta o sudo. Na instalação do Debian, deixe a senha do root EM BRANCO (o LEIA-ME explica)."

# raiz: precisa ser um pendrive/disco removível? só avisa (dá para instalar num HD também)
RAIZ_DEV="$(findmnt -no SOURCE /)"
RAIZ_DISCO="$(lsblk -no PKNAME "$RAIZ_DEV" 2>/dev/null | head -1)"
if [ -n "$RAIZ_DISCO" ]; then
  info "o sistema está em /dev/$RAIZ_DISCO ($(lsblk -dno SIZE,MODEL "/dev/$RAIZ_DISCO" | xargs)) $( [ "$(cat /sys/block/$RAIZ_DISCO/removable 2>/dev/null)" = 1 ] && echo '· removível' )"
fi

# ------------------------------------------------------------------------------------------- 2. repositórios
titulo "2/10 · Repositórios"
if [ -f /etc/apt/sources.list ]; then
  sed -i -E 's|^(deb(-src)? cdrom:)|# \1|' /etc/apt/sources.list                 # o "cdrom" da instalação não existe mais
  sed -i -E '/^deb(-src)? .*debian/ { / contrib( |$)/! s/ main( |$)/ main contrib\1/ }' /etc/apt/sources.list
  sed -i -E '/^deb(-src)? .*debian/ { / non-free-firmware( |$)/! s/$/ non-free-firmware/ }' /etc/apt/sources.list
fi
for f in /etc/apt/sources.list.d/*.sources; do
  [ -f "$f" ] || continue
  grep -q "debian" "$f" || continue
  sed -i -E '/^Components:/ { / contrib( |$)/! s/$/ contrib/ }' "$f"
  sed -i -E '/^Components:/ { / non-free-firmware( |$)/! s/$/ non-free-firmware/ }' "$f"
done
export DEBIAN_FRONTEND=noninteractive
info "atualizando a lista de pacotes…"
apt-get update -q >/dev/null || falha "não consegui falar com os servidores do Debian. Confira a internet (cabo, Wi-Fi ou celular roteando) e rode de novo."
ok "main + contrib + non-free-firmware"

# ------------------------------------------------------------------------------------------- 3. pacotes
titulo "3/10 · Instalando os programas (demora uns minutos)"
ESSENCIAIS=(
  xserver-xorg xinit openbox x11-xserver-utils xdotool wmctrl xprintidle unclutter-xfixes   # a tela
  chromium                                                                                  # mostra a Athena (e faz os PDFs)
  firefox-esr firefox-esr-l10n-pt-br                                                        # o navegador do Senhor
  tor                                                                                       # o Modo Tor da Athena
  python3 python3-venv python3-pip                                                          # a Athena
  pipewire-audio wireplumber alsa-utils pavucontrol                                         # som
  network-manager                                                                           # rede (nmtui para Wi-Fi)
  lxterminal pcmanfm mousepad                                                               # terminal, arquivos, bloco de notas
  fonts-noto-core fonts-noto-color-emoji fonts-dejavu-core                                   # fontes
  xdg-utils ntfs-3g rsync curl ca-certificates unzip                                        # utilidades
  brightnessctl upower zram-tools                                                           # brilho, bateria, memória comprimida
)
OPCIONAIS=( torbrowser-launcher firmware-linux firmware-iwlwifi firmware-realtek firmware-atheros firmware-misc-nonfree )
[ -d /sys/firmware/efi ] && ESSENCIAIS+=( efibootmgr )

apt-get install -y -q "${ESSENCIAIS[@]}" >/dev/null || falha "a instalação dos programas falhou (veja $LOG)."
ok "programas essenciais instalados"
for p in "${OPCIONAIS[@]}"; do
  if apt-get install -y -q "$p" >/dev/null 2>&1; then ok "$p"; else aviso "$p não instalou (não é obrigatório)"; fi
done
# Google Chrome: é ele que mostra a Athena (tem o DRM que o player do Spotify exige e o reconhecimento de voz do Google;
# o Chromium do Debian não tem nenhum dos dois). O Chromium fica como reserva e para fazer os PDFs.
if [ "$(uname -m)" = "x86_64" ]; then
  if ! command -v google-chrome-stable >/dev/null; then
    info "baixando o Google Chrome (site oficial do Google)…"
    if curl -fsSL https://dl.google.com/linux/linux_signing_key.pub -o /usr/share/keyrings/google-chrome.asc; then
      echo "deb [arch=amd64 signed-by=/usr/share/keyrings/google-chrome.asc] https://dl.google.com/linux/chrome/deb/ stable main" \
        > /etc/apt/sources.list.d/google-chrome.list
      apt-get update -q >/dev/null 2>&1 || true
    fi
    if apt-get install -y -q google-chrome-stable >/dev/null 2>&1; then ok "Google Chrome (Spotify e voz do Google funcionando)"
    else aviso "o Google Chrome não instalou: a Athena abre no Chromium (o Spotify não toca nele; o YouTube sim)"; fi
  else
    ok "Google Chrome já instalado"
  fi
else
  aviso "processador $(uname -m): sem Google Chrome para ele; a Athena abre no Chromium (sem Spotify)"
fi
# o Tor do sistema não precisa ficar ligado: a Athena liga o dela só quando o Senhor liga o Modo Tor
systemctl disable --now tor.service >/dev/null 2>&1 || true

# ------------------------------------------------------------------------------------------- 4. achar a Athena
titulo "4/10 · Procurando a Athena"
eh_athena() { [ -f "$1/web_ui.py" ] && [ -d "$1/nucleo" ] && [ -d "$1/ferramentas" ] && [ -d "$1/web" ]; }
CANDIDATOS=()
[ -n "${ATHENA_ORIGEM:-}" ] && eh_athena "$ATHENA_ORIGEM" && CANDIDATOS+=("$ATHENA_ORIGEM")
for c in "$DIR_SCRIPT/athena" "$DIR_SCRIPT/.." "$DIR_SCRIPT"; do
  c="$(cd "$c" 2>/dev/null && pwd || true)"
  [ -n "$c" ] && [ "$c" != "$CASA/athena" ] && eh_athena "$c" && CANDIDATOS+=("$c")
done
if [ ${#CANDIDATOS[@]} -eq 0 ]; then
  info "não está no pendrive pequeno; procurando no disco do Windows (só leitura)…"
  while read -r dev fs; do
    [ "$fs" = "ntfs" ] || continue
    m="/mnt/athena-windows-$(basename "$dev")"; mkdir -p "$m"
    if mount -t ntfs3 -o ro "$dev" "$m" 2>/dev/null || mount -t ntfs-3g -o ro "$dev" "$m" 2>/dev/null; then
      MONTADOS+=("$m")
      while read -r w; do
        d="$(dirname "$w")"; eh_athena "$d" && CANDIDATOS+=("$d")
      done < <(find "$m" -maxdepth 7 \( -path "$m/Windows" -o -path "$m/Program Files" -o -path "$m/Program Files (x86)" \
                 -o -path "$m/ProgramData" -o -name AppData -o -name '$Recycle.Bin' -o -name node_modules -o -name .venv \
                 -o -name dados -o -name _antigo -o -name .git \) -prune -o -type f -name web_ui.py -print 2>/dev/null)
    else
      rmdir "$m" 2>/dev/null || true
      aviso "não consegui ler $dev (se o Windows usa BitLocker, copie a pasta athena para o pendrive pequeno)."
    fi
  done < <(lsblk -rpno NAME,FSTYPE)
fi

ORIGEM=""
if [ ${#CANDIDATOS[@]} -eq 1 ]; then
  ORIGEM="${CANDIDATOS[0]}"
elif [ ${#CANDIDATOS[@]} -gt 1 ]; then
  info "achei mais de uma Athena:"
  i=1; for c in "${CANDIDATOS[@]}"; do
    printf "     ${N}%d)${Z} %s  ${C}(mexida em %s%s)${Z}\n" "$i" "$c" "$(date -r "$c/web_ui.py" '+%d/%m/%Y %H:%M')" "$( [ -f "$c/.env" ] && echo ', com .env' )"; i=$((i+1))
  done
  read -r -p "     qual delas? [1] " n </dev/tty || n=1; n="${n:-1}"
  [[ "$n" =~ ^[0-9]+$ ]] && [ "$n" -ge 1 ] && [ "$n" -le ${#CANDIDATOS[@]} ] || falha "opção inválida."
  ORIGEM="${CANDIDATOS[$((n-1))]}"
fi

# ------------------------------------------------------------------------------------------- 5. copiar
titulo "5/10 · Trazendo a Athena"
DESTINO="$CASA/athena"
COPIAR=""
if eh_athena "$DESTINO"; then
  ok "a Athena já está instalada aqui ($DESTINO)"
  if [ -n "$ORIGEM" ]; then
    info "achei também: $ORIGEM"
    printf "     ${N}1)${Z} atualizar só o código (mantém a memória e o .env DAQUI)\n     ${N}2)${Z} copiar tudo de novo (memória e .env de lá substituem os daqui)\n     ${N}3)${Z} não mexer\n"
    read -r -p "     escolha [1] " n </dev/tty || n=1
    case "${n:-1}" in 1) COPIAR=codigo ;; 2) COPIAR=tudo ;; *) COPIAR="" ;; esac
  fi
else
  [ -n "$ORIGEM" ] || falha "não achei a Athena. Copie a pasta 'athena' (a do Windows, com o .env e a pasta dados) para o pendrive pequeno, ao lado do instalar.sh, e rode de novo."
  COPIAR=tudo
fi
EXCLUI=( --exclude '.venv/' --exclude '__pycache__/' --exclude '*.pyc' --exclude '_antigo/' --exclude 'dados/tor/bin/' --exclude 'sistema/*.log' )
if [ "$COPIAR" = tudo ]; then
  info "copiando de $ORIGEM (pode demorar se a pasta dados estiver grande)…"
  mkdir -p "$DESTINO"
  rsync -a --info=stats0 "${EXCLUI[@]}" "$ORIGEM/" "$DESTINO/"
  ok "Athena copiada: $(du -sh "$DESTINO" | cut -f1)$( [ -f "$DESTINO/.env" ] && echo ' · com o .env' || echo ' · SEM .env (as chaves de IA ficam para configurar)' )"
elif [ "$COPIAR" = codigo ]; then
  rsync -a --info=stats0 "${EXCLUI[@]}" --exclude 'dados/' --exclude '.env' "$ORIGEM/" "$DESTINO/"
  ok "código atualizado (memória e .env daqui mantidos)"
fi
desmonta
chown -R "$USUARIO:$USUARIO" "$DESTINO"

# ------------------------------------------------------------------------------------------- 5b. .env
ENV="$DESTINO/.env"
[ -f "$ENV" ] || { [ -f "$DESTINO/.env.example" ] && cp "$DESTINO/.env.example" "$ENV" || touch "$ENV"; }
python3 - "$ENV" <<'PY'
import sys, re
p = sys.argv[1]
txt = open(p, encoding="utf-8", errors="replace").read().replace("\r\n", "\n")
quero = {"ATHENA_SISTEMA": "1", "ATHENA_CHROME": "/usr/bin/chromium", "TOR_EXE": "/usr/bin/tor", "ATHENA_NAVEGADOR": "firefox-esr"}
for k, v in quero.items():
    rx = re.compile(rf"^\s*#?\s*{k}\s*=.*$", re.M)
    if rx.search(txt):
        txt = rx.sub(f"{k}={v}", txt, count=1)
    else:
        if "# --- Athena System ---" not in txt:
            txt = txt.rstrip("\n") + "\n\n# --- Athena System ---\n"
        txt += f"{k}={v}\n"
open(p, "w", encoding="utf-8").write(txt)
PY
chown "$USUARIO:$USUARIO" "$ENV"; chmod 600 "$ENV"
ok ".env ajustado para o sistema (Chromium, Tor e Firefox daqui)"

# ------------------------------------------------------------------------------------------- 6. Python
titulo "6/10 · Python da Athena"
if [ ! -x "$DESTINO/.venv/bin/python" ]; then
  como python3 -m venv "$DESTINO/.venv"
fi
info "instalando as bibliotecas da Athena…"
como "$DESTINO/.venv/bin/pip" install -q --upgrade pip >/dev/null
como "$DESTINO/.venv/bin/pip" install -q -r "$DESTINO/requirements.txt" || falha "as bibliotecas da Athena não instalaram (veja $LOG)."
ok "Python pronto ($("$DESTINO/.venv/bin/python" --version))"

# ------------------------------------------------------------------------------------------- 7. sessão
titulo "7/10 · Entrar sozinho e abrir a Athena"
mkdir -p /etc/systemd/system/getty@tty1.service.d
cat > /etc/systemd/system/getty@tty1.service.d/athena.conf <<EOF
# Athena System: entra sozinho na tela 1 (as outras telas, Ctrl+Alt+F2…, continuam pedindo senha)
[Service]
ExecStart=
ExecStart=-/sbin/agetty --autologin $USUARIO --noclear %I \$TERM
Type=idle
EOF
ok "login automático na tela principal"

BIN="$CASA/.local/bin"; como mkdir -p "$BIN" "$CASA/.cache" "$CASA/.config/openbox"

# servidor da Athena: sobe com a tela e volta sozinho se cair
cat > "$BIN/athena-servidor" <<'EOF'
#!/usr/bin/env bash
# Athena System: liga o servidor da Athena e religa se ele cair. Registro: ~/.cache/athena.log
exec 9>"$HOME/.cache/athena-servidor.trava"; flock -n 9 || exit 0
cd "$HOME/athena" || exit 1
LOG="$HOME/.cache/athena.log"
while true; do
  [ -f "$LOG" ] && [ "$(stat -c%s "$LOG")" -gt 5000000 ] && mv -f "$LOG" "$LOG.1"
  echo "=== $(date '+%d/%m %H:%M:%S') ligando a Athena" >>"$LOG"
  .venv/bin/python web_ui.py >>"$LOG" 2>&1 || true
  echo "=== $(date '+%d/%m %H:%M:%S') a Athena parou; religando em 2 s" >>"$LOG"
  sleep 2
done
EOF

# a tela: Google Chrome (ou Chromium) em quiosque mostrando a Athena (se fechar, abre de novo)
cat > "$BIN/athena-tela" <<'EOF'
#!/usr/bin/env bash
# Athena System: a tela da Athena (Google Chrome em tela cheia, sem barra nenhuma; Chromium de reserva).
exec 9>"$HOME/.cache/athena-tela.trava"; flock -n 9 || exit 0
PORTA="$(grep -E '^\s*PORT\s*=' "$HOME/athena/.env" 2>/dev/null | tail -1 | cut -d= -f2 | tr -d ' \r"'"'")"
URL="http://127.0.0.1:${PORTA:-8080}/"
PERFIL="$HOME/.config/athena-tela"
NAV="$(command -v google-chrome-stable || command -v chromium)"                        # Chrome: Spotify e voz do Google
for i in $(seq 1 240); do curl -fs -o /dev/null "$URL" && break; sleep 0.5; done     # espera o servidor (até 2 min)
while true; do
  P="$PERFIL/Default/Preferences"   # sem o balão "restaurar páginas?" depois de desligar na marra
  [ -f "$P" ] && sed -i 's/"exited_cleanly":false/"exited_cleanly":true/; s/"exit_type":"[^"]*"/"exit_type":"Normal"/' "$P"
  "$NAV" --kiosk --class=AthenaSystem --user-data-dir="$PERFIL" \
    --no-first-run --no-default-browser-check --noerrdialogs --disable-infobars --disable-session-crashed-bubble --hide-crash-restore-bubble \
    --disable-features=Translate,TranslateUI,MediaRouter --check-for-update-interval=31536000 \
    --autoplay-policy=no-user-gesture-required --use-fake-ui-for-media-stream --password-store=basic \
    --overscroll-history-navigation=0 --disable-pinch "$URL" >/dev/null 2>&1 || true
  sleep 1
done
EOF
chmod +x "$BIN/athena-servidor" "$BIN/athena-tela"

cat > "$CASA/.config/openbox/autostart" <<'EOF'
# Athena System: o que liga junto com a tela
xset s off; xset s noblank; xset -dpms          # quem cuida do descanso de tela é a Athena
unclutter --timeout 4 &                          # some com o cursor parado
"$HOME/.local/bin/athena-servidor" &
"$HOME/.local/bin/athena-tela" &
EOF

cat > "$CASA/.xinitrc" <<'EOF'
# Athena System
exec openbox-session
EOF

# .bash_profile: na tela 1, liga a parte gráfica (o arquivo ~/.athena-sem-tela desliga isso: entra só no terminal)
BP="$CASA/.bash_profile"
[ -f "$BP" ] || printf '# carrega o .profile normal\n[ -f "$HOME/.profile" ] && . "$HOME/.profile"\n' > "$BP"
grep -q '\.profile' "$BP" || sed -i '1i [ -f "$HOME/.profile" ] \&\& . "$HOME/.profile"' "$BP"
if ! grep -q '>>> athena-system' "$BP"; then
  cat >> "$BP" <<'EOF'

# >>> athena-system
if [ -z "${DISPLAY:-}" ] && [ "$(tty)" = "/dev/tty1" ] && [ ! -f "$HOME/.athena-sem-tela" ]; then
  exec startx -- -keeptty >"$HOME/.cache/athena-tela-x.log" 2>&1
fi
# <<< athena-system
EOF
fi
ok "a Athena abre sozinha em tela cheia (e volta se fechar)"

# ------------------------------------------------------------------------------------------- 8. atalhos e programas padrão
titulo "8/10 · Atalhos e programas padrão"
RC="$CASA/.config/openbox/rc.xml"
cp /etc/xdg/openbox/rc.xml "$RC"
python3 - "$RC" <<'PY'
import re, sys
p = sys.argv[1]
s = open(p, encoding="utf-8").read()
atalhos = {"W-a": "wmctrl -x -a AthenaSystem", "W-b": "firefox-esr", "W-t": "lxterminal", "C-A-t": "lxterminal",
           "W-e": "pcmanfm", "W-v": "pavucontrol"}
for k in atalhos:   # tira os atalhos que já existam com essas teclas
    s = re.sub(r'\s*<keybind key="' + re.escape(k) + r'">.*?</keybind>', "", s, flags=re.S)
novos = "".join(f'\n    <keybind key="{k}"><action name="Execute"><command>{c}</command></action></keybind>' for k, c in atalhos.items())
s = s.replace("</keyboard>", "    <!-- Athena System -->" + novos + "\n  </keyboard>", 1)
regras = """
    <!-- Athena System -->
    <application class="AthenaSystem"><decor>no</decor><fullscreen>yes</fullscreen></application>
    <application class="firefox*"><maximized>true</maximized></application>
    <application class="Tor Browser"><maximized>true</maximized></application>
  </applications>"""
if "<applications>" in s:
    s = s.replace("</applications>", regras, 1)
else:
    s = s.replace("</openbox_config>", "  <applications>" + regras + "\n</openbox_config>", 1)
s = re.sub(r"(<desktops>.*?<number>)\d+(</number>)", r"\g<1>1\g<2>", s, count=1, flags=re.S)
open(p, "w", encoding="utf-8").write(s)
PY
como mkdir -p "$CASA/.config/gtk-3.0"
cat > "$CASA/.config/mimeapps.list" <<'EOF'
[Default Applications]
x-scheme-handler/http=firefox-esr.desktop
x-scheme-handler/https=firefox-esr.desktop
text/html=firefox-esr.desktop
inode/directory=pcmanfm.desktop
text/plain=mousepad.desktop
EOF
cat > "$CASA/.config/gtk-3.0/settings.ini" <<'EOF'
[Settings]
gtk-application-prefer-dark-theme=1
EOF
chown -R "$USUARIO:$USUARIO" "$CASA/.config" "$CASA/.local" "$CASA/.cache" "$CASA/.xinitrc" "$BP"
usermod -aG audio,video,netdev "$USUARIO" 2>/dev/null || true
ok "Super+A Athena · Super+B Firefox · Super+T terminal · Super+E arquivos · Super+V som · Alt+Tab troca"

# ------------------------------------------------------------------------------------------- 9. boot seguro
titulo "9/10 · Boot: o Windows continua intocado"
if [ -f /etc/default/grub ]; then
  sed -i -E 's/^#?\s*GRUB_TIMEOUT=.*/GRUB_TIMEOUT=1/' /etc/default/grub
  sed -i -E 's/^#?\s*GRUB_CMDLINE_LINUX_DEFAULT=.*/GRUB_CMDLINE_LINUX_DEFAULT="quiet loglevel=3"/' /etc/default/grub
  grep -q '^GRUB_DISABLE_OS_PROBER' /etc/default/grub && sed -i -E 's/^GRUB_DISABLE_OS_PROBER=.*/GRUB_DISABLE_OS_PROBER=true/' /etc/default/grub \
    || echo 'GRUB_DISABLE_OS_PROBER=true' >> /etc/default/grub
fi
if [ -d /sys/firmware/efi ]; then
  ESP_DEV="$(findmnt -no SOURCE /boot/efi 2>/dev/null || true)"
  ESP_DISCO="$( [ -n "$ESP_DEV" ] && lsblk -no PKNAME "$ESP_DEV" | head -1 || true)"
  if [ -z "$ESP_DEV" ]; then
    aviso "não achei a partição de boot (/boot/efi). Pulei esta parte."
  elif [ -n "$RAIZ_DISCO" ] && [ "$ESP_DISCO" != "$RAIZ_DISCO" ]; then
    aviso "ATENÇÃO: a partição de boot usada é a do disco /dev/$ESP_DISCO, não a do pendrive (/dev/$RAIZ_DISCO)."
    aviso "Não mexi em nada. Me mande uma foto desta tela antes de tirar o pendrive."
  else
    # instala o GRUB no caminho "removível" (o pendrive liga em qualquer PC) e NÃO grava nada na memória da placa-mãe
    echo "grub-efi-amd64 grub2/force_efi_extra_removable boolean true" | debconf-set-selections 2>/dev/null || true
    echo "grub-efi-amd64 grub2/update_nvram boolean false" | debconf-set-selections 2>/dev/null || true
    grub-install --target=x86_64-efi --efi-directory=/boot/efi --removable --no-nvram >/dev/null 2>&1 \
      && ok "GRUB no pendrive (caminho removível: liga em qualquer PC pelo menu de boot)" \
      || aviso "grub-install falhou (o boot atual continua valendo)"
    # tira a entrada "debian" que o instalador gravou na placa-mãe (só a que aponta para ESTE pendrive)
    PU="$(lsblk -no PARTUUID "$ESP_DEV" | tr 'A-Z' 'a-z')"
    if command -v efibootmgr >/dev/null && [ -n "$PU" ]; then
      efibootmgr -v 2>/dev/null | tr 'A-Z' 'a-z' | grep -E "^boot[0-9a-f]{4}" | grep "$PU" | grep -oE "^boot[0-9a-f]{4}" | cut -c5- | while read -r b; do
        efibootmgr -q -b "$b" -B >/dev/null 2>&1 && ok "entrada de boot Boot$b (do pendrive) tirada da placa-mãe: sem o pendrive, liga o Windows"
      done || true
    fi
  fi
else
  # BIOS antiga: o GRUB tem que estar no pendrive, nunca no disco do Windows
  DEST_GRUB="$(debconf-show grub-pc 2>/dev/null | awk -F': ' '/grub-pc\/install_devices:/ {print $2}')"
  info "PC com BIOS antiga; o GRUB foi gravado em: ${DEST_GRUB:-?}"
  if [ -n "$RAIZ_DISCO" ]; then
    grub-install "/dev/$RAIZ_DISCO" >/dev/null 2>&1 && ok "GRUB garantido no pendrive (/dev/$RAIZ_DISCO)" || aviso "grub-install no pendrive falhou"
  fi
  case "$DEST_GRUB" in
    *"$RAIZ_DISCO"*|*"$(ls -l /dev/disk/by-id 2>/dev/null | awk -v d="$RAIZ_DISCO" '$NF ~ "/"d"$" {print $9; exit}')"*) ok "o disco do Windows não foi tocado" ;;
    *) aviso "confira com o LEIA-ME (parte 'BIOS antiga') se o GRUB foi parar no disco do Windows." ;;
  esac
fi
update-grub >/dev/null 2>&1 && ok "menu de boot rápido (1 s)" || aviso "update-grub falhou"

# ------------------------------------------------------------------------------------------- 10. cuidados com o pendrive
titulo "10/10 · Cuidando do pendrive"
if grep -qE '^\S+\s+/\s+ext4\s' /etc/fstab && ! grep -qE '^\S+\s+/\s+ext4\s+\S*noatime' /etc/fstab; then
  sed -i -E 's|^(\S+\s+/\s+ext4\s+)(\S+)|\1noatime,\2|' /etc/fstab && ok "menos escrita no pendrive (noatime)"
fi
mkdir -p /etc/systemd/journald.conf.d
printf '[Journal]\nSystemMaxUse=100M\n' > /etc/systemd/journald.conf.d/athena.conf; ok "registro do sistema limitado a 100 MB"
if [ -f /etc/default/zramswap ]; then
  sed -i -E 's/^#?\s*ALGO=.*/ALGO=zstd/; s/^#?\s*PERCENT=.*/PERCENT=50/' /etc/default/zramswap
  systemctl enable --now zramswap >/dev/null 2>&1 || true
  ok "memória comprimida ligada (ajuda com 4 GB de RAM)"
fi
printf 'vm.swappiness=20\n' > /etc/sysctl.d/90-athena.conf

# ------------------------------------------------------------------------------------------- pronto
printf "\n${V}${N}━━ Pronto, Senhor.${Z}\n"
cat <<EOF
  · Ao reiniciar, a Athena abre sozinha em tela cheia.
  · Atalhos: Super+A volta para a Athena · Super+B Firefox · Super+T terminal · Super+E arquivos · Alt+Tab troca de janela.
  · Wi-Fi pelo terminal: nmtui   ·   Registro da Athena: ~/.cache/athena.log
  · Para entrar só no terminal (manutenção): crie o arquivo ~/.athena-sem-tela e reinicie.
  · Desligar: "Athena, desliga o PC", o botão nas Configurações ou o botão de ligar do PC.
EOF
if pergunta "Reiniciar agora?" s; then
  desmonta; sync; systemctl reboot
fi
