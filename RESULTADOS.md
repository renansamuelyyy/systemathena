# Athena OS · Fase 1 · resultados da máquina virtual

Máquina virtual: KVM, 4 núcleos, 4 GB de RAM, tela 1920 × 1080, vídeo por software (llvmpipe).
No PC real o vídeo é pela placa de vídeo, então animações e abertura tendem a ser mais rápidas.

```
[!p]104[?7hATHENA_INFO plasma_pronto_s 9.25
ATHENA_ESCALA antes 	Scale: 1.05 
ATHENA_ESCALA depois 	Scale: 1 
ATHENA_RAM repouso_mb 1119
ATHENA_BOOT Startup finished in 2.782s (kernel) + 2.405s (userspace) = 5.187s 
ATHENA_ZRAM /dev/zram0 1960MB 
ATHENA_KDED as 16 kded_accounts statusnotifierwatcher mprisservice freespacenotifier bluedevil audioshortcutsservice devicenotifications plasma-session-shortcuts ktimezoned appmenu desktopnotifier plasma_accentcolor_service printmanager networkmanagement keyboard oom-notifier
ATHENA_PROC 179 processos
ATHENA_PSS plasmashell 428MB
ATHENA_PSS kded6 54MB
ATHENA_PSS xdg-desktop-por 43MB
ATHENA_PSS ksmserver 35MB
ATHENA_PSS Xwayland 29MB
ATHENA_PSS startplasma-way 11MB
ATHENA_PSS kactivitymanage 9MB
ATHENA_PSS obexd 6MB
ATHENA_PSS kioworker 6MB
ATHENA_PSS xdg-desktop-por 6MB
ATHENA_PSS pipewire 5MB
ATHENA_PSS wireplumber 5MB
ATHENA_PSS gmenudbusmenupr 4MB
ATHENA_PSS xembedsniproxy 4MB
ATHENA_PSS kwin_wayland_wr 2MB
ATHENA_PSS pipewire-pulse 2MB
ATHENA_PSS plasma_waitforn 1MB
ATHENA_PSS xdg-document-po 1MB
ATHENA_PSS at-spi2-registr 1MB
ATHENA_PSS dbus-daemon 1MB
ATHENA_PSS bash 1MB
ATHENA_PSS at-spi-bus-laun 1MB
ATHENA_PSS xdg-permission- 0MB
ATHENA_PSS dbus-daemon 0MB
ATHENA_PSS athena-medir 0MB
ATHENA_MALLOC plasmashell:  | kaccess rodando: não
ATHENA_SMAPS plasmashell 216 [anon];107 [heap];77 [bibliotecas .so];13 /memfd:mesa-shared;4 /home/athena/.cache/plasma_theme_athena.kcache;3 [arquivos do sistema];1 /memfd:JSGCHeap:QtQml;0 [vvar];
ATHENA_SVC_USUARIO app-athena\x2dmedir@autostart.service
ATHENA_SVC_USUARIO at-spi-dbus-bus.service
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
ATHENA_SVC_USUARIO plasma-xdg-desktop-portal-kde.service
ATHENA_SVC_USUARIO plasma-xembedsniproxy.service
ATHENA_SVC_USUARIO ssh-agent.service
ATHENA_SVC_USUARIO wireplumber.service
ATHENA_SVC_USUARIO xdg-desktop-portal.service
ATHENA_SVC_USUARIO xdg-document-portal.service
ATHENA_SVC_USUARIO xdg-permission-store.service
ATHENA_SVC_SISTEMA accounts-daemon.service
ATHENA_SVC_SISTEMA athena-diagnostico.service
ATHENA_SVC_SISTEMA dbus.service
ATHENA_SVC_SISTEMA getty@tty1.service
ATHENA_SVC_SISTEMA NetworkManager.service
ATHENA_SVC_SISTEMA polkit.service
ATHENA_SVC_SISTEMA power-profiles-daemon.service
ATHENA_SVC_SISTEMA systemd-hostnamed.service
ATHENA_SVC_SISTEMA systemd-journald.service
ATHENA_SVC_SISTEMA systemd-localed.service
ATHENA_SVC_SISTEMA systemd-logind.service
ATHENA_SVC_SISTEMA systemd-resolved.service
ATHENA_SVC_SISTEMA systemd-timesyncd.service
ATHENA_SVC_SISTEMA systemd-udevd.service
ATHENA_SVC_SISTEMA udisks2.service
ATHENA_SVC_SISTEMA unattended-upgrades.service
ATHENA_SVC_SISTEMA usbguard-dbus.service
ATHENA_SVC_SISTEMA usbguard.service
ATHENA_SVC_SISTEMA user@1000.service
ATHENA_SVC_SISTEMA wpa_supplicant.service
ATHENA_TIMER systemd-tmpfiles-clean.timer
ATHENA_TIMER apt-daily-upgrade.timer
ATHENA_TIMER apt-daily.timer
ATHENA_TIMER dpkg-db-backup.timer
ATHENA_TIMER e2scrub_all.timer
ATHENA_TIMER fstrim.timer
ATHENA_U3 pacotes bsdtar=ok unar=ok 7z=ok okular=ok kwrite=ok libreoffice=ok xdg-open=ok  portal=1
ATHENA_U3 abrir fotos.zip mime=application/zip padrao=athena-abrir-especial.desktop janela=athena-arquivos, erro=
ATHENA_U3 abrir trabalho.rar mime=application/vnd.rar padrao=athena-abrir-especial.desktop janela=athena-arquivos, erro=
ATHENA_U3 abrir backup.7z mime=application/x-7z-compressed padrao=athena-abrir-especial.desktop janela=athena-arquivos, erro=
ATHENA_U3 abrir projeto.tar.gz mime=application/x-compressed-tar padrao=athena-abrir-especial.desktop janela=athena-arquivos, erro=
ATHENA_U3 abrir contrato.pdf mime=application/pdf padrao=okularApplication_pdf.desktop janela=org.kde.okular, erro=
ATHENA_U3 abrir relatorio.docx mime=application/vnd.openxmlformats-officedocument.wordprocessingml.document padrao=libreoffice-writer.desktop janela=1797659718035,libreoffice-startcenter,libreoffice-writer, erro=
ATHENA_U3 abrir notas.txt mime=text/plain padrao=org.kde.kate.desktop janela=org.kde.kwrite, erro=
ATHENA_U3 abrir programa-linux.tar.bz2 mime=application/x-bzip2-compressed-tar padrao=athena-abrir-especial.desktop janela=athena-arquivos, erro=
ATHENA_DIAG_INICIO
ATHENA_DIAG_FIM
ATHENA_U3 abrir Programa.AppImage mime=application/vnd.appimage padrao=athena-abrir-especial.desktop janela=org.kde.konsole, erro=
ATHENA_U3 arquivos_log QObject: Cannot create children for a parent that is in a different thread.|(Parent is QApplication(0x7ffd498a1930), parent's thread is QThread(0x5609221184c0), current thread is QQuickPixmapReader(0x5609241c6af0)|QObject::installEventFilter(): Cannot filter events for objects in a different thread.|
ATHENA_MOVE 9300 763 270
ATHENA_DUPLO 9301 763 270
ATHENA_TOQUE 9302 1394 247
ATHENA_U3 extraido fotos.zip,pasta,
ATHENA_TECLA 9303 alt-left
ATHENA_U3 arquivos_log Ignoring sourceSize request for image url that came from grabToImage. Use the targetSize parameter of the grabToImage() function instead.|QObject: Cannot create children for a parent that is in a different thread.|(Parent is QApplication(0x7ffee3d3b7b0), parent's thread is QThread(0x55dba94bd4c0), current thread is QQuickPixmapReader(0x55dbae550dc0)|QObject::installEventFilter(): Cannot filter events for objects in a different thread.|
ATHENA_DIREITO 9304 763 270
ATHENA_TOQUE 9305 823 325
ATHENA_U3 rar_extraido /home/athena/T:,pasta,trabalho.rar,,/home/athena/T/pasta:,leia-me.txt,
ATHENA_U3 arquivos_log QObject: Cannot create children for a parent that is in a different thread.|(Parent is QApplication(0x7ffefdeffd10), parent's thread is QThread(0x5569d48754c0), current thread is QQuickPixmapReader(0x5569d89ae180)|QObject::installEventFilter(): Cannot filter events for objects in a different thread.|
ATHENA_TOQUE 9306 763 270
ATHENA_TECLA 9307 ctrl-a
ATHENA_DIREITO 9308 763 270
ATHENA_TOQUE 9309 823 453
ATHENA_TECLA 9310 ret
ATHENA_U3 compactado Arquivos.zip,contrato.pdf,foto.jpg,relatorio.docx, conteudo=contrato.pdf,foto.jpg,relatorio.docx,
ATHENA_U3 arquivos_log QObject: Cannot create children for a parent that is in a different thread.|(Parent is QApplication(0x7ffe47f5dda0), parent's thread is QThread(0x56217eae64c0), current thread is QQuickPixmapReader(0x562181fd7a40)|QObject::installEventFilter(): Cannot filter events for objects in a different thread.|
ATHENA_DUPLO 9311 763 270
ATHENA_TECLA 9312 e
ATHENA_TECLA 9313 r
ATHENA_TECLA 9314 r
ATHENA_TECLA 9315 a
ATHENA_TECLA 9316 d
ATHENA_TECLA 9317 a
ATHENA_TECLA 9319 ret
ATHENA_TECLA 9320 a
ATHENA_TECLA 9321 t
ATHENA_TECLA 9322 h
ATHENA_TECLA 9323 e
ATHENA_TECLA 9324 n
ATHENA_TECLA 9325 a
ATHENA_TECLA 9326 1
ATHENA_TECLA 9327 2
ATHENA_TECLA 9328 3
ATHENA_TECLA 9330 ret
ATHENA_U3 arquivos_log Ignoring sourceSize request for image url that came from grabToImage. Use the targetSize parameter of the grabToImage() function instead.|QObject: Cannot create children for a parent that is in a different thread.|(Parent is QApplication(0x7ffc0b0e3460), parent's thread is QThread(0x563c568f54c0), current thread is QQuickPixmapReader(0x563c5bbd3ec0)|QObject::installEventFilter(): Cannot filter events for objects in a different thread.|
ATHENA_DUPLO 9331 763 270
ATHENA_TECLA 9332 ret
ATHENA_U3 instalado Programa, desktop=/home/athena/.local/share/applications/athena-programa-programa.desktop,
ATHENA_TECLA 9333 esc
ATHENA_U3 programa_pelo_menu janela=org.kde.konsole,
ATHENA_U3 appimage_info NOME Programa FORMA appimage TAMANHO 64 
ATHENA_U3 desinstalado programas= desktop=0
ATHENA_U3 menu Planilhas Apresentações Documentos Loja Música Navegador Fotos Vídeos Calculadora Terminal Editor de texto Notas Calendário Leitor de PDF            
ATHENA_U3 loja  appstream=appstream.xml,appstream.xml.gz,icons,
ATHENA_U3 kate_no_menu 1 padrao_txt=org.kde.kate.desktop
ATHENA_FIM
```

## Serial completa (final)
```
[!p]104[?7hATHENA_INFO plasma_pronto_s 9.25
ATHENA_ESCALA antes 	Scale: 1.05 
ATHENA_ESCALA depois 	Scale: 1 
ATHENA_RAM repouso_mb 1119
ATHENA_BOOT Startup finished in 2.782s (kernel) + 2.405s (userspace) = 5.187s 
ATHENA_ZRAM /dev/zram0 1960MB 
ATHENA_KDED as 16 kded_accounts statusnotifierwatcher mprisservice freespacenotifier bluedevil audioshortcutsservice devicenotifications plasma-session-shortcuts ktimezoned appmenu desktopnotifier plasma_accentcolor_service printmanager networkmanagement keyboard oom-notifier
ATHENA_PROC 179 processos
ATHENA_PSS plasmashell 428MB
ATHENA_PSS kded6 54MB
ATHENA_PSS xdg-desktop-por 43MB
ATHENA_PSS ksmserver 35MB
ATHENA_PSS Xwayland 29MB
ATHENA_PSS startplasma-way 11MB
ATHENA_PSS kactivitymanage 9MB
ATHENA_PSS obexd 6MB
ATHENA_PSS kioworker 6MB
ATHENA_PSS xdg-desktop-por 6MB
ATHENA_PSS pipewire 5MB
ATHENA_PSS wireplumber 5MB
ATHENA_PSS gmenudbusmenupr 4MB
ATHENA_PSS xembedsniproxy 4MB
ATHENA_PSS kwin_wayland_wr 2MB
ATHENA_PSS pipewire-pulse 2MB
ATHENA_PSS plasma_waitforn 1MB
ATHENA_PSS xdg-document-po 1MB
ATHENA_PSS at-spi2-registr 1MB
ATHENA_PSS dbus-daemon 1MB
ATHENA_PSS bash 1MB
ATHENA_PSS at-spi-bus-laun 1MB
ATHENA_PSS xdg-permission- 0MB
ATHENA_PSS dbus-daemon 0MB
ATHENA_PSS athena-medir 0MB
ATHENA_MALLOC plasmashell:  | kaccess rodando: não
ATHENA_SMAPS plasmashell 216 [anon];107 [heap];77 [bibliotecas .so];13 /memfd:mesa-shared;4 /home/athena/.cache/plasma_theme_athena.kcache;3 [arquivos do sistema];1 /memfd:JSGCHeap:QtQml;0 [vvar];
ATHENA_SVC_USUARIO app-athena\x2dmedir@autostart.service
ATHENA_SVC_USUARIO at-spi-dbus-bus.service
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
ATHENA_SVC_USUARIO plasma-xdg-desktop-portal-kde.service
ATHENA_SVC_USUARIO plasma-xembedsniproxy.service
ATHENA_SVC_USUARIO ssh-agent.service
ATHENA_SVC_USUARIO wireplumber.service
ATHENA_SVC_USUARIO xdg-desktop-portal.service
ATHENA_SVC_USUARIO xdg-document-portal.service
ATHENA_SVC_USUARIO xdg-permission-store.service
ATHENA_SVC_SISTEMA accounts-daemon.service
ATHENA_SVC_SISTEMA athena-diagnostico.service
ATHENA_SVC_SISTEMA dbus.service
ATHENA_SVC_SISTEMA getty@tty1.service
ATHENA_SVC_SISTEMA NetworkManager.service
ATHENA_SVC_SISTEMA polkit.service
ATHENA_SVC_SISTEMA power-profiles-daemon.service
ATHENA_SVC_SISTEMA systemd-hostnamed.service
ATHENA_SVC_SISTEMA systemd-journald.service
ATHENA_SVC_SISTEMA systemd-localed.service
ATHENA_SVC_SISTEMA systemd-logind.service
ATHENA_SVC_SISTEMA systemd-resolved.service
ATHENA_SVC_SISTEMA systemd-timesyncd.service
ATHENA_SVC_SISTEMA systemd-udevd.service
ATHENA_SVC_SISTEMA udisks2.service
ATHENA_SVC_SISTEMA unattended-upgrades.service
ATHENA_SVC_SISTEMA usbguard-dbus.service
ATHENA_SVC_SISTEMA usbguard.service
ATHENA_SVC_SISTEMA user@1000.service
ATHENA_SVC_SISTEMA wpa_supplicant.service
ATHENA_TIMER systemd-tmpfiles-clean.timer
ATHENA_TIMER apt-daily-upgrade.timer
ATHENA_TIMER apt-daily.timer
ATHENA_TIMER dpkg-db-backup.timer
ATHENA_TIMER e2scrub_all.timer
ATHENA_TIMER fstrim.timer
ATHENA_FOTO 01-area-de-trabalho
ATHENA_U3 pacotes bsdtar=ok unar=ok 7z=ok okular=ok kwrite=ok libreoffice=ok xdg-open=ok  portal=1
ATHENA_U3 abrir fotos.zip mime=application/zip padrao=athena-abrir-especial.desktop janela=athena-arquivos, erro=
ATHENA_FOTO 601-abre-fotos
ATHENA_U3 abrir trabalho.rar mime=application/vnd.rar padrao=athena-abrir-especial.desktop janela=athena-arquivos, erro=
ATHENA_FOTO 602-abre-trabalho
ATHENA_U3 abrir backup.7z mime=application/x-7z-compressed padrao=athena-abrir-especial.desktop janela=athena-arquivos, erro=
ATHENA_FOTO 603-abre-backup
ATHENA_U3 abrir projeto.tar.gz mime=application/x-compressed-tar padrao=athena-abrir-especial.desktop janela=athena-arquivos, erro=
ATHENA_FOTO 604-abre-projeto
ATHENA_U3 abrir contrato.pdf mime=application/pdf padrao=okularApplication_pdf.desktop janela=org.kde.okular, erro=
ATHENA_FOTO 605-abre-contrato
ATHENA_U3 abrir relatorio.docx mime=application/vnd.openxmlformats-officedocument.wordprocessingml.document padrao=libreoffice-writer.desktop janela=1797659718035,libreoffice-startcenter,libreoffice-writer, erro=
ATHENA_FOTO 606-abre-relatorio
ATHENA_U3 abrir notas.txt mime=text/plain padrao=org.kde.kate.desktop janela=org.kde.kwrite, erro=
ATHENA_FOTO 607-abre-notas
ATHENA_U3 abrir programa-linux.tar.bz2 mime=application/x-bzip2-compressed-tar padrao=athena-abrir-especial.desktop janela=athena-arquivos, erro=
ATHENA_FOTO 608-abre-programa-linux
ATHENA_DIAG_INICIO
dez 19 02:53:33 athena kernel: Speculative Return Stack Overflow: IBPB-extending microcode not applied!
dez 19 02:53:33 athena kernel: Speculative Return Stack Overflow: WARNING: See https://kernel.org/doc/html/latest/admin-guide/hw-vuln/srso.html for mitigation options.
dez 19 02:53:33 athena kernel: amd_pstate: the _CPC object is not present in SBIOS or ACPI disabled
dez 19 02:53:33 athena kernel: ata3.00: LPM support broken, forcing max_power
dez 19 02:53:33 athena kernel: ata3.00: LPM support broken, forcing max_power
dez 19 02:53:35 athena udisksd[528]: Error probing device: Error sending ATA command IDENTIFY PACKET DEVICE to '/dev/sr0': Unexpected sense data returned:
                                     0000: f0 00 0b 00  58 00 01 0a  00 00 00 00  00 00 00 00    ....X...........
                                     0010: 00 00 00 00  00 00 00 00  00 00 00 00  00 00 00 00    ................
                                      (g-io-error-quark, 0)
dez 19 02:53:36 athena pipewire[633]: mod.rt: RTKit error: org.freedesktop.DBus.Error.ServiceUnknown
dez 19 02:53:36 athena pipewire[633]: mod.rt: RTKit does not give us MaxRealtimePriority, using 1
dez 19 02:53:36 athena pipewire-pulse[637]: mod.rt: RTKit error: org.freedesktop.DBus.Error.ServiceUnknown
dez 19 02:53:36 athena pipewire-pulse[637]: mod.rt: RTKit does not give us MaxRealtimePriority, using 1
dez 19 02:53:36 athena pipewire[633]: mod.rt: RTKit error: org.freedesktop.DBus.Error.ServiceUnknown
dez 19 02:53:36 athena pipewire[633]: mod.rt: RTKit does not give us MinNiceLevel, using 0
dez 19 02:53:36 athena pipewire-pulse[637]: mod.rt: RTKit error: org.freedesktop.DBus.Error.ServiceUnknown
dez 19 02:53:36 athena pipewire-pulse[637]: mod.rt: RTKit does not give us MinNiceLevel, using 0
dez 19 02:53:36 athena pipewire[633]: mod.rt: RTKit error: org.freedesktop.DBus.Error.ServiceUnknown
dez 19 02:53:36 athena pipewire[633]: mod.rt: RTKit does not give us RTTimeUSecMax, using -1
dez 19 02:53:36 athena wireplumber[635]: mod.rt: RTKit error: org.freedesktop.DBus.Error.ServiceUnknown
dez 19 02:53:36 athena wireplumber[635]: mod.rt: RTKit does not give us MaxRealtimePriority, using 1
dez 19 02:53:36 athena wireplumber[635]: mod.rt: RTKit error: org.freedesktop.DBus.Error.ServiceUnknown
dez 19 02:53:36 athena wireplumber[635]: mod.rt: RTKit does not give us MinNiceLevel, using 0
dez 19 02:53:36 athena wireplumber[635]: mod.rt: RTKit error: org.freedesktop.DBus.Error.ServiceUnknown
dez 19 02:53:36 athena pipewire-pulse[637]: mod.rt: RTKit error: org.freedesktop.DBus.Error.ServiceUnknown
dez 19 02:53:36 athena wireplumber[635]: mod.rt: RTKit does not give us RTTimeUSecMax, using -1
dez 19 02:53:36 athena pipewire-pulse[637]: mod.rt: RTKit does not give us RTTimeUSecMax, using -1
dez 19 02:53:36 athena wireplumber[635]: pw.resource: can't create node: Arquivo ou diretório inexistente
dez 19 02:53:36 athena wireplumber[635]: wp-node: failed to create node from factory 'spa-node-factory'
dez 19 02:53:36 athena xdg-desktop-por[682]: Failed to load RealtimeKit property: GDBus.Error:org.freedesktop.DBus.Error.ServiceUnknown: The name org.freedesktop.RealtimeKit1 was not provided by any .service files
dez 19 02:53:36 athena xdg-desktop-por[682]: Failed to load RealtimeKit property: GDBus.Error:org.freedesktop.DBus.Error.ServiceUnknown: The name org.freedesktop.RealtimeKit1 was not provided by any .service files
dez 19 02:53:36 athena xdg-desktop-por[682]: Failed to load RealtimeKit property: GDBus.Error:org.freedesktop.DBus.Error.ServiceUnknown: The name org.freedesktop.RealtimeKit1 was not provided by any .service files
dez 19 02:53:39 athena org.kde.powerdevil.discretegpuhelper[903]: Detected locale "C" with character encoding "ANSI_X3.4-1968", which is not UTF-8.
                                                                  Qt depends on a UTF-8 locale, and has switched to "C.UTF-8" instead.
                                                                  If this causes problems, reconfigure your locale. See the locale(1) manual
                                                                  for more information.
dez 19 02:53:39 athena org.kde.powerdevil.chargethresholdhelper[924]: Detected locale "C" with character encoding "ANSI_X3.4-1968", which is not UTF-8.
                                                                      Qt depends on a UTF-8 locale, and has switched to "C.UTF-8" instead.
                                                                      If this causes problems, reconfigure your locale. See the locale(1) manual
                                                                      for more information.
dez 19 02:53:39 athena org.kde.powerdevil.backlighthelper[932]: org.kde.powerdevil: no kernel backlight interface found
dez 19 02:53:39 athena org.kde.powerdevil.backlighthelper[932]: Detected locale "C" with character encoding "ANSI_X3.4-1968", which is not UTF-8.
                                                                Qt depends on a UTF-8 locale, and has switched to "C.UTF-8" instead.
                                                                If this causes problems, reconfigure your locale. See the locale(1) manual
                                                                for more information.
dez 19 02:53:40 athena obexd[1070]: Unable to acquire registry: Error calling StartServiceByName for org.gnome.evolution.dataserver.Sources5: Unit evolution-source-registry.service not found.
dez 19 02:53:40 athena obexd[1070]: Unable to acquire registry: Error calling StartServiceByName for org.gnome.evolution.dataserver.Sources5: Unit evolution-source-registry.service not found.
dez 19 02:54:37 athena org.kde.KSplash[669]: org.kde.plasma.waitforname: WaitForName: Service was not registered within timeout
dez 19 02:55:28 athena systemd[610]: app-libreoffice\x2dwriter@a17391ed62ac4234971c5116954cc33a.service: Failed with result 'exit-code'.
ATHENA_DIAG_FIM
ATHENA_U3 abrir Programa.AppImage mime=application/vnd.appimage padrao=athena-abrir-especial.desktop janela=org.kde.konsole, erro=
ATHENA_FOTO 609-abre-Programa
ATHENA_U3 arquivos_log QObject: Cannot create children for a parent that is in a different thread.|(Parent is QApplication(0x7ffd498a1930), parent's thread is QThread(0x5609221184c0), current thread is QQuickPixmapReader(0x5609241c6af0)|QObject::installEventFilter(): Cannot filter events for objects in a different thread.|
ATHENA_MOVE 9300 763 270
ATHENA_FOTO 620-zip-antes
ATHENA_DUPLO 9301 763 270
ATHENA_FOTO 621-zip-por-dentro
ATHENA_TOQUE 9302 1394 247
ATHENA_FOTO 622-zip-extrair-tudo
ATHENA_U3 extraido fotos.zip,pasta,
ATHENA_TECLA 9303 alt-left
ATHENA_FOTO 623-zip-de-volta
ATHENA_U3 arquivos_log Ignoring sourceSize request for image url that came from grabToImage. Use the targetSize parameter of the grabToImage() function instead.|QObject: Cannot create children for a parent that is in a different thread.|(Parent is QApplication(0x7ffee3d3b7b0), parent's thread is QThread(0x55dba94bd4c0), current thread is QQuickPixmapReader(0x55dbae550dc0)|QObject::installEventFilter(): Cannot filter events for objects in a different thread.|
ATHENA_DIREITO 9304 763 270
ATHENA_FOTO 624-rar-menu
ATHENA_TOQUE 9305 823 325
ATHENA_FOTO 625-rar-extraido
ATHENA_U3 rar_extraido /home/athena/T:,pasta,trabalho.rar,,/home/athena/T/pasta:,leia-me.txt,
ATHENA_U3 arquivos_log QObject: Cannot create children for a parent that is in a different thread.|(Parent is QApplication(0x7ffefdeffd10), parent's thread is QThread(0x5569d48754c0), current thread is QQuickPixmapReader(0x5569d89ae180)|QObject::installEventFilter(): Cannot filter events for objects in a different thread.|
ATHENA_TOQUE 9306 763 270
ATHENA_TECLA 9307 ctrl-a
ATHENA_DIREITO 9308 763 270
ATHENA_FOTO 626-varios-menu
ATHENA_TOQUE 9309 823 453
ATHENA_FOTO 627-compactar-folha
ATHENA_TECLA 9310 ret
ATHENA_FOTO 628-compactado
ATHENA_U3 compactado Arquivos.zip,contrato.pdf,foto.jpg,relatorio.docx, conteudo=contrato.pdf,foto.jpg,relatorio.docx,
ATHENA_U3 arquivos_log QObject: Cannot create children for a parent that is in a different thread.|(Parent is QApplication(0x7ffe47f5dda0), parent's thread is QThread(0x56217eae64c0), current thread is QQuickPixmapReader(0x562181fd7a40)|QObject::installEventFilter(): Cannot filter events for objects in a different thread.|
ATHENA_DUPLO 9311 763 270
ATHENA_FOTO 629-senha
ATHENA_TECLA 9312 e
ATHENA_TECLA 9313 r
ATHENA_TECLA 9314 r
ATHENA_TECLA 9315 a
ATHENA_TECLA 9316 d
ATHENA_TECLA 9317 a
ATHENA_TECLA 9319 ret
ATHENA_FOTO 630-senha-errada
ATHENA_TECLA 9320 a
ATHENA_TECLA 9321 t
ATHENA_TECLA 9322 h
ATHENA_TECLA 9323 e
ATHENA_TECLA 9324 n
ATHENA_TECLA 9325 a
ATHENA_TECLA 9326 1
ATHENA_TECLA 9327 2
ATHENA_TECLA 9328 3
ATHENA_TECLA 9330 ret
ATHENA_FOTO 631-senha-certa
ATHENA_U3 arquivos_log Ignoring sourceSize request for image url that came from grabToImage. Use the targetSize parameter of the grabToImage() function instead.|QObject: Cannot create children for a parent that is in a different thread.|(Parent is QApplication(0x7ffc0b0e3460), parent's thread is QThread(0x563c568f54c0), current thread is QQuickPixmapReader(0x563c5bbd3ec0)|QObject::installEventFilter(): Cannot filter events for objects in a different thread.|
ATHENA_DUPLO 9331 763 270
ATHENA_FOTO 632-programa-pergunta
ATHENA_TECLA 9332 ret
ATHENA_FOTO 633-programa-instalando
ATHENA_FOTO 634-programa-pronto
ATHENA_U3 instalado Programa, desktop=/home/athena/.local/share/applications/athena-programa-programa.desktop,
ATHENA_TECLA 9333 esc
ATHENA_U3 programa_pelo_menu janela=org.kde.konsole,
ATHENA_FOTO 635-programa-rodando
ATHENA_U3 appimage_info NOME Programa FORMA appimage TAMANHO 64 
ATHENA_U3 desinstalado programas= desktop=0
ATHENA_U3 menu Planilhas Apresentações Documentos Loja Música Navegador Fotos Vídeos Calculadora Terminal Editor de texto Notas Calendário Leitor de PDF            
ATHENA_FOTO 640-loja-firefox
ATHENA_U3 loja  appstream=appstream.xml,appstream.xml.gz,icons,
ATHENA_U3 kate_no_menu 1 padrao_txt=org.kde.kate.desktop
ATHENA_FIM
```
