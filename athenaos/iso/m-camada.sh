#!/bin/bash
# monta em /tmp/camada as mudanças de memória, em níveis (1, 2, 3), para medir quanto cada uma devolve (SOMENTE TESTE)
N=$1; A=$(dirname "$(realpath "$0")")/..; C=/tmp/camada; mkdir -p $C/etc/tmpfiles.d $C/etc/sysctl.d
if [ "$N" -ge 1 ]; then
  printf 'w- /sys/kernel/mm/transparent_hugepage/enabled - - - - madvise\nw- /sys/kernel/mm/transparent_hugepage/shmem_enabled - - - - never\n' > $C/etc/tmpfiles.d/athena-memoria-2.conf
  printf 'vm.min_free_kbytes = 24576\nvm.watermark_scale_factor = 60\n' > $C/etc/sysctl.d/99-athena-memoria-2.conf
fi
if [ "$N" -ge 2 ]; then
  apt-get install -y -q --no-install-recommends gcc libc6-dev libsystemd-dev libxcb1-dev >/dev/null
  mkdir -p $C/usr/libexec/athena $C/etc/systemd/user/plasma-ksmserver.service.d
  gcc -O2 -o $C/usr/libexec/athena/athena-sessao "$A/sistema/sessao/athena-sessao.c" -lsystemd && gcc -O2 -o $C/usr/libexec/athena/athena-fechar-x11 "$A/sistema/sessao/athena-fechar-x11.c" -lsystemd -lxcb && strip $C/usr/libexec/athena/*
  printf '[Service]\nExecStart=\nExecStart=/usr/libexec/athena/athena-sessao\n' > $C/etc/systemd/user/plasma-ksmserver.service.d/athena.conf
  for u in plasma-xembedsniproxy plasma-gmenudbusmenuproxy obex mpris-proxy; do ln -sf /dev/null $C/etc/systemd/user/$u.service; done
  mkdir -p $C/etc/systemd/system; for u in strongswan-starter; do ln -sf /dev/null $C/etc/systemd/system/$u.service; done
fi
if [ "$N" -ge 3 ]; then
  mkdir -p $C/etc/systemd/user/session.slice.d $C/etc/systemd/user.conf.d
  printf '[Manager]\nDefaultEnvironment=MALLOC_ARENA_MAX=2 MALLOC_MMAP_THRESHOLD_=131072 MALLOC_TRIM_THRESHOLD_=131072 MALLOC_TOP_PAD_=65536\n' > $C/etc/systemd/user.conf.d/91-athena-memoria.conf
fi
if [ "$N" -ge 4 ]; then
  mkdir -p $C/usr/local/bin; install -m 755 "$A/sistema/sessao/xrdb" "$A/sistema/sessao/Xwayland" $C/usr/local/bin/; install -m 755 "$A/sistema/sessao/athena-x11-ajustes" $C/usr/libexec/athena/
fi
chown -R 0:0 $C
