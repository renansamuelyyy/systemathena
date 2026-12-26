#!/bin/bash
# SOMENTE TESTE: roda dentro da Athena instalada, na sessão da pessoa (posto no disco pelo testar-instalacao.sh)
L=~/uso-ssd.txt; ok(){ if eval "$1"; then echo "OK   $2" >> $L; else echo "FALHA $2" >> $L; fi; }
sleep 25; D=$(xdg-user-dir DESKTOP)   # depois do login: na 1ª vez as pastas da pessoa ainda estão sendo criadas
if [ ! -e ~/.uso-1 ]; then
  touch ~/.uso-1
  ok '[ ! -e /etc/polkit-1/rules.d/49-athena-ao-vivo.rules ] && [ ! -e /etc/athena/ao-vivo ]' "SSD: a permissão sem senha do pendrive não veio junto"
  ok 'grep -q "init_on_free=1.*transparent_hugepage=madvise" /proc/cmdline' "SSD: o núcleo ligou com as proteções e o ajuste de memória"
  timeout 300 flatpak install -y --noninteractive flathub org.mozilla.firefox com.discordapp.Discord >> ~/uso-ssd-flatpak.txt 2>&1
  ok 'flatpak list --app --columns=application | grep -q firefox && flatpak list --app --columns=application | grep -q Discord' "SSD: Firefox e Discord instalados pela Loja, na conta com senha"
  mkdir -p ~/Downloads/meuapp; printf '#!/bin/sh\nexec athena-calculadora\n' > ~/Downloads/meuapp/meuapp; chmod +x ~/Downloads/meuapp/meuapp
  athena-programas registrar ~/Downloads/meuapp >/dev/null; ln -s /usr/share/applications/athena-camera-app.desktop "$D/"; echo oi > "$D/nota.txt"; sync
  # Fotos: uma foto, as lembranças e os dados do app
  cp "$(find /usr/share/wallpapers -name '*.jpg' -size +200k | head -1)" ~/Imagens/minha-foto.jpg; systemctl --user start athena-lembrancas.service
  mkdir -p ~/.local/share/athena/fotos; echo '{"albuns":[{"nome":"Viagem","fotos":[{"c":"'$HOME'/Imagens/minha-foto.jpg","t":1}]}],"favoritas":[{"c":"'$HOME'/Imagens/minha-foto.jpg","t":1}],"pastas":[],"edicoes":{}}' > ~/.local/share/athena/fotos/dados.json
  # telas do sistema: etiqueta, app de sempre e nome da área de trabalho
  echo oi > ~/etiquetado.txt; python3 -c "import os;os.setxattr(os.path.expanduser('~/etiquetado.txt'),'user.xdg.tags',b'Pessoal')"
  D1=$(busctl --user get-property org.kde.KWin /VirtualDesktopManager org.kde.KWin.VirtualDesktopManager current | cut -d'"' -f2); busctl --user call org.kde.KWin /VirtualDesktopManager org.kde.KWin.VirtualDesktopManager setDesktopName ss "$D1" Casa
  ok 'pgrep -x athena-agente && ! pgrep -f polkit-kde-auth && [ ! -e /usr/bin/krunner ]' "SSD: agente de senha e busca são os da Athena"
  ok 'busctl --user get-property org.kde.KWin /Effects org.kde.kwin.Effects loadedEffects | grep -q athena_visao' "SSD: visão geral da Athena carregada"
  ok '[ ! -e /usr/bin/ksplashqml ] && ! journalctl --user -b -o cat | grep -qi "ksplashqml"' "SSD: a entrada não mostra a tela de carregamento do KDE"
  # apps novos: nota, evento, rascunho, lista de música, letra do Terminal e um app que abre ao ligar
  mkdir -p ~/.local/share/athena/notas ~/.local/share/athena/editor/rascunhos ~/.config/autostart; printf 'Nota do SSD\n' > ~/.local/share/athena/notas/nota-ssd.md
  printf 'BEGIN:VCALENDAR\nVERSION:2.0\nPRODID:-//teste//PT\nBEGIN:VEVENT\nUID:ssd-1\nDTSTAMP:20261224T120000Z\nDTSTART:%sT150000Z\nDTEND:%sT160000Z\nSUMMARY:Evento do SSD\nEND:VEVENT\nEND:VCALENDAR\n' $(date +%Y%m%d) $(date +%Y%m%d) > ~/evento.ics
  printf '{"caminho":"","texto":"Rascunho do SSD"}' > ~/.local/share/athena/editor/rascunhos/abc.json; printf '[General]\nTamanho=18\n' > ~/.config/athena-terminalrc
  sed 's/^\[Desktop Entry\]/&\nX-Athena-Adicionado=sim/' /usr/share/applications/athena-calculadora.desktop > ~/.config/autostart/athena-calculadora.desktop
  for a in "athena-notas" "athena-calendario $HOME/evento.ics" "athena-musica" "athena-editor" "athena-leitor" "athena-monitor" "athena-terminal" "athena-calculadora" "athena-loja"; do $a >/dev/null 2>&1 & P=$!; sleep 6; ok "kill -0 $P" "SSD: abre ${a%% *}"; kill $P; sleep 1; done
  cat ~/.local/share/athena/notas/*.md ~/.local/share/athena/editor/rascunhos/*.json ~/.config/athena-terminalrc ~/.config/autostart/*.desktop | md5sum > ~/novos.md5
  # cofre onde o Chrome, o Brave e o Spotify guardam os logins
  KW="busctl --user call org.kde.kwalletd6 /modules/kwalletd6 org.kde.KWallet"; H=$($KW open sxs kdewallet 0 teste | cut -d' ' -f2); $KW createFolder iss $H Teste teste; $KW writePassword issss $H Teste login login-do-ssd teste; $KW sync is $H teste
  ok '$KW readPassword isss $H Teste login teste | grep -q login-do-ssd' "SSD: o cofre dos apps guarda um login sem perguntar nada"
  nmcli con add type wifi ifname '*' con-name 'Casa da Luisa' ssid 'Casa da Luisa' connection.permissions "user:$USER" wifi-sec.key-mgmt wpa-psk wifi-sec.psk senha-da-casa >/dev/null 2>&1
  bash ~/.bloco4.sh guardar >> $L 2>&1
  touch ~/.uso-1-fim
else
  ok 'flatpak list --app --columns=application | grep -q firefox && flatpak list --app --columns=application | grep -q Discord' "SSD, depois de reiniciar: Firefox e Discord continuam"
  ok '[ -e ~/.local/share/applications/athena-programa-meuapp.desktop ]' "SSD, depois de reiniciar: o programa adicionado aos apps continua"
  ok '[ -L "$D/athena-camera-app.desktop" ] && [ -s "$D/nota.txt" ]' "SSD, depois de reiniciar: o atalho e o arquivo continuam na área de trabalho"
  ok 'python3 -c "import os;assert os.getxattr(os.path.expanduser(\"~/etiquetado.txt\"),\"user.xdg.tags\")==b\"Pessoal\"" && grep -q "Casa" ~/.config/kwinrc' "SSD, depois de reiniciar: a etiqueta e o nome da área de trabalho continuam"
  ok 'pgrep -x athena-agente && systemctl --user show-environment | grep -q PLASMA_INTEGRATION_USE_PORTAL=1' "SSD, depois de reiniciar: as janelas do sistema são as da Athena"
  athena-fotos >/dev/null 2>&1 & F=$!; sleep 6; ok 'kill -0 $F && grep -q Viagem ~/.local/share/athena/fotos/dados.json && [ -s ~/.cache/athena/fotos/indice ]' "SSD, depois de reiniciar: o Fotos abre com a foto, o álbum e a favorita"; kill $F
  ok 'pgrep -f athena-calculadora' "SSD, depois de reiniciar: o app pedido abre ao ligar"; pkill -f athena-calculadora
  ok 'cat ~/.local/share/athena/notas/*.md ~/.local/share/athena/editor/rascunhos/*.json ~/.config/athena-terminalrc ~/.config/autostart/*.desktop | md5sum | cmp -s - ~/novos.md5' "SSD, depois de reiniciar: nota, rascunho, letra do Terminal e app de abrir ao ligar continuam"
  KW="busctl --user call org.kde.kwalletd6 /modules/kwalletd6 org.kde.KWallet"; H=$($KW open sxs kdewallet 0 teste | cut -d' ' -f2); ok '$KW readPassword isss $H Teste login teste | grep -q login-do-ssd' "SSD, depois de reiniciar: o login continua no cofre dos apps"
  ok 'nmcli -s -g 802-11-wireless-security.psk con show "Casa da Luisa" | grep -q senha-da-casa' "SSD, depois de reiniciar: a rede Wi-Fi e a senha dela continuam guardadas"
  for a in athena-notas athena-calendario athena-musica athena-editor athena-leitor athena-monitor athena-terminal athena-loja; do $a >/dev/null 2>&1 & P=$!; sleep 6; ok "kill -0 $P" "SSD, depois de reiniciar: abre $a"; kill $P; sleep 1; done
  bash ~/.bloco4.sh conferir | sed "s/^\(OK   \|FALHA \)/\1SSD, /" >> $L 2>&1
  flatpak run org.mozilla.firefox https://example.com >/dev/null 2>&1 & sleep 25; ok '[ $(pgrep -fc firefox) -gt 2 ]' "SSD, depois de reiniciar: o Firefox abre"
  free -m | tail -2 >> $L; sync
fi
