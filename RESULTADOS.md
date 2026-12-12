# Athena OS · Fase 1 · resultados da máquina virtual

Máquina virtual: KVM, 4 núcleos, 4 GB de RAM, tela 1920 × 1080, vídeo por software (llvmpipe).
No PC real o vídeo é pela placa de vídeo, então animações e abertura tendem a ser mais rápidas.

```
[!p]104[?7hATHENA_INFO plasma_pronto_s 6.81
ATHENA_ESCALA antes 	Scale: 1.05 
ATHENA_ESCALA depois 	Scale: 1 
ATHENA_RAM repouso_mb 1070
ATHENA_BOOT Startup finished in 1.936s (kernel) + 1.955s (userspace) = 3.891s 
ATHENA_ZRAM /dev/zram0 1960MB 
ATHENA_KDED as 16 bluedevil kded_accounts plasma_accentcolor_service mprisservice appmenu devicenotifications networkmanagement printmanager freespacenotifier oom-notifier ktimezoned plasma-session-shortcuts statusnotifierwatcher keyboard audioshortcutsservice desktopnotifier
ATHENA_PROC 161 processos
ATHENA_PSS plasmashell 447MB
ATHENA_PSS kded6 56MB
ATHENA_PSS ksmserver 37MB
ATHENA_PSS Xwayland 30MB
ATHENA_PSS startplasma-way 11MB
ATHENA_PSS kactivitymanage 10MB
ATHENA_PSS obexd 7MB
ATHENA_PSS kioworker 6MB
ATHENA_PSS wireplumber 5MB
ATHENA_PSS pipewire 5MB
ATHENA_PSS gmenudbusmenupr 4MB
ATHENA_PSS xembedsniproxy 4MB
ATHENA_PSS kwin_wayland_wr 2MB
ATHENA_PSS pipewire-pulse 2MB
ATHENA_PSS plasma_waitforn 1MB
ATHENA_PSS at-spi2-registr 1MB
ATHENA_PSS at-spi-bus-laun 1MB
ATHENA_PSS dbus-daemon 0MB
ATHENA_PSS bash 0MB
ATHENA_PSS dbus-daemon 0MB
ATHENA_PSS athena-medir 0MB
ATHENA_PSS mpris-proxy 0MB
ATHENA_PSS dbus-daemon 0MB
ATHENA_PSS athena-medir 0MB
ATHENA_PSS sort 0MB
ATHENA_MALLOC plasmashell:  | kaccess rodando: não
ATHENA_SMAPS plasmashell 238 [anon];104 [heap];80 [bibliotecas .so];13 /memfd:mesa-shared;4 /home/athena/.cache/plasma_theme_athena.kcache;3 [arquivos do sistema];1 /memfd:JSGCHeap:QtQml;0 [vvar];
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
ATHENA_SVC_USUARIO plasma-xembedsniproxy.service
ATHENA_SVC_USUARIO ssh-agent.service
ATHENA_SVC_USUARIO wireplumber.service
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
ATHENA_SVC_SISTEMA systemd-timesyncd.service
ATHENA_SVC_SISTEMA systemd-udevd.service
ATHENA_SVC_SISTEMA udisks2.service
ATHENA_SVC_SISTEMA user@1000.service
ATHENA_TIMER systemd-tmpfiles-clean.timer
ATHENA_TIMER apt-daily-upgrade.timer
ATHENA_TIMER apt-daily.timer
ATHENA_TIMER dpkg-db-backup.timer
ATHENA_TIMER fstrim.timer
ATHENA_AREA_SERVICOS qml: athena-avisos: pronto; dono = true 
ATHENA_MENSAGENS_HISTORICO 8 linhas: {"cat":"app","chave":"app:loja","entrada":"org.kde.discover","icone":"plasmadiscover","id":"1797046290662-0","nome":"Loja","t":1797046290662,"texto":"Firefox, Discord e sistema","titulo":"3 atualizações prontas para instalar","urgencia":2}|{"cat":"app","chave":"app:configurações","entrada":"athena-configuracoes","icone":"athena-configuracoes","id":"1797046291675-0","nome":"Configurações","t":1797046291675,"texto":"Seus arquivos estão guardados","titulo":"Backup concluído no SSD","urgencia"|{"cat":"app","chave":"app:spotify","entrada":"","icone":"","id":"1797046292686-0","nome":"Spotify","t":1797046292686,"texto":"Uma música nova da sua playlist da semana","titulo":"Tocando agora","urgencia":2}|{"cat":"site","chave":"site:instagram.com","icone":"","id":"1797046293699-0","navegador":"","nome":"Instagram","t":1797046293699,"texto":"e mais 12 pessoas","titulo":"maria.souza curtiu sua foto","urgencia":2}|{"cat":"celular","chave":"celular:whatsapp","dispositivo":"Galaxy do Renan","icone":"","id":"1797046294710-0","nome":"WhatsApp","t":1797046294710,"texto":"Já chegou em casa?","titulo":"Mãe","urgencia":2}|{"cat":"app","chave":"app:discord","entrada":"","icone":"discord","id":"1797046295721-0","nome":"Discord","t":1797046295721,"texto":"bora jogar hoje à noite? a gente entra às 21h","titulo":"Lucas em #geral","urgencia":2}|{"cat":"app","chave":"app:discord","nome":"Discord","icone":"discord","titulo":"Você foi mencionado em #projetos","texto":"Ana: @renan olha o protótipo novo","entrada":"discord","id":"1797016800000-0","t":1797016800000}|{"cat":"app","chave":"app:org.kde.merkuro.calendar","nome":"Calendário","icone":"office-calendar","titulo":"Reunião da faculdade amanhã","texto":"Amanhã às 14:00","entrada":"org.kde.merkuro.calendar","id":"1797022800000-0","t":1797022800000}|
ATHENA_APP athena-mensagens abriu 426ms janela 430,159 1060x700 pss_mb 138
ATHENA_APP athena-mensagens abriu 327ms janela 430,159 1060x700 pss_mb 123
ATHENA_TOQUE 1201 1417 235
ATHENA_MENSAGENS_ESCOLHAS [Apps] Lista={"app:discord":{"desligado":true}} 
ATHENA_TOQUE 1202 1417 235
ATHENA_APP athena-mensagens abriu 332ms janela 430,159 1060x700 pss_mb 126
ATHENA_TOQUE 1203 651 806
ATHENA_MENSAGENS_NAO_PERTURBE 2027,12,12,0,32,4.629
ATHENA_TOQUE 1204 651 806
ATHENA_MENSAGENS_NAO_PERTURBE_DEPOIS ''
ATHENA_APP_LOG athena-mensagens qt.scenegraph.general: threaded render loop qt.scenegraph.general: Using sg animation driver qt.scenegraph.general: Animation Driver: using vsync: 13.33 ms qt.scenegraph.general: Using sg animation driver qt.scenegraph.general: Animation Driver: using vsync: 13.33 ms qt.scenegraph.general: Creating QRhi with backend OpenGL for window 0x564af4e70e20 (wflags 0x801)   Graphics API debug/validation layers: 0   Debug markers: 0   Timestamps: 0   Prefer software device: 0   Shader/pipeline cache collection: 1 qt.rhi.general: Created OpenGL context QSurfaceFormat(version 4.5, options QFlags<QSurfaceFormat::FormatOption>(DeprecatedFunctions), depthBufferSize 24, redBufferSize 8, greenBufferSize 8, blueBufferSize 8, alphaBufferSize 8, stencilBufferSize 8, samples 0, swapBehavior QSurfaceFormat::DefaultSwapBehavior, swapInterval 1, colorSpace QColorSpace(), profile  QSurfaceFormat::CompatibilityProfile) qt.rhi.general: OpenGL VENDOR: Mesa RENDERER: llvmpipe (LLVM 19.1.7, 256 bits) VERSION: 4.5 (Compatibility Profile) Mesa 25.0.7-2+deb13u1 qt.scenegraph.general: Created QRhi 0x7fb414001d10 for window 0x564af4e70e20 qt.scenegraph.general: MSAA sample count for the swapchain is 1. Alpha channel requested = yes. qt.scenegraph.general: rhi texture atlas dimensions: 2048x1024 qt.scenegraph.general: animation driver switched to timer mode 
ATHENA_GRAFICO_HISTORICO 724 bytes
ATHENA_APP athena-grafico abriu 307ms janela 430,159 1060x700 pss_mb 126
ATHENA_APP athena-grafico abriu 310ms janela 430,159 1060x700 pss_mb 125
ATHENA_APP athena-grafico abriu 304ms janela 430,159 1060x700 pss_mb 126
ATHENA_APP athena-grafico abriu 292ms janela 430,159 1060x700 pss_mb 117
ATHENA_APP athena-grafico abriu 315ms janela 430,159 1060x700 pss_mb 123
ATHENA_APP athena-grafico abriu 294ms janela 430,159 1060x700 pss_mb 120
ATHENA_APP athena-grafico abriu 294ms janela 430,159 1060x700 pss_mb 116
ATHENA_DIAG_INICIO
ATHENA_DIAG_FIM
ATHENA_APP athena-grafico abriu 288ms janela 430,159 1060x700 pss_mb 125
ATHENA_TOQUE 1210 1184 165
ATHENA_APP_LOG athena-grafico qt.scenegraph.general: threaded render loop qt.scenegraph.general: Using sg animation driver qt.scenegraph.general: Animation Driver: using vsync: 13.33 ms qt.scenegraph.general: Using sg animation driver qt.scenegraph.general: Animation Driver: using vsync: 13.33 ms qt.scenegraph.general: Creating QRhi with backend OpenGL for window 0x55980ca3c3c0 (wflags 0x801)   Graphics API debug/validation layers: 0   Debug markers: 0   Timestamps: 0   Prefer software device: 0   Shader/pipeline cache collection: 1 qt.rhi.general: Created OpenGL context QSurfaceFormat(version 4.5, options QFlags<QSurfaceFormat::FormatOption>(DeprecatedFunctions), depthBufferSize 24, redBufferSize 8, greenBufferSize 8, blueBufferSize 8, alphaBufferSize 8, stencilBufferSize 8, samples 0, swapBehavior QSurfaceFormat::DefaultSwapBehavior, swapInterval 1, colorSpace QColorSpace(), profile  QSurfaceFormat::CompatibilityProfile) qt.rhi.general: OpenGL VENDOR: Mesa RENDERER: llvmpipe (LLVM 19.1.7, 256 bits) VERSION: 4.5 (Compatibility Profile) Mesa 25.0.7-2+deb13u1 qt.scenegraph.general: Created QRhi 0x7fce2c001d10 for window 0x55980ca3c3c0 qt.scenegraph.general: MSAA sample count for the swapchain is 1. Alpha channel requested = yes. qt.scenegraph.general: rhi texture atlas dimensions: 2048x1024 qt.scenegraph.general: animation driver switched to timer mode 
ATHENA_APP athena-relogio abriu 288ms janela 430,159 1060x700 pss_mb 112
ATHENA_TOQUE 1220 800 298
ATHENA_APP athena-relogio abriu 316ms janela 430,159 1060x700 pss_mb 112
ATHENA_APP athena-relogio abriu 293ms janela 430,159 1060x700 pss_mb 119
ATHENA_APP athena-relogio abriu 280ms janela 430,159 1060x700 pss_mb 109
ATHENA_TOQUE 1223 1026 382
ATHENA_TOQUE 1224 894 382
ATHENA_TOQUE 1225 894 382
ATHENA_RELOGIO_TOCOU processos=1 atraso_ms=31 qml: athena-relogio: tocando timer
ATHENA_TOQUE 1226 960 550
ATHENA_RELOGIO_PAROU processos=0
ATHENA_GRAVADOR_MICROFONES 
ATHENA_APP athena-gravador abriu 614ms janela 430,159 1060x700 pss_mb 145
ATHENA_TOQUE 1230 1060 521
ATHENA_GRAVADOR_MIC_VIRTUAL /usr/local/bin/athena-medir: linha 446: pactl: comando não encontrado
ATHENA_APP athena-gravador abriu 312ms janela 430,159 1060x700 pss_mb 145
ATHENA_TOQUE 1231 1091 757
ATHENA_TOQUE 1232 1091 757
ATHENA_GRAVADOR_ARQUIVOS drwxrwxr-x 2 athena athena    4096 dez 12 00:34 .|drwxr-xr-x 3 athena athena    4096 dez 12 00:34 ..|-rw-rw-r-- 1 athena athena 1344044 dez 12 00:34 Aula de física.wav|-rw-rw-r-- 1 athena athena  256044 dez 12 00:34 Ideia para o app.wav|
ATHENA_APP_LOG athena-gravador qt.scenegraph.general: Using sg animation driver qt.scenegraph.general: Animation Driver: using vsync: 13.33 ms qt.scenegraph.general: Using sg animation driver qt.scenegraph.general: Animation Driver: using vsync: 13.33 ms qt.scenegraph.general: Creating QRhi with backend OpenGL for window 0x55b8b61f79e0 (wflags 0x801)   Graphics API debug/validation layers: 0   Debug markers: 0   Timestamps: 0   Prefer software device: 0   Shader/pipeline cache collection: 1 qt.rhi.general: Created OpenGL context QSurfaceFormat(version 4.5, options QFlags<QSurfaceFormat::FormatOption>(DeprecatedFunctions), depthBufferSize 24, redBufferSize 8, greenBufferSize 8, blueBufferSize 8, alphaBufferSize 8, stencilBufferSize 8, samples 0, swapBehavior QSurfaceFormat::DefaultSwapBehavior, swapInterval 1, colorSpace QColorSpace(), profile  QSurfaceFormat::CompatibilityProfile) qt.rhi.general: OpenGL VENDOR: Mesa RENDERER: llvmpipe (LLVM 19.1.7, 256 bits) VERSION: 4.5 (Compatibility Profile) Mesa 25.0.7-2+deb13u1 qt.scenegraph.general: Created QRhi 0x7fa630001d10 for window 0x55b8b61f79e0 qt.scenegraph.general: MSAA sample count for the swapchain is 1. Alpha channel requested = yes. qt.scenegraph.general: rhi texture atlas dimensions: 2048x1024 qt.multimedia.ffmpeg: Using Qt multimedia with FFmpeg version 7.1.5-0+deb13u1 GPL version 2 or later qt.multimedia.ffmpeg: Available HW decoding frameworks: Failed to open VDPAU backend libvdpau_nvidia.so: não é possível abrir arquivo compartilhado: Arquivo ou diretório inexistente qt.multimedia.ffmpeg: Available HW encoding frameworks: qt.scenegraph.general: animation driver switched to timer mode 
ATHENA_APPS_DEPOIS 
ATHENA_UNIDADES_ANTES sda    256M                    usb|sr0   1024M                    sata|zram0  1,9G swap zram0  [SWAP] |vda     12G ext4 athena /      virtio|
ATHENA_APP athena-unidades abriu 324ms janela 430,159 1060x700 pss_mb 122
ATHENA_APP athena-unidades abriu 323ms janela 430,159 1060x700 pss_mb 121
ATHENA_TOQUE 2140 1406 252
ATHENA_TOQUE 2141 1327 165
ATHENA_TOQUE 2142 1082 574
ATHENA_TECLA 2150 a
ATHENA_TECLA 2151 t
ATHENA_TECLA 2152 h
ATHENA_TECLA 2153 e
ATHENA_TECLA 2154 n
ATHENA_TECLA 2155 a
ATHENA_TECLA 2156 ret
ATHENA_UNIDADES_FORMATADO sda    256M                    usb|sr0   1024M                    sata|zram0  1,9G swap zram0  [SWAP] |vda     12G ext4 athena /      virtio|
ATHENA_TOQUE 2160 1244 165
ATHENA_UNIDADES_EJETADO sr0   1024M                    sata|zram0  1,9G swap zram0  [SWAP] |vda     12G ext4 athena /      virtio|
ATHENA_APP athena-unidades abriu 321ms janela 430,159 1060x700 pss_mb 121
ATHENA_APP_LOG athena-unidades qt.scenegraph.general: threaded render loop qt.scenegraph.general: Using sg animation driver qt.scenegraph.general: Animation Driver: using vsync: 13.33 ms qt.scenegraph.general: Using sg animation driver qt.scenegraph.general: Animation Driver: using vsync: 13.33 ms qt.scenegraph.general: Creating QRhi with backend OpenGL for window 0x55bfe1e29220 (wflags 0x801)   Graphics API debug/validation layers: 0   Debug markers: 0   Timestamps: 0   Prefer software device: 0   Shader/pipeline cache collection: 1 qt.rhi.general: Created OpenGL context QSurfaceFormat(version 4.5, options QFlags<QSurfaceFormat::FormatOption>(DeprecatedFunctions), depthBufferSize 24, redBufferSize 8, greenBufferSize 8, blueBufferSize 8, alphaBufferSize 8, stencilBufferSize 8, samples 0, swapBehavior QSurfaceFormat::DefaultSwapBehavior, swapInterval 1, colorSpace QColorSpace(), profile  QSurfaceFormat::CompatibilityProfile) qt.rhi.general: OpenGL VENDOR: Mesa RENDERER: llvmpipe (LLVM 19.1.7, 256 bits) VERSION: 4.5 (Compatibility Profile) Mesa 25.0.7-2+deb13u1 qt.scenegraph.general: Created QRhi 0x7fdc58001d10 for window 0x55bfe1e29220 qt.scenegraph.general: MSAA sample count for the swapchain is 1. Alpha channel requested = yes. qt.scenegraph.general: rhi texture atlas dimensions: 2048x1024 
ATHENA_CRIPTO gocryptfs=gocryptfs 2.5.1; go-fuse 2.4.2; 2025-06-22 go1.24.4 linux/amd64 fusermount=/usr/bin/fusermount3
ATHENA_CRIPTO_INIT 0 gocryptfs.conf gocryptfs.diriv 
ATHENA_APP athena-criptografia abriu 293ms janela 430,159 1060x700 pss_mb 117
ATHENA_TOQUE 2170 1091 446
ATHENA_TECLA 2171 a
ATHENA_TECLA 2172 t
ATHENA_TECLA 2173 h
ATHENA_TECLA 2174 e
ATHENA_TECLA 2175 n
ATHENA_TECLA 2176 a
ATHENA_TECLA 2177 ret
ATHENA_CRIPTO_ABERTO /home/athena/.local/share/athena/cofres/teste01 /home/athena/Cofres/Documentos\040pessoais fuse.gocryptfs rw,nosuid,nodev,relatime,user_id=1000,group_id=1000,max_read=1048576 0 0 | Documentos pessoais 
ATHENA_CRIPTO_CIFRADO gocryptfs.conf gocryptfs.diriv wOIlLQ37QMJExkQkA8tx1w  | conteudo_cifrado_tem_texto=0
ATHENA_TOQUE 2180 1163 446
ATHENA_CRIPTO_TRANCADO montado=0 pasta=
ATHENA_TOQUE 2181 487 813
ATHENA_APP_LOG athena-criptografia qt.scenegraph.general: threaded render loop qt.scenegraph.general: Using sg animation driver qt.scenegraph.general: Animation Driver: using vsync: 13.33 ms qt.scenegraph.general: Using sg animation driver qt.scenegraph.general: Animation Driver: using vsync: 13.33 ms qt.scenegraph.general: Creating QRhi with backend OpenGL for window 0x5653fb978ce0 (wflags 0x801)   Graphics API debug/validation layers: 0   Debug markers: 0   Timestamps: 0   Prefer software device: 0   Shader/pipeline cache collection: 1 qt.rhi.general: Created OpenGL context QSurfaceFormat(version 4.5, options QFlags<QSurfaceFormat::FormatOption>(DeprecatedFunctions), depthBufferSize 24, redBufferSize 8, greenBufferSize 8, blueBufferSize 8, alphaBufferSize 8, stencilBufferSize 8, samples 0, swapBehavior QSurfaceFormat::DefaultSwapBehavior, swapInterval 1, colorSpace QColorSpace(), profile  QSurfaceFormat::CompatibilityProfile) qt.rhi.general: OpenGL VENDOR: Mesa RENDERER: llvmpipe (LLVM 19.1.7, 256 bits) VERSION: 4.5 (Compatibility Profile) Mesa 25.0.7-2+deb13u1 qt.scenegraph.general: Created QRhi 0x7f0d80001d10 for window 0x5653fb978ce0 qt.scenegraph.general: MSAA sample count for the swapchain is 1. Alpha channel requested = yes. qt.scenegraph.general: rhi texture atlas dimensions: 2048x1024 qt.scenegraph.general: animation driver switched to timer mode 
ATHENA_APP athena-mapas abriu 557ms janela 430,159 1060x700 pss_mb 294
ATHENA_APP athena-mapas abriu 465ms janela 430,159 1060x700 pss_mb 303
ATHENA_APP_LOG athena-mapas Switching to disk-based behavior qt.scenegraph.general: Using sg animation driver qt.scenegraph.general: Animation Driver: using vsync: 13.33 ms qt.scenegraph.general: Creating QRhi with backend OpenGL for window 0x7f872c001d50 (wflags 0x801)   Graphics API debug/validation layers: 0   Debug markers: 0   Timestamps: 0   Prefer software device: 0   Shader/pipeline cache collection: 1 qt.rhi.general: Created OpenGL context QSurfaceFormat(version 4.5, options QFlags<QSurfaceFormat::FormatOption>(DeprecatedFunctions), depthBufferSize 24, redBufferSize 8, greenBufferSize 8, blueBufferSize 8, alphaBufferSize 8, stencilBufferSize 8, samples 0, swapBehavior QSurfaceFormat::DefaultSwapBehavior, swapInterval 1, colorSpace QColorSpace(), profile  QSurfaceFormat::CompatibilityProfile) qt.rhi.general: OpenGL VENDOR: Mesa RENDERER: llvmpipe (LLVM 19.1.7, 256 bits) VERSION: 4.5 (Compatibility Profile) Mesa 25.0.7-2+deb13u1 qt.scenegraph.general: Created QRhi 0x7f86bc0024c0 for window 0x7f872c001d50 qt.scenegraph.general: MSAA sample count for the swapchain is 1. Alpha channel requested = yes. qt.scenegraph.general: rhi texture atlas dimensions: 2048x1024 [5985:8:1212/003744.990460:ERROR:command_buffer_proxy_impl.cc(131)] ContextResult::kTransientFailure: Failed to send GpuControl.CreateCommandBuffer. [5868:5965:1212/003745.624937:ERROR:context_group.cc(146)] ContextResult::kFatalFailure: WebGL1 blocklisted [5868:5965:1212/003745.633662:ERROR:context_group.cc(146)] ContextResult::kFatalFailure: WebGL1 blocklisted [5868:5965:1212/003745.641461:ERROR:context_group.cc(146)] ContextResult::kFatalFailure: WebGL1 blocklisted [5868:5965:1212/003745.648846:ERROR:context_group.cc(146)] ContextResult::kFatalFailure: WebGL1 blocklisted js: Failed to create WebGPU Context Provider 
ATHENA_APPS2_DEPOIS 
ATHENA_FIM
```

## Serial completa (final)
```
01 1417 235
ATHENA_MENSAGENS_ESCOLHAS [Apps] Lista={"app:discord":{"desligado":true}} 
ATHENA_FOTO 103-mensagens-discord-calado
ATHENA_TOQUE 1202 1417 235
ATHENA_APP athena-mensagens abriu 332ms janela 430,159 1060x700 pss_mb 126
ATHENA_TOQUE 1203 651 806
ATHENA_MENSAGENS_NAO_PERTURBE 2027,12,12,0,32,4.629
ATHENA_FOTO 104-claro-mensagens-nao-perturbe
ATHENA_TOQUE 1204 651 806
ATHENA_MENSAGENS_NAO_PERTURBE_DEPOIS ''
ATHENA_FOTO 105-escuro-mensagens
ATHENA_APP_LOG athena-mensagens qt.scenegraph.general: threaded render loop qt.scenegraph.general: Using sg animation driver qt.scenegraph.general: Animation Driver: using vsync: 13.33 ms qt.scenegraph.general: Using sg animation driver qt.scenegraph.general: Animation Driver: using vsync: 13.33 ms qt.scenegraph.general: Creating QRhi with backend OpenGL for window 0x564af4e70e20 (wflags 0x801)   Graphics API debug/validation layers: 0   Debug markers: 0   Timestamps: 0   Prefer software device: 0   Shader/pipeline cache collection: 1 qt.rhi.general: Created OpenGL context QSurfaceFormat(version 4.5, options QFlags<QSurfaceFormat::FormatOption>(DeprecatedFunctions), depthBufferSize 24, redBufferSize 8, greenBufferSize 8, blueBufferSize 8, alphaBufferSize 8, stencilBufferSize 8, samples 0, swapBehavior QSurfaceFormat::DefaultSwapBehavior, swapInterval 1, colorSpace QColorSpace(), profile  QSurfaceFormat::CompatibilityProfile) qt.rhi.general: OpenGL VENDOR: Mesa RENDERER: llvmpipe (LLVM 19.1.7, 256 bits) VERSION: 4.5 (Compatibility Profile) Mesa 25.0.7-2+deb13u1 qt.scenegraph.general: Created QRhi 0x7fb414001d10 for window 0x564af4e70e20 qt.scenegraph.general: MSAA sample count for the swapchain is 1. Alpha channel requested = yes. qt.scenegraph.general: rhi texture atlas dimensions: 2048x1024 qt.scenegraph.general: animation driver switched to timer mode 
ATHENA_GRAFICO_HISTORICO 724 bytes
ATHENA_APP athena-grafico abriu 307ms janela 430,159 1060x700 pss_mb 126
ATHENA_FOTO 110-claro-grafico-geral
ATHENA_APP athena-grafico abriu 310ms janela 430,159 1060x700 pss_mb 125
ATHENA_FOTO 111-claro-grafico-processador
ATHENA_APP athena-grafico abriu 304ms janela 430,159 1060x700 pss_mb 126
ATHENA_FOTO 111-claro-grafico-memoria
ATHENA_APP athena-grafico abriu 292ms janela 430,159 1060x700 pss_mb 117
ATHENA_FOTO 111-claro-grafico-temperatura
ATHENA_APP athena-grafico abriu 315ms janela 430,159 1060x700 pss_mb 123
ATHENA_FOTO 111-claro-grafico-disco
ATHENA_APP athena-grafico abriu 294ms janela 430,159 1060x700 pss_mb 120
ATHENA_FOTO 111-claro-grafico-rede
ATHENA_APP athena-grafico abriu 294ms janela 430,159 1060x700 pss_mb 116
ATHENA_FOTO 111-claro-grafico-bateria
ATHENA_DIAG_INICIO
dez 12 00:30:55 athena kernel: Speculative Return Stack Overflow: IBPB-extending microcode not applied!
dez 12 00:30:55 athena kernel: Speculative Return Stack Overflow: WARNING: See https://kernel.org/doc/html/latest/admin-guide/hw-vuln/srso.html for mitigation options.
dez 12 00:30:55 athena kernel: amd_pstate: The CPPC feature is supported but currently disabled by the BIOS.
                               Please enable it if your BIOS has the CPPC option.
dez 12 00:30:55 athena kernel: amd_pstate: the _CPC object is not present in SBIOS or ACPI disabled
dez 12 00:30:55 athena kernel: ata3.00: LPM support broken, forcing max_power
dez 12 00:30:55 athena kernel: ata3.00: LPM support broken, forcing max_power
dez 12 00:30:56 athena udisksd[524]: Error probing device: Error sending ATA command IDENTIFY PACKET DEVICE to '/dev/sr0': Unexpected sense data returned:
                                     0000: f0 00 0b 00  58 00 01 0a  00 00 00 00  00 00 00 00    ....X...........
                                     0010: 00 00 00 00  00 00 00 00  00 00 00 00  00 00 00 00    ................
                                      (g-io-error-quark, 0)
dez 12 00:30:57 athena pipewire[603]: mod.rt: RTKit error: org.freedesktop.DBus.Error.ServiceUnknown
dez 12 00:30:57 athena pipewire-pulse[606]: mod.rt: RTKit error: org.freedesktop.DBus.Error.ServiceUnknown
dez 12 00:30:57 athena pipewire-pulse[606]: mod.rt: RTKit does not give us MaxRealtimePriority, using 1
dez 12 00:30:57 athena pipewire[603]: mod.rt: RTKit does not give us MaxRealtimePriority, using 1
dez 12 00:30:57 athena pipewire[603]: mod.rt: RTKit error: org.freedesktop.DBus.Error.ServiceUnknown
dez 12 00:30:57 athena pipewire-pulse[606]: mod.rt: RTKit error: org.freedesktop.DBus.Error.ServiceUnknown
dez 12 00:30:57 athena pipewire-pulse[606]: mod.rt: RTKit does not give us MinNiceLevel, using 0
dez 12 00:30:57 athena pipewire[603]: mod.rt: RTKit does not give us MinNiceLevel, using 0
dez 12 00:30:57 athena pipewire-pulse[606]: mod.rt: RTKit error: org.freedesktop.DBus.Error.ServiceUnknown
dez 12 00:30:57 athena pipewire[603]: mod.rt: RTKit error: org.freedesktop.DBus.Error.ServiceUnknown
dez 12 00:30:57 athena pipewire[603]: mod.rt: RTKit does not give us RTTimeUSecMax, using -1
dez 12 00:30:57 athena pipewire-pulse[606]: mod.rt: RTKit does not give us RTTimeUSecMax, using -1
dez 12 00:30:57 athena wireplumber[604]: mod.rt: RTKit error: org.freedesktop.DBus.Error.ServiceUnknown
dez 12 00:30:57 athena wireplumber[604]: mod.rt: RTKit does not give us MaxRealtimePriority, using 1
dez 12 00:30:57 athena wireplumber[604]: mod.rt: RTKit error: org.freedesktop.DBus.Error.ServiceUnknown
dez 12 00:30:57 athena wireplumber[604]: mod.rt: RTKit does not give us MinNiceLevel, using 0
dez 12 00:30:57 athena wireplumber[604]: mod.rt: RTKit error: org.freedesktop.DBus.Error.ServiceUnknown
dez 12 00:30:57 athena wireplumber[604]: mod.rt: RTKit does not give us RTTimeUSecMax, using -1
dez 12 00:30:57 athena wireplumber[604]: pw.resource: can't create node: Arquivo ou diretório inexistente
dez 12 00:30:57 athena wireplumber[604]: wp-node: failed to create node from factory 'spa-node-factory'
dez 12 00:30:59 athena org.kde.powerdevil.discretegpuhelper[828]: Detected locale "C" with character encoding "ANSI_X3.4-1968", which is not UTF-8.
                                                                  Qt depends on a UTF-8 locale, and has switched to "C.UTF-8" instead.
                                                                  If this causes problems, reconfigure your locale. See the locale(1) manual
                                                                  for more information.
dez 12 00:30:59 athena org.kde.powerdevil.chargethresholdhelper[836]: Detected locale "C" with character encoding "ANSI_X3.4-1968", which is not UTF-8.
                                                                      Qt depends on a UTF-8 locale, and has switched to "C.UTF-8" instead.
                                                                      If this causes problems, reconfigure your locale. See the locale(1) manual
                                                                      for more information.
dez 12 00:30:59 athena org.kde.powerdevil.backlighthelper[856]: org.kde.powerdevil: no kernel backlight interface found
dez 12 00:30:59 athena org.kde.powerdevil.backlighthelper[856]: Detected locale "C" with character encoding "ANSI_X3.4-1968", which is not UTF-8.
                                                                Qt depends on a UTF-8 locale, and has switched to "C.UTF-8" instead.
                                                                If this causes problems, reconfigure your locale. See the locale(1) manual
                                                                for more information.
dez 12 00:31:00 athena obexd[994]: Unable to acquire registry: Error calling StartServiceByName for org.gnome.evolution.dataserver.Sources5: Unit evolution-source-registry.service not found.
dez 12 00:31:00 athena obexd[994]: Unable to acquire registry: Error calling StartServiceByName for org.gnome.evolution.dataserver.Sources5: Unit evolution-source-registry.service not found.
dez 12 00:31:59 athena org.kde.KSplash[634]: org.kde.plasma.waitforname: WaitForName: Service was not registered within timeout
ATHENA_DIAG_FIM
ATHENA_APP athena-grafico abriu 288ms janela 430,159 1060x700 pss_mb 125
ATHENA_TOQUE 1210 1184 165
ATHENA_FOTO 112-claro-grafico-5min
ATHENA_FOTO 113-escuro-grafico
ATHENA_APP_LOG athena-grafico qt.scenegraph.general: threaded render loop qt.scenegraph.general: Using sg animation driver qt.scenegraph.general: Animation Driver: using vsync: 13.33 ms qt.scenegraph.general: Using sg animation driver qt.scenegraph.general: Animation Driver: using vsync: 13.33 ms qt.scenegraph.general: Creating QRhi with backend OpenGL for window 0x55980ca3c3c0 (wflags 0x801)   Graphics API debug/validation layers: 0   Debug markers: 0   Timestamps: 0   Prefer software device: 0   Shader/pipeline cache collection: 1 qt.rhi.general: Created OpenGL context QSurfaceFormat(version 4.5, options QFlags<QSurfaceFormat::FormatOption>(DeprecatedFunctions), depthBufferSize 24, redBufferSize 8, greenBufferSize 8, blueBufferSize 8, alphaBufferSize 8, stencilBufferSize 8, samples 0, swapBehavior QSurfaceFormat::DefaultSwapBehavior, swapInterval 1, colorSpace QColorSpace(), profile  QSurfaceFormat::CompatibilityProfile) qt.rhi.general: OpenGL VENDOR: Mesa RENDERER: llvmpipe (LLVM 19.1.7, 256 bits) VERSION: 4.5 (Compatibility Profile) Mesa 25.0.7-2+deb13u1 qt.scenegraph.general: Created QRhi 0x7fce2c001d10 for window 0x55980ca3c3c0 qt.scenegraph.general: MSAA sample count for the swapchain is 1. Alpha channel requested = yes. qt.scenegraph.general: rhi texture atlas dimensions: 2048x1024 qt.scenegraph.general: animation driver switched to timer mode 
ATHENA_APP athena-relogio abriu 288ms janela 430,159 1060x700 pss_mb 112
ATHENA_FOTO 120-claro-relogio-alarmes
ATHENA_TOQUE 1220 800 298
ATHENA_FOTO 121-claro-relogio-editar-alarme
ATHENA_APP athena-relogio abriu 316ms janela 430,159 1060x700 pss_mb 112
ATHENA_FOTO 122-claro-relogio-mundial
ATHENA_APP athena-relogio abriu 293ms janela 430,159 1060x700 pss_mb 119
ATHENA_FOTO 123-claro-relogio-timer
ATHENA_APP athena-relogio abriu 280ms janela 430,159 1060x700 pss_mb 109
ATHENA_TOQUE 1223 1026 382
ATHENA_TOQUE 1224 894 382
ATHENA_TOQUE 1225 894 382
ATHENA_FOTO 124-claro-relogio-cronometro
ATHENA_RELOGIO_TOCOU processos=1 atraso_ms=31 qml: athena-relogio: tocando timer
ATHENA_FOTO 125-relogio-timer-tocando
ATHENA_TOQUE 1226 960 550
ATHENA_RELOGIO_PAROU processos=0
ATHENA_GRAVADOR_MICROFONES 
ATHENA_APP athena-gravador abriu 614ms janela 430,159 1060x700 pss_mb 145
ATHENA_FOTO 130-claro-gravador
ATHENA_TOQUE 1230 1060 521
ATHENA_FOTO 131-claro-gravador-tocando
ATHENA_GRAVADOR_MIC_VIRTUAL /usr/local/bin/athena-medir: linha 446: pactl: comando não encontrado
ATHENA_APP athena-gravador abriu 312ms janela 430,159 1060x700 pss_mb 145
ATHENA_TOQUE 1231 1091 757
ATHENA_FOTO 132-claro-gravador-gravando
ATHENA_TOQUE 1232 1091 757
ATHENA_FOTO 133-claro-gravador-gravou
ATHENA_GRAVADOR_ARQUIVOS drwxrwxr-x 2 athena athena    4096 dez 12 00:34 .|drwxr-xr-x 3 athena athena    4096 dez 12 00:34 ..|-rw-rw-r-- 1 athena athena 1344044 dez 12 00:34 Aula de física.wav|-rw-rw-r-- 1 athena athena  256044 dez 12 00:34 Ideia para o app.wav|
ATHENA_APP_LOG athena-gravador qt.scenegraph.general: Using sg animation driver qt.scenegraph.general: Animation Driver: using vsync: 13.33 ms qt.scenegraph.general: Using sg animation driver qt.scenegraph.general: Animation Driver: using vsync: 13.33 ms qt.scenegraph.general: Creating QRhi with backend OpenGL for window 0x55b8b61f79e0 (wflags 0x801)   Graphics API debug/validation layers: 0   Debug markers: 0   Timestamps: 0   Prefer software device: 0   Shader/pipeline cache collection: 1 qt.rhi.general: Created OpenGL context QSurfaceFormat(version 4.5, options QFlags<QSurfaceFormat::FormatOption>(DeprecatedFunctions), depthBufferSize 24, redBufferSize 8, greenBufferSize 8, blueBufferSize 8, alphaBufferSize 8, stencilBufferSize 8, samples 0, swapBehavior QSurfaceFormat::DefaultSwapBehavior, swapInterval 1, colorSpace QColorSpace(), profile  QSurfaceFormat::CompatibilityProfile) qt.rhi.general: OpenGL VENDOR: Mesa RENDERER: llvmpipe (LLVM 19.1.7, 256 bits) VERSION: 4.5 (Compatibility Profile) Mesa 25.0.7-2+deb13u1 qt.scenegraph.general: Created QRhi 0x7fa630001d10 for window 0x55b8b61f79e0 qt.scenegraph.general: MSAA sample count for the swapchain is 1. Alpha channel requested = yes. qt.scenegraph.general: rhi texture atlas dimensions: 2048x1024 qt.multimedia.ffmpeg: Using Qt multimedia with FFmpeg version 7.1.5-0+deb13u1 GPL version 2 or later qt.multimedia.ffmpeg: Available HW decoding frameworks: Failed to open VDPAU backend libvdpau_nvidia.so: não é possível abrir arquivo compartilhado: Arquivo ou diretório inexistente qt.multimedia.ffmpeg: Available HW encoding frameworks: qt.scenegraph.general: animation driver switched to timer mode 
ATHENA_APPS_DEPOIS 
ATHENA_UNIDADES_ANTES sda    256M                    usb|sr0   1024M                    sata|zram0  1,9G swap zram0  [SWAP] |vda     12G ext4 athena /      virtio|
ATHENA_APP athena-unidades abriu 324ms janela 430,159 1060x700 pss_mb 122
ATHENA_FOTO 140-claro-unidades-sistema
ATHENA_APP athena-unidades abriu 323ms janela 430,159 1060x700 pss_mb 121
ATHENA_FOTO 141-claro-unidades-pendrive
ATHENA_TOQUE 2140 1406 252
ATHENA_FOTO 142-claro-unidades-pendrive-aberto
ATHENA_TOQUE 2141 1327 165
ATHENA_FOTO 143-claro-unidades-formatar
ATHENA_TOQUE 2142 1082 574
ATHENA_FOTO 144-unidades-formatando
ATHENA_TECLA 2150 a
ATHENA_TECLA 2151 t
ATHENA_TECLA 2152 h
ATHENA_TECLA 2153 e
ATHENA_TECLA 2154 n
ATHENA_TECLA 2155 a
ATHENA_TECLA 2156 ret
ATHENA_UNIDADES_FORMATADO sda    256M                    usb|sr0   1024M                    sata|zram0  1,9G swap zram0  [SWAP] |vda     12G ext4 athena /      virtio|
ATHENA_FOTO 145-claro-unidades-formatado
ATHENA_TOQUE 2160 1244 165
ATHENA_FOTO 146-claro-unidades-ejetado
ATHENA_UNIDADES_EJETADO sr0   1024M                    sata|zram0  1,9G swap zram0  [SWAP] |vda     12G ext4 athena /      virtio|
ATHENA_APP athena-unidades abriu 321ms janela 430,159 1060x700 pss_mb 121
ATHENA_FOTO 147-escuro-unidades
ATHENA_APP_LOG athena-unidades qt.scenegraph.general: threaded render loop qt.scenegraph.general: Using sg animation driver qt.scenegraph.general: Animation Driver: using vsync: 13.33 ms qt.scenegraph.general: Using sg animation driver qt.scenegraph.general: Animation Driver: using vsync: 13.33 ms qt.scenegraph.general: Creating QRhi with backend OpenGL for window 0x55bfe1e29220 (wflags 0x801)   Graphics API debug/validation layers: 0   Debug markers: 0   Timestamps: 0   Prefer software device: 0   Shader/pipeline cache collection: 1 qt.rhi.general: Created OpenGL context QSurfaceFormat(version 4.5, options QFlags<QSurfaceFormat::FormatOption>(DeprecatedFunctions), depthBufferSize 24, redBufferSize 8, greenBufferSize 8, blueBufferSize 8, alphaBufferSize 8, stencilBufferSize 8, samples 0, swapBehavior QSurfaceFormat::DefaultSwapBehavior, swapInterval 1, colorSpace QColorSpace(), profile  QSurfaceFormat::CompatibilityProfile) qt.rhi.general: OpenGL VENDOR: Mesa RENDERER: llvmpipe (LLVM 19.1.7, 256 bits) VERSION: 4.5 (Compatibility Profile) Mesa 25.0.7-2+deb13u1 qt.scenegraph.general: Created QRhi 0x7fdc58001d10 for window 0x55bfe1e29220 qt.scenegraph.general: MSAA sample count for the swapchain is 1. Alpha channel requested = yes. qt.scenegraph.general: rhi texture atlas dimensions: 2048x1024 
ATHENA_CRIPTO gocryptfs=gocryptfs 2.5.1; go-fuse 2.4.2; 2025-06-22 go1.24.4 linux/amd64 fusermount=/usr/bin/fusermount3
ATHENA_CRIPTO_INIT 0 gocryptfs.conf gocryptfs.diriv 
ATHENA_APP athena-criptografia abriu 293ms janela 430,159 1060x700 pss_mb 117
ATHENA_FOTO 150-claro-cripto-trancado
ATHENA_TOQUE 2170 1091 446
ATHENA_FOTO 151-claro-cripto-senha
ATHENA_TECLA 2171 a
ATHENA_TECLA 2172 t
ATHENA_TECLA 2173 h
ATHENA_TECLA 2174 e
ATHENA_TECLA 2175 n
ATHENA_TECLA 2176 a
ATHENA_TECLA 2177 ret
ATHENA_CRIPTO_ABERTO /home/athena/.local/share/athena/cofres/teste01 /home/athena/Cofres/Documentos\040pessoais fuse.gocryptfs rw,nosuid,nodev,relatime,user_id=1000,group_id=1000,max_read=1048576 0 0 | Documentos pessoais 
ATHENA_CRIPTO_CIFRADO gocryptfs.conf gocryptfs.diriv wOIlLQ37QMJExkQkA8tx1w  | conteudo_cifrado_tem_texto=0
ATHENA_FOTO 152-claro-cripto-aberto
ATHENA_TOQUE 2180 1163 446
ATHENA_CRIPTO_TRANCADO montado=0 pasta=
ATHENA_FOTO 153-claro-cripto-trancado-de-novo
ATHENA_TOQUE 2181 487 813
ATHENA_FOTO 154-claro-cripto-novo
ATHENA_APP_LOG athena-criptografia qt.scenegraph.general: threaded render loop qt.scenegraph.general: Using sg animation driver qt.scenegraph.general: Animation Driver: using vsync: 13.33 ms qt.scenegraph.general: Using sg animation driver qt.scenegraph.general: Animation Driver: using vsync: 13.33 ms qt.scenegraph.general: Creating QRhi with backend OpenGL for window 0x5653fb978ce0 (wflags 0x801)   Graphics API debug/validation layers: 0   Debug markers: 0   Timestamps: 0   Prefer software device: 0   Shader/pipeline cache collection: 1 qt.rhi.general: Created OpenGL context QSurfaceFormat(version 4.5, options QFlags<QSurfaceFormat::FormatOption>(DeprecatedFunctions), depthBufferSize 24, redBufferSize 8, greenBufferSize 8, blueBufferSize 8, alphaBufferSize 8, stencilBufferSize 8, samples 0, swapBehavior QSurfaceFormat::DefaultSwapBehavior, swapInterval 1, colorSpace QColorSpace(), profile  QSurfaceFormat::CompatibilityProfile) qt.rhi.general: OpenGL VENDOR: Mesa RENDERER: llvmpipe (LLVM 19.1.7, 256 bits) VERSION: 4.5 (Compatibility Profile) Mesa 25.0.7-2+deb13u1 qt.scenegraph.general: Created QRhi 0x7f0d80001d10 for window 0x5653fb978ce0 qt.scenegraph.general: MSAA sample count for the swapchain is 1. Alpha channel requested = yes. qt.scenegraph.general: rhi texture atlas dimensions: 2048x1024 qt.scenegraph.general: animation driver switched to timer mode 
ATHENA_APP athena-mapas abriu 557ms janela 430,159 1060x700 pss_mb 294
ATHENA_FOTO 160-claro-mapas
ATHENA_APP athena-mapas abriu 465ms janela 430,159 1060x700 pss_mb 303
ATHENA_FOTO 161-claro-mapas-busca
ATHENA_APP_LOG athena-mapas Switching to disk-based behavior qt.scenegraph.general: Using sg animation driver qt.scenegraph.general: Animation Driver: using vsync: 13.33 ms qt.scenegraph.general: Creating QRhi with backend OpenGL for window 0x7f872c001d50 (wflags 0x801)   Graphics API debug/validation layers: 0   Debug markers: 0   Timestamps: 0   Prefer software device: 0   Shader/pipeline cache collection: 1 qt.rhi.general: Created OpenGL context QSurfaceFormat(version 4.5, options QFlags<QSurfaceFormat::FormatOption>(DeprecatedFunctions), depthBufferSize 24, redBufferSize 8, greenBufferSize 8, blueBufferSize 8, alphaBufferSize 8, stencilBufferSize 8, samples 0, swapBehavior QSurfaceFormat::DefaultSwapBehavior, swapInterval 1, colorSpace QColorSpace(), profile  QSurfaceFormat::CompatibilityProfile) qt.rhi.general: OpenGL VENDOR: Mesa RENDERER: llvmpipe (LLVM 19.1.7, 256 bits) VERSION: 4.5 (Compatibility Profile) Mesa 25.0.7-2+deb13u1 qt.scenegraph.general: Created QRhi 0x7f86bc0024c0 for window 0x7f872c001d50 qt.scenegraph.general: MSAA sample count for the swapchain is 1. Alpha channel requested = yes. qt.scenegraph.general: rhi texture atlas dimensions: 2048x1024 [5985:8:1212/003744.990460:ERROR:command_buffer_proxy_impl.cc(131)] ContextResult::kTransientFailure: Failed to send GpuControl.CreateCommandBuffer. [5868:5965:1212/003745.624937:ERROR:context_group.cc(146)] ContextResult::kFatalFailure: WebGL1 blocklisted [5868:5965:1212/003745.633662:ERROR:context_group.cc(146)] ContextResult::kFatalFailure: WebGL1 blocklisted [5868:5965:1212/003745.641461:ERROR:context_group.cc(146)] ContextResult::kFatalFailure: WebGL1 blocklisted [5868:5965:1212/003745.648846:ERROR:context_group.cc(146)] ContextResult::kFatalFailure: WebGL1 blocklisted js: Failed to create WebGPU Context Provider 
ATHENA_APPS2_DEPOIS 
ATHENA_FIM
```
