"""Testes da revisão (Claude) para a peça 02: os pedidos do Senhor, ponta a ponta."""

from __future__ import annotations

import io
import os
import subprocess
import sys
import tarfile
import time
from pathlib import Path

import pytest

RAIZ = Path(__file__).resolve().parent.parent


def _desktop(pasta: Path, nome: str, conteudo: str) -> Path:
    pasta.mkdir(parents=True, exist_ok=True)
    p = pasta / nome
    p.write_text("[Desktop Entry]\nType=Application\n" + conteudo, encoding="utf-8")
    return p


@pytest.fixture
def ambiente(tmp_path, monkeypatch):
    casa = tmp_path / "casa"
    (casa / "Downloads").mkdir(parents=True)
    monkeypatch.setenv("HOME", str(casa))
    monkeypatch.setenv("XDG_DATA_HOME", str(casa / ".local/share"))
    monkeypatch.setenv("XDG_CONFIG_HOME", str(casa / ".config"))
    monkeypatch.setenv("XDG_CURRENT_DESKTOP", "Athena")
    monkeypatch.delenv("ATHENA_SISTEMA_SIMULA", raising=False)
    sistema = tmp_path / "usr/share/applications"
    bin_ = tmp_path / "bin"
    bin_.mkdir()
    for prog in ("firefox-esr", "thunar", "gedit", "monitor"):
        (bin_ / prog).write_text("#!/bin/sh\n"); (bin_ / prog).chmod(0o755)
    monkeypatch.setenv("PATH", f"{bin_}:{os.environ['PATH']}")
    _desktop(sistema, "firefox-esr.desktop", "Name=Firefox ESR\nGenericName[pt_BR]=Navegador web\nExec=firefox-esr %u\n"
             "Icon=firefox-esr\nActions=new-window;\n\n[Desktop Action new-window]\nName=Nova janela\nExec=firefox-esr --new-window %u\n")
    _desktop(sistema, "org.gnome.gedit.desktop", "Name=Editor de texto\nExec=gedit %F\nStartupWMClass=Gedit\n")
    _desktop(sistema, "monitor.desktop", "Name=Monitor do sistema\nExec=monitor\n")
    _desktop(sistema, "escondido.desktop", "Name=Escondido\nExec=gedit\nNoDisplay=true\n")
    return casa, sistema


def _novo_catalogo(casa: Path, sistema: Path, janelas: list[dict], executados: list, ativadas: list):
    from ferramentas.catalogo import Catalogo
    embutidos = [
        {"id": "athena:navegador", "nome": "Navegador", "icone_chave": "navegador", "argv": ["firefox-esr"], "classes": ["firefox-esr", "firefox"]},
        {"id": "athena:arquivos", "nome": "Arquivos", "icone_chave": "arquivos", "argv": ["thunar"], "classes": ["thunar"]},
        {"id": "athena:tor", "nome": "Tor Browser", "icone_chave": "tor", "argv": None, "classes": ["tor browser"]},
    ]
    return Catalogo(embutidos=embutidos, janelas=lambda: list(janelas),
                    ativar_janela=lambda i: ativadas.append(i) or True,
                    pasta_config=str(casa / ".config/athena-os"),
                    pastas_apps=[str(casa / ".local/share/applications"), str(sistema)],
                    executar=lambda argv, opc: executados.append(argv) or 4242, simulado=False)


def _jan(wid, res_name, res_class, minimizada=False, emp=1):
    return {"id": wid, "classe": f"{res_name}.{res_class}", "res_name": res_name, "res_class": res_class,
            "titulo": "", "pid": 0, "minimizada": minimizada, "ativa": False, "empilhamento": emp}


def test_sem_duplicata_e_ocultos(ambiente):
    casa, sistema = ambiente
    c = _novo_catalogo(casa, sistema, [], [], [])
    c.iniciar()
    try:
        apps = c.apps
        nomes = sorted(a["nome"] for a in apps.values())
        assert "Escondido" not in nomes
        assert sum(1 for n in nomes if "Firefox" in n or n == "Navegador") == 1, nomes   # embutido absorve o .desktop
    finally:
        c.parar()


def test_tor_nunca_vira_firefox_nem_editor(ambiente):
    casa, sistema = ambiente
    c = _novo_catalogo(casa, sistema, [], [], [])
    tor = _jan("0x1", "Navigator", "Tor Browser")
    ff = _jan("0x2", "Navigator", "firefox-esr")
    assert c.app_da_janela(tor) == "athena:tor"
    assert c.app_da_janela(ff) == "athena:navegador"
    assert c.app_da_janela(_jan("0x3", "gedit", "Gedit")) == "org.gnome.gedit.desktop"


def test_instancia_unica_e_clique_duplo(ambiente):
    casa, sistema = ambiente
    janelas, executados, ativadas = [], [], []
    c = _novo_catalogo(casa, sistema, janelas, executados, ativadas)
    r1 = c.abrir("athena:arquivos")
    assert r1["feito"] == "abriu" and len(executados) == 1
    assert c.abrir("athena:arquivos")["feito"] == "aguardando" and len(executados) == 1    # clique duplo
    janelas.append(_jan("0xa", "thunar", "Thunar", minimizada=True, emp=1))
    janelas.append(_jan("0xb", "thunar", "Thunar", minimizada=False, emp=2))
    r3 = c.abrir("athena:arquivos")                       # janela já apareceu: foca a mais à frente, não minimizada
    assert r3["feito"] == "focou" and ativadas[-1] == "0xb" and len(executados) == 1
    r4 = c.abrir("athena:arquivos", nova_janela=True)
    assert r4["feito"] == "abriu" and len(executados) == 2


def test_nova_janela_usa_acao_do_app(ambiente):
    casa, sistema = ambiente
    executados = []
    c = _novo_catalogo(casa, sistema, [], executados, [])
    c.abrir("athena:navegador", nova_janela=True)
    assert "--new-window" in executados[-1], executados[-1]


def test_fixados_sobrevivem_a_reinicio(ambiente):
    casa, sistema = ambiente
    c = _novo_catalogo(casa, sistema, [], [], [])
    c.fixar("barra", "org.gnome.gedit.desktop")
    ordem = list(reversed(c.fixados["barra"]))
    c.ordenar("barra", ordem)
    c2 = _novo_catalogo(casa, sistema, [], [], [])
    assert c2.fixados["barra"] == ordem


def _tor_falso_tar_xz(destino: Path) -> Path:
    """Estrutura igual à do Tor Browser oficial, em .tar.xz."""
    buf = io.BytesIO()
    with tarfile.open(fileobj=buf, mode="w:xz") as tf:
        def add(nome, dados=b"", modo=0o644):
            ti = tarfile.TarInfo(nome); ti.size = len(dados); ti.mode = modo
            tf.addfile(ti, io.BytesIO(dados))
        add("tor-browser/start-tor-browser.desktop", b"[Desktop Entry]\nName=Tor Browser\nExec=sh -c ./Browser/start-tor-browser\n")
        add("tor-browser/Browser/start-tor-browser", b"#!/bin/sh\necho tor\n", 0o755)
        add("tor-browser/Browser/browser/chrome/icons/default/default48.png", b"\x89PNG" + b"0" * 40)
        add("tor-browser/Browser/browser/chrome/icons/default/default128.png", b"\x89PNG" + b"0" * 400)
    p = destino / "tor-browser-linux-x86_64-14.0.tar.xz"
    p.write_bytes(buf.getvalue())
    return p


def test_tor_baixado_instala_e_aparece_sozinho(ambiente):
    casa, sistema = ambiente
    from ferramentas.instalador_apps import InstaladorApps
    c = _novo_catalogo(casa, sistema, [], [], [])
    c.iniciar()
    try:
        arq = _tor_falso_tar_xz(casa / "Downloads")
        inst = InstaladorApps(c, pasta_apps=str(casa / "Aplicativos"))
        assert inst.detectar(str(arq))["tipo"] == "tar.xz"              # pela assinatura do xz
        assert any("tor-browser" in (a.get("nome_sugerido") or "") for a in inst.arquivos_instalaveis())
        job = inst.instalar(str(arq))
        fim = time.time() + 10
        while time.time() < fim and inst.job(job)["estado"] in ("fila", "rodando"):
            time.sleep(0.05)
        assert inst.job(job)["estado"] == "ok", inst.job(job)
        desk = casa / ".local/share/applications/athena-torbrowser.desktop"
        assert desk.is_file()
        txt = desk.read_text()
        assert "StartupWMClass=Tor Browser" in txt and "default128.png" in txt and "--detach" in txt
        # a vigia percebe sozinha e o app entra no catálogo como "baixado"
        fim = time.time() + 3
        while time.time() < fim and "athena-torbrowser.desktop" not in c.apps:
            time.sleep(0.05)
        assert c.apps["athena-torbrowser.desktop"]["origem"] == "baixado"
        # e a janela do Tor passa a ser desse app (o baixado vale mais que o embutido)
        assert c.app_da_janela(_jan("0x9", "Navigator", "Tor Browser")) == "athena-torbrowser.desktop"
        # o arquivo já instalado sai da lista de "baixados para instalar", mesmo depois de reiniciar
        assert not any("tor-browser" in (a.get("nome_sugerido") or "") for a in inst.arquivos_instalaveis())
        inst2 = InstaladorApps(c, pasta_apps=str(casa / "Aplicativos"))
        assert not any("tor-browser" in (a.get("nome_sugerido") or "") for a in inst2.arquivos_instalaveis())
        # baixou de novo (outro arquivo com o mesmo nome): volta para a lista
        arq.write_bytes(arq.read_bytes() + b"\0" * 16)
        assert any("tor-browser" in (a.get("nome_sugerido") or "") for a in inst2.arquivos_instalaveis())
    finally:
        c.parar()


def test_rota_instalar_so_aceita_arquivo_da_pasta_pessoal(ambiente, tmp_path):
    casa, sistema = ambiente
    from flask import Flask
    from ferramentas import apps_rotas
    from ferramentas.instalador_apps import InstaladorApps
    c = _novo_catalogo(casa, sistema, [], [], [])
    inst = InstaladorApps(c, pasta_apps=str(casa / "Aplicativos"))
    pedidos = []
    inst.instalar = lambda caminho: pedidos.append(caminho) or "job1"
    app = Flask(__name__)
    app.register_blueprint(apps_rotas.criar_blueprint(c, inst, None, None, lambda: None, lambda aid: {"ok": True}))
    cli = app.test_client()
    fora = tmp_path / "fora.deb"; fora.write_bytes(b"!<arch>\n")
    (casa / "Downloads/atalho.deb").symlink_to(fora)          # atalho dentro de Downloads apontando para fora
    for caminho in ("/etc/passwd", str(fora), str(casa / "Downloads/../../fora.deb"), str(casa / "Downloads/atalho.deb"),
                    str(casa / "Downloads/nao-existe.deb"), "rel\0ativo"):
        r = cli.post("/api/os/apps/instalar", json={"caminho": caminho})
        assert r.get_json()["ok"] is False, caminho
    dentro = casa / "Downloads/bom.deb"; dentro.write_bytes(b"!<arch>\n")
    r = cli.post("/api/os/apps/instalar", json={"caminho": str(dentro)})
    assert r.get_json() == {"ok": True, "job": "job1"} and pedidos == [str(dentro)]
    # rotas no lugar certo (sem prefixo somado) e sem campos internos nas respostas
    regras = {r.rule for r in app.url_map.iter_rules()}
    assert {"/api/os/apps/instalaveis", "/api/os/loja/tarefas", "/api/os/apps/padrao"} <= regras and not any(r.startswith("/api/os/apps/api/") for r in regras), regras


def test_tar_malicioso_nao_escapa(ambiente):
    casa, sistema = ambiente
    from ferramentas.instalador_apps import InstaladorApps
    buf = io.BytesIO()
    with tarfile.open(fileobj=buf, mode="w:gz") as tf:
        for nome in ("app/../../../fora.txt", "/etc/athena-fora.txt"):
            ti = tarfile.TarInfo(nome); dados = b"x"; ti.size = 1
            tf.addfile(ti, io.BytesIO(dados))
        ln = tarfile.TarInfo("app/link"); ln.type = tarfile.SYMTYPE; ln.linkname = "/etc/passwd"
        tf.addfile(ln)
    arq = casa / "Downloads/mau.tar.gz"
    arq.write_bytes(buf.getvalue())
    inst = InstaladorApps(None, pasta_apps=str(casa / "Aplicativos"))
    job = inst.instalar(str(arq))
    fim = time.time() + 10
    while time.time() < fim and inst.job(job)["estado"] in ("fila", "rodando"):
        time.sleep(0.05)
    assert inst.job(job)["estado"] == "erro"
    assert not (casa.parent / "fora.txt").exists() and not Path("/etc/athena-fora.txt").exists()


def test_importa_como_modulo_de_topo():
    pasta = str(RAIZ / "ferramentas")
    r = subprocess.run([sys.executable, "-c", f"import sys; sys.path.insert(0, {pasta!r}); "
                        "import catalogo, instalador_apps, loja, apps_padrao, apps_rotas; print('ok')"],
                       capture_output=True, text=True, timeout=30)
    assert r.returncode == 0 and r.stdout.strip() == "ok", r.stderr[-800:]


def _no_sistema(rel: str) -> Path:
    """Os arquivos do sistema ficam no repositório athena-os (os/raiz); no pacote de revisão, em raiz/."""
    for base in (RAIZ / "raiz", RAIZ.parent / "athena-os/os/raiz", RAIZ / "../athena-os/os/raiz"):
        if (base / rel).exists():
            return base / rel
    pytest.skip(f"{rel} não está ao lado da Athena")


def test_ajudante_root_recusa_o_que_deve():
    sc = _no_sistema("usr/local/bin/athena-instalar-pacote")
    for args in ([], ["apt-remover"], ["rm", "x"], ["apt-instalar", "-y"], ["apt-instalar", "pkg", "extra"]):
        r = subprocess.run([sys.executable, str(sc), *args], capture_output=True, text=True, timeout=20)
        assert r.returncode != 0 and "ERRO" in r.stdout, (args, r.stdout)


def test_sudoers_valido():
    import shutil
    if not shutil.which("visudo"):
        pytest.skip("sem visudo")
    r = subprocess.run(["visudo", "-cf", str(_no_sistema("etc/sudoers.d/athena-pacotes"))], capture_output=True, text=True)
    assert r.returncode == 0, r.stdout + r.stderr


def test_falha_do_ajudante_vira_erro_e_nao_concluido(ambiente):
    """Antes: sem executor nada rodava e tudo dava "Concluído"; com erro também dava "Concluído"."""
    casa, sistema = ambiente
    from ferramentas.instalador_apps import InstaladorApps
    from ferramentas.loja import Loja
    deb = casa / "Downloads/app.deb"
    deb.write_bytes(b"!<arch>\ndebian-binary   " + b"\x00" * 64)
    falso = lambda cmd, opc, stream=False: ["PASSO 20 Conferindo", "ERRO O apt não conseguiu instalar app"] if stream else 1
    inst = InstaladorApps(None, executar=falso, pasta_apps=str(casa / "Aplicativos"))
    job = inst.instalar(str(deb))
    fim = time.time() + 5
    while time.time() < fim and inst.job(job)["estado"] in ("fila", "rodando"):
        time.sleep(0.05)
    assert inst.job(job)["estado"] == "erro" and "apt" in inst.job(job)["texto"]
    loja = Loja(None, executar=falso, http_get=lambda *a, **k: b"{}", pasta_cache=str(casa / ".cache/loja"))
    r = loja._executar_apt("apt-instalar", "gimp")
    assert r["estado"] == "erro"


def test_processo_real_com_codigo_de_erro():
    from ferramentas.loja import _Processo, _falhou
    p = _Processo([sys.executable, "-c", "import sys; print('PASSO 10 x'); sys.exit(3)"])
    linhas = list(p)
    assert linhas and _falhou(p)
    ok = _Processo([sys.executable, "-c", "print('PASSO 100 Pronto')"])
    list(ok)
    assert _falhou(ok) is None
