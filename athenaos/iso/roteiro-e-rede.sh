#!/bin/bash
# o símbolo da rede, a lista de Wi-Fi e a bateria da barra. Com camada=1, põe por cima da ISO guardada o que foi compilado antes (SOMENTE TESTE)
A=$(dirname "$(realpath "$0")")
if [ "$(sed -n 's/^camada=//p' "$A/teste-ao-vivo")" = 1 ]; then
  DEBIAN_FRONTEND=noninteractive apt-get install -y -q --no-install-recommends git ca-certificates zstd >/dev/null
  C=/tmp/camada; mkdir -p $C; mount -t tmpfs none $C      # (as marcas de "arquivo tirado" não podem ser criadas em cima de outra camada)
  git -c safe.directory='*' -C /w fetch -q --depth 1 origin camada; git -c safe.directory='*' -C /w show FETCH_HEAD:camada.tar.zst | tar --zstd -xp -C $C ; chown -R 0:0 $C; export CAMADA=$C && echo "camada: $(find $C | wc -l) itens"
fi
exec "$A/ao-vivo.sh" "$1" "$A/roteiro-e-rede.py" "$2"
