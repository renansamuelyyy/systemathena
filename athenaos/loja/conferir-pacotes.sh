#!/bin/bash
# O que o Debian recomenda e a Athena não instala (a montagem não traz os recomendados): é assim que faltou o serviço da bateria.
# Resolve a lista de pacotes da Athena num Debian 13 limpo, sem instalar nada, e mostra os recomendados que ficaram de fora.
A=$(dirname "$(realpath "$0")")/..; export DEBIAN_FRONTEND=noninteractive
sed -i 's/^Components: .*/Components: main contrib non-free-firmware/' /etc/apt/sources.list.d/debian.sources; dpkg --add-architecture i386; apt-get update -q >/dev/null; apt-get install -y -q --no-install-recommends python3-apt >/dev/null 2>&1
PC=$(sed -n '/^PC_REAL="/,/"$/p' "$A/iso/montar-iso.sh" | tr -d '"' | sed 's/PC_REAL=//')
L=$(for p in $(grep -hv '^#' "$A"/vm/pacotes.txt "$A"/vm/modulos.txt "$A"/vm/apps.txt) $PC wine wine64 wine32:i386; do apt-cache show "$p" >/dev/null 2>&1 && echo "$p"; done)
apt-get install -s --no-install-recommends $L 2>/tmp/erro | awk '/^Inst /{print $2}' | sort -u > /tmp/entra; cat /tmp/erro | tail -3; dpkg-query -W -f '${Package}\n' >> /tmp/entra; sort -u -o /tmp/entra /tmp/entra; echo "pacotes que entram: $(wc -l < /tmp/entra)"
python3 - <<'PY'
import apt_pkg; apt_pkg.init(); c = apt_pkg.Cache(None); d = apt_pkg.DepCache(c)
tem = {l.strip().split(":")[0] for l in open("/tmp/entra")}; falta = {}
prov = set(tem)
for n in tem:
    if n in c:
        v = d.get_candidate_ver(c[n])
        if v: prov |= {p[0] for p in v.provides_list}
for n in sorted(tem):
    if n not in c: continue
    v = d.get_candidate_ver(c[n])
    if not v: continue
    for grupo in v.depends_list.get("Recommends", []):
        nomes = [g.target_pkg.name for g in grupo]
        if not any(x in prov for x in nomes): falta.setdefault(" | ".join(nomes), []).append(n)
for k, q in sorted(falta.items(), key=lambda x: (-len(x[1]), x[0])): print("FALTA", k, "<-", ", ".join(q[:5]))
PY
echo; echo "firmwares do Debian:"; apt-cache search --names-only '^firmware-' | sort | while read -r p r; do grep -qx "$p" /tmp/entra && echo "  tem  $p" || echo "  FORA $p $r"; done
