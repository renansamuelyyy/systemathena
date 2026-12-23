#!/bin/bash
# SOMENTE TESTE: roda dentro da Athena instalada, na sessão da pessoa (posto no disco pelo testar-instalacao.sh)
L=~/uso-ssd.txt; ok(){ if eval "$1"; then echo "OK   $2" >> $L; else echo "FALHA $2" >> $L; fi; }
sleep 25; D=$(xdg-user-dir DESKTOP)   # depois do login: na 1ª vez as pastas da pessoa ainda estão sendo criadas
if [ ! -e ~/.uso-1 ]; then
  touch ~/.uso-1
  ok '[ ! -e /etc/polkit-1/rules.d/49-athena-ao-vivo.rules ] && [ ! -e /etc/athena/ao-vivo ]' "SSD: a permissão sem senha do pendrive não veio junto"
  timeout 300 flatpak install -y --noninteractive flathub org.mozilla.firefox com.discordapp.Discord >> ~/uso-ssd-flatpak.txt 2>&1
  ok 'flatpak list --app --columns=application | grep -q firefox && flatpak list --app --columns=application | grep -q Discord' "SSD: Firefox e Discord instalados pela Loja, na conta com senha"
  mkdir -p ~/Downloads/meuapp; printf '#!/bin/sh\nexec kcalc\n' > ~/Downloads/meuapp/meuapp; chmod +x ~/Downloads/meuapp/meuapp
  athena-programas registrar ~/Downloads/meuapp >/dev/null; ln -s /usr/share/applications/athena-camera-app.desktop "$D/"; echo oi > "$D/nota.txt"; sync
  touch ~/.uso-1-fim
else
  ok 'flatpak list --app --columns=application | grep -q firefox && flatpak list --app --columns=application | grep -q Discord' "SSD, depois de reiniciar: Firefox e Discord continuam"
  ok '[ -e ~/.local/share/applications/athena-programa-meuapp.desktop ]' "SSD, depois de reiniciar: o programa adicionado aos apps continua"
  ok '[ -L "$D/athena-camera-app.desktop" ] && [ -s "$D/nota.txt" ]' "SSD, depois de reiniciar: o atalho e o arquivo continuam na área de trabalho"
  flatpak run org.mozilla.firefox https://example.com >/dev/null 2>&1 & sleep 25; ok '[ $(pgrep -fc firefox) -gt 2 ]' "SSD, depois de reiniciar: o Firefox abre"
  free -m | tail -2 >> $L; sync
fi
