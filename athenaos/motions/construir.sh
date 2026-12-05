#!/bin/bash
# Motions da Athena: exporta as peças dos ícones, compila os shaders e instala o módulo QML org.athena.motions.
# Depois desenha quadros de teste (mesmo componente da Athena) para conferir pixel a pixel com o motion aprovado.
# uso: construir.sh <raiz-de-instalação> <pasta-de-saída-dos-testes>
set -euo pipefail
AQUI="$(cd "$(dirname "$0")" && pwd)"
RAIZ="$1"; TESTES="$2"
DEBIAN_FRONTEND=noninteractive apt-get install -y -q --no-install-recommends librsvg2-bin fonts-inter fonts-dejavu-core python3-pil \
  qt6-shader-baker qt6-declarative-dev qml6-module-qtquick qml6-module-qtqml-workerscript xvfb xauth libgl1-mesa-dri qt6-qpa-plugins qml6-module-org-kde-kirigami
MOD="$RAIZ/usr/lib/x86_64-linux-gnu/qt6/qml/org/athena/motions"
mkdir -p "$MOD/shaders" "$MOD/pecas"
cp "$AQUI"/qml/*.qml "$MOD/"
cat > "$MOD/qmldir" <<'X'
module org.athena.motions
IconeMotion 1.0 IconeMotion.qml
IconeCamadas 1.0 IconeCamadas.qml
Peca 1.0 Peca.qml
X
QSB=""
for c in "$(command -v qsb || true)" /usr/lib/qt6/bin/qsb /usr/lib/qt6/libexec/qsb; do [ -n "$c" ] && [ -x "$c" ] && { QSB="$c"; break; }; done
[ -n "$QSB" ] || { echo "qsb não encontrado"; exit 1; }
for f in "$AQUI"/qml/shaders/*.frag; do
  "$QSB" --glsl "100 es,120,150" --hlsl 50 --msl 12 -o "$MOD/shaders/$(basename "$f").qsb" "$f"
done
# peças: só dos ícones que já têm o movimento medido
for m in "$AQUI"/movimentos/*.movimento.json; do
  [ -e "$m" ] || continue
  ic=$(basename "$m" .movimento.json)
  python3 "$AQUI/icones_camadas.py" "$MOD/pecas" 256 "$ic"
  cp "$m" "$MOD/pecas/$ic/movimento.json"
  python3 - "$MOD/pecas/$ic" <<'PY'
import json, sys
d = sys.argv[1]
pilha = json.load(open(d + "/pilha.json")); mov = json.load(open(d + "/movimento.json"))
open(d + "/Dados.qml", "w").write("import QtQml\nQtObject {\n    readonly property var pilha: " + json.dumps(pilha, ensure_ascii=False)
                                  + "\n    readonly property var movimento: " + json.dumps(mov, separators=(",", ":")) + "\n}\n")
PY
done
du -sh "$MOD"

# ── quadros de teste ──
cmake -S "$AQUI/ferramenta" -B /tmp/mq-build -DCMAKE_BUILD_TYPE=Release >/dev/null
cmake --build /tmp/mq-build -j"$(nproc)" >/dev/null
mkdir -p "$TESTES"
for m in "$AQUI"/movimentos/*.movimento.json; do
  [ -e "$m" ] || continue
  ic=$(basename "$m" .movimento.json)
  # um quadro a cada 8 do flipbook (192 por segundo)
  ms=$(python3 -c "import json;d=json.load(open('$m'));n=round(d['duracao_ms']*192/1000);print(' '.join(str(round(i*1000/192,4)) for i in range(0,n,8)))")
  QT_QPA_PLATFORM=xcb LIBGL_ALWAYS_SOFTWARE=1 xvfb-run -a -s "-screen 0 640x480x24" \
    /tmp/mq-build/athena-motion-quadros "$MOD" "$ic" 96 "$TESTES/$ic" $ms 2>&1 | tail -5
done
ls "$TESTES" | head
