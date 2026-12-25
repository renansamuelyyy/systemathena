#!/bin/bash
# Loja: faz o catálogo dentro do sistema montado e anota quais apps vieram com ele (a página Instalados mostra só o que a pessoa pôs).
R=$1; D="$R/usr/share/athena/loja"; mkdir -p "$D"
chroot "$R" env LC_ALL=C.UTF-8 HOME=/tmp athena-loja-indice --saida /usr/share/athena/loja/catalogo.db || echo "AVISO: catálogo da Loja não foi feito"
ls "$R/usr/share/applications" | grep '\.desktop$' | sort > "$D/de-fabrica.txt"; echo "Loja: $(wc -l < "$D/de-fabrica.txt") apps de fábrica"
