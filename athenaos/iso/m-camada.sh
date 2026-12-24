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
  mkdir -p $C/usr/local/bin $C/usr/lib/x86_64-linux-gnu/qt6/plugins/plasma/kcminit $C/usr/share/athena/inicio-desligado $C/etc/systemd/user/plasma-kded6.service.d
  sed 's|^systemd-run|{ date; ps -eo pid,ppid,lstart,args --sort=start_time \| tail -45; ss -xpa \| grep X11; } > /tmp/quem-x11.txt 2>\&1 </dev/null\nsystemd-run|' "$A/sistema/sessao/Xwayland" > $C/usr/local/bin/Xwayland; chmod 755 $C/usr/local/bin/Xwayland; cat $C/usr/local/bin/Xwayland; install -m 755 "$A/sistema/sessao/athena-x11-ajustes" "$A/sistema/sessao/athena-kded" $C/usr/libexec/athena/
  printf '[Service]\nExecStart=\nExecStart=/usr/libexec/athena/athena-kded\n' > $C/etc/systemd/user/plasma-kded6.service.d/athena.conf
  # os dois módulos saem do login (na ISO de verdade, com dpkg-divert; aqui, apagados pela camada e copiados do sistema da ISO)
  xorriso -osirrox on -indev "${ISO0:-.vm/teste.iso}" -extract /live/filesystem.squashfs /tmp/f.sq >/dev/null 2>&1
  apt-get install -y -q --no-install-recommends squashfs-tools >/dev/null
  for m in kcm_fonts_init kcm_style_init; do
    unsquashfs -q -n -f -d /tmp/sq /tmp/f.sq usr/lib/x86_64-linux-gnu/qt6/plugins/plasma/kcminit/$m.so >/dev/null 2>&1; cp /tmp/sq/usr/lib/x86_64-linux-gnu/qt6/plugins/plasma/kcminit/$m.so $C/usr/share/athena/inicio-desligado/
    mknod $C/usr/lib/x86_64-linux-gnu/qt6/plugins/plasma/kcminit/$m.so c 0 0
  done; rm -f /tmp/f.sq; ls -la $C/usr/share/athena/inicio-desligado
fi
chown -R 0:0 $C
