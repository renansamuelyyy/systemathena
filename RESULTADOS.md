# Athena OS · Fase 1 · resultados da máquina virtual

Máquina virtual: KVM, 4 núcleos, 4 GB de RAM, tela 1920 × 1080, vídeo por software (llvmpipe).
No PC real o vídeo é pela placa de vídeo, então animações e abertura tendem a ser mais rápidas.

```
[!p]104[?7hATHENA_INFO plasma_pronto_s 6.69
ATHENA_ESCALA antes 	Scale: 1.05 
ATHENA_ESCALA depois 	Scale: 1 
ATHENA_RAM repouso_mb 1011
ATHENA_BOOT Startup finished in 1.849s (kernel) + 1.933s (userspace) = 3.783s 
ATHENA_ZRAM /dev/zram0 1960MB 
ATHENA_KDED as 14 appmenu oom-notifier bluedevil keyboard ktimezoned mprisservice desktopnotifier plasma_accentcolor_service audioshortcutsservice networkmanagement plasma-session-shortcuts statusnotifierwatcher freespacenotifier devicenotifications
ATHENA_PROC 151 processos
ATHENA_PSS plasmashell 412MB
ATHENA_PSS kded6 55MB
ATHENA_PSS ksmserver 37MB
ATHENA_PSS Xwayland 30MB
ATHENA_PSS startplasma-way 11MB
ATHENA_PSS kactivitymanage 10MB
ATHENA_PSS obexd 8MB
ATHENA_PSS kioworker 6MB
ATHENA_PSS wireplumber 5MB
ATHENA_PSS pipewire 5MB
ATHENA_PSS gmenudbusmenupr 4MB
ATHENA_PSS xembedsniproxy 4MB
ATHENA_PSS kwin_wayland_wr 2MB
ATHENA_PSS pipewire-pulse 2MB
ATHENA_PSS plasma_waitforn 1MB
ATHENA_PSS bash 1MB
ATHENA_PSS dbus-daemon 0MB
ATHENA_PSS athena-medir 0MB
ATHENA_PSS mpris-proxy 0MB
ATHENA_PSS dbus-daemon 0MB
ATHENA_PSS athena-medir 0MB
ATHENA_PSS sort 0MB
ATHENA_PSS head 0MB
ATHENA_MALLOC plasmashell:  | kaccess rodando: não
ATHENA_SMAPS plasmashell 207 [anon];102 [heap];79 [bibliotecas .so];12 /memfd:mesa-shared;4 /home/athena/.cache/plasma_theme_athena.kcache;3 [arquivos do sistema];1 /memfd:JSGCHeap:QtQml;0 [vvar];
ATHENA_SVC_USUARIO app-athena\x2dmedir@autostart.service
ATHENA_SVC_USUARIO dbus.service
ATHENA_SVC_USUARIO mpris-proxy.service
ATHENA_SVC_USUARIO obex.service
ATHENA_SVC_USUARIO pipewire-pulse.service
ATHENA_SVC_USUARIO pipewire.service
ATHENA_SVC_USUARIO plasma-gmenudbusmenuproxy.service
ATHENA_SVC_USUARIO plasma-kactivitymanagerd.service
ATHENA_SVC_USUARIO plasma-kded6.service
ATHENA_SVC_USUARIO plasma-ksmserver.service
ATHENA_SVC_USUARIO plasma-kwin_wayland.service
ATHENA_SVC_USUARIO plasma-plasmashell.service
ATHENA_SVC_USUARIO plasma-polkit-agent.service
ATHENA_SVC_USUARIO plasma-powerdevil.service
ATHENA_SVC_USUARIO plasma-xembedsniproxy.service
ATHENA_SVC_USUARIO wireplumber.service
ATHENA_SVC_SISTEMA accounts-daemon.service
ATHENA_SVC_SISTEMA athena-diagnostico.service
ATHENA_SVC_SISTEMA dbus.service
ATHENA_SVC_SISTEMA getty@tty1.service
ATHENA_SVC_SISTEMA NetworkManager.service
ATHENA_SVC_SISTEMA polkit.service
ATHENA_SVC_SISTEMA systemd-hostnamed.service
ATHENA_SVC_SISTEMA systemd-journald.service
ATHENA_SVC_SISTEMA systemd-localed.service
ATHENA_SVC_SISTEMA systemd-logind.service
ATHENA_SVC_SISTEMA systemd-udevd.service
ATHENA_SVC_SISTEMA udisks2.service
ATHENA_SVC_SISTEMA user@1000.service
ATHENA_TIMER systemd-tmpfiles-clean.timer
ATHENA_TIMER dpkg-db-backup.timer
ATHENA_TIMER fstrim.timer
ATHENA_TIMER apt-daily.timer
ATHENA_TIMER apt-daily-upgrade.timer
ATHENA_CONFIG_ESTADO inicio cores=AthenaClaro destaque=52,120,246 selecao=112,160,248 icones=Athena modo= animados=true galeria= canto= areas=u 1
ATHENA_CONFIG pagina aparencia abriu 371ms janela 430,165 1060x700 ram_kb 260472
ATHENA_CONFIG pagina doca abriu 348ms janela 430,165 1060x700 ram_kb 242420
ATHENA_CONFIG pagina multitarefa abriu 319ms janela 430,165 1060x700 ram_kb 240964
ATHENA_CONFIG pagina telas abriu 298ms janela 430,165 1060x700 ram_kb 240912
ATHENA_CONFIG pagina som abriu 303ms janela 430,165 1060x700 ram_kb 236864
ATHENA_CONFIG pagina aparencia abriu 331ms janela 430,165 1060x700 ram_kb 247536
ATHENA_TOQUE 601 1091 326
ATHENA_TOQUE 602 986 489
ATHENA_CONFIG_DESTAQUE athenarc=#af52de kdeglobals=175,82,222
ATHENA_CONFIG_ESTADO depois_escuro_roxo cores=AthenaEscuro destaque=175,82,222 selecao=131,66,166 icones=AthenaEscuro modo=escuro animados=true galeria= canto= areas=u 1
ATHENA_CONFIG pagina doca abriu 348ms janela 430,165 1060x700 ram_kb 241052
ATHENA_CONFIG pagina multitarefa abriu 306ms janela 430,165 1060x700 ram_kb 240312
ATHENA_CONFIG pagina telas abriu 313ms janela 430,165 1060x700 ram_kb 241388
ATHENA_CONFIG pagina som abriu 320ms janela 430,165 1060x700 ram_kb 237180
ATHENA_CONFIG pagina doca abriu 362ms janela 430,165 1060x700 ram_kb 241240
ATHENA_TOQUE 603 1091 425
ATHENA_TOQUE 604 986 683
ATHENA_TOQUE 605 1414 290
ATHENA_CONFIG_ESTADO depois_doca cores=AthenaEscuro destaque=175,82,222 selecao=131,66,166 icones=AthenaEscuro modo=escuro animados=false galeria=Icon=/usr/share/athena/icones-alternativos/org.kde.gwenview/2-Vitral.png canto= areas=u 1
ATHENA_CONFIG pagina multitarefa abriu 312ms janela 430,165 1060x700 ram_kb 240656
ATHENA_TOQUE 606 1414 290
ATHENA_CONFIG_ESTADO depois_multitarefa cores=AthenaEscuro destaque=175,82,222 selecao=131,66,166 icones=AthenaEscuro modo=escuro animados=false galeria=Icon=/usr/share/athena/icones-alternativos/org.kde.gwenview/2-Vitral.png canto=9 areas=u 1
ATHENA_CONFIG_ESTADO depois_reiniciar_shell cores=AthenaEscuro destaque=175,82,222 selecao=131,66,166 icones=AthenaEscuro modo=escuro animados=false galeria=Icon=/usr/share/athena/icones-alternativos/org.kde.gwenview/2-Vitral.png canto=9 areas=u 1
ATHENA_CONFIG pagina doca abriu 350ms janela 430,165 1060x700 ram_kb 242340
ATHENA_DIAG_INICIO
ATHENA_DIAG_FIM
ATHENA_CONFIG_ESTADO final cores=AthenaClaro destaque=52,120,246 selecao=112,160,248 icones=Athena modo=claro animados=true galeria= canto=7 areas=u 1
ATHENA_FIM
```

## Serial completa (final)
```
[!p]104[?7hATHENA_INFO plasma_pronto_s 6.69
ATHENA_ESCALA antes 	Scale: 1.05 
ATHENA_ESCALA depois 	Scale: 1 
ATHENA_RAM repouso_mb 1011
ATHENA_BOOT Startup finished in 1.849s (kernel) + 1.933s (userspace) = 3.783s 
ATHENA_ZRAM /dev/zram0 1960MB 
ATHENA_KDED as 14 appmenu oom-notifier bluedevil keyboard ktimezoned mprisservice desktopnotifier plasma_accentcolor_service audioshortcutsservice networkmanagement plasma-session-shortcuts statusnotifierwatcher freespacenotifier devicenotifications
ATHENA_PROC 151 processos
ATHENA_PSS plasmashell 412MB
ATHENA_PSS kded6 55MB
ATHENA_PSS ksmserver 37MB
ATHENA_PSS Xwayland 30MB
ATHENA_PSS startplasma-way 11MB
ATHENA_PSS kactivitymanage 10MB
ATHENA_PSS obexd 8MB
ATHENA_PSS kioworker 6MB
ATHENA_PSS wireplumber 5MB
ATHENA_PSS pipewire 5MB
ATHENA_PSS gmenudbusmenupr 4MB
ATHENA_PSS xembedsniproxy 4MB
ATHENA_PSS kwin_wayland_wr 2MB
ATHENA_PSS pipewire-pulse 2MB
ATHENA_PSS plasma_waitforn 1MB
ATHENA_PSS bash 1MB
ATHENA_PSS dbus-daemon 0MB
ATHENA_PSS athena-medir 0MB
ATHENA_PSS mpris-proxy 0MB
ATHENA_PSS dbus-daemon 0MB
ATHENA_PSS athena-medir 0MB
ATHENA_PSS sort 0MB
ATHENA_PSS head 0MB
ATHENA_MALLOC plasmashell:  | kaccess rodando: não
ATHENA_SMAPS plasmashell 207 [anon];102 [heap];79 [bibliotecas .so];12 /memfd:mesa-shared;4 /home/athena/.cache/plasma_theme_athena.kcache;3 [arquivos do sistema];1 /memfd:JSGCHeap:QtQml;0 [vvar];
ATHENA_SVC_USUARIO app-athena\x2dmedir@autostart.service
ATHENA_SVC_USUARIO dbus.service
ATHENA_SVC_USUARIO mpris-proxy.service
ATHENA_SVC_USUARIO obex.service
ATHENA_SVC_USUARIO pipewire-pulse.service
ATHENA_SVC_USUARIO pipewire.service
ATHENA_SVC_USUARIO plasma-gmenudbusmenuproxy.service
ATHENA_SVC_USUARIO plasma-kactivitymanagerd.service
ATHENA_SVC_USUARIO plasma-kded6.service
ATHENA_SVC_USUARIO plasma-ksmserver.service
ATHENA_SVC_USUARIO plasma-kwin_wayland.service
ATHENA_SVC_USUARIO plasma-plasmashell.service
ATHENA_SVC_USUARIO plasma-polkit-agent.service
ATHENA_SVC_USUARIO plasma-powerdevil.service
ATHENA_SVC_USUARIO plasma-xembedsniproxy.service
ATHENA_SVC_USUARIO wireplumber.service
ATHENA_SVC_SISTEMA accounts-daemon.service
ATHENA_SVC_SISTEMA athena-diagnostico.service
ATHENA_SVC_SISTEMA dbus.service
ATHENA_SVC_SISTEMA getty@tty1.service
ATHENA_SVC_SISTEMA NetworkManager.service
ATHENA_SVC_SISTEMA polkit.service
ATHENA_SVC_SISTEMA systemd-hostnamed.service
ATHENA_SVC_SISTEMA systemd-journald.service
ATHENA_SVC_SISTEMA systemd-localed.service
ATHENA_SVC_SISTEMA systemd-logind.service
ATHENA_SVC_SISTEMA systemd-udevd.service
ATHENA_SVC_SISTEMA udisks2.service
ATHENA_SVC_SISTEMA user@1000.service
ATHENA_TIMER systemd-tmpfiles-clean.timer
ATHENA_TIMER dpkg-db-backup.timer
ATHENA_TIMER fstrim.timer
ATHENA_TIMER apt-daily.timer
ATHENA_TIMER apt-daily-upgrade.timer
ATHENA_FOTO 01-area-de-trabalho
ATHENA_CONFIG_ESTADO inicio cores=AthenaClaro destaque=52,120,246 selecao=112,160,248 icones=Athena modo= animados=true galeria= canto= areas=u 1
ATHENA_CONFIG pagina aparencia abriu 371ms janela 430,165 1060x700 ram_kb 260472
ATHENA_FOTO 50-config-aparencia
ATHENA_CONFIG pagina doca abriu 348ms janela 430,165 1060x700 ram_kb 242420
ATHENA_FOTO 50-config-doca
ATHENA_CONFIG pagina multitarefa abriu 319ms janela 430,165 1060x700 ram_kb 240964
ATHENA_FOTO 50-config-multitarefa
ATHENA_CONFIG pagina telas abriu 298ms janela 430,165 1060x700 ram_kb 240912
ATHENA_FOTO 50-config-telas
ATHENA_CONFIG pagina som abriu 303ms janela 430,165 1060x700 ram_kb 236864
ATHENA_FOTO 50-config-som
ATHENA_CONFIG pagina aparencia abriu 331ms janela 430,165 1060x700 ram_kb 247536
ATHENA_TOQUE 601 1091 326
ATHENA_TOQUE 602 986 489
ATHENA_CONFIG_DESTAQUE athenarc=#af52de kdeglobals=175,82,222
ATHENA_FOTO 51-config-escuro-roxo
ATHENA_CONFIG_ESTADO depois_escuro_roxo cores=AthenaEscuro destaque=175,82,222 selecao=131,66,166 icones=AthenaEscuro modo=escuro animados=true galeria= canto= areas=u 1
ATHENA_CONFIG pagina doca abriu 348ms janela 430,165 1060x700 ram_kb 241052
ATHENA_FOTO 52-config-escuro-doca
ATHENA_CONFIG pagina multitarefa abriu 306ms janela 430,165 1060x700 ram_kb 240312
ATHENA_FOTO 52-config-escuro-multitarefa
ATHENA_CONFIG pagina telas abriu 313ms janela 430,165 1060x700 ram_kb 241388
ATHENA_FOTO 52-config-escuro-telas
ATHENA_CONFIG pagina som abriu 320ms janela 430,165 1060x700 ram_kb 237180
ATHENA_FOTO 52-config-escuro-som
ATHENA_CONFIG pagina doca abriu 362ms janela 430,165 1060x700 ram_kb 241240
ATHENA_TOQUE 603 1091 425
ATHENA_FOTO 53-config-doca-versoes
ATHENA_TOQUE 604 986 683
ATHENA_TOQUE 605 1414 290
ATHENA_FOTO 54-config-doca-trocou
ATHENA_CONFIG_ESTADO depois_doca cores=AthenaEscuro destaque=175,82,222 selecao=131,66,166 icones=AthenaEscuro modo=escuro animados=false galeria=Icon=/usr/share/athena/icones-alternativos/org.kde.gwenview/2-Vitral.png canto= areas=u 1
ATHENA_CONFIG pagina multitarefa abriu 312ms janela 430,165 1060x700 ram_kb 240656
ATHENA_TOQUE 606 1414 290
ATHENA_FOTO 55-config-multitarefa-mudou
ATHENA_CONFIG_ESTADO depois_multitarefa cores=AthenaEscuro destaque=175,82,222 selecao=131,66,166 icones=AthenaEscuro modo=escuro animados=false galeria=Icon=/usr/share/athena/icones-alternativos/org.kde.gwenview/2-Vitral.png canto=9 areas=u 1
ATHENA_CONFIG_ESTADO depois_reiniciar_shell cores=AthenaEscuro destaque=175,82,222 selecao=131,66,166 icones=AthenaEscuro modo=escuro animados=false galeria=Icon=/usr/share/athena/icones-alternativos/org.kde.gwenview/2-Vitral.png canto=9 areas=u 1
ATHENA_CONFIG pagina doca abriu 350ms janela 430,165 1060x700 ram_kb 242340
ATHENA_FOTO 56-config-depois-de-reiniciar
ATHENA_DIAG_INICIO
dez 06 13:27:35 athena kernel: Speculative Return Stack Overflow: IBPB-extending microcode not applied!
dez 06 13:27:35 athena kernel: Speculative Return Stack Overflow: WARNING: See https://kernel.org/doc/html/latest/admin-guide/hw-vuln/srso.html for mitigation options.
dez 06 13:27:35 athena kernel: amd_pstate: The CPPC feature is supported but currently disabled by the BIOS.
                               Please enable it if your BIOS has the CPPC option.
dez 06 13:27:35 athena kernel: amd_pstate: the _CPC object is not present in SBIOS or ACPI disabled
dez 06 13:27:35 athena kernel: ata3.00: LPM support broken, forcing max_power
dez 06 13:27:35 athena kernel: ata3.00: LPM support broken, forcing max_power
dez 06 13:27:36 athena udisksd[511]: Error probing device: Error sending ATA command IDENTIFY PACKET DEVICE to '/dev/sr0': Unexpected sense data returned:
                                     0000: f0 00 0b 00  58 00 01 0a  00 00 00 00  00 00 00 00    ....X...........
                                     0010: 00 00 00 00  00 00 00 00  00 00 00 00  00 00 00 00    ................
                                      (g-io-error-quark, 0)
dez 06 13:27:37 athena wireplumber[582]: mod.rt: RTKit error: org.freedesktop.DBus.Error.ServiceUnknown
dez 06 13:27:37 athena wireplumber[582]: mod.rt: RTKit does not give us MaxRealtimePriority, using 1
dez 06 13:27:37 athena wireplumber[582]: mod.rt: RTKit error: org.freedesktop.DBus.Error.ServiceUnknown
dez 06 13:27:37 athena pipewire[581]: mod.rt: RTKit error: org.freedesktop.DBus.Error.ServiceUnknown
dez 06 13:27:37 athena pipewire[581]: mod.rt: RTKit does not give us MaxRealtimePriority, using 1
dez 06 13:27:37 athena pipewire-pulse[584]: mod.rt: RTKit error: org.freedesktop.DBus.Error.ServiceUnknown
dez 06 13:27:37 athena pipewire-pulse[584]: mod.rt: RTKit does not give us MaxRealtimePriority, using 1
dez 06 13:27:37 athena wireplumber[582]: mod.rt: RTKit does not give us MinNiceLevel, using 0
dez 06 13:27:37 athena pipewire-pulse[584]: mod.rt: RTKit error: org.freedesktop.DBus.Error.ServiceUnknown
dez 06 13:27:37 athena pipewire-pulse[584]: mod.rt: RTKit does not give us MinNiceLevel, using 0
dez 06 13:27:37 athena pipewire[581]: mod.rt: RTKit error: org.freedesktop.DBus.Error.ServiceUnknown
dez 06 13:27:37 athena pipewire[581]: mod.rt: RTKit does not give us MinNiceLevel, using 0
dez 06 13:27:37 athena wireplumber[582]: mod.rt: RTKit error: org.freedesktop.DBus.Error.ServiceUnknown
dez 06 13:27:37 athena wireplumber[582]: mod.rt: RTKit does not give us RTTimeUSecMax, using -1
dez 06 13:27:37 athena pipewire-pulse[584]: mod.rt: RTKit error: org.freedesktop.DBus.Error.ServiceUnknown
dez 06 13:27:37 athena pipewire-pulse[584]: mod.rt: RTKit does not give us RTTimeUSecMax, using -1
dez 06 13:27:37 athena pipewire[581]: mod.rt: RTKit error: org.freedesktop.DBus.Error.ServiceUnknown
dez 06 13:27:37 athena pipewire[581]: mod.rt: RTKit does not give us RTTimeUSecMax, using -1
dez 06 13:27:37 athena wireplumber[582]: pw.resource: can't create node: Arquivo ou diretório inexistente
dez 06 13:27:37 athena wireplumber[582]: wp-node: failed to create node from factory 'spa-node-factory'
dez 06 13:27:39 athena org.kde.powerdevil.discretegpuhelper[789]: Detected locale "C" with character encoding "ANSI_X3.4-1968", which is not UTF-8.
                                                                  Qt depends on a UTF-8 locale, and has switched to "C.UTF-8" instead.
                                                                  If this causes problems, reconfigure your locale. See the locale(1) manual
                                                                  for more information.
dez 06 13:27:39 athena org.kde.powerdevil.chargethresholdhelper[803]: Detected locale "C" with character encoding "ANSI_X3.4-1968", which is not UTF-8.
                                                                      Qt depends on a UTF-8 locale, and has switched to "C.UTF-8" instead.
                                                                      If this causes problems, reconfigure your locale. See the locale(1) manual
                                                                      for more information.
dez 06 13:27:39 athena org.kde.powerdevil.backlighthelper[820]: org.kde.powerdevil: no kernel backlight interface found
dez 06 13:27:39 athena org.kde.powerdevil.backlighthelper[820]: Detected locale "C" with character encoding "ANSI_X3.4-1968", which is not UTF-8.
                                                                Qt depends on a UTF-8 locale, and has switched to "C.UTF-8" instead.
                                                                If this causes problems, reconfigure your locale. See the locale(1) manual
                                                                for more information.
dez 06 13:27:40 athena obexd[947]: Unable to acquire registry: Error calling StartServiceByName for org.gnome.evolution.dataserver.Sources5: Unit evolution-source-registry.service not found.
dez 06 13:27:40 athena obexd[947]: Unable to acquire registry: Error calling StartServiceByName for org.gnome.evolution.dataserver.Sources5: Unit evolution-source-registry.service not found.
dez 06 13:28:38 athena org.kde.KSplash[612]: org.kde.plasma.waitforname: WaitForName: Service was not registered within timeout
ATHENA_DIAG_FIM
ATHENA_CONFIG_ESTADO final cores=AthenaClaro destaque=52,120,246 selecao=112,160,248 icones=Athena modo=claro animados=true galeria= canto=7 areas=u 1
ATHENA_FIM
```
