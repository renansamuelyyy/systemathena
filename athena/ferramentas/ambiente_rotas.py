"""Rotas da API do ambiente (Athena System).

expõe o estado das janelas do X11 em tempo real ao frontend. O grosso da
lógica está em :mod:`ferramentas.ambiente`; aqui só traduzimos HTTP em
chamadas ao motor e cuidamos da trava de "fora do sistema".

Dois detalhes que valem um comentário:

* **A trava (``guarda``) vem antes de tudo.** Cada rota consulta ``guarda()``
  primeiro; se ela devolver algo diferente de ``None``, a rota devolve
  esse valor sem tocar no motor. É o gancho de "tela bloqueada" e "fora do
  sistema" que o projeto já tem.
* **As mensagens internas nunca vazam.** Qualquer exceção vira um erro
  genérico em português no corpo da resposta; o detalhe fica no log.
"""

from __future__ import annotations

import json
import logging
import queue
import time
from typing import Callable, Iterable

from flask import Blueprint, Response, request, stream_with_context

try:  # pragma: no cover - o pacote é normalmente importado como "ferramentas"
    from .ambiente import RE_APP_ID, Ambiente, LimiteAssinantes
except ImportError:  # pragma: no cover - uso avulso do arquivo
    from ambiente import RE_APP_ID, Ambiente, LimiteAssinantes  # type: ignore[no-redef]

log = logging.getLogger("athena.ambiente.rotas")

#: Prefixo das rotas.
PREFIXO = "/api/os/ambiente"

#: Intervalo entre os comentários ": vivo" do fluxo SSE.
INTERVALO_VIVO = 15.0

#: Erro devolvido quando o pedido é inválido.
ERRO_INVALIDO = {"ok": False, "erro": "pedido inválido"}


def _json(dados) -> Response:
    """Resposta JSON com ``ensure_ascii=False`` (acentos legíveis)."""
    corpo = json.dumps(dados, ensure_ascii=False)
    return Response(corpo, mimetype="application/json")


def _erro(mensagem: str, codigo: int = 400) -> Response:
    """Resposta de erro em JSON."""
    return _json({"ok": False, "erro": mensagem}), codigo


def _inteiro(valor, nome: str) -> int:
    """Valida um inteiro vindo do corpo do pedido."""
    if isinstance(valor, bool) or not isinstance(valor, int):
        raise ValueError(f"{nome} deve ser inteiro")
    return valor


def criar_blueprint(
    ambiente: Ambiente, guarda: Callable[[], Response | tuple | None]
) -> Blueprint:
    """Cria o ``Blueprint`` das rotas do ambiente.

    ``guarda`` é chamada no início de toda rota. Se devolver algo diferente
    de ``None``, a rota retorna esse valor (é a trava de "fora do sistema"
    e de "tela bloqueada").
    """
    blueprint = Blueprint("ambiente_os", __name__)

    def _guardado() -> Response | tuple | None:
        """Chama a trava e devolve a resposta de bloqueio, se houver."""
        try:
            return guarda()
        except Exception:
            log.exception("falha na trava de acesso")
            return _erro("sistema indisponível", 503)

    # -- leitura -----------------------------------------------------------

    @blueprint.get(PREFIXO)
    def estado():
        trava = _guardado()
        if trava is not None:
            return trava
        return _json(ambiente.estado())

    @blueprint.get(PREFIXO + "/zonas")
    def zonas():
        trava = _guardado()
        if trava is not None:
            return trava
        monitor = request.args.get("monitor", 0)
        try:
            monitor = int(monitor)
        except (TypeError, ValueError):
            return _erro("monitor inválido")
        if monitor < 0:
            return _erro("monitor inválido")
        return _json(
            {
                "ok": True,
                "zonas": ambiente.zonas(monitor),
                "layouts": ambiente.layouts(),
            }
        )

    @blueprint.get(PREFIXO + "/icone/<id>")
    def icone(id: str):
        trava = _guardado()
        if trava is not None:
            return trava
        png = ambiente.icone_png(id)
        if png is None:
            return _erro("ícone não encontrado", 404)
        resposta = Response(png, mimetype="image/png")
        # O hash do ícone entra na URL, então o conteúdo é imutável para
        # uma dada janela: podemos cachear para sempre.
        resposta.headers["Cache-Control"] = "public, max-age=31536000, immutable"
        return resposta

    # -- ações -------------------------------------------------------------

    @blueprint.post(PREFIXO + "/janela")
    def acao_janela():
        trava = _guardado()
        if trava is not None:
            return trava
        corpo = request.get_json(silent=True)
        if not isinstance(corpo, dict):
            return _erro("pedido inválido")
        acao = corpo.get("acao")
        id = corpo.get("id")
        if not isinstance(acao, str) or not isinstance(id, str):
            return _erro("acao e id são obrigatórios")

        params: dict = {}
        try:
            if acao == "mover":
                for campo in ("x", "y", "largura", "altura"):
                    params[campo] = _inteiro(corpo.get(campo), campo)
                if params["largura"] <= 0 or params["altura"] <= 0:
                    raise ValueError("largura e altura devem ser positivas")
                limites = ambiente.estado().get("monitores") or []
                if limites:
                    maior_x = max(m["x"] + m["largura"] for m in limites)
                    maior_y = max(m["y"] + m["altura"] for m in limites)
                    if not (
                        -maior_x <= params["x"] <= 2 * maior_x
                        and -maior_y <= params["y"] <= 2 * maior_y
                    ):
                        raise ValueError("posição fora da tela")
            elif acao == "encaixar":
                zona = corpo.get("zona")
                if not isinstance(zona, str) or not zona:
                    raise ValueError("zona é obrigatória")
                monitor = corpo.get("monitor")
                if monitor is not None:
                    monitor = _inteiro(monitor, "monitor")
                    if monitor < 0:
                        raise ValueError("monitor inválido")
                folga = corpo.get("folga")
                if folga is not None:
                    folga = _inteiro(folga, "folga")
                    if folga < 0 or folga > 200:
                        raise ValueError("folga inválida")
                params = {"zona": zona}
                if monitor is not None:
                    params["monitor"] = monitor
                if folga is not None:
                    params["folga"] = folga
                # A zona precisa existir: validamos contra as zonas do
                # monitor pedido (ou do monitor 0, como padrão).
                monitor_efetivo = monitor if monitor is not None else 0
                conhecidas = {z["id"] for z in ambiente.zonas(monitor_efetivo)}
                if zona not in conhecidas:
                    raise ValueError(f"zona desconhecida: {zona}")
        except ValueError as erro:
            return _erro(str(erro))

        try:
            return _json(ambiente.acao_janela(acao, id, **params))
        except Exception:
            log.exception("falha ao executar a ação %s", acao)
            return _erro("falha ao executar a ação")

    @blueprint.post(PREFIXO + "/app")
    def acao_app():
        trava = _guardado()
        if trava is not None:
            return trava
        corpo = request.get_json(silent=True)
        if not isinstance(corpo, dict):
            return _erro("pedido inválido")
        acao = corpo.get("acao")
        app_id = corpo.get("app_id")
        if not isinstance(acao, str) or not isinstance(app_id, str):
            return _erro("acao e app_id são obrigatórios")
        if not ambiente_regex_app_id(app_id):
            return _erro("app_id inválido")
        try:
            return _json(ambiente.acao_app(acao, app_id))
        except Exception:
            log.exception("falha ao executar a ação de app")
            return _erro("falha ao executar a ação")

    # -- eventos (SSE) -----------------------------------------------------

    @blueprint.get(PREFIXO + "/eventos")
    def eventos():
        trava = _guardado()
        if trava is not None:
            return trava
        try:
            fila = ambiente.assinar()
        except LimiteAssinantes:
            return _erro("limite de conexões de eventos atingido", 503)

        @stream_with_context
        def gerar():
            try:
                # Logo ao conectar, mandamos o estado completo.
                yield _evento_estado(ambiente.estado())
                ultimo = time.monotonic()
                while True:
                    try:
                        aviso = fila.get(timeout=1.0)
                    except queue.Empty:
                        agora = time.monotonic()
                        if agora - ultimo >= INTERVALO_VIVO:
                            ultimo = agora
                            yield ": vivo\n\n"
                        continue
                    ultimo = time.monotonic()
                    if aviso is None:
                        continue
                    yield _evento_estado(ambiente.estado())
            except GeneratorExit:
                raise
            except Exception:
                log.exception("falha no fluxo de eventos")
            finally:
                ambiente.cancelar(fila)

        resposta = Response(
            gerar(),
            mimetype="text/event-stream",
            headers={
                "Cache-Control": "no-cache",
                # nginx não deve bufferizar: o objetivo é atualizar a barra
                # em tempo real.
                "X-Accel-Buffering": "no",
                "Connection": "keep-alive",
            },
        )
        return resposta

    return blueprint


def ambiente_regex_app_id(app_id: str) -> bool:
    """Valida o formato do ``app_id``."""
    return bool(RE_APP_ID.match(app_id))


def _evento_estado(estado: dict) -> str:
    """Serializa o estado como um evento SSE."""
    corpo = json.dumps(estado, ensure_ascii=False)
    return f"event: estado\ndata: {corpo}\n\n"
