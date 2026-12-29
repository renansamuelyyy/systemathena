#!/usr/bin/env python3
"""Gera os arquivos do tema da Athena OS numa raiz de instalação (argumento 1).
Ícones Vidro/Plano em todos os tamanhos, papéis de parede (claro/escuro), cores e aparência."""
import json, os, shutil, sys
from PIL import Image, ImageChops, ImageFilter
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from molde import moldar   # proporções da grade de ícones (corpo 824/1024 + sombra)

AQUI = os.path.dirname(os.path.abspath(__file__))
RAIZ = sys.argv[1]
SHARE = os.path.join(RAIZ, "usr/share")
TAMANHOS = [16, 22, 24, 32, 48, 64, 96, 128, 256, 512]

# nome do ícone no tema -> arquivo de origem (o mesmo desenho para os nomes que os apps usam)
MAPA = {
    "arquivos": ["system-file-manager", "org.kde.dolphin", "athena-arquivos"],
    "navegador": ["internet-web-browser", "web-browser", "org.kde.falkon", "falkon", "org.kde.konqueror"],
    "musica": ["org.kde.elisa", "elisa", "multimedia-audio-player", "audio-player", "athena-musica"],
    "fotos": ["athena-fotos", "org.kde.gwenview", "gwenview", "image-viewer", "multimedia-photo-viewer"],
    "videos": ["org.kde.haruna", "haruna", "org.kde.dragonplayer", "multimedia-video-player", "video-player"],
    "calendario": ["office-calendar", "org.kde.merkuro.calendar", "org.kde.kalendar", "athena-calendario"],
    "calendario-vazio": ["athena-calendario-vazio"],      # a folha sem o dia: a doca e o menu escrevem o dia de hoje
    "notas": ["knotes", "org.kde.knotes", "org.kde.marknote", "marknote", "athena-notas"],
    "editor": ["org.kde.kwrite", "kwrite", "accessories-text-editor", "athena-editor", "org.kde.kate"],
    "leitor": ["org.kde.okular", "okular", "athena-leitor"],
    "calculadora": ["accessories-calculator", "org.kde.kcalc", "kcalc", "athena-calculadora"],
    "terminal": ["utilities-terminal", "org.kde.konsole", "konsole", "terminal", "athena-terminal"],
    "loja": ["athena-loja", "plasmadiscover", "org.kde.discover", "system-software-install", "software-store"],
    "instalar": ["athena-instalador"],
    "monitor": ["utilities-system-monitor", "org.kde.plasma-systemmonitor", "ksysguard", "athena-monitor"],
    "configuracoes": ["athena-configuracoes", "preferences-system", "systemsettings", "org.kde.systemsettings"],
    "downloads": ["athena-downloads"],
    # a lixeira é a mesma em todos os estilos (Vidro, Plano, Clássico, claro e escuro): vazia e cheia (pedido do Renan)
    "lixeira": ["user-trash", "trashcan_empty"],
    "lixeira-cheia": ["user-trash-full", "trashcan_full"],
}
LIXEIRAS = {"lixeira", "lixeira-cheia"}   # vêm de icones-fonte/classicos, em qualquer estilo
TERCEIROS = {"firefox": ["firefox", "firefox-esr", "org.mozilla.firefox"], "discord": ["discord", "com.discordapp.Discord"], "tor": ["torbrowser", "tor-browser", "org.torproject.torbrowser-launcher"]}
LUGARES = {"lixeira", "lixeira-cheia"}
# avisos do sistema: no lugar dos desenhos do KDE, em qualquer estilo
AVISOS = {"bateria-fraca": ["battery-low", "battery-caution", "battery-empty", "battery-low-symbolic", "battery-caution-symbolic"]}

# pastas e arquivos (desenho do app Arquivos): os mesmos no Vidro e no Plano
PASTAS = {
    "pasta": ["folder", "inode-directory", "folder-blue", "folder-open", "folder-blue-open", "folder-saved-search", "folder-root"],
    "pasta-documentos": ["folder-documents", "folder-document", "folder-text"],
    "pasta-downloads": ["folder-downloads", "folder-download"],
    "pasta-musica": ["folder-music", "folder-sound", "folder-audio"],
    # pasta de Imagens: a azul com a flor da galeria gravada (lista lateral, atalhos, tamanhos pequenos)
    "pasta-fotos": ["folder-pictures", "folder-images", "folder-image", "folder-photos"],
    # a pasta Imagens da pessoa (na pasta pessoal) usa a estampada, colorida: ver etc/skel/Imagens/.directory
    "pasta-fotos-estampada": ["athena-pasta-fotos-estampada", "folder-pictures-athena"],
    "pasta-imagens": ["athena-pasta-imagens"],
    "pasta-videos": ["folder-videos", "folder-video", "folder-movies"],
    "pasta-modelos": ["folder-templates"],
    "pasta-publica": ["folder-publicshare", "folder-public"],
    "pasta-area-de-trabalho": ["user-desktop", "folder-desktop"],
    "pasta-inicio": ["user-home", "folder-home"],
    "pasta-rede": ["folder-network", "folder-remote", "network-workgroup"],
    "pasta-recentes": ["folder-recent", "document-open-recent-folder"],
}
ARQUIVOS = {
    "documento": ["text-x-generic", "text-plain", "x-office-document", "application-vnd.oasis.opendocument.text",
                  "application-msword", "application-vnd.openxmlformats-officedocument.wordprocessingml.document",
                  "application-rtf", "message-rfc822", "message", "application-x-subrip", "text-x-subrip", "text-vtt", "text-x-ssa", "text-markdown", "text-x-readme", "application-vnd.oasis.opendocument.text-template"],
    "pdf": ["application-pdf", "application-x-pdf"],
    "audio": ["audio-x-generic", "audio-mpeg", "audio-mp3", "audio-flac", "audio-x-flac", "audio-x-wav", "audio-wav", "audio-ogg",
              "audio-x-vorbis+ogg", "audio-aac", "audio-mp4", "audio-x-m4a", "audio-x-ms-wma", "audio-x-opus+ogg"],
    "planilha": ["x-office-spreadsheet", "application-vnd.oasis.opendocument.spreadsheet", "application-vnd.ms-excel",
                 "application-vnd.openxmlformats-officedocument.spreadsheetml.sheet", "text-csv", "text-x-csv"],
    "apresentacao": ["x-office-presentation", "application-vnd.oasis.opendocument.presentation", "application-vnd.ms-powerpoint",
                     "application-vnd.openxmlformats-officedocument.presentationml.presentation"],
    "imagem": ["image-x-generic", "image-png", "image-jpeg", "image-gif", "image-webp", "image-bmp", "image-tiff", "image-svg+xml", "image-heif", "image-avif"],
    "video": ["video-x-generic", "video-mp4", "video-x-matroska", "video-webm", "video-mpeg", "video-quicktime", "video-x-msvideo", "video-ogg"],
    "compactado": ["package-x-generic", "application-zip", "application-x-zip", "application-x-tar", "application-x-compressed-tar",
                   "application-x-bzip-compressed-tar", "application-x-xz-compressed-tar", "application-x-7z-compressed",
                   "application-x-rar", "application-vnd.rar", "application-gzip", "application-x-zstd-compressed-tar", "application-x-archive"],
    "codigo": ["text-x-script", "text-x-python", "text-x-csrc", "text-x-c++src", "text-x-chdr", "text-html", "text-css",
               "application-javascript", "text-javascript", "application-json", "application-x-shellscript", "text-x-java", "application-xml", "text-xml"],
    "executavel": ["application-x-executable", "application-x-ms-dos-executable", "application-x-msdownload", "application-x-msi",
                   "application-x-sharedlib", "application-x-appimage"],
    "generico": ["unknown", "application-octet-stream", "empty"],
}


def com_borda(r):
    """as folhas são brancas: pequenas, sobre a lista branca, sumiam. Até 48 px ganham um fio cinza-azulado na beirada"""
    t = r.width
    if t > 48: return r
    a = r.getchannel("A").point(lambda v: 0 if v < 90 else v)
    fio = ImageChops.subtract(a, a.filter(ImageFilter.MinFilter(3))).point(lambda v: int(v * (.42 if t <= 24 else .36)))
    cor = Image.new("RGBA", r.size, (62, 74, 104, 0)); cor.putalpha(fio)
    return Image.alpha_composite(r, cor)


def tema_icones(nome, rotulo, pasta, herda, incluir_terceiros, escuro=False):
    base = os.path.join(SHARE, "icons", nome)
    dirs = []
    for t in TAMANHOS:
        for ctx, nomectx in (("apps", "Applications"), ("places", "Places"), ("mimetypes", "MimeTypes")):
            os.makedirs(os.path.join(base, f"{t}x{t}", ctx), exist_ok=True)
            dirs.append((f"{t}x{t}/{ctx}", t, nomectx))
    fontes = {k: os.path.join(AQUI, "icones-fonte", pasta, k + ".png") for k in MAPA}
    if escuro:   # variante de fundo grafite, para os ícones que têm uma
        for k in MAPA:
            e = os.path.join(AQUI, "icones-fonte", pasta, k + "-escuro.png")
            if os.path.exists(e): fontes[k] = e
    for k in LIXEIRAS:
        fontes[k] = os.path.join(AQUI, "icones-fonte", "classicos", k + ".png")
    fontes.update({k: os.path.join(AQUI, "icones-fonte", "classicos", k + ".png") for k in AVISOS})
    if incluir_terceiros:
        fontes.update({k: os.path.join(AQUI, "icones-fonte", "terceiros", k + ".png") for k in TERCEIROS})
    nomes = {**MAPA, **AVISOS, **(TERCEIROS if incluir_terceiros else {})}
    for chave, alvo in nomes.items():
        img = moldar(Image.open(fontes[chave]).convert("RGBA"))
        ctx = "places" if chave in LUGARES else "apps"
        for t in TAMANHOS:
            if t > img.width:  # não amplia além do original
                continue
            r = img.resize((t, t), Image.LANCZOS)
            p0 = os.path.join(base, f"{t}x{t}", ctx, alvo[0] + ".png")
            r.save(p0, optimize=True)
            for extra in alvo[1:]:
                l = os.path.join(base, f"{t}x{t}", ctx, extra + ".png")
                if not os.path.exists(l):
                    os.symlink(alvo[0] + ".png", l)
    # pastas (places) e tipos de arquivo (mimetypes)
    for grupo, ctx in ((PASTAS, "places"), (ARQUIVOS, "mimetypes")):
        for chave, alvo in grupo.items():
            img = Image.open(os.path.join(AQUI, "icones-fonte", "arquivos", chave + ".png")).convert("RGBA")
            for t in TAMANHOS:
                if t > img.width:
                    continue
                r = img.resize((t, t), Image.LANCZOS)
                (com_borda(r) if ctx == "mimetypes" else r).save(os.path.join(base, f"{t}x{t}", ctx, alvo[0] + ".png"), optimize=True)
                for extra in alvo[1:]:
                    l = os.path.join(base, f"{t}x{t}", ctx, extra + ".png")
                    if not os.path.lexists(l):
                        os.symlink(alvo[0] + ".png", l)
    # atalho na área de trabalho: sem a correntinha do KDE por cima do ícone (Informações continua dizendo "Atalho de")
    for t in TAMANHOS:
        Image.new("RGBA", (t, t), (0, 0, 0, 0)).save(os.path.join(base, f"{t}x{t}", "mimetypes", "emblem-symbolic-link.png"), optimize=True)
    linhas = [f"[Icon Theme]\nName={rotulo}\nComment=Ícones da Athena OS\nInherits={herda}\nDirectories=" + ",".join(d for d, _, _ in dirs) + "\n"]
    for d, t, c in dirs:
        linhas.append(f"[{d}]\nSize={t}\nContext={c}\nType=Fixed\n")
    open(os.path.join(base, "index.theme"), "w").write("\n".join(linhas))


tema_icones("Athena", "Athena (Vidro)", "vidro", "breeze,hicolor", True)
tema_icones("AthenaPlano", "Athena (Plano)", "plano", "breeze,hicolor", True)
# Plano usa os mesmos ícones de terceiros do Vidro (Firefox, Discord, Tor)
for t in TAMANHOS:
    for chave, alvo in TERCEIROS.items():
        for n in alvo:
            de = os.path.join(SHARE, "icons/Athena", f"{t}x{t}/apps", n + ".png")
            para = os.path.join(SHARE, "icons/AthenaPlano", f"{t}x{t}/apps", n + ".png")
            if os.path.exists(de):
                if os.path.lexists(para): os.remove(para)
                os.symlink(f"../../../Athena/{t}x{t}/apps/{n}.png", para)

# versões escuras: mesmos ícones de apps, símbolos (setas, lupa, engrenagem) do Breeze escuro
def tema_escuro(nome, base, rotulo):
    d = os.path.join(SHARE, "icons", nome)
    os.makedirs(d, exist_ok=True)
    idx = open(os.path.join(SHARE, "icons", base, "index.theme")).read()
    for sub in sorted(os.listdir(os.path.join(SHARE, "icons", base))):
        if sub.endswith("x" + sub.split("x")[0]) and os.path.isdir(os.path.join(SHARE, "icons", base, sub)):
            os.symlink(f"../{base}/{sub}", os.path.join(d, sub))
    idx = idx.replace("Inherits=breeze,hicolor", "Inherits=breeze-dark,hicolor").replace(f"Name=", f"Name={rotulo}\nX-Antigo=", 1)
    open(os.path.join(d, "index.theme"), "w").write(idx)
# Vidro escuro: os ícones de fundo claro (Fotos, Navegador, Calendário, Notas, Configurações, Lixeira) em grafite
tema_icones("AthenaEscuro", "Athena (Vidro, escuro)", "vidro", "breeze-dark,hicolor", True)
# opcional (Configurações › Doca e área de trabalho): no escuro, os ícones de fundo claro ficam grafite
tema_icones("AthenaEscuroGrafite", "Athena (Vidro, escuro, ícones grafite)", "vidro", "breeze-dark,hicolor", True, escuro=True)
tema_escuro("AthenaPlanoEscuro", "AthenaPlano", "Athena (Plano, escuro)")

# versões alternativas de ícones (Configurações › Doca e área de trabalho › Ícone de cada app), já no molde
ALTERNATIVOS = {"athena-fotos": [("1-Bolhas", "galeria-v1-bolhas"), ("2-Vitral", "galeria-v4-vitral"), ("3-Íris", "galeria-v2-iris"), ("4-Fotos", "galeria-v3-fotos")]}
for app, versoes in ALTERNATIVOS.items():
    d = os.path.join(SHARE, "athena/icones-alternativos", app)
    os.makedirs(d, exist_ok=True)
    for nome, arq in versoes:
        moldar(Image.open(os.path.join(AQUI, "icones-fonte/propostas", arq + ".png")).convert("RGBA").resize((512, 512), Image.LANCZOS)).save(os.path.join(d, nome + ".png"))

# Configurações › Aparência › Ícones: as duas pastas do desenho (Vidro e Plano)
os.makedirs(os.path.join(SHARE, "athena/configuracoes"), exist_ok=True)
for estilo in ("vidro", "plano"):
    Image.open(os.path.join(AQUI, "icones-fonte", estilo, "arquivos.png")).convert("RGBA").resize((128, 128), Image.LANCZOS) \
        .save(os.path.join(SHARE, "athena/configuracoes", f"estilo-{estilo}.png"))

# a pasta Imagens de cada pessoa nova nasce com o ícone da pasta estampada
os.makedirs(os.path.join(RAIZ, "etc/skel/Imagens"), exist_ok=True)
open(os.path.join(RAIZ, "etc/skel/Imagens/.directory"), "w").write("[Desktop Entry]\nIcon=athena-pasta-fotos-estampada\n")

# papéis de parede: cada um com versão clara e escura (a escura recebe o véu do desenho).
# Os que o Renan mandou em 8K (PNG) entram com a qualidade máxima: o arquivo original vai para o pacote sem ser
# recomprimido, e a versão escura sai do original, também em PNG (sem perda). Junto vão versões menores feitas do
# original (4K, 1440p e 1080p, PNG): o Plasma escolhe a do tamanho da tela — na tela de 1920 × 1080 a imagem já vem
# reduzida com o melhor filtro, sem o sistema carregar 8K (130 MB) na memória.
PAPEIS = [("Floresta", "floresta", .38), ("Arco", "arco", .38), ("Praia", "praia", .38), ("Aurora", "aurora", .18),
          ("Estrelas no mar", "estrelas", .18), ("Pássaros", "passaros", .18), ("Poste", "poste", .18),
          ("Montanhas", "montanhas", .38), ("Lâmina", "lamina", None)]
MENORES = [(3840, 2160), (2560, 1440), (1920, 1080)]
Image.MAX_IMAGE_PIXELS = None
def salvar_tamanhos(img, pasta, original=None):
    """a imagem no tamanho dela (ou o arquivo original, copiado byte a byte) + as menores do mesmo formato de tela"""
    ext = os.path.splitext(original)[1].lower() if original else ".png"
    if original:
        shutil.copyfile(original, os.path.join(pasta, f"{img.width}x{img.height}{ext}"))
    else:
        img.save(os.path.join(pasta, f"{img.width}x{img.height}.png"), compress_level=6)
    if img.width >= 3000:   # só as grandes ganham versões menores (as antigas já são pequenas)
        for w, h in MENORES:
            if w >= img.width: continue
            k = max(w / img.width, h / img.height)
            r = img.resize((round(img.width * k), round(img.height * k)), Image.LANCZOS)
            l, t = (r.width - w) // 2, (r.height - h) // 2
            r.crop((l, t, l + w, t + h)).save(os.path.join(pasta, f"{w}x{h}.png"), compress_level=6)
for rot, chave, veu in PAPEIS:
    base = os.path.join(SHARE, "wallpapers", "Athena" + chave.capitalize())
    os.makedirs(os.path.join(base, "contents/images"), exist_ok=True)
    os.makedirs(os.path.join(base, "contents/images_dark"), exist_ok=True)
    if veu is None:
        org_c, org_e = os.path.join(AQUI, "papeis", "lamina-claro.jpg"), os.path.join(AQUI, "papeis", "lamina-escuro.jpg")
        claro, escuro = Image.open(org_c).convert("RGB"), Image.open(org_e).convert("RGB")
    else:
        org_c = next(os.path.join(AQUI, "papeis", chave + e) for e in (".png", ".jpg") if os.path.exists(os.path.join(AQUI, "papeis", chave + e)))
        claro = Image.open(org_c).convert("RGB")
        escuro = Image.blend(claro, Image.new("RGB", claro.size, (6, 8, 10)), veu)
        org_e = None
    salvar_tamanhos(claro, os.path.join(base, "contents/images"), org_c)
    if org_e: salvar_tamanhos(escuro, os.path.join(base, "contents/images_dark"), org_e)
    elif org_c.endswith(".png"): salvar_tamanhos(escuro, os.path.join(base, "contents/images_dark"))
    else: escuro.save(os.path.join(base, f"contents/images_dark/{escuro.width}x{escuro.height}.jpg"), quality=95)
    mini = claro.copy(); mini.thumbnail((400, 400), Image.LANCZOS)
    mini.save(os.path.join(base, "contents/screenshot.jpg"), quality=92)
    json.dump({"KPlugin": {"Id": "Athena" + chave.capitalize(), "Name": rot, "Authors": [{"Name": "Athena OS"}], "License": "Uso na Athena OS"}},
              open(os.path.join(base, "metadata.json"), "w"), ensure_ascii=False, indent=1)
    del claro, escuro

# papéis animados (vídeos enviados pelo Renan, em loop sem emenda feito por papeis/vivos/laco.sh: 60 fps, sem som)
# + o primeiro quadro de cada um (a imagem parada é exatamente o quadro em que o vídeo começa).
# Quem toca é o plugin org.athena.vivo.
for chave, rot in (("horizonte", "Horizonte"), ("orbita", "Órbita")):
    base = os.path.join(SHARE, "wallpapers", "Athena" + chave.capitalize())
    for sub in ("contents/videos", "contents/images", "contents/images_dark"):
        os.makedirs(os.path.join(base, sub), exist_ok=True)
    shutil.copy(os.path.join(AQUI, "papeis", "vivos", chave + ".mp4"), os.path.join(base, "contents/videos", chave + ".mp4"))
    poster = Image.open(os.path.join(AQUI, "papeis", "vivos", chave + ".png")).convert("RGB")
    poster.save(os.path.join(base, f"contents/images/{poster.width}x{poster.height}.png"))
    poster.save(os.path.join(base, f"contents/images_dark/{poster.width}x{poster.height}.png"))
    poster.resize((400, 225), Image.LANCZOS).save(os.path.join(base, "contents/screenshot.jpg"), quality=90)
    json.dump({"KPlugin": {"Id": "Athena" + chave.capitalize(), "Name": rot, "Authors": [{"Name": "Athena OS"}], "License": "Uso na Athena OS"},
               "X-Athena-Animado": True},
              open(os.path.join(base, "metadata.json"), "w"), ensure_ascii=False, indent=1)
# o plugin do papel animado (QML)
shutil.copytree(os.path.join(AQUI, "..", "shell", "bloqueio", "vivo"), os.path.join(SHARE, "plasma/wallpapers/org.athena.vivo"), dirs_exist_ok=True)
# (a tela de bloqueio entra no pacote da shell do Plasma pelo athena-bloqueio, na montagem e depois de cada apt)
shutil.copytree(os.path.join(AQUI, "..", "shell", "bloqueio", "tela"), os.path.join(SHARE, "athena/bloqueio/tela"), dirs_exist_ok=True)

# fontes que o Debian não traz: Albert Sans (relógio da tela de bloqueio), licença OFL
shutil.copytree(os.path.join(AQUI, "fontes", "albert-sans"), os.path.join(SHARE, "fonts/truetype/albert-sans"), dirs_exist_ok=True)

# cores
os.makedirs(os.path.join(SHARE, "color-schemes"), exist_ok=True)
for f in os.listdir(os.path.join(AQUI, "cores")):
    shutil.copy(os.path.join(AQUI, "cores", f), os.path.join(SHARE, "color-schemes", f))

# aparência global (Configurações › Aparência): claro e escuro
for pid, rot, cores, icones in (("org.athena.claro", "Athena Claro", "AthenaClaro", "Athena"), ("org.athena.escuro", "Athena Escuro", "AthenaEscuro", "AthenaEscuro")):
    base = os.path.join(SHARE, "plasma/look-and-feel", pid, "contents")
    os.makedirs(base, exist_ok=True)
    json.dump({"KPlugin": {"Id": pid, "Name": rot, "Authors": [{"Name": "Athena OS"}], "License": "GPL-2.0+"},
               "KPackageStructure": "Plasma/LookAndFeel", "X-Plasma-MainScript": "defaults"},
              open(os.path.join(SHARE, "plasma/look-and-feel", pid, "metadata.json"), "w"), ensure_ascii=False, indent=1)
    os.makedirs(os.path.join(base, "layouts"), exist_ok=True)
    shutil.copy(os.path.join(AQUI, "..", "shell", "aparencia", "layout.js"), os.path.join(base, "layouts", "org.kde.plasma.desktop-layout.js"))
    open(os.path.join(base, "defaults"), "w").write(
        f"[kdeglobals][KDE]\nwidgetStyle=Athena\n\n[kdeglobals][General]\nColorScheme={cores}\n\n[kdeglobals][Icons]\nTheme=Athena\n\n"
        "[plasmarc][Theme]\nname=athena\n\n[ksplashrc][KSplash]\nEngine=none\nTheme=None\n\n[kcminputrc][Mouse]\ncursorTheme=Breeze_Light\n\n"
        "[kwinrc][org.kde.kdecoration2]\nlibrary=org.athena.decoracao\ntheme=Athena\nButtonsOnLeft=\nButtonsOnRight=IAX\n\n"
        "[Wallpaper]\nImage=AthenaPoste\n")
import subprocess
subprocess.run([sys.executable, os.path.join(AQUI, "plasma", "gerar_plasma.py"), RAIZ], check=True)
# telas da partida: menu Athena/Windows (rEFInd) e destrancar o disco (Plymouth)
subprocess.run([sys.executable, os.path.join(AQUI, "partida", "gerar_partida.py"), RAIZ], check=True)
# widgets da área de trabalho (plasmoides em QML)
pl = os.path.join(SHARE, "plasma/plasmoids")
os.makedirs(pl, exist_ok=True)
for w in os.listdir(os.path.join(AQUI, "..", "shell", "widgets")):
    shutil.copytree(os.path.join(AQUI, "..", "shell", "widgets", w), os.path.join(pl, w), dirs_exist_ok=True)
# efeitos e scripts do KWin da Athena (janelas abrindo da doca, gestos)
for origem, destino in (("efeitos", "kwin/effects"), ("scripts", "kwin/scripts"), ("troca", "kwin/tabbox")):
    base_k = os.path.join(AQUI, "..", "shell", "kwin", origem)
    for nome in os.listdir(base_k):
        shutil.copytree(os.path.join(base_k, nome), os.path.join(SHARE, destino, nome), dirs_exist_ok=True)
# sombra dos cartões (imagem de 9 partes)
import subprocess
subprocess.run([sys.executable, os.path.join(AQUI, "sombras_widgets.py"), os.path.join(pl, "org.athena.widgets/contents/ui")], check=True)
print("tema gerado em", RAIZ)

# Mensagens, Gráfico, Relógio, Gravador, Unidades, Criptografia e Mapas: os ícones que o Renan desenhou,
# os mesmos nos dois estilos (Atual e Clássico); vão para o hicolor, que todos os temas herdam
for app in ["mensagens", "grafico", "relogio", "gravador", "unidades", "criptografia", "mapas", "camera"]:
    img = Image.open(os.path.join(AQUI, "icones-fonte/classicos", app + ".png")).convert("RGBA")
    for t in TAMANHOS:
        d = os.path.join(SHARE, "icons/hicolor", f"{t}x{t}", "apps")
        os.makedirs(d, exist_ok=True)
        img.resize((t, t), Image.LANCZOS).save(os.path.join(d, f"athena-{app}.png"))

# ── estilo Clássico (Configurações › Aparência › Ícones): os ícones clássicos que o Renan escolheu.
# O tema herda o Vidro: app sem ícone clássico continua com o ícone normal (no modo Clássico ele vai para a parte
# separada do menu de apps e só aparece na doca enquanto está aberto). A lista de nomes fica em
# /usr/share/athena/icones-classicos.txt para a doca e o menu de apps saberem quem tem ícone clássico.
CLASSICOS = {"firefox": TERCEIROS["firefox"], "tor": TERCEIROS["tor"], "videos": MAPA["videos"],
             "downloads": MAPA["downloads"], "loja": MAPA["loja"], "musica": MAPA["musica"], "fotos": MAPA["fotos"],
             "calendario": MAPA["calendario"], "calendario-vazio": MAPA["calendario-vazio"], "calculadora": MAPA["calculadora"], "terminal": MAPA["terminal"],
             "monitor": MAPA["monitor"], "configuracoes": MAPA["configuracoes"],
             "lixeira": ["user-trash", "trashcan_empty"], "lixeira-cheia": ["user-trash-full", "trashcan_full"]}
NOVOS_APPS = ["mensagens", "grafico", "relogio", "gravador", "unidades", "criptografia", "mapas", "camera"]   # os mesmos nos dois estilos
def tema_classico(nome, rotulo, herda):
    base = os.path.join(SHARE, "icons", nome)
    dirs = []
    for t in TAMANHOS:
        os.makedirs(os.path.join(base, f"{t}x{t}", "apps"), exist_ok=True)
        dirs.append((f"{t}x{t}/apps", t))
    for chave, alvo in CLASSICOS.items():
        img = Image.open(os.path.join(AQUI, "icones-fonte/classicos", chave + ".png")).convert("RGBA")
        for t in TAMANHOS:
            img.resize((t, t), Image.LANCZOS).save(os.path.join(base, f"{t}x{t}", "apps", alvo[0] + ".png"), optimize=True)
            for extra in alvo[1:]:
                l = os.path.join(base, f"{t}x{t}", "apps", extra + ".png")
                if not os.path.lexists(l): os.symlink(alvo[0] + ".png", l)
    linhas = [f"[Icon Theme]\nName={rotulo}\nComment=Ícones clássicos da Athena OS\nInherits={herda}\nDirectories=" + ",".join(d for d, _ in dirs) + "\n"]
    for d, t in dirs:
        linhas.append(f"[{d}]\nSize={t}\nContext=Applications\nType=Fixed\n")
    open(os.path.join(base, "index.theme"), "w").write("\n".join(linhas))
tema_classico("AthenaClassico", "Athena (Clássico)", "Athena,breeze,hicolor")
tema_classico("AthenaClassicoEscuro", "Athena (Clássico, escuro)", "AthenaEscuro,breeze-dark,hicolor")
nomes = sorted({n for alvo in CLASSICOS.values() for n in alvo if n != "athena-calendario-vazio"} | {"athena-" + a for a in NOVOS_APPS} | {"athena-lixeira"})
open(os.path.join(SHARE, "athena/icones-classicos.txt"), "w").write("\n".join(nomes) + "\n")
Image.open(os.path.join(AQUI, "icones-fonte/classicos/loja.png")).convert("RGBA").resize((128, 128), Image.LANCZOS) \
    .save(os.path.join(SHARE, "athena/configuracoes", "estilo-classico.png"))
