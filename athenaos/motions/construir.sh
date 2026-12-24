#!/bin/bash
# Motions da Athena (flipbook): monta as folhas de quadros do motion aprovado no tamanho exato da doca
# (62 px da doca com zoom e 124 px para telas com escala; 54 e 108 para os quadros de teste) e instala o módulo QML org.athena.motions.
# Depois desenha quadros de teste com o mesmo componente da Athena, para conferir com o motion aprovado.
# uso: construir.sh <raiz-de-instalação> <pasta-de-saída-dos-testes>
set -euo pipefail
AQUI="$(cd "$(dirname "$0")" && pwd)"
RAIZ="$1"; TESTES="$2"
DEBIAN_FRONTEND=noninteractive apt-get install -y -q --no-install-recommends python3-pil python3-numpy qt6-shader-baker \
  qt6-declarative-dev qml6-module-qtquick qml6-module-qtquick-window qml6-module-qtqml-workerscript xvfb xauth libgl1-mesa-dri \
  qt6-qpa-plugins qml6-module-org-kde-kirigami cmake g++ make
MOD="$RAIZ/usr/lib/x86_64-linux-gnu/qt6/qml/org/athena/motions"
rm -rf "$MOD"; mkdir -p "$MOD/quadros" "$MOD/shaders"
cp "$AQUI/qml/IconeMotion.qml" "$MOD/"
QSB=""
for c in "$(command -v qsb || true)" /usr/lib/qt6/bin/qsb /usr/lib/qt6/libexec/qsb; do [ -n "$c" ] && [ -x "$c" ] && { QSB="$c"; break; }; done
[ -n "$QSB" ] || { echo "qsb não encontrado"; exit 1; }
"$QSB" --glsl "100 es,120,150" --hlsl 50 --msl 12 -o "$MOD/shaders/quadro.frag.qsb" "$AQUI/qml/shaders/quadro.frag"
"$QSB" --glsl "100 es,120,150" --hlsl 50 --msl 12 -o "$MOD/shaders/calendario.frag.qsb" "$AQUI/qml/shaders/calendario.frag"
printf 'module org.athena.motions\nIconeMotion 1.0 IconeMotion.qml\n' > "$MOD/qmldir"
# SOMENTE TESTE (velocidade): as folhas só são refeitas quando o motion, o molde ou os ícones mudam
CACHE=${CACHE:-}
CH=$( { cat "$AQUI/flipbook.py" "$AQUI/../tema/molde.py" "$AQUI/construir.sh"; find "$AQUI/aprovado" "$AQUI/../tema/icones-fonte/vidro" -type f -print0 | sort -z | xargs -0 sha256sum; } | sha256sum | cut -c1-16)
NOVAS=1
if [ -n "$CACHE" ] && [ -f "$CACHE/motions/$CH/quadros.js" ]; then
  echo "folhas guardadas: $CH"
  cp -a "$CACHE/motions/$CH/." "$MOD/quadros/"
  NOVAS=0
else
  python3 "$AQUI/flipbook.py" "$AQUI/aprovado" "$AQUI/../tema/icones-fonte/vidro" "$MOD/quadros" 54 62 108 124
  if [ -n "$CACHE" ]; then rm -rf "$CACHE/motions"; mkdir -p "$CACHE/motions/$CH"; cp -a "$MOD/quadros/." "$CACHE/motions/$CH/"; fi
fi
mv "$MOD/quadros/quadros.js" "$MOD/"
du -sh "$MOD"
# os quadros de teste (conferência com o motion aprovado) só quando as folhas mudaram
if [ "$NOVAS" = 0 ] && [ "${ATHENA_QUADROS:-0}" != 1 ]; then echo "quadros de teste: folhas iguais às do último teste"; exit 0; fi

# ── quadros de teste: o componente de verdade, a 54 px, um quadro a cada 8 do flipbook ──
cmake -S "$AQUI/ferramenta" -B /tmp/mq-build -DCMAKE_BUILD_TYPE=Release >/dev/null
cmake --build /tmp/mq-build -j"$(nproc)" >/dev/null
mkdir -p "$TESTES"
python3 - "$MOD/quadros.js" > /tmp/mq-lista <<'PY'
import json, re, sys
info = json.loads(re.search(r"var info = (\{.*\})", open(sys.argv[1]).read(), re.S).group(1))
for k, d in info.items():
    print(k, " ".join(str(i) for i in range(0, d["n"], 8)))
PY
while read -r ic qs; do
  QT_QPA_PLATFORM=xcb LIBGL_ALWAYS_SOFTWARE=1 xvfb-run -a -s "-screen 0 640x480x24" \
    /tmp/mq-build/athena-motion-quadros "$MOD" "$ic" 54 "$TESTES/$ic" $qs 2>&1 | tail -3
done < /tmp/mq-lista
ls "$TESTES" | head
