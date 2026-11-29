"""Rotas do shell novo: preferências válidas, inválidas recusadas, eventos e o "Sobre este sistema"."""
import json
import os
import sys
import threading

import pytest

sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "ferramentas"))


@pytest.fixture
def cli(tmp_path, monkeypatch):
    monkeypatch.setenv("ATHENA_OS_DIR", str(tmp_path))
    import shell_rotas
    from flask import Flask
    app = Flask(__name__)
    app.register_blueprint(shell_rotas.criar_blueprint(None, lambda: "v54"))
    return app.test_client(), shell_rotas, tmp_path


def test_prefs_padrao_e_mudanca(cli):
    c, sr, pasta = cli
    d = c.get("/api/os/shell/prefs").get_json()
    assert d["estilo"] == "athena" and d["tema"] == "claro" and d["ok"]
    r = c.post("/api/os/shell/prefs", json={"tema": "escuro", "estilo": "mac", "rotulos": True}).get_json()
    assert r["ok"] and r["tema"] == "escuro" and r["estilo"] == "mac" and r["rotulos"] is True
    assert json.load(open(pasta / "shell.json"))["tema"] == "escuro"
    assert oct(os.stat(pasta / "shell.json").st_mode & 0o777) == "0o600"


def test_prefs_invalidas_sao_recusadas(cli):
    c, sr, _ = cli
    r = c.post("/api/os/shell/prefs", json={"tema": "roxo", "rotulos": "sim", "hack": 1, "estilo": "windows"}).get_json()
    assert not r["ok"] and r["tema"] == "claro" and r["rotulos"] is False and "hack" not in r
    assert r["estilo"] == "athena"   # "windows" é o nome antigo do estilo Athena
    assert c.post("/api/os/shell/prefs", data="x", content_type="application/json").status_code == 400


def test_material_do_vidro(cli):
    c, sr, _ = cli
    assert c.get("/api/os/shell/prefs").get_json()["material"] == "liquido"
    for m in ("fosco", "cristal", "liquido"):
        r = c.post("/api/os/shell/prefs", json={"material": m}).get_json()
        assert r["ok"] and r["material"] == m
    r = c.post("/api/os/shell/prefs", json={"material": "plastico"}).get_json()
    assert not r["ok"] and r["material"] == "liquido"


def test_arquivo_estragado_volta_ao_padrao(cli):
    c, sr, pasta = cli
    (pasta / "shell.json").write_text('{"tema": 7, "estilo": "mac"')
    assert c.get("/api/os/shell/prefs").get_json()["tema"] == "claro"


def test_eventos_prefs_e_comando(cli):
    c, sr, _ = cli
    q = sr.difusor.assinar()
    try:
        c.post("/api/os/shell/prefs", json={"tamanho": "g"})
        assert '"tamanho": "g"' in q.get(timeout=1) and q.get_nowait  # evento prefs
        assert c.post("/api/os/shell/comando", json={"comando": "central"}).get_json()["ok"]
        assert "event: comando" in q.get(timeout=1)
        assert c.post("/api/os/shell/comando", json={"comando": "rm -rf"}).status_code == 400
    finally:
        sr.difusor.sair(q)


def test_sistema_tem_os_campos(cli):
    c, sr, _ = cli
    d = c.get("/api/os/shell/sistema").get_json()
    assert d["ok"] and d["nome"] == "Athena System" and d["versao"] == "v54"
    for k in ("kernel", "cpu", "ram_total", "disco_total", "usuario"):
        assert d.get(k), k


def test_status_acao_e_athena(tmp_path, monkeypatch):
    monkeypatch.setenv("ATHENA_OS_DIR", str(tmp_path))
    import importlib
    import shell_rotas as sr
    importlib.reload(sr)
    from flask import Flask
    app = Flask(__name__)
    feito = []
    app.register_blueprint(sr.criar_blueprint(None, lambda: "", {"volume": lambda: {"nivel": 40, "mudo": False}, "notificacoes": lambda: {"nao_perturbe": True, "total": 2}},
                                              lambda n, v: feito.append((n, v)) or {"ok": True}))
    c = app.test_client()
    d = c.get("/api/os/shell/status").get_json()
    assert d["ok"] and d["volume"]["nivel"] == 40 and d["nao_perturbe"] is True and d["notificacoes"] == 2 and "athena" in d
    assert c.post("/api/os/shell/acao", json={"acao": "volume", "valor": 30}).get_json()["ok"]
    assert feito == [("volume", 30)]
    assert c.post("/api/os/shell/acao", json={"acao": "rm -rf"}).status_code == 400
    c.post("/api/os/shell/athena", json={"modo": "evil", "acento": "#FF0000", "falando": True})
    d = c.get("/api/os/shell/status").get_json()
    assert d["athena"]["modo"] == "evil" and d["athena"]["falando"] is True and d["acento"] == "#ff0000"
    c.post("/api/os/shell/athena", json={"modo": "outro", "acento": "vermelho"})
    assert c.get("/api/os/shell/status").get_json()["athena"]["modo"] == "evil"
    assert c.get("/api/os/shell/host").get_json()["ativo"] is False
    assert c.post("/api/os/shell/comando", json={"comando": "jarvis"}).get_json()["ok"]


def test_painel(tmp_path, monkeypatch):
    monkeypatch.setenv("ATHENA_OS_DIR", str(tmp_path))
    import importlib
    import shell_rotas as sr
    importlib.reload(sr)
    from flask import Flask
    pedidos = []
    app = Flask(__name__)
    app.register_blueprint(sr.criar_blueprint(None, lambda: "", {}, None, None, lambda e, x, y, w, h: pedidos.append((e, x, y, w, h)) or {"ok": True, "estado": e}))
    c = app.test_client()
    assert c.post("/api/os/shell/painel", json={"estado": "compacto", "x": 463, "y": 40, "largura": 440, "altura": 640}).get_json()["ok"]
    assert pedidos == [("compacto", 463, 40, 440, 640)]
    import sys
    sys.path.insert(0, "ferramentas")
    import athena_os
    monkeypatch.setattr(athena_os.sistema, "_simula", lambda: True)
    assert athena_os.painel_janela("voando")["ok"] is False
    assert athena_os.painel_janela("compacto", 0, 0, 50, 50)["ok"] is False
    assert athena_os.painel_janela("grande", 10, 10, 1200, 760)["ok"] is True
    assert athena_os.camada(True).get("painel") == "grande"      # no modo painel a "camada" antiga não mexe na janela
    athena_os.painel_janela("tela", 0, 0, 1366, 768)
    assert "painel" not in athena_os.camada(False)


def test_musica_estado_comandos_e_central(tmp_path, monkeypatch):
    monkeypatch.setenv("ATHENA_OS_DIR", str(tmp_path))
    import importlib
    import shell_rotas as sr
    importlib.reload(sr)
    from flask import Flask
    feito = []
    app = Flask(__name__)
    app.register_blueprint(sr.criar_blueprint(None, lambda: "", {"midia": lambda: {"tem": False}}, lambda n, v: feito.append(n) or {"ok": True}))
    c = app.test_client()
    assert c.get("/api/os/shell/musica").get_json()["ativo"] is False
    q = sr.difusor.assinar()
    try:
        c.post("/api/os/shell/musica", json={"ativo": True, "fonte": "youtube", "titulo": "Música\u0000 boa", "artista": "Banda", "tocando": True,
                                             "pos": 12, "dur": 200, "capa": "https://i.ytimg.com/vi/dQw4w9WgXcQ/mqdefault.jpg",
                                             "fila": [{"i": 1, "titulo": "Outra", "capa": "https://ataque.exemplo/x.jpg"}] * 20})
        ev = q.get(timeout=1)
        assert ev.startswith("event: musica") and "Música  boa" in ev
        m = c.get("/api/os/shell/musica").get_json()
        assert m["ativo"] and m["dur"] == 200 and len(m["fila"]) == 8 and m["fila"][0]["capa"] == ""   # capa de endereço estranho cai fora
        # a central mostra a música da Athena e os botões dela vão para a Athena (não para o playerctl)
        st = c.get("/api/os/shell/status").get_json()
        assert st["midia"]["athena"] and st["midia"]["titulo"] == "Música  boa" and "YouTube" in st["midia"]["artista"]
        while not q.empty():
            q.get_nowait()
        assert c.post("/api/os/shell/acao", json={"acao": "midia_proxima"}).get_json()["ok"] and feito == []
        assert '"acao": "proxima"' in q.get(timeout=1)
        assert c.post("/api/os/shell/musica/comando", json={"acao": "buscar", "valor": "999999"}).get_json()["ok"]
        assert '"valor": 86400' in q.get(timeout=1)
        assert c.post("/api/os/shell/musica/comando", json={"acao": "rm -rf"}).status_code == 400
        # parou: volta o que o sistema tocar (playerctl)
        c.post("/api/os/shell/musica", json={"ativo": False})
        assert c.get("/api/os/shell/status").get_json()["midia"] == {"tem": False}
        c.post("/api/os/shell/acao", json={"acao": "midia_alternar"})
        assert feito == ["midia_alternar"]
    finally:
        sr.difusor.sair(q)


def test_papel_de_parede(tmp_path, monkeypatch):
    monkeypatch.setenv("ATHENA_OS_DIR", str(tmp_path))
    import base64
    import importlib
    import io
    import shell_rotas as sr
    importlib.reload(sr)
    from flask import Flask
    from PIL import Image
    bloqueado = {"sim": True}
    app = Flask(__name__)
    app.register_blueprint(sr.criar_blueprint(lambda: ("travado", 423) if bloqueado["sim"] else None))
    c = app.test_client()
    bloqueado["sim"] = False
    d = c.get("/api/os/shell/prefs").get_json()
    assert d["papel"] == "liquido" and d["papel_urls"]["claro"]["g"].endswith("fundo-liquido-claro.svg")
    # um do sistema: 4K, Full HD e prévia, por tema
    d = c.post("/api/os/shell/prefs", json={"papel": "aurora"}).get_json()
    assert d["ok"] and d["papel_urls"]["escuro"] == {"g": "/static/shell/papeis/aurora-escuro.jpg", "m": "/static/shell/papeis/aurora-escuro-fhd.jpg",
                                                     "mini": "/static/shell/papeis/aurora-escuro-mini.jpg"}
    assert not c.post("/api/os/shell/prefs", json={"papel": "../../etc/passwd"}).get_json()["ok"]
    assert not c.post("/api/os/shell/prefs", json={"papel": "meu"}).get_json()["ok"]          # sem imagem ainda
    # a imagem do Senhor: com EXIF (GPS) e de lado → sai sem metadados, de pé, no máximo 3840 px
    im = Image.new("RGB", (5000, 2500), (20, 120, 200))
    ex = Image.Exif(); ex[0x0112] = 6; ex[0x8825] = {2: (1.0, 2.0, 3.0)}
    b = io.BytesIO(); im.save(b, "JPEG", exif=ex.tobytes()); url = "data:image/jpeg;base64," + base64.b64encode(b.getvalue()).decode()
    d = c.post("/api/os/shell/papel", json={"imagem": url}).get_json()
    assert d["ok"] and d["papel"] == "meu" and d["papel_urls"]["claro"]["g"].startswith("/api/os/shell/papel/meu.jpg?v=")
    salvo = Image.open(tmp_path / "papel" / "meu.jpg")
    assert max(salvo.size) == 3840 and salvo.height > salvo.width and not salvo.getexif()
    assert oct(os.stat(tmp_path / "papel" / "meu.jpg").st_mode & 0o777) == "0o600"
    assert Image.open(tmp_path / "papel" / "meu-mini.jpg").size == (512, 288)
    # a imagem carrega mesmo com a tela bloqueada (a área de trabalho fica atrás do bloqueio); o resto não
    bloqueado["sim"] = True
    r = c.get(d["papel_urls"]["claro"]["g"])
    assert r.status_code == 200 and r.mimetype == "image/jpeg"
    assert c.get("/api/os/shell/prefs").status_code == 423
    assert c.get("/api/os/shell/papel/../shell.json").status_code == 404
    bloqueado["sim"] = False
    # lixo é recusado
    for ruim in ("oi", "data:image/png;base64,AAAA", "data:text/html;base64,PGgxPm9pPC9oMT4=",
                 "data:image/png;base64," + base64.b64encode(b"<svg onload=alert(1)>").decode()):
        assert c.post("/api/os/shell/papel", json={"imagem": ruim}).status_code == 400
    # remover volta para o Líquido
    d = c.post("/api/os/shell/papel", json={"remover": True}).get_json()
    assert d["papel"] == "liquido" and not (tmp_path / "papel" / "meu.jpg").exists() and "meu_mini" not in d["papel_urls"]


def test_variante_vem_da_montagem(cli, monkeypatch, tmp_path):
    c, sr, _ = cli
    assert c.get("/api/os/shell/prefs").get_json()["variante"] in ("os", "system")
    arq = tmp_path / "athena-variante"
    arq.write_text("system\n")
    real = open

    def abre(caminho, *a, **k):
        return real(arq if caminho == "/etc/athena-variante" else caminho, *a, **k)

    monkeypatch.setattr("builtins.open", abre)
    assert sr.variante() == "system"
    assert c.get("/api/os/shell/prefs").get_json()["variante"] == "system"
