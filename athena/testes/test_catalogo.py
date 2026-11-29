"""
testes/test_catalogo.py
Testes de unidade para ferramentas/catalogo.py.
"""

from __future__ import annotations

import os
import re
import time
import types
from pathlib import Path
from typing import Any

import pytest


# ---------------------------------------------------------------------------
# Fixtures
# ---------------------------------------------------------------------------


@pytest.fixture()
def tmp_desktop(tmp_path: Path):
    """Cria um .desktop falso."""
    pasta = tmp_path / "apps"
    pasta.mkdir()
    def _criar(nome_arquivo: str, conteudo: str):
        caminho = pasta / nome_arquivo
        caminho.write_text(conteudo, encoding="utf-8")
        return str(caminho)
    return _criar


@pytest.fixture()
def mock_catalogo(tmp_path: Path, tmp_desktop):
    """Catalogo com dados mínimos."""
    fake = types.ModuleType("ferramentas.catalogo")
    # Tenta importar o módulo real
    import sys
    caminho = str(Path(__file__).resolve().parent.parent / "ferramentas")
    if caminho not in sys.path:
        sys.path.insert(0, caminho)
    import ferramentas.catalogo as cat_mod

    apps: dict[str, dict] = {}
    app_lock = cat_mod.threading.RLock()

    def _listar_janelas() -> list[dict]:
        return [
            {"id": "win1", "res_class": "firefox-esr", "res_name": "Navigator", "pid": 12345},
            {"id": "win2", "res_class": "Discord", "res_name": "discord", "pid": 12346},
            {"id": "win3", "res_class": "Tor Browser", "res_name": "Tor", "pid": 12347},
            {"id": "win4", "res_class": "crx_abcdefghijklmnopqrstu", "res_name": "ChatGPT", "pid": 12348},
        ]

    def _ativar(wid: str) -> bool:
        return True

    def _executar(cmd: list[str], opts: dict) -> int:
        return 9999

    catalogo = cat_mod.Catalogo(
        embutidos=[],
        janelas=_listar_janelas,
        ativar_janela=_ativar,
        pasta_config=str(tmp_path),
        pastas_apps=[str(tmp_path / "apps")],
        executar=_executar,
        simulado=True,
    )

    # Adiciona apps de teste
    catalogo._apps = {
        "firefox-esr.desktop": {
            "id": "firefox-esr.desktop",
            "nome": "Firefox ESR",
            "nome_generico": "Navegador",
            "descricao": "Navegador web",
            "icone_url": None,
            "icone_chave": "firefox",
            "categorias": ["Network", "WebBrowser"],
            "palavras": ["internet", "web"],
            "classe_janela": "firefox-esr",
            "origem": "sistema",
            "acoes": [],
            "terminal": False,
            "novo": False,
            "removivel": False,
            "instalado_em": None,
            "abertas": 1,
            "exec_raw": "firefox-esr %u",
            "_argv": ["firefox-esr"],
            "_classes": ["firefox-esr", "firefox"],
            "_path": None,
            "_path_dir": str(tmp_path),
            "_mime_types": ["text/html"],
            "_flatpak_id": None,
            "_x_origem": None,
        },
        "discord.desktop": {
            "id": "discord.desktop",
            "nome": "Discord",
            "nome_generico": "",
            "descricao": "",
            "icone_url": None,
            "icone_chave": "discord",
            "categorias": [],
            "palavras": ["chat", "voz"],
            "classe_janela": "Discord",
            "origem": "flatpak",
            "acoes": [],
            "terminal": False,
            "novo": False,
            "removivel": True,
            "instalado_em": None,
            "abertas": 1,
            "exec_raw": "flatpak run com.discordapp.Discord",
            "_argv": ["flatpak", "run", "com.discordapp.Discord"],
            "_classes": ["Discord"],
            "_path": None,
            "_path_dir": str(tmp_path),
            "_mime_types": [],
            "_flatpak_id": "com.discordapp.Discord",
            "_x_origem": None,
        },
        "athena:tor": {
            "id": "athena:tor",
            "nome": "Tor Browser",
            "nome_generico": "",
            "descricao": "",
            "icone_url": None,
            "icone_chave": "torbrowser",
            "categorias": [],
            "palavras": ["tor"],
            "classe_janela": "Tor Browser",
            "origem": "athena",
            "acoes": [],
            "terminal": False,
            "novo": False,
            "removivel": False,
            "instalado_em": None,
            "abertas": 1,
            "exec_raw": None,
            "_argv": ["/home/user/Aplicativos/tor-browser/Browser/start-tor-browser"],
            "_classes": ["Tor Browser"],
            "_path": None,
            "_path_dir": str(tmp_path),
            "_mime_types": [],
            "_flatpak_id": None,
            "_x_origem": None,
        },
    }
    catalogo._janelas_cache = (time.monotonic(), {
        "win1": "firefox-esr.desktop",
        "win2": "discord.desktop",
        "win3": "athena:tor",
    })
    return catalogo


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------


def _normalizar(texto: str) -> str:
    import unicodedata
    if not texto:
        return ""
    nfkd = unicodedata.normalize("NFKD", texto)
    return "".join(c for c in nfkd if not unicodedata.combining(c))


def _slug(texto: str) -> str:
    return re.sub(r"[^a-z0-9-]+", "-", texto.lower()).strip("-")


# ---------------------------------------------------------------------------
# Testes
# ---------------------------------------------------------------------------


class TestNormalizar:

    def test_remove_acentos(self):
        assert _normalizar("coração") == "coracao"

    def test_vazio(self):
        assert _normalizar("") == ""

    def test_sem_acentos(self):
        assert _normalizar("windows") == "windows"


class TestSlug:

    def test_basico(self):
        assert _slug("Firefox ESR") == "firefox-esr"

    def test_caracteres_especiais(self):
        assert _slug("A!@#B") == "a-b"

    def test_com_caminho(self):
        assert _slug("Discord Messaging") == "discord-messaging"


class TestParseIdArquivo:

    def test_id_desktop(self):
        import ferramentas.catalogo as cat_mod
        assert cat_mod._parse_id_arquivo("firefox-esr.desktop") == "firefox-esr.desktop"

    def test_id_subpastas(self):
        import ferramentas.catalogo as cat_mod
        assert cat_mod._parse_id_arquivo("com/discordapp/Discord.desktop") == "com-discordapp-Discord.desktop"


class TestUnescapeDesktop:

    def test_espaco(self):
        import ferramentas.catalogo as cat_mod
        # `\ ` não é um escape suportado na função; o caractere de espaço
        # literal não é convertido.
        assert cat_mod._unescape_desktop("firefox\\ esr") == "firefox\\ esr"

    def test_nova_linha(self):
        import ferramentas.catalogo as cat_mod
        assert cat_mod._unescape_desktop("linha1\\nlinha2") == "linha1\nlinha2"

    def test_backslash(self):
        import ferramentas.catalogo as cat_mod
        assert cat_mod._unescape_desktop("caminho\\\\arquivo") == "caminho\\arquivo"


class TestSplitListaDesktop:

    def test_lista_simples(self):
        import ferramentas.catalogo as cat_mod
        assert cat_mod._split_lista_desktop("Network;WebBrowser") == ["Network", "WebBrowser"]

    def test_com_ponto_virgula_escapado(self):
        import ferramentas.catalogo as cat_mod
        assert cat_mod._split_lista_desktop("foo;bar\\;baz") == ["foo", "bar;baz"]

    def test_vazio(self):
        import ferramentas.catalogo as cat_mod
        assert cat_mod._split_lista_desktop("") == []


class TestLerDesktop:

    def test_basico(self, tmp_desktop):
        import ferramentas.catalogo as cat_mod
        conteudo = """[Desktop Entry]
Type=Application
Name=Test App
Exec=test-app %u
Icon=test-icon
"""
        caminho = tmp_desktop("test-app.desktop", conteudo)
        info = cat_mod._ler_desktop(caminho)
        assert info is not None
        assert info["nome"] == "Test App"
        assert info["exec_raw"] == "test-app %u"
        assert info["icone"] == "test-icon"

    def test_hidden_true(self, tmp_desktop):
        import ferramentas.catalogo as cat_mod
        conteudo = """[Desktop Entry]
Type=Application
Hidden=true
Name=Hidden App
Exec=hidden-app
"""
        caminho = tmp_desktop("hidden.desktop", conteudo)
        info = cat_mod._ler_desktop(caminho)
        assert info is None

    def test_nodisplay(self, tmp_desktop):
        import ferramentas.catalogo as cat_mod
        conteudo = """[Desktop Entry]
Type=Application
NoDisplay=true
Name=NoDisplay App
Exec=nd-app
"""
        caminho = tmp_desktop("nodisplay.desktop", conteudo)
        info = cat_mod._ler_desktop(caminho)
        assert info is None

    def test_type_nao_application(self, tmp_desktop):
        import ferramentas.catalogo as cat_mod
        conteudo = """[Desktop Entry]
Type=Directory
Name=Dir App
"""
        caminho = tmp_desktop("dir.desktop", conteudo)
        info = cat_mod._ler_desktop(caminho)
        assert info is None

    def test_tryexec_nao_encontrado(self, tmp_desktop):
        import ferramentas.catalogo as cat_mod
        conteudo = """[Desktop Entry]
Type=Application
Name=Missing App
Exec=this-program-does-not-exist-xyz
TryExec=this-program-does-not-exist-xyz
"""
        caminho = tmp_desktop("missing.desktop", conteudo)
        info = cat_mod._ler_desktop(caminho)
        assert info is None

    def test_categories(self, tmp_desktop):
        import ferramentas.catalogo as cat_mod
        conteudo = """[Desktop Entry]
Type=Application
Name=Browser
Exec=firefox-esr %u
Categories=Network;WebBrowser;
"""
        caminho = tmp_desktop("firefox.desktop", conteudo)
        info = cat_mod._ler_desktop(caminho)
        assert "Network" in info["categorias"]
        assert "WebBrowser" in info["categorias"]

    def test_generic_name(self, tmp_desktop, monkeypatch):
        import ferramentas.catalogo as cat_mod
        monkeypatch.setenv("LANG", "pt_BR.UTF-8")
        monkeypatch.setenv("LANGUAGE", "")
        monkeypatch.setenv("LC_ALL", "")
        conteudo = """[Desktop Entry]
Type=Application
Name=Firefox ESR
GenericName[pt_BR]=Navegador web
Exec=firefox-esr
"""
        caminho = tmp_desktop("firefox.desktop", conteudo)
        info = cat_mod._ler_desktop(caminho)
        assert info["nome_generico"] == "Navegador web"

    def test_acoes(self, tmp_desktop):
        import ferramentas.catalogo as cat_mod
        conteudo = """[Desktop Entry]
Type=Application
Name=Firefox
Exec=firefox %u
Actions=newwin;

[Desktop Action newwin]
Name=New Window
Exec=firefox --new-window
"""
        caminho = tmp_desktop("firefox.desktop", conteudo)
        info = cat_mod._ler_desktop(caminho)
        assert len(info["acoes"]) == 1
        assert info["acoes"][0]["id"] == "newwin"
        assert info["acoes"][0]["nome"] == "New Window"


class TestParseExec:

    def test_simples(self):
        import ferramentas.catalogo as cat_mod
        assert cat_mod._parse_exec("firefox-esr %u") == ["firefox-esr", "%u"]

    def test_com_aspas(self):
        import ferramentas.catalogo as cat_mod
        assert cat_mod._parse_exec('"/usr/bin/my app" --flag') == ["/usr/bin/my app", "--flag"]

    def test_campo_codigos(self):
        import ferramentas.catalogo as cat_mod
        resultado = cat_mod._parse_exec("myapp %f %F %u %U %i %c %k")
        assert "firefox-esr" not in resultado
        assert "%f" in resultado
        assert "%i" in resultado

    def test_backslash(self):
        import ferramentas.catalogo as cat_mod
        assert cat_mod._parse_exec("app \\") == ["app"]

    def test_obsoletos_removidos(self):
        import ferramentas.catalogo as cat_mod
        app = {"icone_chave": "test", "nome": "Test", "_path": "/fake/desktop"}
        resultado = cat_mod._tratar_exec("app %d %D %n %N %v %m %f", app, [])
        assert "%d" not in resultado
        assert "%D" not in resultado


class TestTratarExec:

    def test_percentagem_f(self):
        import ferramentas.catalogo as cat_mod
        app = {"icone_chave": "firefox", "nome": "Firefox", "_path": "/fake/desktop"}
        resultado = cat_mod._tratar_exec("firefox %f", app, ["/home/user/arquivo.html"])
        assert "firefox" in resultado
        assert "/home/user/arquivo.html" in resultado

    def test_percentagem_u(self):
        import ferramentas.catalogo as cat_mod
        app = {"icone_chave": "firefox", "nome": "Firefox", "_path": "/fake/desktop"}
        resultado = cat_mod._tratar_exec("firefox %u", app, ["https://example.com"])
        assert "https://example.com" in resultado

    def test_percentagem_F(self):
        import ferramentas.catalogo as cat_mod
        app = {"icone_chave": "firefox", "nome": "Firefox", "_path": "/fake/desktop"}
        resultado = cat_mod._tratar_exec("firefox %F", app, ["a.html", "b.html"])
        assert "a.html" in resultado
        assert "b.html" in resultado

    def test_percentagem_i(self):
        import ferramentas.catalogo as cat_mod
        app = {"icone_chave": "firefox", "nome": "Firefox", "_path": "/fake/desktop"}
        resultado = cat_mod._tratar_exec("firefox --icon %i", app, [])
        assert "--icon" in resultado
        assert "firefox" in resultado

    def test_percentagem_percent(self):
        import ferramentas.catalogo as cat_mod
        app = {"icone_chave": "test", "nome": "Test", "_path": "/fake/desktop"}
        resultado = cat_mod._tratar_exec("app %%", app, [])
        assert "%" in resultado

    def test_sem_percentagens(self):
        import ferramentas.catalogo as cat_mod
        app = {"icone_chave": "test", "nome": "Test", "_path": "/fake/desktop"}
        resultado = cat_mod._tratar_exec("app --flag", app, [])
        assert "app" in resultado
        assert "--flag" in resultado


class TestBuscar:

    def test_busca_exata(self, mock_catalogo):
        resultados = mock_catalogo.buscar("Firefox ESR")
        assert any(r["id"] == "firefox-esr.desktop" for r in resultados)

    def test_busca_substring(self, mock_catalogo):
        resultados = mock_catalogo.buscar("fox")
        assert any(r["id"] == "firefox-esr.desktop" for r in resultados)

    def test_busca_generico(self, mock_catalogo):
        resultados = mock_catalogo.buscar("navegador")
        assert any(r["id"] == "firefox-esr.desktop" for r in resultados)

    def test_busca_vazia(self, mock_catalogo):
        resultados = mock_catalogo.buscar("")
        assert resultados == []

    def test_busca_inexistente(self, mock_catalogo):
        resultados = mock_catalogo.buscar("nenhumappdesses")
        assert resultados == []

    def test_busca_tor(self, mock_catalogo):
        resultados = mock_catalogo.buscar("tor")
        assert any(r["id"] == "athena:tor" for r in resultados)

    def test_busca_linux_distro(self, mock_catalogo):
        """Não deve retornar 'linux' ao buscar 'lin'."""
        resultados = mock_catalogo.buscar("lin")
        for r in resultados:
            assert r["nome"].lower() != "linux"


class TestAppDaJanela:

    def test_tor_browser(self, mock_catalogo):
        janela = {"id": "w1", "res_class": "tor browser", "res_name": "Tor", "pid": 1}
        app_id = mock_catalogo.app_da_janela(janela)
        assert app_id == "athena:tor"

    def test_firefox_por_class(self, mock_catalogo):
        janela = {"id": "w1", "res_class": "firefox-esr", "res_name": "Navigator", "pid": 1}
        app_id = mock_catalogo.app_da_janela(janela)
        assert app_id == "firefox-esr.desktop"

    def test_discord_por_class(self, mock_catalogo):
        janela = {"id": "w1", "res_class": "Discord", "res_name": "discord", "pid": 1}
        app_id = mock_catalogo.app_da_janela(janela)
        assert app_id == "discord.desktop"

    def test_chrome_pwa_por_app_id(self, mock_catalogo):
        janela = {"id": "win4", "res_class": "crx_firefox", "res_name": "Firefox", "pid": 1}
        app_id = mock_catalogo.app_da_janela(janela)
        assert app_id == "firefox-esr.desktop"


class TestCatalogoPropriedades:

    def test_versao(self, mock_catalogo):
        v = mock_catalogo.versao
        assert isinstance(v, int)

    def test_apps_lista(self, mock_catalogo):
        apps = mock_catalogo.apps
        assert "firefox-esr.desktop" in apps
        assert "discord.desktop" in apps
        assert "athena:tor" in apps

    def test_fixados_inicial(self, mock_catalogo):
        fixados = mock_catalogo.fixados
        assert isinstance(fixados["barra"], list)
        assert isinstance(fixados["menu"], list)

    def test_recentes_inicial(self, mock_catalogo):
        recentes = mock_catalogo.recentes
        assert isinstance(recentes, list)


class TestFixados:

    def test_fixar_barra(self, mock_catalogo):
        mock_catalogo.fixar("barra", "discord.desktop")
        assert "discord.desktop" in mock_catalogo.fixados["barra"]

    def test_desafixar_barra(self, mock_catalogo):
        mock_catalogo.fixar("barra", "discord.desktop")
        mock_catalogo.desafixar("barra", "discord.desktop")
        assert "discord.desktop" not in mock_catalogo.fixados["barra"]

    def test_ordem_barra(self, mock_catalogo):
        ids = ["discord.desktop", "firefox-esr.desktop", "athena:tor"]
        mock_catalogo._fixados_barra = list(ids)
        mock_catalogo.ordenar("barra", list(reversed(ids)))
        assert mock_catalogo.fixados["barra"] == list(reversed(ids))


class TestRecomendados:

    def test_sem_frequencia(self, mock_catalogo):
        recs = mock_catalogo.recomendados(4)
        assert isinstance(recs, list)

    def test_frequencia_influencia(self, mock_catalogo):
        # Adiciona frequência alta para discord
        mock_catalogo._frequencia["discord.desktop"] = 1000
        recs = mock_catalogo.recomendados(1)
        assert "discord.desktop" in recs


class TestIconeReserva:

    def test_svg_firefox(self):
        import ferramentas.catalogo as cat_mod
        svg = cat_mod._icone_reserva("firefox-esr.desktop", "Firefox ESR")
        assert "<svg" in svg
        assert "FE" in svg  # Primeiras letras

    def test_svg_nome_curto(self):
        import ferramentas.catalogo as cat_mod
        svg = cat_mod._icone_reserva("a.desktop", "XY")
        assert "<svg" in svg

    def test_svg_vazio(self):
        import ferramentas.catalogo as cat_mod
        svg = cat_mod._icone_reserva("x.desktop", "")
        assert "<svg" in svg


class TestAssinaturas:

    def test_assinar_cancelar(self, mock_catalogo):
        import queue
        q = mock_catalogo.assinar()
        assert isinstance(q, queue.Queue)
        mock_catalogo.cancelar(q)

    def test_publicar_evento(self, mock_catalogo):
        import queue
        q = mock_catalogo.assinar()
        mock_catalogo._notificar({"tipo": "teste", "ok": True})
        ev = q.get(timeout=1)
        assert ev["tipo"] == "teste"
        mock_catalogo.cancelar(q)


class TestSimularInstalar:

    def test_simular(self, mock_catalogo):
        mock_catalogo.simular_instalar("SuperApp v2")
        app_id = _slug("SuperApp v2") + ".desktop"
        assert app_id in mock_catalogo.apps
        assert mock_catalogo.apps[app_id]["nome"] == "SuperApp v2"


class TestInstaladorDetectar:

    def test_appimage(self, tmp_path: Path, monkeypatch):
        from ferramentas.instalador_apps import InstaladorApps
        monkeypatch.setenv("HOME", str(tmp_path))
        appimage = tmp_path / "myapp"          # sem extensão: tem de reconhecer pela assinatura
        # ELF com a marca de AppImage tipo 2 ("AI\x02" no byte 8)
        appimage.write_bytes(b"\x7fELF\x02\x01\x01\x00AI\x02" + b"\x00" * 200)
        inst = InstaladorApps(catalogo=None)
        info = inst.detectar(str(appimage))
        assert info["tipo"] == "appimage"

    def test_deb(self, tmp_path: Path, monkeypatch):
        from ferramentas.instalador_apps import InstaladorApps
        monkeypatch.setenv("HOME", str(tmp_path))
        deb = tmp_path / "pkg.bin"             # extensão errada: tem de reconhecer pela assinatura
        deb.write_bytes(b"!<arch>\ndebian-binary" + b"\x00" * 100)
        inst = InstaladorApps(catalogo=None)
        info = inst.detectar(str(deb))
        assert info["tipo"] == "deb"

    def test_tar_gz_extensao(self, tmp_path: Path, monkeypatch):
        from ferramentas.instalador_apps import InstaladorApps
        monkeypatch.setenv("HOME", str(tmp_path))
        tar = tmp_path / "pkg.tar.gz"
        tar.write_bytes(b"\x1f\x8b" + b"\x00" * 100)
        inst = InstaladorApps(catalogo=None)
        info = inst.detectar(str(tar))
        assert info["tipo"] == "tar.gz"

    def test_arquivo_invalido(self, tmp_path: Path):
        from ferramentas.instalador_apps import InstaladorApps
        txt = tmp_path / "readme.txt"
        txt.write_text("hello")
        inst = InstaladorApps(catalogo=None)
        info = inst.detectar(str(txt))
        assert info["tipo"] is None

    def test_fora_pasta_pessoal(self, tmp_path: Path):
        from ferramentas.instalador_apps import InstaladorApps
        fake = "/tmp/appimage.AppImage"
        Path(fake).write_bytes(b"\x7fELF" + b"\x00" * 100)
        inst = InstaladorApps(catalogo=None)
        info = inst.detectar(fake)
        assert info["tipo"] is None
        os.remove(fake)


class TestLojaRegex:

    @pytest.fixture(autouse=True)
    def _skip_if_no_flask(self):
        pytest.importorskip("flask")
        yield

    def test_flatpak_id_valido(self):
        import ferramentas.apps_rotas as ar
        assert bool(ar._RE_FLATPAK_ID.match("com.discordapp.Discord"))

    def test_flatpak_id_invalido(self):
        import ferramentas.apps_rotas as ar
        assert not bool(ar._RE_FLATPAK_ID.match("invalid"))

    def test_deb_pkg_valido(self):
        import ferramentas.apps_rotas as ar
        assert bool(ar._RE_DEB_PKG.match("firefox-esr"))

    def test_deb_pkg_invalido(self):
        import ferramentas.apps_rotas as ar
        assert not bool(ar._RE_DEB_PKG.match("-pacote"))      # começar com "-" seria opção do apt
        assert not bool(ar._RE_DEB_PKG.match("Pacote"))
        assert not bool(ar._RE_DEB_PKG.match("pkg=1.0"))

    def test_app_id_embutido(self):
        import ferramentas.apps_rotas as ar
        assert bool(ar._RE_APP_ID.match("athena:tor"))

    def test_app_id_desktop(self):
        import ferramentas.apps_rotas as ar
        assert bool(ar._RE_APP_ID.match("firefox-esr.desktop"))


class TestAppsPadraoTipo:

    def test_mime_html(self, mock_catalogo):
        from ferramentas.apps_padrao import AppsPadrao
        ap = AppsPadrao(mock_catalogo)
        assert ap.tipo_de("pagina.html") == "text/html"

    def test_mime_pdf(self, mock_catalogo):
        from ferramentas.apps_padrao import AppsPadrao
        ap = AppsPadrao(mock_catalogo)
        assert ap.tipo_de("doc.pdf") == "application/pdf"

    def test_mime_png(self, mock_catalogo):
        from ferramentas.apps_padrao import AppsPadrao
        ap = AppsPadrao(mock_catalogo)
        assert ap.tipo_de("foto.png") == "image/png"

    def test_mime_mp4(self, mock_catalogo):
        from ferramentas.apps_padrao import AppsPadrao
        ap = AppsPadrao(mock_catalogo)
        assert ap.tipo_de("video.mp4") == "video/mp4"

    def test_mime_mkv(self, mock_catalogo):
        from ferramentas.apps_padrao import AppsPadrao
        ap = AppsPadrao(mock_catalogo)
        assert ap.tipo_de("filme.mkv") == "video/x-matroska"

    def test_mime_zip(self, mock_catalogo):
        from ferramentas.apps_padrao import AppsPadrao
        ap = AppsPadrao(mock_catalogo)
        assert ap.tipo_de("backup.zip") == "application/zip"

    def test_mime_markdown(self, mock_catalogo):
        from ferramentas.apps_padrao import AppsPadrao
        ap = AppsPadrao(mock_catalogo)
        assert ap.tipo_de("README.md") == "text/markdown"


def test_catalogo_sobe_sem_poder_criar_pastas_do_sistema(tmp_path, monkeypatch):
    """No sistema de verdade o usuário não é administrador e nem sempre há Flatpak/Snap: criar /var/lib/snapd/...
    dava PermissionError e derrubava o catálogo inteiro (menu e barra sem nenhum app)."""
    import sys
    sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "ferramentas"))
    import catalogo as cat
    monkeypatch.setenv("HOME", str(tmp_path))
    criar = os.makedirs

    def makedirs_de_usuario(p, *a, **k):
        if not str(p).startswith(str(tmp_path)):
            raise PermissionError(13, "Permission denied", str(p))
        return criar(p, *a, **k)

    monkeypatch.setattr(cat.os, "makedirs", makedirs_de_usuario)
    pastas = [str(tmp_path / ".local/share/applications"), "/var/lib/snapd/desktop/applications", "/nao/existe/applications"]
    emb = [{"id": f"athena:{k}", "nome": k, "icone_chave": k, "argv": None, "classes": []} for k in ("navegador", "arquivos", "terminal", "notas")]
    c = cat.Catalogo(embutidos=emb, janelas=lambda: [], ativar_janela=lambda w: True,
                     pasta_config=str(tmp_path / "cfg"), pastas_apps=pastas, pastas_icones=[], simulado=False)
    assert "athena:navegador" in c.apps
    assert c.fixados["barra"] == ["athena:navegador", "athena:arquivos", "athena:terminal"]
    assert "athena:notas" in c.fixados["menu"]
