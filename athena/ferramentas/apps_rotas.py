"""
ferramentas/apps_rotas.py
Blueprint Flask com toda a API de apps, loja, apps padrão e autostart.
"""

from __future__ import annotations

import hashlib
import json
import io
import logging
import os
import re
import time
from collections.abc import Iterator
from pathlib import Path
from typing import Any, Callable, Optional

from flask import Blueprint, Response, jsonify, request, stream_with_context

logger = logging.getLogger("athena.apps")

_RE_APP_ID = re.compile(r"^(athena:[a-z0-9_-]{1,40}|[A-Za-z0-9._+-]{1,200}\.desktop)$")
_RE_LISTA = re.compile(r"^(barra|menu)$")
_RE_FLATPAK_ID = re.compile(r"^[A-Za-z][A-Za-z0-9_-]*(\.[A-Za-z0-9_-]+){2,}$")
_RE_DEB_PKG = re.compile(r"^[a-z0-9][a-z0-9.+-]{1,62}$")
_RE_FONTE = re.compile(r"^(flathub|debian)$")
_RE_FUNCAO = re.compile(r"^(navegador|email|pdf|imagens|video|musica|texto|compactados|terminal)$")
_RE_TIPO = re.compile(r"^[a-z0-9.+-]+/[a-z0-9.+*-]+$")


def _erro(msg: str, status: int = 400):
    return jsonify({"ok": False, "erro": msg}), status


def _validar(campo: str, regex: re.Pattern) -> bool:
    return bool(regex.match(campo))


def criar_blueprint(
    catalogo,
    instalador,
    loja,
    padrao,
    guarda: Callable[[], Any | None],
    abrir_embutido: Callable[[str], dict] | None = None,
) -> Blueprint:
    bp = Blueprint("apps", __name__, url_prefix="/api/os/apps")

    # ------------------------------------------------------------------
    # Apps
    # ------------------------------------------------------------------

    @bp.route("", methods=["GET"])
    def listar_apps():
        g = guarda()
        if g is not None:
            return g
        return jsonify({
            "ok": True,
            "versao": catalogo.versao,
            "apps": list(catalogo.apps.values()),
            "fixados": catalogo.fixados,
            "recentes": catalogo.recentes,
        })

    @bp.route("/eventos")
    def eventos():
        g = guarda()
        if g is not None:
            return g

        def gerador() -> Iterator[str]:
            fila = catalogo.assinar()
            try:
                yield ": vivo\n\n"
                while True:
                    try:
                        ev = fila.get(timeout=15)
                        if ev.get("tipo") in ("apps", "fixados", "instalacao", "loja"):
                            yield f"event: {ev['tipo']}\n"
                            yield f"data: {__import__('json').dumps(ev, ensure_ascii=False)}\n\n"
                        else:
                            yield f"event: {ev['tipo']}\n"
                            yield f"data: {__import__('json').dumps(ev, ensure_ascii=False)}\n\n"
                    except Exception:
                        yield ": vivo\n\n"
            finally:
                catalogo.cancelar(fila)

        return Response(stream_with_context(gerador()), mimetype="text/event-stream")

    @bp.route("/abrir", methods=["POST"])
    def abrir_app():
        g = guarda()
        if g is not None:
            return g
        try:
            dados = request.get_json(force=True) or {}
        except Exception:
            return _erro("JSON inválido")
        app_id = dados.get("app_id", "")
        if not _validar(app_id, _RE_APP_ID):
            return _erro("app_id inválido")
        nova_janela = bool(dados.get("nova_janela", False))
        acao = dados.get("acao")
        arquivos = dados.get("arquivos", [])
        if not isinstance(arquivos, list):
            arquivos = []
        resultado = catalogo.abrir(
            app_id,
            nova_janela=nova_janela,
            arquivos=arquivos,
            acao=acao,
            abrir_embutido=abrir_embutido,
        )
        return jsonify(resultado)

    @bp.route("/fixar", methods=["POST"])
    def fixar():
        g = guarda()
        if g is not None:
            return g
        try:
            dados = request.get_json(force=True) or {}
        except Exception:
            return _erro("JSON inválido")
        lista = dados.get("lista", "")
        app_id = dados.get("app_id", "")
        fixar = bool(dados.get("fixar", True))
        posicao = dados.get("posicao")
        if not _validar(lista, _RE_LISTA):
            return _erro("lista inválida")
        if not _validar(app_id, _RE_APP_ID):
            return _erro("app_id inválido")
        if fixar:
            catalogo.fixar(lista, app_id, posicao)
        else:
            catalogo.desafixar(lista, app_id)
        return jsonify({"ok": True})

    @bp.route("/ordem", methods=["POST"])
    def ordem():
        g = guarda()
        if g is not None:
            return g
        try:
            dados = request.get_json(force=True) or {}
        except Exception:
            return _erro("JSON inválido")
        lista = dados.get("lista", "")
        ids = dados.get("ids", [])
        if not _validar(lista, _RE_LISTA):
            return _erro("lista inválida")
        try:
            catalogo.ordenar(lista, ids)
        except ValueError:
            return _erro("IDs não correspondem à lista atual")
        return jsonify({"ok": True})

    @bp.route("/buscar")
    def buscar():
        g = guarda()
        if g is not None:
            return g
        texto = request.args.get("q", "")
        try:
            limite = int(request.args.get("limite", 12))
        except (ValueError, TypeError):
            limite = 12
        return jsonify({"ok": True, "apps": catalogo.buscar(texto, limite=limite)})

    @bp.route("/icone/<path:app_id>")
    def icone(app_id: str):
        g = guarda()
        if g is not None:
            return g
        app = catalogo.apps.get(app_id)
        if not app:
            # Reserva
            svg = catalogo.icone_svg_reserva(app_id)
            return Response(svg, mimetype="image/svg+xml", headers={"Cache-Control": "public, max-age=31536000, immutable"})

        # sem ícone no tema (ex.: embutidos da Athena) icone_arquivo devolve None (revisão: antes dava erro 500)
        caminho_icone, mime = catalogo.icone_arquivo(app_id) or (None, None)
        if caminho_icone and os.path.isfile(caminho_icone):
            try:
                dados = Path(caminho_icone).read_bytes()
                return Response(dados, mimetype=mime, headers={"Cache-Control": "public, max-age=31536000, immutable"})
            except Exception:
                pass

        svg = catalogo.icone_svg_reserva(app_id)
        return Response(svg, mimetype="image/svg+xml", headers={"Cache-Control": "public, max-age=31536000, immutable"})

    # ------------------------------------------------------------------
    # Instalador
    # ------------------------------------------------------------------

    @bp.route("/instalaveis")
    def instalaveis():
        g = guarda()
        if g is not None:
            return g
        return jsonify({"ok": True, "apps": instalador.arquivos_instalaveis()})

    @bp.route("/instalar", methods=["POST"])
    def instalar():
        g = guarda()
        if g is not None:
            return g
        try:
            dados = request.get_json(force=True) or {}
        except Exception:
            return _erro("JSON inválido")
        caminho = dados.get("caminho", "")
        if not isinstance(caminho, str) or len(caminho) > 4096 or "\0" in caminho:
            return _erro("caminho inválido")
        # só arquivos da pasta do usuário (Downloads, Área de Trabalho...): nada de /etc, /proc ou de outro usuário
        casa = os.path.realpath(os.path.expanduser("~"))
        real = os.path.realpath(caminho)
        if os.path.commonpath([casa, real]) != casa or not os.path.isfile(real):
            return _erro("só instalo arquivos da sua pasta pessoal")
        try:
            job_id = instalador.instalar(real)
            return jsonify({"ok": True, "job": job_id})
        except ValueError as e:
            return _erro(str(e))
        except Exception as e:
            logger.exception("Erro ao instalar")
            return _erro("Erro ao instalar")

    @bp.route("/instalacao/<job_id>")
    def status_instalacao(job_id: str):
        g = guarda()
        if g is not None:
            return g
        job = instalador.job(job_id)
        if not job:
            return _erro("Job não encontrado", 404)
        return jsonify(job)

    @bp.route("/remover", methods=["POST"])
    def remover():
        g = guarda()
        if g is not None:
            return g
        try:
            dados = request.get_json(force=True) or {}
        except Exception:
            return _erro("JSON inválido")
        app_id = dados.get("app_id", "")
        if not _validar(app_id, _RE_APP_ID):
            return _erro("app_id inválido")
        resultado = instalador.remover(app_id)
        return jsonify(resultado)

    @bp.route("/recomendados")
    def recomendados():
        g = guarda()
        if g is not None:
            return g
        try:
            limite = int(request.args.get("limite", 6))
        except (ValueError, TypeError):
            limite = 6
        return jsonify({"ok": True, "apps": catalogo.recomendados(limite=limite)})

    @bp.route("/arquivos-recentes")
    def arquivos_recentes():
        g = guarda()
        if g is not None:
            return g
        app_id = request.args.get("app_id", "")
        if not _validar(app_id, _RE_APP_ID):
            return _erro("app_id inválido")
        try:
            limite = int(request.args.get("limite", 8))
        except (ValueError, TypeError):
            limite = 8
        return jsonify({"ok": True, "arquivos": catalogo.arquivos_recentes(app_id, limite=limite)})

    # ------------------------------------------------------------------
    # Loja
    # ------------------------------------------------------------------

    loja_bp = Blueprint("loja", __name__, url_prefix="/api/os/loja")

    @loja_bp.route("/vitrine")
    def vitrine():
        g = guarda()
        if g is not None:
            return g
        return jsonify({"ok": True, "vitrine": loja.vitrine_flathub()})

    @loja_bp.route("/buscar")
    def loja_buscar():
        g = guarda()
        if g is not None:
            return g
        texto = request.args.get("q", "")
        fonte = request.args.get("fonte", "todas")
        terminal = request.args.get("terminal", "0")
        mostrar_terminal = terminal == "1"
        resultados = []
        if fonte in ("todas", "flathub"):
            resultados.extend(loja.buscar_flathub(texto))
        if fonte in ("todas", "debian"):
            resultados.extend(loja.buscar_debian(texto, mostrar_terminal=mostrar_terminal))
        return jsonify({"ok": True, "apps": resultados})

    @loja_bp.route("/app")
    def loja_app():
        g = guarda()
        if g is not None:
            return g
        fonte = request.args.get("fonte", "")
        app_id = request.args.get("id", "")
        if not _validar(fonte, _RE_FONTE):
            return _erro("fonte inválida")
        if not app_id:
            return _erro("id inválido")
        if fonte == "flathub":
            dados = loja.detalhes_flathub(app_id)
        else:
            dados = loja.detalhes_debian(app_id)
        if not dados:
            return _erro("App não encontrado", 404)
        return jsonify(dados)

    @loja_bp.route("/instalar", methods=["POST"])
    def loja_instalar():
        g = guarda()
        if g is not None:
            return g
        try:
            dados = request.get_json(force=True) or {}
        except Exception:
            return _erro("JSON inválido")
        fonte = dados.get("fonte", "")
        app_id = dados.get("id", "")
        if not _validar(fonte, _RE_FONTE):
            return _erro("fonte inválida")
        if fonte == "flathub" and not _validar(app_id, _RE_FLATPAK_ID):
            return _erro("id do Flathub inválido")
        if fonte == "debian" and not _validar(app_id, _RE_DEB_PKG):
            return _erro("nome de pacote inválido")
        if fonte == "flathub":
            resultado = loja.instalar_flathub(app_id)
        else:
            resultado = loja.instalar_debian(app_id)
        return jsonify(resultado)

    @loja_bp.route("/remover", methods=["POST"])
    def loja_remover():
        g = guarda()
        if g is not None:
            return g
        try:
            dados = request.get_json(force=True) or {}
        except Exception:
            return _erro("JSON inválido")
        fonte = dados.get("fonte", "")
        app_id = dados.get("id", "")
        if fonte == "flathub":
            resultado = loja.remover_flathub(app_id)
        else:
            resultado = loja.remover_debian(app_id)
        return jsonify(resultado)

    @loja_bp.route("/atualizar", methods=["POST"])
    def loja_atualizar():
        g = guarda()
        if g is not None:
            return g
        try:
            dados = request.get_json(force=True) or {}
        except Exception:
            return _erro("JSON inválido")
        app_id = dados.get("id")
        resultado = loja.atualizar_flathub(app_id)
        return jsonify(resultado)

    @loja_bp.route("/tarefas")
    def loja_tarefas():
        g = guarda()
        if g is not None:
            return g
        try:
            limite = int(request.args.get("minutos", 10))
        except (ValueError, TypeError):
            limite = 10
        return jsonify({"ok": True, "tarefas": loja.tarefas(limite_minutos=limite)})

    @loja_bp.route("/cancelar", methods=["POST"])
    def loja_cancelar():
        g = guarda()
        if g is not None:
            return g
        try:
            dados = request.get_json(force=True) or {}
        except Exception:
            return _erro("JSON inválido")
        tarefa_id = dados.get("tarefa", "")
        return jsonify(loja.cancelar(tarefa_id))

    @loja_bp.route("/atualizacoes")
    def loja_atualizacoes():
        g = guarda()
        if g is not None:
            return g
        return jsonify({"ok": True, "atualizacoes": loja.atualizacoes_flathub()})

    @loja_bp.route("/imagem/<hash_img>")
    def loja_imagem(hash_img: str):
        g = guarda()
        if g is not None:
            return g
        caminho = loja.imagem_caminho(hash_img)
        if not caminho or not os.path.isfile(caminho):
            return _erro("Imagem não encontrada", 404)
        dados = Path(caminho).read_bytes()
        ext = os.path.splitext(caminho)[1].lower()
        mime = "image/png" if ext == ".png" else "image/jpeg" if ext in (".jpg", ".jpeg") else "image/webp"
        return Response(dados, mimetype=mime, headers={"Cache-Control": "public, max-age=31536000, immutable"})

    @loja_bp.route("/preparar-flatpak", methods=["POST"])
    def preparar_flatpak():
        g = guarda()
        if g is not None:
            return g
        return jsonify(loja.preparar_flatpak())

    # ------------------------------------------------------------------
    # Apps padrão e inicialização
    # ------------------------------------------------------------------

    padrao_bp = Blueprint("padrao", __name__, url_prefix="/api/os/apps")

    @padrao_bp.route("/padrao")
    def funcoes():
        g = guarda()
        if g is not None:
            return g
        return jsonify({"ok": True, "funcoes": padrao.funcoes()})

    @padrao_bp.route("/padrao", methods=["POST"])
    def definir_padrao():
        g = guarda()
        if g is not None:
            return g
        try:
            dados = request.get_json(force=True) or {}
        except Exception:
            return _erro("JSON inválido")
        funcao = dados.get("funcao", "")
        tipo = dados.get("tipo", "")
        app_id = dados.get("app_id", "")
        if funcao and not _validar(funcao, _RE_FUNCAO):
            return _erro("função inválida")
        if tipo and not _validar(tipo, _RE_TIPO):
            return _erro("tipo inválido")
        if app_id and not _validar(app_id, _RE_APP_ID):
            return _erro("app_id inválido")
        if funcao:
            padrao.definir_funcao(funcao, app_id)
        elif tipo:
            padrao.definir_padrao(tipo, app_id)
        return jsonify({"ok": True})

    @padrao_bp.route("/abrir-com")
    def abrir_com_get():
        g = guarda()
        if g is not None:
            return g
        caminho = request.args.get("caminho", "")
        if not isinstance(caminho, str) or len(caminho) > 4096 or not caminho:
            return _erro("caminho inválido")
        tipo = padrao.tipo_de(caminho)
        padrao_app = padrao.padrao(tipo)
        opcoes = [{"id": a["id"], "nome": a["nome"]} for a in padrao.apps_para(tipo)]
        return jsonify({"ok": True, "tipo": tipo, "padrao": padrao_app, "opcoes": opcoes})

    @padrao_bp.route("/abrir-com", methods=["POST"])
    def abrir_com_post():
        g = guarda()
        if g is not None:
            return g
        try:
            dados = request.get_json(force=True) or {}
        except Exception:
            return _erro("JSON inválido")
        caminho = dados.get("caminho", "")
        app_id = dados.get("app_id")
        if not isinstance(caminho, str) or len(caminho) > 4096:
            return _erro("caminho inválido")
        if app_id and not _validar(app_id, _RE_APP_ID):
            return _erro("app_id inválido")
        resultado = padrao.abrir_com(caminho, app_id=app_id, abrir_embutido=abrir_embutido)
        return jsonify(resultado)

    @padrao_bp.route("/ao-ligar")
    def ao_ligar_get():
        g = guarda()
        if g is not None:
            return g
        return jsonify({"ok": True, "apps": padrao.ao_ligar()})

    @padrao_bp.route("/ao-ligar", methods=["POST"])
    def ao_ligar_post():
        g = guarda()
        if g is not None:
            return g
        try:
            dados = request.get_json(force=True) or {}
        except Exception:
            return _erro("JSON inválido")
        app_id = dados.get("app_id", "")
        ativo = bool(dados.get("ativo", True))
        if not app_id:
            return _erro("app_id inválido")
        padrao.definir_ao_ligar(app_id, ativo)
        return jsonify({"ok": True})

    # Registra ambos
    # Os três ficam lado a lado sob um blueprint sem prefixo (revisão: aninhados, o Flask somava os prefixos e
    # a loja ia parar em /api/os/apps/api/os/loja/...).
    raiz_bp = Blueprint("apps_raiz", __name__)

    def _limpo(v):
        """Tira os campos internos (comando, caminhos: tudo que começa com "_", e o exec_raw) das respostas."""
        if isinstance(v, dict):
            return {k: _limpo(x) for k, x in v.items() if not (isinstance(k, str) and (k.startswith("_") or k == "exec_raw"))}
        if isinstance(v, list):
            return [_limpo(x) for x in v]
        return v

    def _sem_internos(resp):
        if resp.mimetype == "application/json" and not resp.direct_passthrough:
            dados = resp.get_json(silent=True)
            if dados is not None:
                resp.set_data(json.dumps(_limpo(dados), ensure_ascii=False))
        return resp

    for _b in (bp, loja_bp, padrao_bp):
        _b.after_request(_sem_internos)
    raiz_bp.register_blueprint(bp)
    raiz_bp.register_blueprint(loja_bp)
    raiz_bp.register_blueprint(padrao_bp)
    return raiz_bp
