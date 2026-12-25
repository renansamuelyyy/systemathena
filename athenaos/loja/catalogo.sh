#!/bin/bash
# Loja: faz o catálogo dentro do sistema montado e anota quais apps vieram com ele (a página Instalados mostra só o que a pessoa pôs).
set -uo pipefail
R=$1; D="$R/usr/share/athena/loja"; mkdir -p "$D"; F=/var/lib/flatpak/appstream/flathub/x86_64/active
indice(){ chroot "$R" env LC_ALL=C.UTF-8 HOME=/tmp athena-loja-indice --saida /usr/share/athena/loja/catalogo.db "$@"; }
if [ -e "$R$F/appstream.xml.gz" ] || [ -e "$R$F/appstream.xml" ]; then indice || echo "AVISO: catálogo da Loja não foi feito"
else   # o flatpak não deixou o catálogo no lugar: vem direto do endereço dele, só para fazer o índice (a Loja renova sozinha depois)
  echo "catálogo do Flathub ausente em $F: baixando direto"
  python3 -c 'import sys,urllib.request; open(sys.argv[2],"wb").write(urllib.request.urlopen(sys.argv[1],timeout=180).read())' https://dl.flathub.org/repo/appstream/x86_64/appstream.xml.gz "$R/tmp/flathub.xml.gz" \
    && indice --flathub /tmp/flathub.xml.gz || echo "AVISO: catálogo da Loja não foi feito"
  rm -f "$R/tmp/flathub.xml.gz"
fi
ls "$R/usr/share/applications" | grep '\.desktop$' | sort > "$D/de-fabrica.txt"; echo "Loja: $(wc -l < "$D/de-fabrica.txt") apps de fábrica"
