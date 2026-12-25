#!/usr/bin/env python3
# Baixa os dados públicos da Loja (Flathub, notas do ODRS, catálogo do Debian) para uma pasta. Só para fazer e testar a Loja.
import gzip, json, os, re, sys, time, urllib.request
from concurrent.futures import ThreadPoolExecutor
D = sys.argv[1]; os.makedirs(D, exist_ok=True)
def baixa(u, p=None, t=90):
    for k in range(3):
        try:
            with urllib.request.urlopen(urllib.request.Request(u, headers={"User-Agent": "Athena-Loja/1.0"}), timeout=t) as r: b = r.read()
            if p: os.makedirs(os.path.dirname(f"{D}/{p}") or D, exist_ok=True); open(f"{D}/{p}", "wb").write(b)
            return b
        except Exception as e: err = e; time.sleep(1 + 2 * k)
    print("FALTOU", u, err); return b""
x = baixa("https://dl.flathub.org/repo/appstream/x86_64/appstream.xml.gz", "appstream.xml.gz", 300); print("appstream", len(x))
print("notas", len(baixa("https://odrs.gnome.org/1.0/reviews/api/ratings", "ratings.json")))
print("debian", len(baixa("https://deb.debian.org/debian/dists/trixie/main/dep11/Components-amd64.yml.gz", "Components-amd64.yml.gz", 300)))
baixa("https://dl.flathub.org/repo/flathub.flatpakrepo", "flathub.flatpakrepo"); baixa("https://dl.flathub.org/repo/appstream/org.stellarium.Stellarium.flatpakref", "stellarium.flatpakref")
pop = []
for n in range(1, 21):
    b = baixa(f"https://flathub.org/api/v2/collection/popular?page={n}&per_page=250&locale=pt-BR")
    if not b: break
    j = json.loads(b)
    if n == 1: open(f"{D}/popular-1.json", "wb").write(b); print("popular:", {k: (v if not isinstance(v, list) else len(v)) for k, v in j.items()})
    h = j.get("hits", []); pop += [(a.get("app_id") or a.get("id"), a.get("installs_last_month")) for a in h]
    if len(h) < 250 or n >= j.get("totalPages", 99): break
json.dump(pop, open(f"{D}/popular.json", "w")); print("populares", len(pop), pop[:5])
for n in ("collection/trending?per_page=60", "collection/recently-updated?per_page=30", "collection/recently-added?per_page=30", "collection/verified?per_page=5", "stats", "collection/category/Game", "app-picks/apps-of-the-week/2026-12-24", "app-picks/app-of-the-day/2026-12-24", "stats/org.stellarium.Stellarium", "summary/org.stellarium.Stellarium", "appstream/org.stellarium.Stellarium?locale=pt-BR"):
    b = baixa(f"https://flathub.org/api/v2/{n}", "api/" + re.sub(r"[^\w.-]", "_", n) + ".json"); print(n, len(b), b[:160])
ids = [a for a, _ in pop[:600]]
def um(a):
    baixa(f"https://flathub.org/api/v2/summary/{a}", f"resumo/{a}.json"); time.sleep(.2)
    baixa(f"https://dl.flathub.org/repo/appstream/x86_64/icons/128x128/{a}.png", f"icones/128x128/{a}.png")
with ThreadPoolExecutor(4) as p: list(p.map(um, ids))
# fotos das telas dos 60 mais baixados (as menores), para testar a página do app
t = gzip.decompress(x).decode("utf-8", "replace") if x else ""
for c in re.findall(r"<component .*?</component>", t, re.S):
    m = re.search(r"<id>(.*?)</id>", c); i = m and m[1].removesuffix(".desktop")
    if i in ids[:60] or i == "org.stellarium.Stellarium":
        for k, u in enumerate(re.findall(r'<image type="thumbnail" width="(?:752|624)[^>]*>(.*?)</image>', c)[:4]): baixa(u, f"telas/{i}-{k}." + u.rsplit(".", 1)[-1][:4])
os.system(f"du -sh {D} {D}/*")
