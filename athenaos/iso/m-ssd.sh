#!/bin/bash
# SOMENTE TESTE: roda dentro da Athena instalada (posto no disco pelo testar-instalacao.sh): baixar e descompactar 1 GB com o PC em uso
L=~/uso-ssd.txt; exec >> $L 2>&1; [ -e ~/.uso-1 ] && exit 0; touch ~/.uso-1; sleep 25
estado(){ echo "$1: $(free -m | awk 'NR==2{print "usa " $3 " MB, livre " $7 " MB"} NR==3{print "troca " $3 " MB"}' | tr '\n' ' ')"; }
lsblk -o NAME,TYPE,SIZE,ROTA,SCHED,MOUNTPOINT; estado "ao ligar"
falkon https://pt.wikipedia.org/wiki/Brasil https://g1.globo.com https://www.youtube.com >/dev/null 2>&1 & sleep 30; athena-arquivos ~/Downloads >/dev/null 2>&1 & sleep 10; estado "com navegador e Arquivos"
~/.travadas 15 /tmp/parado.txt; echo "sem carga: $(tail -2 /tmp/parado.txt)"
~/.travadas 110 /tmp/m1.txt & M=$!
python3 - <<'X'
import os, time
a = open(os.path.expanduser('~/.projeto.zip'), 'rb'); b = open(os.path.expanduser('~/Downloads/projeto.zip'), 'wb'); t = time.time(); n = 0
while c := a.read(1 << 20): b.write(c); n += len(c); time.sleep(max(0, t + n / 40e6 - time.time()))
print('download inteiro:', n >> 20, 'MB em', round(time.time() - t), 's')
X
I=$(date +%s); ( athena-fotos >/dev/null 2>&1 & sleep 6; athena-configuracoes >/dev/null 2>&1 & )
echo | athena-compactados extrair ~/Downloads/projeto.zip ~/Downloads | tail -1; echo "descompactar levou $(( $(date +%s) - I )) s"; sync
wait $M; echo "── paradas da tela e da barra (110 s) ──"; cat /tmp/m1.txt; estado "no fim"; journalctl -b -k --no-pager -o short | grep -iE 'hung|blocked for|out of memory' | tail -3
W=$(grep -oE "parada [0-9.]+" /tmp/m1.txt | awk '$2>1.5' | wc -l); [ "$W" = 0 ] && echo "OK   SSD: nada parou mais de 1,5 s baixando e descompactando 1 GB" || echo "FALHA SSD: $W paradas de mais de 1,5 s"; sync
