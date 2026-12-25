#!/bin/bash
exec bash /w/athenaos/loja/conferir-atualizar.sh
#!/bin/bash
# confere num Debian limpo como ficam o catálogo do Flathub e o do Debian, e faz o índice da Loja com eles (só teste)
set -uo pipefail; export DEBIAN_FRONTEND=noninteractive
apt-get update -q >/dev/null; apt-get install -y -q --no-install-recommends ca-certificates flatpak appstream apt-config-icons g++ pkg-config qt6-base-dev libyaml-dev zlib1g-dev libqt6sql6-sqlite >/dev/null 2>&1
flatpak --version; flatpak remote-add --system --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo; flatpak update --appstream -y 2>&1 | tail -3
ls -la /var/lib/flatpak/appstream/flathub/ /var/lib/flatpak/appstream/flathub/*/; ls -laL /var/lib/flatpak/appstream/flathub/x86_64/active/ | head; ls /var/lib/flatpak/appstream/flathub/x86_64/active/icons/*/ | head -4
apt-get update -q | grep -i icon; appstreamcli refresh-cache --force; ls /var/lib/swcatalog /var/lib/swcatalog/yaml; for i in /var/lib/swcatalog/icons/*/*; do echo "$i $(ls "$i" | wc -l)"; ls "$i" | head -2; done
cd /w/athenaos/apps/loja/indice; g++ -std=c++20 -O1 -fPIC main.cpp -o /tmp/ind $(pkg-config --cflags --libs Qt6Core Qt6Sql yaml-0.1 zlib) && LC_ALL=C.UTF-8 /tmp/ind --textos /w/athenaos/loja/textos.txt --saida /tmp/c.db
bash /w/athenaos/sistema/carteira/conferir.sh
