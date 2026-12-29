#!/bin/bash
# Monta o sistema base (roda dentro de um contêiner debian:trixie, como root) e gera o disco virtual.
set -euo pipefail
AQUI=$(cd "$(dirname "$0")/.." && pwd)
SAIDA=${SAIDA:-/w/.vm}
CACHE=${CACHE:-/w/.cache-athena}
mkdir -p "$SAIDA" "$CACHE"
rm -rf "$SAIDA/raiz"
t0=$(date +%s); marca(){ echo "TEMPO $1 $(( $(date +%s) - t0 ))s"; }

# SOMENTE TESTE (velocidade): os .deb das ferramentas de compilação ficam guardados entre um teste e outro, e o
# compilador reaproveita o que não mudou (ccache). Nada disso entra no sistema montado.
rm -f /etc/apt/apt.conf.d/docker-clean
mkdir -p "$CACHE/apt/partial" "$CACHE/ccache"
printf 'Dir::Cache::Archives "%s/apt";\nAPT::Keep-Downloaded-Packages "true";\n' "$CACHE" > /etc/apt/apt.conf.d/90athena-cache
DEBIAN_FRONTEND=noninteractive apt-get install -y -q --no-install-recommends ccache zstd >/dev/null
export CCACHE_DIR="$CACHE/ccache" CCACHE_BASEDIR=/w CCACHE_COMPRESS=1 CCACHE_MAXSIZE=400M CMAKE_CXX_COMPILER_LAUNCHER=ccache CMAKE_C_COMPILER_LAUNCHER=ccache

# ── tema da Athena (decoração em C++ e arquivos gerados) numa raiz à parte, copiada para o sistema
TEMA_RAIZ="$SAIDA/tema-raiz"; rm -rf "$TEMA_RAIZ" "$SAIDA/apagamento-build" "$SAIDA/seguranca-build" "$SAIDA/cofre-build" "$SAIDA/estilo-build" "$SAIDA/componentes-build" "$SAIDA/bloqueio-build" "$SAIDA/decoracao-build" "$SAIDA/doca-build" "$SAIDA/barra-build" "$SAIDA/config-build"; mkdir -p "$TEMA_RAIZ"
DEV=$(apt-cache --names-only search '^libkdecorations?3-dev$' | awk '{print $1}')
echo "pacote de desenvolvimento da decoração: $DEV"
DEBIAN_FRONTEND=noninteractive apt-get install -y -q --no-install-recommends cmake g++ make extra-cmake-modules qt6-base-dev libkf6coreaddons-dev $DEV python3-pil fonts-inter fonts-dejavu-core >/dev/null
cmake -S "$AQUI/tema/decoracao" -B "$SAIDA/decoracao-build" -DCMAKE_INSTALL_PREFIX=/usr -DCMAKE_BUILD_TYPE=Release -DBUILD_TESTING=OFF
cmake --build "$SAIDA/decoracao-build" -j"$(nproc)"
DESTDIR="$TEMA_RAIZ" cmake --install "$SAIDA/decoracao-build"
find "$TEMA_RAIZ" -name "org.athena.decoracao.so"
echo "deb http://deb.debian.org/debian trixie-backports main" > /etc/apt/sources.list.d/bp.list
apt-get update -q >/dev/null 2>&1 || true
echo "VERSOES_KWIN:"; apt-cache policy kwin-wayland libkdecorations3-dev | grep -E "^[a-z]|Candidate|[0-9]+:|[0-9]\.[0-9]" | head -12 || true
rm -f /etc/apt/sources.list.d/bp.list
# cantos arredondados nos 4 cantos de toda janela (efeito do KWin, pela placa de vídeo).
# O Plasma 6.3 do Debian 13 ainda não deixa a decoração recortar a janela; com o 6.4+, a decoração faz isso sozinha.
# Projeto: KDE-Rounded-Corners (GPL-3.0), versão fixa v0.9.0 — aprovado pelo Renan.
DEBIAN_FRONTEND=noninteractive apt-get install -y -q --no-install-recommends git kwin-dev qt6-base-private-dev qt6-base-dev-tools libkf6kcmutils-dev libkf6configwidgets-dev libkf6i18n-dev libdrm-dev libepoxy-dev gettext >/dev/null
rm -rf "$SAIDA/cantos" && git clone -q --depth 1 --branch v0.9.0 https://github.com/matinlotfali/KDE-Rounded-Corners "$SAIDA/cantos"
cmake -S "$SAIDA/cantos" -B "$SAIDA/cantos/build" -DCMAKE_INSTALL_PREFIX=/usr -DCMAKE_BUILD_TYPE=Release -DBUILD_TESTING=OFF > "$SAIDA/cantos.log" 2>&1 || { tail -30 "$SAIDA/cantos.log"; exit 1; }
cmake --build "$SAIDA/cantos/build" -j"$(nproc)" >> "$SAIDA/cantos.log" 2>&1 || { tail -40 "$SAIDA/cantos.log"; exit 1; }
DESTDIR="$TEMA_RAIZ" cmake --install "$SAIDA/cantos/build" >> "$SAIDA/cantos.log" 2>&1
grep -E "Found KWin|Installing:.*\.so" "$SAIDA/cantos.log" | head -5

marca cantos
# doca (widget do Plasma em C++/QML; a janela é uma camada do Wayland dentro do plasmashell)
DEBIAN_FRONTEND=noninteractive apt-get install -y -q --no-install-recommends liblayershellqtinterface-dev libkf6windowsystem-dev libkf6config-dev libkf6package-dev libkf6guiaddons-dev libpulse-dev libudev-dev pkg-config qt6-declarative-dev libplasma-dev >/dev/null
cmake -S "$AQUI/shell/doca" -B "$SAIDA/doca-build" -DCMAKE_INSTALL_PREFIX=/usr -DCMAKE_BUILD_TYPE=Release
cmake --build "$SAIDA/doca-build" -j"$(nproc)"
DESTDIR="$TEMA_RAIZ" cmake --install "$SAIDA/doca-build"
# barra do topo (widget do Plasma em C++/QML; a busca usa o KIO, a lista de apps e os atalhos globais)
DEBIAN_FRONTEND=noninteractive apt-get install -y -q --no-install-recommends libkf6kio-dev libkf6service-dev libkf6globalaccel-dev >/dev/null
cmake -S "$AQUI/shell/barra" -B "$SAIDA/barra-build" -DCMAKE_INSTALL_PREFIX=/usr -DCMAKE_BUILD_TYPE=Release
cmake --build "$SAIDA/barra-build" -j"$(nproc)"
DESTDIR="$TEMA_RAIZ" cmake --install "$SAIDA/barra-build"
# Configurações (app nativo em C++/QML; o Qt Multimedia tira o primeiro quadro de um vídeo adicionado)
DEBIAN_FRONTEND=noninteractive apt-get install -y -q --no-install-recommends qt6-multimedia-dev qt6-declarative-dev-tools libkf6kio-dev libkf6service-dev libkf6solid-dev libkf6coreaddons-dev libkf6guiaddons-dev libkf6networkmanagerqt-dev libcups2-dev >/dev/null
cmake -S "$AQUI/apps/configuracoes" -B "$SAIDA/config-build" -DCMAKE_INSTALL_PREFIX=/usr -DCMAKE_BUILD_TYPE=Release
cmake --build "$SAIDA/config-build" -j"$(nproc)"
DESTDIR="$TEMA_RAIZ" cmake --install "$SAIDA/config-build"
# Arquivos (app nativo em C++/QML, operações do KIO)
DEBIAN_FRONTEND=noninteractive apt-get install -y -q --no-install-recommends libkf6kio-dev libkf6service-dev libkf6solid-dev libkf6coreaddons-dev >/dev/null
cmake -S "$AQUI/apps/arquivos" -B "$SAIDA/arquivos-build" -DCMAKE_INSTALL_PREFIX=/usr -DCMAKE_BUILD_TYPE=Release
cmake --build "$SAIDA/arquivos-build" -j"$(nproc)"
DESTDIR="$TEMA_RAIZ" cmake --install "$SAIDA/arquivos-build"
# Mensagens, Gráfico, Relógio, Gravador, Unidades, Criptografia e Mapas (apps nativos em C++/QML; a janela, o tema e os símbolos vêm de apps/comum)
# Criptografia (cofre forte): Argon2id e OpenSSL; e o serviço do sistema que abre e tranca as áreas dos cofres fortes
DEBIAN_FRONTEND=noninteractive apt-get install -y -q --no-install-recommends libargon2-dev libssl-dev pkg-config >/dev/null
# segurança: apagar de verdade (athena-apagar) e limpar ao desligar
cmake -S "$AQUI/sistema/seguranca" -B "$SAIDA/seguranca-build" -DCMAKE_INSTALL_PREFIX=/usr -DCMAKE_BUILD_TYPE=Release
cmake --build "$SAIDA/seguranca-build" -j"$(nproc)"
DESTDIR="$TEMA_RAIZ" cmake --install "$SAIDA/seguranca-build"
# Apagamento seguro de discos (serviço do sistema; confere a senha pelo PAM)
DEBIAN_FRONTEND=noninteractive apt-get install -y -q --no-install-recommends libpam0g-dev >/dev/null
cmake -S "$AQUI/sistema/apagamento" -B "$SAIDA/apagamento-build" -DCMAKE_INSTALL_PREFIX=/usr -DCMAKE_BUILD_TYPE=Release
cmake --build "$SAIDA/apagamento-build" -j"$(nproc)"
DESTDIR="$TEMA_RAIZ" cmake --install "$SAIDA/apagamento-build"
cmake -S "$AQUI/sistema/cofre" -B "$SAIDA/cofre-build" -DCMAKE_INSTALL_PREFIX=/usr -DCMAKE_BUILD_TYPE=Release
cmake --build "$SAIDA/cofre-build" -j"$(nproc)"
DESTDIR="$TEMA_RAIZ" cmake --install "$SAIDA/cofre-build"
# colar no app da frente (Meta+V e Meta+.): C puro + o protocolo fake_input do KWin (só ele, autorizado pelo .desktop)
DEBIAN_FRONTEND=noninteractive apt-get install -y -q --no-install-recommends libwayland-dev libxkbcommon-dev plasma-wayland-protocols >/dev/null
sh "$AQUI/sistema/colar/montar.sh" "$SAIDA/colar-build"
install -D -m 755 "$SAIDA/colar-build/athena-colar" "$TEMA_RAIZ/usr/libexec/athena/athena-colar"
install -D -m 644 "$AQUI/sistema/colar/athena-colar.desktop" "$TEMA_RAIZ/usr/share/applications/athena-colar.desktop"
# gerente da sessão leve, sem X11 (no lugar do ksmserver)
DEBIAN_FRONTEND=noninteractive apt-get install -y -q --no-install-recommends libsystemd-dev libxcb1-dev >/dev/null
mkdir -p "$TEMA_RAIZ/usr/libexec/athena"
gcc -O2 -Wall -o "$TEMA_RAIZ/usr/libexec/athena/athena-sessao" "$AQUI/sistema/sessao/athena-sessao.c" -lsystemd
gcc -O2 -Wall -o "$TEMA_RAIZ/usr/libexec/athena/athena-fechar-x11" "$AQUI/sistema/sessao/athena-fechar-x11.c" -lsystemd -lxcb
strip "$TEMA_RAIZ/usr/libexec/athena/athena-sessao" "$TEMA_RAIZ/usr/libexec/athena/athena-fechar-x11"
# janela de senha: o agente do polkit (C) que abre o athena-dialogo na hora
gcc -O2 -Wall -o "$TEMA_RAIZ/usr/libexec/athena/athena-agente" "$AQUI/sistema/agente/athena-agente.c" -lsystemd
strip "$TEMA_RAIZ/usr/libexec/athena/athena-agente"
# janelas do sistema (abrir, salvar, abrir com, senha, avisos, desligar): apps/dialogos
DEBIAN_FRONTEND=noninteractive apt-get install -y -q --no-install-recommends libpolkit-agent-1-dev libkf6solid-dev >/dev/null
# gravar a tela (Meta+Shift+R): a tela vem do KWin pelo PipeWire (KPipeWire grava a imagem), o som pelo pw-record,
# e as bibliotecas do FFmpeg juntam tudo num MP4 em Vídeos
DEBIAN_FRONTEND=noninteractive apt-get install -y -q --no-install-recommends libkpipewire-dev libavformat-dev libavcodec-dev libavutil-dev libswscale-dev >/dev/null
# cópia de segurança (o motor; por baixo, o restic)
cmake -S "$AQUI/sistema/copia" -B "$SAIDA/copia-build" -DCMAKE_INSTALL_PREFIX=/usr -DCMAKE_BUILD_TYPE=Release
cmake --build "$SAIDA/copia-build" -j"$(nproc)"
DESTDIR="$TEMA_RAIZ" cmake --install "$SAIDA/copia-build"
cmake -S "$AQUI/sistema/gravartela" -B "$SAIDA/gravartela-build" -DCMAKE_INSTALL_PREFIX=/usr -DCMAKE_BUILD_TYPE=Release
cmake --build "$SAIDA/gravartela-build" -j"$(nproc)"
DESTDIR="$TEMA_RAIZ" cmake --install "$SAIDA/gravartela-build"
# Notas, Calendário, Música, Editor, Leitor de PDF, Monitor, Terminal e Calculadora
DEBIAN_FRONTEND=noninteractive apt-get install -y -q --no-install-recommends libkf6calendarcore-dev libmpv-dev libtag-dev libkf6syntaxhighlighting-dev libkf6sonnet-dev libpoppler-qt6-dev libvterm-dev file >/dev/null
# Loja
DEBIAN_FRONTEND=noninteractive apt-get install -y -q --no-install-recommends libflatpak-dev libpackagekitqt6-dev libyaml-dev zlib1g-dev >/dev/null
for app in mensagens grafico relogio gravador unidades criptografia mapas instalador camera emoji copiados fotos dialogos calculadora notas calendario musica editor leitor monitor terminal loja captura; do
  cmake -S "$AQUI/apps/$app" -B "$SAIDA/$app-build" -DCMAKE_INSTALL_PREFIX=/usr -DCMAKE_BUILD_TYPE=Release
  cmake --build "$SAIDA/$app-build" -j"$(nproc)"
  DESTDIR="$TEMA_RAIZ" cmake --install "$SAIDA/$app-build"
done
# tela de bloqueio e papel animado: módulo QML org.athena.bloqueio (estado da sessão, vidro aceso, vídeo)
BLOQ_DEV="qt6-multimedia-dev qt6-shadertools-dev libkf6config-dev"
# DPMS (tela apagada): o nome do pacote de desenvolvimento do libkscreen muda; entra o que tiver candidato
for c in libkf6screen-dev libkscreen-dev $(apt-cache --names-only search 'screen.*-dev$' | awk '{print $1}' | grep -iE 'kscreen|kf6screen'); do
  if apt-cache policy "$c" 2>/dev/null | grep -q 'Candidate: [0-9]'; then BLOQ_DEV="$BLOQ_DEV $c"; echo "libkscreen (dev): $c"; break; fi
done
DEBIAN_FRONTEND=noninteractive apt-get install -y -q --no-install-recommends $BLOQ_DEV >/dev/null
cmake -S "$AQUI/shell/bloqueio/modulo" -B "$SAIDA/bloqueio-build" -DCMAKE_INSTALL_PREFIX=/usr -DCMAKE_BUILD_TYPE=Release
cmake --build "$SAIDA/bloqueio-build" -j"$(nproc)"
DESTDIR="$TEMA_RAIZ" cmake --install "$SAIDA/bloqueio-build"
# módulo QML org.athena.vidro (desfoque de vidro para a troca de janelas, que roda dentro do KWin)
rm -rf "$SAIDA/vidro-build"; cmake -S "$AQUI/shell/vidro" -B "$SAIDA/vidro-build" -DCMAKE_INSTALL_PREFIX=/usr -DCMAKE_BUILD_TYPE=Release
cmake --build "$SAIDA/vidro-build" -j"$(nproc)"
DESTDIR="$TEMA_RAIZ" cmake --install "$SAIDA/vidro-build"
# extensão do KWin: teclas lentas e ponteiro pelo teclado numérico (usa os cabeçalhos do kwin-dev, já instalados para os cantos)
rm -rf "$SAIDA/teclas-build"; cmake -S "$AQUI/shell/teclas" -B "$SAIDA/teclas-build" -DCMAKE_INSTALL_PREFIX=/usr -DCMAKE_BUILD_TYPE=Release
cmake --build "$SAIDA/teclas-build" -j"$(nproc)"
DESTDIR="$TEMA_RAIZ" cmake --install "$SAIDA/teclas-build"

# estilo dos controles dos apps do KDE (botões, campos, menus, abas…) no desenho da Athena
cmake -S "$AQUI/tema/estilo" -B "$SAIDA/estilo-build" -DCMAKE_INSTALL_PREFIX=/usr -DCMAKE_BUILD_TYPE=Release
cmake --build "$SAIDA/estilo-build" -j"$(nproc)"
DESTDIR="$TEMA_RAIZ" cmake --install "$SAIDA/estilo-build"
find "$TEMA_RAIZ" -name "libathena.so" -path "*styles*" | grep -q . || { echo "estilo Athena não instalado"; exit 1; }

# Terminal: o prompt do desenho
install -D -m 644 "$AQUI/tema/terminal/prompt.sh" "$TEMA_RAIZ/etc/athena/prompt.sh"

# SOMENTE TESTE: janela com os controles do Qt, para comparar com o desenho "Componentes" (fora da ISO)
[ "${ISO:-0}" = 1 ] || {
cmake -S "$AQUI/vm/teste-componentes" -B "$SAIDA/componentes-build" -DCMAKE_INSTALL_PREFIX=/usr -DCMAKE_BUILD_TYPE=Release
cmake --build "$SAIDA/componentes-build" -j"$(nproc)"
DESTDIR="$TEMA_RAIZ" cmake --install "$SAIDA/componentes-build"
}

# SOMENTE TESTE: um programa do Windows pequeno (com ícone próprio) e o instalador dele, para testar o Wine (fora da ISO)
[ "${ISO:-0}" = 1 ] || {
DEBIAN_FRONTEND=noninteractive apt-get install -y -q --no-install-recommends gcc-mingw-w64-i686 binutils-mingw-w64-i686 nsis >/dev/null
TW="$SAIDA/teste-windows"; rm -rf "$TW"; cp -r "$AQUI/vm/teste-windows" "$TW"
( cd "$TW" && i686-w64-mingw32-windres ola.rc -O coff -o ola.res && i686-w64-mingw32-gcc -O2 -mwindows ola.c ola.res -o ola.exe \
  && makensis -V2 instalador.nsi && ls -l ola.exe setup-ola.exe )
install -D -m 644 "$TW/ola.exe" "$TEMA_RAIZ/usr/share/athena/teste-windows/ola.exe"
install -D -m 644 "$TW/setup-ola.exe" "$TEMA_RAIZ/usr/share/athena/teste-windows/setup-ola.exe"
}

# motions dos ícones (camadas ao vivo) + quadros de teste
marca programas
CACHE="$CACHE" bash -x "$AQUI/motions/construir.sh" "$TEMA_RAIZ" "$SAIDA/motion-quadros"
marca motions

marca compilado
python3 "$AQUI/tema/gerar.py" "$TEMA_RAIZ"
mkdir -p "$TEMA_RAIZ/etc/xdg" && cp -r "$AQUI"/tema/etc-xdg/* "$TEMA_RAIZ/etc/xdg/"
install -D -m 644 "$AQUI/tema/glib/90_athena.gschema.override" "$TEMA_RAIZ/usr/share/glib-2.0/schemas/90_athena.gschema.override"
export TEMA_RAIZ

PACOTES=$(grep -v '^#' "$AQUI/vm/pacotes.txt" | tr -s ' \n' ',' | sed 's/^,//;s/,$//')
# kscreen-doctor (ajuste de tela pela linha de comando): o nome do pacote muda entre versões do Debian
KSB=$(apt-cache --names-only search 'screen.*-bin$' | awk '{print $1}' | grep -iE 'kscreen|kf6screen' | head -1)
echo "pacote do kscreen-doctor: ${KSB:-nenhum}"
[ -n "$KSB" ] && PACOTES="$PACOTES,$KSB"
# módulo QML do Bluetooth (o nome muda entre versões)
BQ=$(apt-cache --names-only search 'bluezqt' | awk '{print $1}' | grep -E '^qml6?-module-org-kde-bluezqt$' | grep qml6 | head -1)
echo "módulo QML do bluetooth: ${BQ:-nenhum}"
[ -n "$BQ" ] && PACOTES="$PACOTES,$BQ"

# apps que ainda vêm do Debian: entra cada um que existir
for app in $(grep -v '^#' "$AQUI/vm/apps.txt"); do
  if apt-cache show "$app" >/dev/null 2>&1; then PACOTES="$PACOTES,$app"; echo "app da doca: $app"; else echo "app da doca ausente no Debian: $app"; fi
done
# módulos QML que os apps da Athena usam (seletor de arquivos, janela, ícones SVG)
for m in $(grep -v '^#' "$AQUI/vm/modulos.txt"); do
  if apt-cache show "$m" >/dev/null 2>&1; then PACOTES="$PACOTES,$m"; else echo "módulo ausente no Debian: $m"; fi
done
# programas do Windows (.exe) pelo Wine. O Wine do Debian 13 ainda roda os programas de 32 bits (a maioria dos
# instaladores) com as bibliotecas de 32 bits do próprio Debian: por isso entra também a arquitetura i386.
PACOTES="$PACOTES,wine,wine64,wine32:i386"
# as bibliotecas que os programas da Athena usam de verdade: lidas dos próprios programas (nenhum fica sem abrir por falta de uma)
LIBS=$(find "$TEMA_RAIZ/usr" -type f \( -perm -u+x -o -name '*.so*' \) -exec file {} + | grep 'ELF 64' | cut -d: -f1 | xargs -r ldd 2>/dev/null | awk '/=> \//{print $3}' | sort -u | while read -r l; do r=$(readlink -f "$l"); dpkg -S "$r" 2>/dev/null || dpkg -S "${r#/usr}" 2>/dev/null; done | cut -d: -f1 | sort -u | tr '\n' ' ')
echo "BIBLIOTECAS dos programas da Athena: $LIBS"
for l in $LIBS; do case ",$PACOTES," in *,"$l",*) ;; *) PACOTES="$PACOTES,$l" ;; esac; done

marca tema
# Sistema base (Debian + Plasma + apps): SOMENTE TESTE (velocidade) — fica guardado entre os testes enquanto a
# lista de pacotes não muda (e é refeito a cada dia, para a ISO já nascer com as correções do Debian). O que é da Athena
# (tema, doca, barra, apps, ajustes) entra sempre de novo por cima, no personalizar.sh.
CHAVE=$(printf '%s\n' "$PACOTES" | cat - "$AQUI/vm/pacotes.txt" | sha256sum | cut -c1-16)-$(date +%Y%m%d)
BASE="$CACHE/base/base-$CHAVE.tar.zst"
mkdir -p "$CACHE/base" "$SAIDA/raiz"
if [ -f "$BASE" ]; then
  echo "BASE guardada: $BASE"
  tar --zstd -xpf "$BASE" -C "$SAIDA/raiz" --numeric-owner --xattrs --xattrs-include='*'
else
  echo "BASE nova: $BASE"
  rm -rf "$SAIDA/raiz"
  mmdebstrap \
    --variant=apt \
    --architectures=amd64,i386 \
    --components=main,contrib,non-free-firmware \
    --aptopt='APT::Install-Recommends "false"' \
    --aptopt='APT::Install-Suggests "false"' \
    --include="$PACOTES" \
    --customize-hook='chroot "$1" apt-get clean' \
    trixie "$SAIDA/raiz" \
    "deb http://deb.debian.org/debian trixie main contrib non-free-firmware" \
    "deb http://deb.debian.org/debian trixie-updates main contrib non-free-firmware" \
    "deb http://security.debian.org/debian-security trixie-security main contrib non-free-firmware"
  rm -f "$CACHE"/base/base-*.tar.zst
  tar --zstd -cpf "$BASE" -C "$SAIDA/raiz" --numeric-owner --xattrs --xattrs-include='*' .
fi
marca base
# a parte da Athena, com /proc, /sys e /dev disponíveis para os comandos que rodam dentro do sistema
for d in proc sys dev; do mount --bind "/$d" "$SAIDA/raiz/$d"; done
trap 'for d in dev sys proc; do umount -l "$SAIDA/raiz/$d" 2>/dev/null || true; done' EXIT
"$AQUI/vm/personalizar.sh" "$SAIDA/raiz"
for d in dev sys proc; do umount -l "$SAIDA/raiz/$d"; done
trap - EXIT
marca personalizado

echo "TAMANHO_RAIZ $(du -sh --apparent-size "$SAIDA/raiz" | cut -f1)"
echo "PACOTES_INSTALADOS $(chroot "$SAIDA/raiz" dpkg-query -f '.\n' -W | wc -l)"
chroot "$SAIDA/raiz" dpkg-query -W -f '${Installed-Size}\t${Package}\n' | sort -rn > "$SAIDA/maiores-pacotes.txt"
sed -i '26,$d' "$SAIDA/maiores-pacotes.txt"

# a ISO continua daqui com a raiz pronta (iso/montar-iso.sh)
if [ "${ISO:-0}" = 1 ]; then echo "raiz pronta para a ISO"; exit 0; fi

cp "$SAIDA"/raiz/boot/vmlinuz-* "$SAIDA/vmlinuz"
cp "$SAIDA"/raiz/boot/initrd.img-* "$SAIDA/initrd"

rm -f "$SAIDA/disco.img"
truncate -s 12G "$SAIDA/disco.img"
mkfs.ext4 -q -L athena -d "$SAIDA/raiz" "$SAIDA/disco.img"
marca disco
rm -rf "$SAIDA/raiz"
ls -lh "$SAIDA"
