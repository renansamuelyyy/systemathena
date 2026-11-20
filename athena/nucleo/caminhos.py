"""
Onde fica cada coisa da Athena (um lugar só para todos os caminhos).

    athena/
    ├── web_ui.py          ← liga a Athena:  python web_ui.py
    ├── nucleo/            ← o cérebro: IA, Gerente, Diretor, memória, hábitos, padrões
    ├── ferramentas/       ← clima, GPS, música, ISS, voos, holograma, mapas, notícias…
    │   └── atlas/         ← dados geográficos que vêm com a Athena
    ├── web/               ← a interface: paginas/ (HTML), css/, js/
    ├── personalidade/     ← o jeito dela falar (dá para editar)
    ├── skills/            ← instruções extras (dá para editar)
    └── dados/             ← TUDO que é do Senhor: memória, voz, tarefas, galeria, caches, mapas baixados

Para atualizar a Athena, basta trocar tudo menos a pasta dados/, o .env e a .venv.
"""
from __future__ import annotations

import os
import shutil

RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
NUCLEO = os.path.join(RAIZ, "nucleo")
FERRAMENTAS = os.path.join(RAIZ, "ferramentas")
WEB = os.path.join(RAIZ, "web")
PAGINAS = os.path.join(WEB, "paginas")
ATLAS = os.path.join(FERRAMENTAS, "atlas")
PERSONALIDADE = os.path.join(RAIZ, "personalidade")
SKILLS = os.path.join(RAIZ, "skills")
DADOS = os.environ.get("ATHENA_DADOS") or os.path.join(RAIZ, "dados")


def dados(*partes: str) -> str:
    """Caminho dentro de dados/ (a pasta é criada se ainda não existir)."""
    os.makedirs(DADOS, exist_ok=True)
    return os.path.join(DADOS, *partes)


# ------------------------------------------------------------------ migração da organização antiga
# Antes, os dados ficavam soltos na pasta principal. Na primeira vez que a Athena nova liga,
# eles vão sozinhos para dados/ — nada se perde.
_DADOS_ANTIGOS = ["tarefas.json", "iss_tle.json", "plates.json", "galeria", "holo_cache", "tts_cache", "sat_cache", "mapas", "memoria"]
# código antigo que ficou na pasta principal (se o Senhor extraiu a versão nova por cima da velha):
# vai para _antigo/, para nunca ser carregado no lugar do novo.
_CODIGO_ANTIGO = ["agent.py", "llm_client.py", "gerente.py", "memoria.py", "habitos.py", "padroes.py", "skills.py", "attachments.py",
                  "director.py", "atlas.py", "states.py", "clima.py", "corpo.py", "decide.py", "flights.py", "gallery.py", "geo.py",
                  "gps.py", "holograma.py", "hf_spaces.py", "image_edit.py", "image_gen.py", "iss.py", "links.py", "mapas.py",
                  "music.py", "news.py", "protocols.py", "qrcode_svg.py", "quakes.py", "quotes.py", "satellites.py", "sintomas.py",
                  "sites.py", "tasks.py", "tts.py", "voice.py", "web_search.py", "templates", "static", "atlas"]


def migrar() -> list[str]:
    """Move dados e código da organização antiga. Devolve o que foi feito (para o log)."""
    feito = []
    if os.environ.get("ATHENA_DADOS") is None:
        os.makedirs(DADOS, exist_ok=True)
    for nome in _DADOS_ANTIGOS:
        velho, novo = os.path.join(RAIZ, nome), os.path.join(DADOS, nome)
        if not os.path.exists(velho):
            continue
        if os.path.exists(novo):
            feito.append(f"{nome}: já existe um em dados/, o da pasta principal ficou onde estava (nada foi apagado)")
            continue
        try:
            shutil.move(velho, novo)
            feito.append(f"{nome} → dados/")
        except OSError as e:
            # arquivo preso (antivírus, OneDrive...): copia em vez de mover, para nada se perder
            try:
                if os.path.isdir(velho):
                    shutil.copytree(velho, novo)
                else:
                    shutil.copy2(velho, novo)
                feito.append(f"{nome} copiado para dados/ (o original ficou na pasta principal: {e})")
            except OSError as e2:
                if os.path.isdir(novo):
                    shutil.rmtree(novo, ignore_errors=True)   # cópia pela metade não fica: tenta de novo na próxima vez
                feito.append(f"{nome}: não consegui mover nem copiar ({e2}); a Athena tenta de novo na próxima vez")
    # o cache das divisas dos estados ficava dentro de atlas/
    velho = os.path.join(RAIZ, "atlas", "states.json")
    if os.path.exists(velho) and not os.path.exists(os.path.join(DADOS, "states.json")):
        try:
            shutil.move(velho, os.path.join(DADOS, "states.json"))
            feito.append("atlas/states.json → dados/")
        except OSError:
            pass
    antigo = os.path.join(RAIZ, "_antigo")
    for nome in _CODIGO_ANTIGO:
        velho = os.path.join(RAIZ, nome)
        if not os.path.exists(velho):
            continue
        # só mexe se a versão nova já existe (senão, não é a organização nova)
        novo_existe = (os.path.exists(os.path.join(NUCLEO, nome)) or os.path.exists(os.path.join(FERRAMENTAS, nome)) or
                       nome in ("templates", "static", "atlas"))
        if not novo_existe or not os.path.isdir(NUCLEO):
            continue
        try:
            os.makedirs(antigo, exist_ok=True)
            destino = os.path.join(antigo, nome)
            if os.path.exists(destino):
                shutil.rmtree(destino) if os.path.isdir(destino) else os.remove(destino)
            shutil.move(velho, destino)
            feito.append(f"{nome} (versão antiga) → _antigo/")
        except OSError as e:
            feito.append(f"{nome}: não consegui mover ({e})")
    return feito
