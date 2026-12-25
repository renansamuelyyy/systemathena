# (só teste) escolhe até dois pacotes pequenos que têm versão mais velha no Debian e podem voltar sem mexer em mais nada
export LC_ALL=C
apt-cache policy $(dpkg-query -W -f '${db:Status-Abbrev} ${Installed-Size} ${Package}\n' | awk '$1=="ii" && $2<4000{print $3}') 2>/dev/null \
 | awk '/^[^ ]/{p=substr($1,1,length($1)-1)} /Installed:/{i=$2} /^ (\*\*\*|   ) [^ ]+ [0-9]+$/{v=($1=="***")?$2:$1; if(v!=i&&!(p in f)){f[p]=1; print p}}' | head -40 \
 | while read -r p; do apt-get -s install --allow-downgrades "$p/trixie" 2>/dev/null | awk -v p="$p" '/^Inst/{n++} /^Remv/{r++} END{if(n==1&&!r)print p}'; done | head -2 | tr '\n' ' '
