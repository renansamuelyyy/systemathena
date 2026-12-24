#!/bin/bash
# quem liga o Xwayland com o sistema parado? e os arquivos novos aparecem na área de trabalho depois que o kded reinicia? (SOMENTE TESTE)
A=$(dirname "$(realpath "$0")"); C=/tmp/camada; mkdir -p $C/usr/local/bin $C/usr/libexec/athena
sed 's|^systemd-run|{ date; ps -eo pid,ppid,lstart,args --sort=start_time \| tail -60; ss -xpa; } > /tmp/quem-x11-$$.txt 2>\&1 </dev/null\nsystemd-run|' "$A/../sistema/sessao/Xwayland" > $C/usr/local/bin/Xwayland
cp "$A/../sistema/sessao/athena-x11-ajustes" $C/usr/libexec/athena/ajustes-novo; chmod 755 $C/usr/local/bin/Xwayland $C/usr/libexec/athena/ajustes-novo; chown -R 0:0 $C
export CAMADA=$C
exec "$A/ao-vivo.sh" "$1" "$A/roteiro-m-quem.py" "$2"
