#!/bin/bash
# SOMENTE TESTE (como administrador): o que o kwin e a barra leram do disco e quanto dos arquivos deles está na memória agora
for n in kwin_wayland plasmashell; do
  P=$(pgrep -x $n | head -1); echo "$n: leituras do disco $(awk '{print $12}' /proc/$P/stat)"
  ( awk '$6 ~ "^/usr/" {print $6}' /proc/$P/maps; [ $n = kwin_wayland ] && find /usr/share/kwin/effects/athena* /usr/share/kwin/tabbox/athena -type f ) | sort -u | xargs fincore -b -n -r -o RES,SIZE,FILE 2>&1 | awk '{r+=$1; s+=$2; f=$2-$1; if (f>400000) print int(f/1024) " KB fora: " $3} END{print "  na memoria " int(r/1048576) " de " int(s/1048576) " MB"}' | sort -rn | head -${1:-12}
done
for g in user.slice user.slice/user-1000.slice/user@1000.service user.slice/user-1000.slice/user@1000.service/session.slice user.slice/user-1000.slice/user@1000.service/app.slice system.slice; do S=/sys/fs/cgroup/$g; echo "$(basename $g): usa $(( $(cat $S/memory.current) >> 20 )) MB, protege $(( $(cat $S/memory.low) >> 20 )) MB, $(grep -E '^(anon|file|shmem|zswapped) ' $S/memory.stat | awk '{printf "%s %d  ", $1, $2/1048576}'), $(tr '\n' ' ' < $S/memory.events | cut -c1-40)"; done
