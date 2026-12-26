#!/bin/bash
# instalar.sh <raiz>: põe no sistema tudo que segura as travadas de disco (usado na montagem e no teste do pendrive)
S=$(dirname "$(realpath "$0")"); R=${1%/}
install -D -m 644 "$S/60-athena-disco.rules" "$R/etc/udev/rules.d/60-athena-disco.rules"
install -D -m 755 "$S/athena-disco" "$R/usr/libexec/athena/athena-disco"
install -D -m 755 "$S/athena-aquecer" "$R/usr/libexec/athena/athena-aquecer"
install -D -m 644 "$S/91-athena-gravacao.conf" "$R/etc/sysctl.d/91-athena-gravacao.conf"
install -D -m 644 "$S/athena-aquecer.service" "$R/etc/systemd/user/athena-aquecer.service"
mkdir -p "$R/etc/systemd/user/plasma-workspace.target.wants"; ln -sf ../athena-aquecer.service "$R/etc/systemd/user/plasma-workspace.target.wants/athena-aquecer.service"
# a tela (kwin e área de trabalho, na session.slice) é a última a perder memória e a primeira na fila do disco. Para isso valer, a
# permissão precisa descer desde o topo: user.slice › user-1000.slice › user@1000.service › session.slice
mkdir -p "$R"/etc/systemd/system/{user.slice.d,user-.slice.d,user@.service.d} "$R/etc/systemd/user/session.slice.d"
printf '[Slice]\nMemoryLow=28%%\n' > "$R/etc/systemd/system/user.slice.d/athena.conf"
printf '[Slice]\nMemoryLow=28%%\n' > "$R/etc/systemd/system/user-.slice.d/20-athena.conf"
printf '[Service]\nMemoryLow=28%%\nDelegate=cpu io memory pids\n' > "$R/etc/systemd/system/user@.service.d/20-athena.conf"
printf '[Slice]\nMemoryLow=25%%\n' > "$R/etc/systemd/user/session.slice.d/20-athena-disco.conf"
# modo ao vivo sem guardar: o espaço livre é o que cabe de verdade na memória (o programa é compilado pela montagem ou pela camada)
install -D -m 644 "$S/athena-espaco-vivo.service" "$R/etc/systemd/system/athena-espaco-vivo.service"
mkdir -p "$R/etc/systemd/system/multi-user.target.wants"; ln -sf ../athena-espaco-vivo.service "$R/etc/systemd/system/multi-user.target.wants/athena-espaco-vivo.service"
