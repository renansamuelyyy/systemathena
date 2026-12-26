#!/bin/bash
# telas do sistema (busca, visão geral, abrir, salvar, senha, avisos, desligar). Com o ramo "camada" no GitHub, põe por cima
# da ISO guardada o que foi compilado antes (teste rápido); sem ele, testa a ISO como ela é (SOMENTE TESTE)
A=$(dirname "$(realpath "$0")")
if [ "$(sed -n 's/^camada=//p' "$A/teste-ao-vivo")" = 1 ]; then
  DEBIAN_FRONTEND=noninteractive apt-get install -y -q --no-install-recommends git ca-certificates zstd >/dev/null
  C=/tmp/camada; mkdir -p $C; mount -t tmpfs none $C      # (as marcas de "arquivo tirado" não podem ser criadas em cima de outra camada)
  git -c safe.directory='*' -C /w fetch -q --depth 1 origin camada; git -c safe.directory='*' -C /w show FETCH_HEAD:camada.tar.zst | tar --zstd -xp -C $C ; chown -R 0:0 $C; export CAMADA=$C && echo "camada: $(find $C | wc -l) itens"
fi
EXTRA="systemd.setenv=KWIN_EFFECTS_FORCE_ANIMATIONS=1" exec "$A/ao-vivo.sh" "$1" "$A/roteiro-e-janelas.py" "$2"
