"""Motor do ambiente: mantém a lista de janelas do X11 em tempo real.

Substitui a consulta periódica a ``wmctrl -lGx``/``xdotool`` por uma escuta
orientada a eventos do servidor X. O defeito principal corrigido aqui é o
comportamento do ``wmctrl``: ele só devolve janelas mapeadas, então uma
janela minimizada *desaparece* da barra. Aqui a lista vem de
``_NET_CLIENT_LIST``, que o gerenciador mantém mesmo com a janela iconificada.

Decisões de projeto que valem um comentário:

* **Duas conexões X, nunca compartilhadas.** Uma conexão exclusiva para a
  thread de escuta e outra para as ações. O Xlib só é thread-safe no
  sentido de ``XInitThreads``; misturar threads sobre a mesma conexão
  corrompe estado silenciosamente. As ações usam a segunda conexão sob um
  ``Lock`` próprio.
* **Nada de polling.** O estado só muda quando chega um evento. A única
  leitura periódica é a de monitores (RandR), porque a extensão não é
  obrigatória.
* **Debounce de 30 ms.** Arrastar uma janela gera uma rajada de
  ``ConfigureNotify``. Cada evento é aplicado na hora ao cache (a geometria
  fica correta imediatamente), mas o aviso aos assinantes sai agrupado, para
  o navegador não repintar a barra a cada pixel de arraste.
* **Somente EWMH/ICCCM.** Nenhum detalhe de Openbox ou xfwm4. As
  mensagens seguem a EWMH seção 3 (destino = raiz, o campo ``window`` do
  ``ClientMessage`` aponta para a janela alvo).

Convenções verificadas empiricamente contra Openbox e xfwm4:

* ``_NET_MOVERESIZE_WINDOW`` com gravidade estática posiciona pelo
  *cliente*: para o retângulo externo ``(X, Y, W, H)`` e extents
  ``(l, r, t, b)`` manda-se ``(X + l, Y + t, W - l - r, H - t - b)``.
* ``XMoveResizeWindow`` no cliente já reparentado usa o retângulo
  *externo* como origem: manda-se ``(X, Y, W - l - r, H - t - b)``.
* Restaurar uma janela iconificada é ``_NET_WM_STATE`` com ação *remove* e
  ``_NET_WM_STATE_HIDDEN``. O ``WM_CHANGE_STATE`` do ICCCM com
  ``NormalState`` é ignorado pelos dois gerenciadores.
"""

from __future__ import annotations

import hashlib
import logging
import os
import queue
import re
import threading
import time
from dataclasses import dataclass
from typing import Callable

try:  # pragma: no cover - importado como pacote ("ferramentas.ambiente", nos testes)
    from . import x11
except ImportError:  # pragma: no cover - módulo de topo: é assim que a Athena carrega (ferramentas/ no sys.path)
    import x11  # type: ignore[no-redef]

ConexaoPerdida = x11.ConexaoPerdida
ErroX11 = x11.ErroX11

log = logging.getLogger("athena.ambiente")

#: Regex de validação do identificador de janela vindo do cliente HTTP.
RE_ID_JANELA = re.compile(r"^0x[0-9a-fA-F]{1,10}$")

#: Regex de validação do ``app_id``.
RE_APP_ID = re.compile(r"^[a-z0-9._+-]{1,80}$")

#: Folga padrão entre zonas de encaixe, em pixels.
FOLGA_PADRAO = 6

#: Tempo de agrupamento dos avisos aos assinantes.
DEBOUNCE_SEGUNDOS = 0.030

#: Intervalo de reconexão após a queda do X.
RECONEXAO_SEGUNDOS = 3.0

#: Máximo de assinantes simultâneos.
MAX_ASSINANTES = 16

#: Capacidade das filas de assinantes.
CAPACIDADE_FILA = 8

#: Fração da área do monitor a partir da qual a janela "cobre" o monitor.
FRACAO_COBERTURA = 0.72

#: Lado mínimo para o ícone ser considerado aproveitável.
TAMANHO_ICONE_MINIMO = 64

#: Lado máximo aceito para um ícone (proteção contra PropertyNotify enorme).
TAMANHO_ICONE_MAXIMO = 1024

#: Número máximo de PNGs de ícone guardados em memória.
TAMANHO_CACHE_ICONES = 200

#: Intervalo mínimo entre duas leituras de posição absoluta durante um
#: arraste. ``ConfigureNotify`` chega em rajada e cada leitura de posição
#: absoluta custa uma ida ao servidor; limitar a taxa mantém a barra
#: responsiva sem inundar o servidor de requisições.
INTERVALO_GEOMETRIA = 0.050


# ---------------------------------------------------------------------------
# Nomes de átomo usados com frequência
# ---------------------------------------------------------------------------

A_CLIENT_LIST = "_NET_CLIENT_LIST"
A_CLIENT_LIST_STACKING = "_NET_CLIENT_LIST_STACKING"
A_ACTIVE_WINDOW = "_NET_ACTIVE_WINDOW"
A_WORKAREA = "_NET_WORKAREA"
A_NUMBER_OF_DESKTOPS = "_NET_NUMBER_OF_DESKTOPS"
A_CURRENT_DESKTOP = "_NET_CURRENT_DESKTOP"
A_WM_NAME = "_NET_WM_NAME"
A_WM_STATE = "_NET_WM_STATE"
A_WM_ICON = "_NET_WM_ICON"
A_WM_PID = "_NET_WM_PID"
A_WM_DESKTOP = "_NET_WM_DESKTOP"
A_WM_WINDOW_TYPE = "_NET_WM_WINDOW_TYPE"
A_FRAME_EXTENTS = "_NET_FRAME_EXTENTS"
A_HINTS = "WM_HINTS"
A_CLASS = "WM_CLASS"
A_TRANSIENT_FOR = "WM_TRANSIENT_FOR"

A_STATE_MAXIMIZED_VERT = "_NET_WM_STATE_MAXIMIZED_VERT"
A_STATE_MAXIMIZED_HORZ = "_NET_WM_STATE_MAXIMIZED_HORZ"
A_STATE_FULLSCREEN = "_NET_WM_STATE_FULLSCREEN"
A_STATE_HIDDEN = "_NET_WM_STATE_HIDDEN"
A_STATE_DEMANDS_ATTENTION = "_NET_WM_STATE_DEMANDS_ATTENTION"
A_STATE_SKIP_TASKBAR = "_NET_WM_STATE_SKIP_TASKBAR"

A_TYPE_NORMAL = "_NET_WM_WINDOW_TYPE_NORMAL"

#: Bit de urgência dentro de ``WM_HINTS.flags`` (Xh, ``XUrgencyHint``).
BIT_URGENCIA_WM_HINTS = 1 << 8

#: Ações de ``_NET_WM_STATE``.
ACAO_REMOVER = 0
ACAO_ADICIONAR = 1
ACAO_ALTERNAR = 2

#: Fonte da mensagem: 1 = aplicação, 2 = pager (barra de tarefas).
FONTE_PAGER = 2

#: Gravidade estática (EWMH 4.2): o WM posiciona a janela pelo canto NO.
GRAVIDADE_ESTATICA = 10


class LimiteAssinantes(Exception):
    """Houve mais assinantes do que o permitido."""


# ---------------------------------------------------------------------------
# Modelo
# ---------------------------------------------------------------------------


@dataclass
class Janela:
    """Estado de uma janela, mantido a partir das propriedades do X."""

    id: int
    classe: str = ""
    titulo: str = ""
    nome: str = ""
    icone: str = "app"
    icone_url: str = ""
    pid: int = 0
    mesa: int = 0
    minimizada: bool = False
    maximizada: bool = False
    tela_cheia: bool = False
    ativa: bool = False
    urgente: bool = False
    x: int = 0
    y: int = 0
    largura: int = 0
    altura: int = 0
    monitor: int = 0
    empilhamento: int = 0

    # -- dados internos, recalculados a partir do X -----------------------

    #: Retângulo do cliente, sem a moldura.
    x_cliente: int = 0
    y_cliente: int = 0
    largura_cliente: int = 0
    altura_cliente: int = 0
    #: Extents da moldura: (esquerda, direita, cima, baixo).
    moldura: tuple[int, int, int, int] = (0, 0, 0, 0)
    #: Hash do ícone bruto, para invalidar o cache do PNG.
    hash_icone: str = ""
    #: Bytes do PNG do ícone (None sem Pillow ou sem ícone).
    png_icone: bytes | None = None
    #: Resultado das regras de exclusão que dependem do X.
    urgente_ewmh: bool = False
    urgente_hints: bool = False
    tipo_normal: bool = True
    skip_taskbar: bool = False
    transiente: bool = False

    def copia_publica(self) -> dict:
        """Cópia dos campos públicos (sem os dados internos)."""
        return {
            "id": f"0x{self.id:08x}",
            "classe": self.classe,
            "app_id": app_id_para(self.classe),
            "titulo": self.titulo,
            "nome": self.nome,
            "icone": self.icone,
            "icone_url": self.icone_url,
            "pid": self.pid,
            "mesa": self.mesa,
            "minimizada": self.minimizada,
            "maximizada": self.maximizada,
            "tela_cheia": self.tela_cheia,
            "ativa": self.ativa,
            "urgente": self.urgente,
            "x": self.x,
            "y": self.y,
            "largura": self.largura,
            "altura": self.altura,
            "monitor": self.monitor,
            "empilhamento": self.empilhamento,
        }


# ---------------------------------------------------------------------------
# Helpers de dados
# ---------------------------------------------------------------------------


def app_id_para(classe: str) -> str:
    """Deriva a chave estável de agrupamento a partir de ``res_name.res_class``.

    A regra geral é ``res_class`` em minúsculas, com espaços trocados por
    ``-``. A exceção é o Tor Browser: ele é um Firefox por dentro, e sem a
    exceção as janelas dos dois seriam agrupadas como o mesmo app.
    """
    _, _, res_class = classe.partition(".")
    base = (res_class or classe).strip()
    if not base:
        return "app"
    if "tor browser" in base.lower() or "torbrowser" in base.lower():
        return "torbrowser"
    return base.lower().replace(" ", "-")


def _nome_padrao(classe: str) -> str:
    """Nome amigável padrão: a ``res_class`` da janela."""
    _, _, res_class = classe.partition(".")
    return res_class or classe or "app"


def _sem_borda(valor: int) -> int:
    """Normaliza um valor que pode vir negativo de um ``c_long``."""
    return valor & 0xFFFFFFFF


def _proxima_no_ciclo(janelas: list[Janela], atual: Janela) -> Janela:
    """Janela seguinte no ciclo, por ordem de empilhamento."""
    ordenadas = sorted(janelas, key=lambda j: j.empilhamento)
    ids = [j.id for j in ordenadas]
    try:
        posicao = ids.index(atual.id)
    except ValueError:
        return ordenadas[-1]
    return ordenadas[(posicao + 1) % len(ordenadas)]


# ---------------------------------------------------------------------------
# Motor
# ---------------------------------------------------------------------------


class Ambiente:
    """Mantém e publica o estado das janelas do servidor X.

    Todos os métodos públicos são seguros para uso concorrente.
    """

    def __init__(
        self,
        identificar: Callable[[str, str], tuple[str, str]] | None = None,
        ignorar: Callable[[dict], bool] | None = None,
        simulado: bool | None = None,
        display: str | None = None,
    ) -> None:
        self._identificar = identificar
        self._ignorar = ignorar
        self._display = display
        if simulado is None:
            simulado = os.environ.get("ATHENA_SISTEMA_SIMULA") == "1"
        self._simulado = bool(simulado)

        self._lock = threading.RLock()
        self._lock_acao = threading.RLock()
        self._cond = threading.Condition(self._lock)

        self._janelas: dict[int, Janela] = {}
        self._ordem: list[int] = []
        self._empilhamento: dict[int, int] = {}
        self._ativa: int | None = None
        self._monitores: list[dict] = []
        self._workarea: list[tuple[int, int, int, int]] = []
        self._num_mesas = 1
        self._mesa_atual = 0
        self._versao = 0
        self._assinantes: list[queue.Queue] = []

        # Debounce: ``_prazo`` é o instante em que o aviso pode sair.
        self._pendente = False
        self._prazo = 0.0

        self._thread: threading.Thread | None = None
        self._thread_publicador: threading.Thread | None = None
        self._parar = threading.Event()
        self._display_escuta: x11.Display | None = None
        self._display_acao: x11.Display | None = None
        self._disponivel = False
        self._randr_base = 0
        self._cache_icones: dict[tuple[int, str], bytes] = {}
        self._pendente_geometria: set[int] = set()
        self._proxima_geometria = 0.0
        self._janela_simulada_seq = 0

        if self._simulado:
            self._preparar_simulado()

    # -- ciclo de vida -----------------------------------------------------

    def iniciar(self) -> None:
        """Sobe as threads de escuta e publicação. Idempotente."""
        with self._lock:
            if self._thread_publicador is not None and self._thread_publicador.is_alive():
                return
            self._parar.clear()
            self._thread_publicador = threading.Thread(
                target=self._laco_publicador, name="athena-ambiente-aviso", daemon=True
            )
            self._thread_publicador.start()
            if self._simulado:
                self._disponivel = True
                return
        self._thread = threading.Thread(
            target=self._laco, name="athena-ambiente-escuta", daemon=True
        )
        self._thread.start()

    def parar(self) -> None:
        """Desce as threads e fecha as conexões. Idempotente."""
        with self._lock:
            self._parar.set()
            self._cond.notify_all()
            thread = self._thread
            publicador = self._thread_publicador
            self._thread = None
            self._thread_publicador = None
        for alvo in (thread, publicador):
            if alvo is not None and alvo.is_alive():
                alvo.join(timeout=5.0)
        self._descartar_display_acao()
        with self._lock:
            if self._display_escuta is not None:
                try:
                    self._display_escuta.fechar()
                except Exception:
                    log.debug("falha ao fechar display", exc_info=True)
            self._display_escuta = None
            self._disponivel = False

    @property
    def disponivel(self) -> bool:
        """Há conexão viva com o X (ou estamos no modo simulado)."""
        with self._lock:
            return self._disponivel

    @property
    def versao(self) -> int:
        """Contador que muda a cada alteração relevante do estado."""
        with self._lock:
            return self._versao

    # -- assinatura --------------------------------------------------------

    def assinar(self) -> queue.Queue:
        """Cria uma fila que recebe ``{"tipo": "janelas", "versao": N}``."""
        fila: queue.Queue = queue.Queue(maxsize=CAPACIDADE_FILA)
        with self._lock:
            if len(self._assinantes) >= MAX_ASSINANTES:
                raise LimiteAssinantes(
                    f"limite de {MAX_ASSINANTES} assinantes atingido"
                )
            self._assinantes.append(fila)
        return fila

    def cancelar(self, fila: queue.Queue) -> None:
        """Remove uma fila previamente criada por :meth:`assinar`."""
        with self._lock:
            if fila in self._assinantes:
                self._assinantes.remove(fila)

    def _marcar_mudanca(self) -> None:
        """Marca o estado como sujo e reagenda o aviso (debounce)."""
        with self._cond:
            self._pendente = True
            self._prazo = time.monotonic() + DEBOUNCE_SEGUNDOS
            self._versao += 1
            self._cond.notify_all()

    def _avisar(self) -> None:
        """Envia o aviso aos assinantes. Descarta o mais antigo se encher."""
        with self._lock:
            versao = self._versao
            assinantes = list(self._assinantes)
        for fila in assinantes:
            try:
                fila.put_nowait({"tipo": "janelas", "versao": versao})
            except queue.Full:
                # O consumidor só precisa saber que mudou: o aviso antigo é
                # dispensável.
                try:
                    fila.get_nowait()
                except queue.Empty:
                    pass
                try:
                    fila.put_nowait({"tipo": "janelas", "versao": versao})
                except queue.Full:
                    pass

    def _laco_publicador(self) -> None:
        """Agrupa as mudanças e avisa os assinantes após o debounce."""
        while not self._parar.is_set():
            with self._cond:
                while not self._parar.is_set():
                    if not self._pendente:
                        self._cond.wait(0.5)
                        continue
                    restante = self._prazo - time.monotonic()
                    if restante > 0:
                        self._cond.wait(restante)
                        continue
                    self._pendente = False
                    break
                if self._parar.is_set():
                    return
            self._avisar()

    # -- consultas ---------------------------------------------------------

    def janelas(self) -> list[dict]:
        """Janelas que vão para a barra, na ordem em que foram abertas."""
        with self._lock:
            return [
                self._dict_publico(self._janelas[i])
                for i in self._ordem
                if i in self._janelas and self._deve_listar(self._janelas[i])
            ]

    def estado(self) -> dict:
        """Fotografia completa do ambiente."""
        with self._lock:
            monitores = []
            for indice, monitor in enumerate(self._monitores):
                util = self._area_util_de(indice)
                item = dict(monitor)
                item["indice"] = indice
                item["area_util"] = (
                    {
                        "x": util[0],
                        "y": util[1],
                        "largura": util[2],
                        "altura": util[3],
                    }
                    if util is not None
                    else None
                )
                monitores.append(item)
            return {
                "ok": True,
                "disponivel": self._disponivel,
                "versao": self._versao,
                "monitores": monitores,
                "ativa": f"0x{self._ativa:08x}" if self._ativa else None,
                "janelas": [
                    self._dict_publico(self._janelas[i])
                    for i in self._ordem
                    if i in self._janelas and self._deve_listar(self._janelas[i])
                ],
            }

    def _dict_publico(self, janela: Janela) -> dict:
        """Dicionário público de uma janela, com o campo ``cobre``."""
        item = janela.copia_publica()
        item["cobre"] = self._cobre(janela)
        return item

    def _cobre(self, janela: Janela) -> bool:
        """``True`` quando a janela cobre o monitor onde está."""
        if janela.minimizada:
            return False
        if janela.maximizada or janela.tela_cheia:
            return True
        indice = janela.monitor
        if indice >= len(self._monitores):
            return False
        monitor = self._monitores[indice]
        area_monitor = monitor["largura"] * monitor["altura"]
        if area_monitor <= 0:
            return False
        area_janela = max(0, janela.largura) * max(0, janela.altura)
        return area_janela >= area_monitor * FRACAO_COBERTURA

    def _area_util_de(self, indice: int) -> tuple[int, int, int, int] | None:
        """Área útil (workarea) de um monitor, já recortada ao monitor."""
        if indice >= len(self._monitores):
            return None
        monitor = self._monitores[indice]
        mx, my = monitor["x"], monitor["y"]
        mw, mh = monitor["largura"], monitor["altura"]
        if self._mesa_atual < len(self._workarea):
            wx, wy, ww, wh = self._workarea[self._mesa_atual]
        else:
            wx, wy, ww, wh = mx, my, mw, mh
        # Interseção da workarea com o monitor.
        x0 = max(mx, wx)
        y0 = max(my, wy)
        x1 = min(mx + mw, wx + ww)
        y1 = min(my + mh, wy + wh)
        if x1 <= x0 or y1 <= y0:
            return (mx, my, mw, mh)
        return (x0, y0, x1 - x0, y1 - y0)

    # -- zonas e layouts ----------------------------------------------------

    def zonas(self, monitor: int = 0) -> list[dict]:
        """Zonas de encaixe de um monitor, com retângulos absolutos."""
        with self._lock:
            util = self._area_util_de(monitor)
            if util is None:
                return []
            return _calcular_zonas(util, monitor)

    def layouts(self) -> list[dict]:
        """Os cinco layouts de encaixe, com as zonas que os compõem."""
        return [
            {
                "id": "metade",
                "rotulo": "Duas metades",
                "zonas": ["metade-esquerda", "metade-direita"],
            },
            {
                "id": "dois-tercos",
                "rotulo": "Dois terços e um terço",
                "zonas": ["dois-tercos-esquerda", "terco-3"],
            },
            {
                "id": "tercos",
                "rotulo": "Três terços",
                "zonas": ["terco-1", "terco-2", "terco-3"],
            },
            {
                "id": "meio-e-quartos",
                "rotulo": "Metade e dois quartos",
                "zonas": ["metade-esquerda", "quarto-sup-dir", "quarto-inf-dir"],
            },
            {
                "id": "quartos",
                "rotulo": "Quatro quartos",
                "zonas": [
                    "quarto-sup-esq",
                    "quarto-sup-dir",
                    "quarto-inf-esq",
                    "quarto-inf-dir",
                ],
            },
        ]

    # -- ícones -------------------------------------------------------------

    def icone_png(self, id: str) -> bytes | None:
        """PNG do ícone de uma janela, ou ``None``."""
        if not isinstance(id, str) or not RE_ID_JANELA.match(id):
            return None
        try:
            alvo = int(id, 16)
        except ValueError:
            return None
        with self._lock:
            janela = self._janelas.get(alvo)
            if janela is None:
                return None
            return janela.png_icone

    # -- ações --------------------------------------------------------------

    def acao_janela(self, acao: str, id: str, **params) -> dict:
        """Executa uma ação sobre uma janela."""
        if not isinstance(id, str) or not RE_ID_JANELA.match(id):
            return {"ok": False, "erro": "identificador de janela inválido"}
        try:
            alvo = int(id, 16)
        except ValueError:
            return {"ok": False, "erro": "identificador de janela inválido"}

        with self._lock:
            janela = self._janelas.get(alvo)
            if janela is None:
                return {"ok": False, "erro": "janela não encontrada"}

        try:
            if self._simulado:
                return self._acao_simulada(acao, janela, params)
            return self._acao_real(acao, janela, params)
        except ConexaoPerdida:
            # Só a conexão de ação é desta thread. A de escuta é da outra thread:
            # fechá-la daqui enquanto ela espera eventos derrubaria o processo.
            self._descartar_display_acao()
            return {"ok": False, "erro": "conexão com o servidor X perdida"}
        except ErroX11 as erro:
            log.warning("falha na ação %s: %s", acao, erro)
            return {"ok": False, "erro": "falha ao falar com o servidor X"}

    def acao_app(self, acao: str, app_id: str) -> dict:
        """Executa uma ação sobre todas as janelas de um app."""
        if not isinstance(app_id, str) or not RE_APP_ID.match(app_id):
            return {"ok": False, "erro": "app_id inválido"}
        with self._lock:
            janelas = [
                j
                for j in self._janelas.values()
                if app_id_para(j.classe) == app_id and self._deve_listar(j)
            ]
        if not janelas:
            return {"ok": False, "erro": "sem janelas"}

        if acao == "clique":
            return self._clique_app(janelas)
        if acao == "fechar":
            for janela in janelas:
                self.acao_janela("fechar", f"0x{janela.id:08x}")
            return {"ok": True, "feito": "fechou", "quantidade": len(janelas)}
        if acao == "minimizar":
            for janela in janelas:
                self.acao_janela("minimizar", f"0x{janela.id:08x}")
            return {"ok": True, "feito": "minimizou", "quantidade": len(janelas)}
        return {"ok": False, "erro": f"ação desconhecida: {acao}"}

    def _clique_app(self, janelas: list[Janela]) -> dict:
        """Semântica de clique num botão de app, como na barra do Windows."""
        if len(janelas) == 1:
            janela = janelas[0]
            if janela.ativa and not janela.minimizada:
                self.acao_janela("minimizar", f"0x{janela.id:08x}")
                return {"ok": True, "feito": "minimizou", "id": f"0x{janela.id:08x}"}
            self.acao_janela("ativar", f"0x{janela.id:08x}")
            return {"ok": True, "feito": "ativou", "id": f"0x{janela.id:08x}"}

        ativas = [j for j in janelas if j.ativa]
        if ativas:
            # Cicla para a próxima na ordem de empilhamento.
            atual = max(ativas, key=lambda j: j.empilhamento)
            seguinte = _proxima_no_ciclo(janelas, atual)
            self.acao_janela("ativar", f"0x{seguinte.id:08x}")
            return {"ok": True, "feito": "ciclou", "id": f"0x{seguinte.id:08x}"}

        mais_recente = max(janelas, key=lambda j: j.empilhamento)
        self.acao_janela("ativar", f"0x{mais_recente.id:08x}")
        return {"ok": True, "feito": "ativou", "id": f"0x{mais_recente.id:08x}"}

    # -- ações reais --------------------------------------------------------

    def _descartar_display_acao(self) -> None:
        """Fecha a conexão de ação (sob o lock dela); a próxima ação reabre."""
        with self._lock_acao:
            display, self._display_acao = self._display_acao, None
            if display is not None:
                try:
                    display.fechar()
                except Exception:
                    log.debug("falha ao fechar a conexão de ação", exc_info=True)

    def _acao_real(self, acao: str, janela: Janela, params: dict) -> dict:
        with self._lock_acao:
            display = self._display_acao
            if display is not None and display.perdido:
                try:
                    display.fechar()
                except Exception:
                    pass
                display = self._display_acao = None
            if display is None:
                # Reabre sob demanda (a escuta pode estar viva e a ação ter caído).
                display = self._display_acao = x11.Display.abrir(self._display)
            if acao == "ativar":
                return self._ativar(display, janela)
            if acao == "minimizar":
                display.iconificar(janela.id)
                return {"ok": True, "feito": "minimizou"}
            if acao == "restaurar":
                return self._restaurar(display, janela)
            if acao == "fechar":
                return self._fechar(display, janela)
            if acao in ("maximizar", "desmaximizar", "alternar_maximizar"):
                return self._mudar_maximizacao(display, janela, acao)
            if acao == "tela_cheia":
                return self._alternar_tela_cheia(display, janela)
            if acao == "mover":
                return self._mover(display, janela, params)
            if acao == "encaixar":
                return self._encaixar(display, janela, params)
        return {"ok": False, "erro": f"ação desconhecida: {acao}"}

    def _ativar(self, display: x11.Display, janela: Janela) -> dict:
        """Ativa a janela; restaura antes se ela estiver minimizada."""
        if janela.minimizada:
            self._restaurar(display, janela)
        # EWMH 3.8: data.l[0] = fonte, data.l[1] = timestamp. Usamos
        # CurrentTime: os dois gerenciadores o tratam como "agora" e
        # ignoram a prevenção de focus-stealing, que é o que queremos de
        # um clique na barra.
        display.enviar_mensagem(
            janela.id, A_ACTIVE_WINDOW, [FONTE_PAGER, x11.CurrentTime, 0, 0, 0]
        )
        # Reserva: alguns WMs ignoram a mensagem (por exemplo quando a
        # janela estava iconificada no momento do envio). Se em 150 ms a
        # janela não estiver ativa, usamos o caminho direto do X.
        time.sleep(0.15)
        with self._lock:
            ativa = self._ativa
        if ativa != janela.id:
            display.mapear_e_elevar(janela.id)
            display.foco(janela.id)
        return {"ok": True, "feito": "ativou"}

    def _restaurar(self, display: x11.Display, janela: Janela) -> dict:
        """Remove o estado minimizada ou maximizada."""
        with self._lock:
            minimizada = janela.minimizada
            maximizada = janela.maximizada
        if minimizada:
            # O estado HIDDEN é do WM, mas remover ele é o pedido de
            # "desiconificar" que os dois gerenciadores respeitam. O
            # WM_CHANGE_STATE do ICCCM com NormalState é ignorado por
            # ambos, então não serve aqui.
            oculto = display.atom(A_STATE_HIDDEN)
            display.enviar_mensagem(
                janela.id, A_WM_STATE, [ACAO_REMOVER, oculto, 0, FONTE_PAGER, 0]
            )
        if maximizada:
            self._mudar_maximizacao(display, janela, "desmaximizar")
        if not minimizada and not maximizada:
            display.mapear_e_elevar(janela.id)
        return {"ok": True, "feito": "restaurou"}

    def _fechar(self, display: x11.Display, janela: Janela) -> dict:
        """Pede ao WM que feche a janela (EWMH 4.1)."""
        display.enviar_mensagem(
            janela.id, "_NET_CLOSE_WINDOW", [0, FONTE_PAGER, 0, 0, 0]
        )
        return {"ok": True, "feito": "fechou"}

    def _mudar_maximizacao(self, display: x11.Display, janela: Janela, acao: str) -> dict:
        """Maximiza, desmaximiza ou alterna a maximização (EWMH 5.7)."""
        if acao == "maximizar":
            operacao = ACAO_ADICIONAR
        elif acao == "desmaximizar":
            operacao = ACAO_REMOVER
        else:
            operacao = ACAO_ALTERNAR
        vert = display.atom(A_STATE_MAXIMIZED_VERT)
        horz = display.atom(A_STATE_MAXIMIZED_HORZ)
        # data.l[0] = ação, l[1] e l[2] = propriedades, l[3] = fonte.
        display.enviar_mensagem(
            janela.id,
            A_WM_STATE,
            [operacao, vert, horz, FONTE_PAGER, 0],
        )
        return {"ok": True, "feito": acao}

    def _alternar_tela_cheia(self, display: x11.Display, janela: Janela) -> dict:
        """Alterna o modo tela cheia (EWMH 5.7)."""
        full = display.atom(A_STATE_FULLSCREEN)
        display.enviar_mensagem(
            janela.id, A_WM_STATE, [ACAO_ALTERNAR, full, 0, FONTE_PAGER, 0]
        )
        return {"ok": True, "feito": "tela_cheia"}

    def _mover(self, display: x11.Display, janela: Janela, params: dict) -> dict:
        """Move e redimensiona a janela pelo retângulo *externo* (com moldura)."""
        try:
            alvo_x = int(params["x"])
            alvo_y = int(params["y"])
            alvo_largura = int(params["largura"])
            alvo_altura = int(params["altura"])
        except (KeyError, TypeError, ValueError):
            return {"ok": False, "erro": "x, y, largura e altura são obrigatórios"}

        with self._lock:
            maximizada = janela.maximizada
            esquerda, direita, cima, baixo = janela.moldura
        # Uma janela maximizada ignora pedidos de movimento: tiramos a
        # maximização antes.
        if maximizada:
            self._mudar_maximizacao(display, janela, "desmaximizar")
            time.sleep(0.05)

        largura_cliente = max(1, alvo_largura - esquerda - direita)
        altura_cliente = max(1, alvo_altura - cima - baixo)

        flags = (
            GRAVIDADE_ESTATICA
            | x11.MOVERESIZE_PRESENTE_X
            | x11.MOVERESIZE_PRESENTE_Y
            | x11.MOVERESIZE_PRESENTE_LARGURA
            | x11.MOVERESIZE_PRESENTE_ALTURA
            | (FONTE_PAGER << 12)
        )
        # A EWMH 4.2 posiciona pelo retângulo do cliente: compensamos os
        # extents da moldura para que o retângulo *externo* pedido seja o
        # que fica na tela.
        display.enviar_mensagem(
            janela.id,
            "_NET_MOVERESIZE_WINDOW",
            [
                flags,
                alvo_x + esquerda,
                alvo_y + cima,
                largura_cliente,
                altura_cliente,
            ],
        )
        time.sleep(0.10)
        # Confere no servidor (o cache da escuta pode estar até 50 ms atrás).
        try:
            gx, gy, _gl, _ga = display.geometria(janela.id)
        except ErroX11:
            gx, gy = alvo_x + esquerda, alvo_y + cima
        moveu = gx == alvo_x + esquerda and gy == alvo_y + cima
        if not moveu:
            # Reserva para WMs que não implementam _NET_MOVERESIZE_WINDOW.
            # Aqui a origem já é a do retângulo externo.
            display.mover_redimensionar(
                janela.id, alvo_x, alvo_y, largura_cliente, altura_cliente
            )
        return {"ok": True, "feito": "moveu"}

    def _encaixar(self, display: x11.Display, janela: Janela, params: dict) -> dict:
        """Aplica uma zona de encaixe à janela."""
        zona = params.get("zona")
        if not isinstance(zona, str) or not zona:
            return {"ok": False, "erro": "zona inválida"}
        monitor = params.get("monitor")
        with self._lock:
            if monitor is None:
                monitor = janela.monitor
            try:
                monitor = int(monitor)
            except (TypeError, ValueError):
                return {"ok": False, "erro": "monitor inválido"}
            util = self._area_util_de(monitor)
        if util is None:
            return {"ok": False, "erro": "monitor inexistente"}
        try:
            folga = int(params.get("folga", FOLGA_PADRAO))
        except (TypeError, ValueError):
            return {"ok": False, "erro": "folga inválida"}

        zonas = _calcular_zonas(util, monitor, folga)
        alvo = next((z for z in zonas if z["id"] == zona), None)
        if alvo is None:
            return {"ok": False, "erro": f"zona desconhecida: {zona}"}
        if zona == "maximizar":
            return self._mudar_maximizacao(display, janela, "maximizar")
        return self._mover(
            display,
            janela,
            {
                "x": alvo["x"],
                "y": alvo["y"],
                "largura": alvo["largura"],
                "altura": alvo["altura"],
            },
        )

    # -- modo simulado ------------------------------------------------------

    def _preparar_simulado(self) -> None:
        """Monta o estado simulado descrito na especificação."""
        self._monitores = [
            {
                "x": 0,
                "y": 0,
                "largura": 1366,
                "altura": 768,
                "nome": "simulado",
                "principal": True,
            }
        ]
        self._workarea = [(0, 52, 1366, 716)]
        self._num_mesas = 1
        self._mesa_atual = 0
        self._janela_simulada_seq = 0x03200001
        exemplos = [
            # classe, título, minimizada, x, y, largura, altura
            ("Navigator.firefox-esr", "Firefox", False, 100, 60, 900, 600),
            ("Thunar.Thunar", "Thunar", True, 120, 80, 800, 520),
            ("Navigator.Tor Browser", "Tor Browser", False, 140, 100, 1000, 640),
        ]
        for classe, titulo, minimizada, x, y, largura, altura in exemplos:
            self._janela_simulada_seq += 1
            janela = Janela(
                id=self._janela_simulada_seq,
                classe=classe,
                titulo=titulo,
                x=x,
                y=y,
                largura=largura,
                altura=altura,
                x_cliente=x,
                y_cliente=y,
                largura_cliente=largura,
                altura_cliente=altura,
                minimizada=minimizada,
            )
            self._janelas[janela.id] = janela
            self._ordem.append(janela.id)
            self._empilhamento[janela.id] = len(self._ordem) - 1
            self._aplicar_identificacao(janela)
        # A primeira janela é a ativa.
        self._ativa = self._ordem[0]
        self._janelas[self._ordem[0]].ativa = True
        self._versao += 1

    def _acao_simulada(self, acao: str, janela: Janela, params: dict) -> dict:
        """Aplica a ação ao estado em memória."""
        with self._lock:
            if acao == "ativar":
                if janela.minimizada:
                    janela.minimizada = False
                for outra in self._janelas.values():
                    outra.ativa = False
                janela.ativa = True
                self._ativa = janela.id
                self._empilhamento[janela.id] = len(self._janelas)
                janela.empilhamento = self._empilhamento[janela.id]
                feito = "ativou"
            elif acao == "minimizar":
                janela.minimizada = True
                feito = "minimizou"
            elif acao == "restaurar":
                janela.minimizada = False
                janela.maximizada = False
                feito = "restaurou"
            elif acao == "fechar":
                self._janelas.pop(janela.id, None)
                if janela.id in self._ordem:
                    self._ordem.remove(janela.id)
                self._empilhamento.pop(janela.id, None)
                if self._ativa == janela.id:
                    self._ativa = None
                feito = "fechou"
            elif acao == "maximizar":
                janela.maximizada = True
                feito = "maximizou"
            elif acao == "desmaximizar":
                janela.maximizada = False
                feito = "desmaximizou"
            elif acao == "alternar_maximizar":
                janela.maximizada = not janela.maximizada
                feito = "alternou maximização"
            elif acao == "tela_cheia":
                janela.tela_cheia = not janela.tela_cheia
                feito = "alternou tela cheia"
            elif acao == "mover":
                try:
                    janela.x = int(params["x"])
                    janela.y = int(params["y"])
                    janela.largura = int(params["largura"])
                    janela.altura = int(params["altura"])
                except (KeyError, TypeError, ValueError):
                    return {
                        "ok": False,
                        "erro": "x, y, largura e altura são obrigatórios",
                    }
                janela.x_cliente = janela.x
                janela.y_cliente = janela.y
                janela.largura_cliente = janela.largura
                janela.altura_cliente = janela.altura
                feito = "moveu"
            elif acao == "encaixar":
                zona = params.get("zona")
                monitor = params.get("monitor")
                if monitor is None:
                    monitor = janela.monitor
                try:
                    monitor = int(monitor)
                    folga = int(params.get("folga", FOLGA_PADRAO))
                except (TypeError, ValueError):
                    return {"ok": False, "erro": "monitor ou folga inválidos"}
                util = self._area_util_de(monitor)
                if util is None:
                    return {"ok": False, "erro": "monitor inexistente"}
                alvo = next(
                    (
                        z
                        for z in _calcular_zonas(util, monitor, folga)
                        if z["id"] == zona
                    ),
                    None,
                )
                if alvo is None:
                    return {"ok": False, "erro": f"zona desconhecida: {zona}"}
                if zona == "maximizar":
                    janela.maximizada = True
                    feito = "maximizou"
                else:
                    janela.x = alvo["x"]
                    janela.y = alvo["y"]
                    janela.largura = alvo["largura"]
                    janela.altura = alvo["altura"]
                    janela.x_cliente = janela.x
                    janela.y_cliente = janela.y
                    janela.largura_cliente = janela.largura
                    janela.altura_cliente = janela.altura
                    feito = "encaixou"
            else:
                return {"ok": False, "erro": f"ação desconhecida: {acao}"}
        self._marcar_mudanca()
        return {"ok": True, "feito": feito}

    def simular_abrir(self, classe: str, titulo: str = "") -> str:
        """Abre uma janela no estado simulado. Devolve o id."""
        if not self._simulado:
            raise ErroX11("simular_abrir só funciona no modo simulado")
        with self._lock:
            self._janela_simulada_seq += 1
            janela = Janela(
                id=self._janela_simulada_seq,
                classe=classe,
                titulo=titulo,
                x=100,
                y=100,
                largura=800,
                altura=600,
                x_cliente=100,
                y_cliente=100,
                largura_cliente=800,
                altura_cliente=600,
            )
            self._janelas[janela.id] = janela
            self._ordem.append(janela.id)
            self._empilhamento[janela.id] = len(self._ordem) - 1
            janela.empilhamento = self._empilhamento[janela.id]
            self._aplicar_identificacao(janela)
        self._marcar_mudanca()
        return f"0x{janela.id:08x}"

    def simular_fechar(self, id: str) -> bool:
        """Fecha uma janela do estado simulado."""
        if not self._simulado:
            raise ErroX11("simular_fechar só funciona no modo simulado")
        if not isinstance(id, str) or not RE_ID_JANELA.match(id):
            return False
        alvo = int(id, 16)
        with self._lock:
            if alvo not in self._janelas:
                return False
            self._janelas.pop(alvo)
            if alvo in self._ordem:
                self._ordem.remove(alvo)
            self._empilhamento.pop(alvo, None)
            if self._ativa == alvo:
                self._ativa = None
        self._marcar_mudanca()
        return True

    # -- escuta -------------------------------------------------------------

    def _laco(self) -> None:
        """Laço principal da thread de escuta."""
        while not self._parar.is_set():
            try:
                if self._display_escuta is None:
                    if not self._conectar():
                        self._parar.wait(RECONEXAO_SEGUNDOS)
                        continue
                display = self._display_escuta
                assert display is not None
                evento = display.proximo_evento(timeout=INTERVALO_GEOMETRIA)
                if evento is not None:
                    self._processar_evento(evento)
                # Com eventos chegando sem parar (arraste), a posição absoluta também
                # precisa andar: a função já limita a taxa a uma leitura a cada 50 ms.
                self._atualizar_geometrias_pendentes()
            except ConexaoPerdida:
                log.warning("conexão com o X perdida; tentando reconectar")
                self._marcar_indisponivel()
                self._parar.wait(RECONEXAO_SEGUNDOS)
            except ErroX11 as erro:
                log.warning("erro do X na escuta: %s", erro)
                self._marcar_indisponivel()
                self._parar.wait(RECONEXAO_SEGUNDOS)
            except Exception:
                log.exception("falha inesperada na thread de escuta")
                self._parar.wait(1.0)

    def _conectar(self) -> bool:
        """Abre as conexões e carrega o estado inicial."""
        try:
            escuta = x11.Display.abrir(self._display)
            acao = x11.Display.abrir(self._display)
        except ErroX11 as erro:
            log.warning("não foi possível conectar ao servidor X: %s", erro)
            self._marcar_indisponivel()
            return False
        with self._lock_acao:
            antiga, self._display_acao = self._display_acao, acao
        if antiga is not None:
            try:
                antiga.fechar()
            except Exception:
                pass
        with self._lock:
            self._display_escuta = escuta
            self._disponivel = True
        try:
            self._carregar_estado_inicial(escuta)
            self._selecionar_eventos(escuta)
            self._randr_base = escuta.assinar_mudancas_de_monitor()
        except ErroX11 as erro:
            log.warning("falha ao carregar o estado inicial: %s", erro)
        log.info("motor do ambiente conectado")
        return True

    def _selecionar_eventos(self, display: x11.Display) -> None:
        """Assina os eventos que interessam na raiz e em cada cliente."""
        display.selecionar_eventos(
            display.raiz, x11.PropertyChangeMask | x11.SubstructureNotifyMask
        )
        with self._lock:
            clientes = list(self._janelas)
        for janela in clientes:
            try:
                display.selecionar_eventos(
                    janela, x11.PropertyChangeMask | x11.StructureNotifyMask
                )
            except ErroX11:
                # A janela pode ter fechado entre a leitura e a seleção.
                continue

    def _carregar_estado_inicial(self, display: x11.Display) -> None:
        """Lê o estado atual do servidor X."""
        raiz = display.raiz
        self._ler_monitores(display)
        with self._lock:
            self._num_mesas = max(
                1, (display.prop_cardinais(raiz, A_NUMBER_OF_DESKTOPS) or [1])[0]
            )
            desktops = display.prop_cardinais(raiz, A_CURRENT_DESKTOP)
            self._mesa_atual = desktops[0] if desktops else 0
            self._ler_workarea(display)
            clientes = display.prop_janelas(raiz, A_CLIENT_LIST)
            pilha = display.prop_janelas(raiz, A_CLIENT_LIST_STACKING)
            ativas = display.prop_janelas(raiz, A_ACTIVE_WINDOW)
            self._ativa = ativas[0] if ativas else None
            self._empilhamento = {janela: i for i, janela in enumerate(pilha)}
            self._ordem = list(clientes)
        for janela in clientes:
            self._atualizar_janela(display, janela, completa=True)
        self._marcar_mudanca()

    def _processar_evento(self, evento: x11.Evento) -> None:
        """Aplica um evento ao cache."""
        if evento.tipo == "property":
            self._processar_propriedade(evento)
        elif evento.tipo == "configure":
            self._processar_configure(evento)
        elif evento.tipo == "create":
            self._processar_create(evento)
        elif evento.tipo == "destroy":
            with self._lock:
                self._janelas.pop(evento.janela, None)
                if evento.janela in self._ordem:
                    self._ordem.remove(evento.janela)
                self._empilhamento.pop(evento.janela, None)
            self._marcar_mudanca()
        elif evento.tipo == "map":
            # Num WM real, o que é mapeado na raiz são as molduras, menus, dicas e
            # popups (override-redirect), não os clientes. Cliente é só quem o WM
            # põe em _NET_CLIENT_LIST, e essa mudança chega como PropertyNotify.
            return
        elif (
            evento.tipo == "outro"
            and self._randr_base
            and evento.codigo in (self._randr_base, self._randr_base + 1)
        ):
            # Evento do RandR: os monitores podem ter mudado.
            display = self._display_escuta
            if display is not None:
                self._ler_monitores(display)
                self._marcar_mudanca()

    def _processar_propriedade(self, evento: x11.Evento) -> None:
        """Reage a uma mudança de propriedade."""
        display = self._display_escuta
        if display is None:
            return
        raiz = display.raiz
        nome = self._nome_atomo(display, evento.atom)
        if evento.janela == raiz:
            if nome == A_CLIENT_LIST:
                self._ler_lista_clientes(display)
            elif nome == A_CLIENT_LIST_STACKING:
                self._ler_empilhamento(display)
            elif nome == A_ACTIVE_WINDOW:
                self._ler_ativa(display)
            elif nome == A_WORKAREA:
                with self._lock:
                    self._ler_workarea(display)
                self._marcar_mudanca()
            elif nome == A_CURRENT_DESKTOP:
                with self._lock:
                    desktops = display.prop_cardinais(raiz, A_CURRENT_DESKTOP)
                    self._mesa_atual = desktops[0] if desktops else 0
                self._marcar_mudanca()
            elif nome == A_NUMBER_OF_DESKTOPS:
                with self._lock:
                    self._num_mesas = max(
                        1,
                        (display.prop_cardinais(raiz, A_NUMBER_OF_DESKTOPS) or [1])[0],
                    )
                self._marcar_mudanca()
            return
        # Propriedade de uma janela cliente: relemos só a que mudou.
        with self._lock:
            janela = self._janelas.get(evento.janela)
        if janela is None:
            return
        self._atualizar_janela(
            display, evento.janela, completa=False, propriedade=nome
        )
        self._marcar_mudanca()

    def _processar_configure(self, evento: x11.Evento) -> None:
        """Configuração da janela: a geometria do cliente mudou."""
        with self._lock:
            janela = self._janelas.get(evento.janela)
        if janela is None:
            return
        # O ConfigureNotify traz o tamanho do cliente, que é exato. A
        # posição, porém, é relativa ao pai (que sob um WM com moldura é a
        # moldura, não a raiz), então a posição absoluta é lida do X com
        # periodicidade limitada.
        with self._lock:
            janela.largura_cliente = evento.largura
            janela.altura_cliente = evento.altura
            self._recalcular_externo(janela)
            self._pendente_geometria.add(evento.janela)
        self._marcar_mudanca()

    def _atualizar_geometrias_pendentes(self) -> None:
        """Lê a posição absoluta das janelas que mudaram de tamanho."""
        agora = time.monotonic()
        with self._lock:
            if agora < self._proxima_geometria:
                return
            pendentes = list(self._pendente_geometria)
            self._pendente_geometria.clear()
            self._proxima_geometria = agora + INTERVALO_GEOMETRIA
        display = self._display_escuta
        if display is None:
            return
        for janela in pendentes:
            try:
                x, y, largura, altura = display.geometria(janela)
            except ErroX11:
                continue
            with self._lock:
                alvo = self._janelas.get(janela)
                if alvo is None:
                    continue
                alvo.x_cliente = x
                alvo.y_cliente = y
                if largura:
                    alvo.largura_cliente = largura
                if altura:
                    alvo.altura_cliente = altura
                self._recalcular_externo(alvo)

    def _processar_create(self, evento: x11.Evento) -> None:
        """Nova janela criada: pode ser um cliente em breve."""
        display = self._display_escuta
        if display is None:
            return
        try:
            display.selecionar_eventos(
                evento.janela, x11.PropertyChangeMask | x11.StructureNotifyMask
            )
        except ErroX11:
            pass

    def _ler_lista_clientes(self, display: x11.Display) -> None:
        """Relê ``_NET_CLIENT_LIST`` e sincroniza o cache."""
        clientes = display.prop_janelas(display.raiz, A_CLIENT_LIST)
        with self._lock:
            self._ordem = list(clientes)
            existentes = set(self._janelas)
        for janela in clientes:
            if janela not in existentes:
                self._atualizar_janela(display, janela, completa=True)
            try:
                display.selecionar_eventos(
                    janela, x11.PropertyChangeMask | x11.StructureNotifyMask
                )
            except ErroX11:
                continue
        with self._lock:
            removidas = [j for j in self._janelas if j not in set(clientes)]
            for janela in removidas:
                self._janelas.pop(janela, None)
                self._empilhamento.pop(janela, None)
        self._marcar_mudanca()

    def _ler_empilhamento(self, display: x11.Display) -> None:
        pilha = display.prop_janelas(display.raiz, A_CLIENT_LIST_STACKING)
        with self._lock:
            self._empilhamento = {janela: i for i, janela in enumerate(pilha)}
            for indice, janela in enumerate(pilha):
                alvo = self._janelas.get(janela)
                if alvo is not None:
                    alvo.empilhamento = indice
        self._marcar_mudanca()

    def _ler_ativa(self, display: x11.Display) -> None:
        ativas = display.prop_janelas(display.raiz, A_ACTIVE_WINDOW)
        alvo = ativas[0] if ativas else None
        with self._lock:
            self._ativa = alvo
            for janela in self._janelas.values():
                janela.ativa = janela.id == alvo
        self._marcar_mudanca()

    def _ler_workarea(self, display: x11.Display) -> None:
        """Lê ``_NET_WORKAREA`` (x, y, largura, altura por mesa)."""
        valores = display.prop_cardinais(display.raiz, A_WORKAREA)
        self._workarea = [
            (valores[i], valores[i + 1], valores[i + 2], valores[i + 3])
            for i in range(0, len(valores) - 3, 4)
        ]

    def _ler_monitores(self, display: x11.Display) -> None:
        with self._lock:
            self._monitores = display.monitores()
            self._recalcular_monitores()

    def _recalcular_monitores(self) -> None:
        """Atualiza o índice de monitor de cada janela."""
        for janela in self._janelas.values():
            janela.monitor = self._monitor_de(janela)

    def _monitor_de(self, janela: Janela) -> int:
        """Índice do monitor que contém o centro da janela."""
        if not self._monitores:
            return 0
        centro_x = janela.x_cliente + janela.largura_cliente // 2
        centro_y = janela.y_cliente + janela.altura_cliente // 2
        for indice, monitor in enumerate(self._monitores):
            if (
                monitor["x"] <= centro_x < monitor["x"] + monitor["largura"]
                and monitor["y"] <= centro_y < monitor["y"] + monitor["altura"]
            ):
                return indice
        return 0

    def _atualizar_janela(
        self,
        display: x11.Display,
        id: int,
        completa: bool,
        propriedade: str | None = None,
    ) -> None:
        """Relê as propriedades de uma janela.

        Com ``completa`` lê tudo; senão lê apenas ``propriedade`` (para não
        reler o mundo a cada ``PropertyNotify``).
        """
        with self._lock:
            janela = self._janelas.get(id)
            if janela is None:
                if id not in self._ordem:
                    # Não é cliente (moldura, menu, dica): nunca entra na lista.
                    return
                janela = Janela(id=id)
                self._janelas[id] = janela

        if completa or propriedade is None:
            self._ler_identidade(display, janela)
            self._ler_estados(display, janela)
            self._ler_moldura(display, janela)
            self._ler_icone(display, janela)
            self._ler_geometria(display, janela)
            self._ler_mesa(display, janela)
            self._ler_picante(display, janela)
            self._ler_exclusoes(display, janela)
        else:
            if propriedade in (A_WM_NAME, "WM_NAME", A_CLASS):
                self._ler_identidade(display, janela)
            elif propriedade == A_WM_STATE:
                self._ler_estados(display, janela)
                self._ler_exclusoes(display, janela)
            elif propriedade == A_FRAME_EXTENTS:
                self._ler_moldura(display, janela)
            elif propriedade == A_WM_ICON:
                self._ler_icone(display, janela)
            elif propriedade == A_WM_DESKTOP:
                self._ler_mesa(display, janela)
            elif propriedade == A_HINTS:
                self._ler_picante(display, janela)
            elif propriedade in (A_WM_WINDOW_TYPE, A_TRANSIENT_FOR):
                self._ler_exclusoes(display, janela)

        with self._lock:
            self._recalcular_externo(janela)
            self._aplicar_identificacao(janela)
            janela.empilhamento = self._empilhamento.get(id, janela.empilhamento)

    def _ler_identidade(self, display: x11.Display, janela: Janela) -> None:
        res_name, res_class = display.wm_class(janela.id)
        titulo = display.prop_texto(janela.id, A_WM_NAME)
        if not titulo:
            titulo = display.prop_texto(janela.id, "WM_NAME")
        with self._lock:
            janela.classe = f"{res_name}.{res_class}" if res_class else res_name
            janela.titulo = titulo or ""
            pids = display.prop_cardinais(janela.id, A_WM_PID)
            janela.pid = pids[0] if pids else 0

    def _ler_estados(self, display: x11.Display, janela: Janela) -> None:
        estados = display.prop_atomos(janela.id, A_WM_STATE)
        with self._lock:
            janela.maximizada = (
                display.atom(A_STATE_MAXIMIZED_VERT) in estados
                and display.atom(A_STATE_MAXIMIZED_HORZ) in estados
            )
            janela.tela_cheia = display.atom(A_STATE_FULLSCREEN) in estados
            janela.minimizada = display.atom(A_STATE_HIDDEN) in estados
            janela.urgente_ewmh = display.atom(A_STATE_DEMANDS_ATTENTION) in estados
            janela.urgente = janela.urgente_ewmh or janela.urgente_hints

    def _ler_moldura(self, display: x11.Display, janela: Janela) -> None:
        extents = display.prop_cardinais(janela.id, A_FRAME_EXTENTS)
        with self._lock:
            if len(extents) >= 4:
                janela.moldura = (
                    _sem_borda(extents[0]),
                    _sem_borda(extents[1]),
                    _sem_borda(extents[2]),
                    _sem_borda(extents[3]),
                )

    def _ler_geometria(self, display: x11.Display, janela: Janela) -> None:
        try:
            x, y, largura, altura = display.geometria(janela.id)
        except ErroX11:
            return
        with self._lock:
            janela.x_cliente = x
            janela.y_cliente = y
            janela.largura_cliente = largura
            janela.altura_cliente = altura

    def _ler_mesa(self, display: x11.Display, janela: Janela) -> None:
        mesas = display.prop_cardinais(janela.id, A_WM_DESKTOP)
        with self._lock:
            janela.mesa = mesas[0] if mesas else self._mesa_atual

    def _ler_picante(self, display: x11.Display, janela: Janela) -> None:
        """Bit de urgência de ``WM_HINTS`` (Xh)."""
        hints = display.prop_cardinais(janela.id, A_HINTS)
        with self._lock:
            janela.urgente_hints = bool(hints and (hints[0] & BIT_URGENCIA_WM_HINTS))
            janela.urgente = janela.urgente_ewmh or janela.urgente_hints

    def _ler_exclusoes(self, display: x11.Display, janela: Janela) -> None:
        """Lê as propriedades que decidem se a janela entra na barra."""
        tipos = display.prop_atomos(janela.id, A_WM_WINDOW_TYPE)
        estados = display.prop_atomos(janela.id, A_WM_STATE)
        transiente = bool(display.prop_cardinais(janela.id, A_TRANSIENT_FOR))
        with self._lock:
            # Tipo da janela: sem o atributo, consideramos NORMAL.
            janela.tipo_normal = (not tipos) or (
                display.atom(A_TYPE_NORMAL) in tipos
            )
            janela.skip_taskbar = display.atom(A_STATE_SKIP_TASKBAR) in estados
            janela.transiente = transiente

    def _ler_icone(self, display: x11.Display, janela: Janela) -> None:
        """Lê ``_NET_WM_ICON`` e converte para PNG (se houver Pillow)."""
        dados = display.prop_cardinais(janela.id, A_WM_ICON)
        if not dados:
            with self._lock:
                janela.hash_icone = ""
                janela.png_icone = None
            return
        bruto = b"".join(d.to_bytes(4, "little", signed=False) for d in dados)
        hash_icone = hashlib.sha1(bruto).hexdigest()
        chave = (janela.id, hash_icone)
        with self._lock:
            janela.hash_icone = hash_icone
            em_cache = self._cache_icones.get(chave)
        if em_cache is not None:
            with self._lock:
                # Reordena para manter a ordem LRU do cache.
                self._cache_icones.pop(chave, None)
                self._cache_icones[chave] = em_cache
                janela.png_icone = em_cache
            return
        png = _icone_para_png(dados)
        with self._lock:
            self._cache_icones[chave] = png  # type: ignore[assignment]
            while len(self._cache_icones) > TAMANHO_CACHE_ICONES:
                self._cache_icones.pop(next(iter(self._cache_icones)))
            janela.png_icone = png

    def _aplicar_identificacao(self, janela: Janela) -> None:
        """Aplica o callback ``identificar`` para nome e ícone."""
        if self._identificar is not None:
            try:
                nome, icone = self._identificar(janela.classe, janela.titulo)
            except Exception:
                log.exception("falha no callback identificar")
                nome, icone = _nome_padrao(janela.classe), "app"
        else:
            nome, icone = _nome_padrao(janela.classe), "app"
        janela.nome = nome or janela.classe
        janela.icone = icone or "app"
        janela.icone_url = (
            f"/api/os/ambiente/icone/0x{janela.id:08x}?v={janela.hash_icone[:8]}"
            if janela.hash_icone
            else ""
        )

    def _recalcular_externo(self, janela: Janela) -> None:
        """Deriva o retângulo externo (com moldura) do retângulo do cliente."""
        esquerda, direita, cima, baixo = janela.moldura
        janela.x = janela.x_cliente - esquerda
        janela.y = janela.y_cliente - cima
        janela.largura = janela.largura_cliente + esquerda + direita
        janela.altura = janela.altura_cliente + cima + baixo
        janela.monitor = self._monitor_de(janela)

    def _deve_listar(self, janela: Janela) -> bool:
        """Aplica as regras de exclusão da lista da barra."""
        with self._lock:
            if not janela.tipo_normal or janela.skip_taskbar or janela.transiente:
                return False
            classe = janela.classe.lower()
            if "athenasystem" in classe or "athenacamada" in classe:
                return False
        if self._ignorar is not None:
            try:
                if self._ignorar(janela.copia_publica()):
                    return False
            except Exception:
                log.exception("falha no callback ignorar")
        return True

    def _marcar_indisponivel(self) -> None:
        """Perdeu a conexão: zera o estado e avisa os assinantes."""
        self._descartar_display_acao()
        with self._lock:
            self._disponivel = False
            if self._display_escuta is not None:
                try:
                    self._display_escuta.fechar()
                except Exception:
                    pass
            self._display_escuta = None
            self._janelas.clear()
            self._ordem.clear()
            self._empilhamento.clear()
            self._ativa = None
            self._pendente_geometria.clear()
        self._marcar_mudanca()

    def _nome_atomo(self, display: x11.Display, atom: int) -> str:
        """Nome do átomo, com cache por display para não repetir chamadas."""
        cache = getattr(display, "_cache_nomes", None)
        if cache is None:
            cache = {}
            setattr(display, "_cache_nomes", cache)
        nome = cache.get(atom)
        if nome is None:
            try:
                nome = display.nome_atomo(atom)
            except ErroX11:
                return ""
            cache[atom] = nome
        return nome


# ---------------------------------------------------------------------------
# Zonas de encaixe
# ---------------------------------------------------------------------------


def _calcular_zonas(
    util: tuple[int, int, int, int], monitor: int, folga: int = FOLGA_PADRAO
) -> list[dict]:
    """Calcula as zonas de encaixe dentro da área útil de um monitor.

    A ``folga`` é aplicada nas bordas da área útil e entre zonas vizinhas,
    de modo que duas zonas lado a lado fiquem com exatamente ``folga`` pixels
    entre si. O arredondamento é inteiro e fecha sem sobrar nem faltar
    pixel: as sobras da divisão vão para as últimas colunas/linhas.
    """
    ax, ay, aw, ah = util
    folga = max(0, folga)
    # Área interna: a área útil sem a folga das bordas.
    ix = ax + folga
    iy = ay + folga
    iw = max(1, aw - 2 * folga)
    ih = max(1, ah - 2 * folga)

    def divisao(total: int, partes: int) -> list[int]:
        """Divide ``total`` em ``partes`` inteiros, com sobras ao final."""
        if partes <= 0:
            return []
        base = total // partes
        resto = total - base * partes
        return [
            base + (1 if indice >= partes - resto else 0) for indice in range(partes)
        ]

    # Grade de 3 colunas: base dos terços e dos dois-terços.
    colunas3 = divisao(iw - 2 * folga, 3)
    # Grade de 2 colunas: base das metades e dos quartos.
    colunas2 = divisao(iw - folga, 2)
    # Grade de 2 linhas: base dos quartos.
    linhas2 = divisao(ih - folga, 2)

    def x_de(indice: int, colunas: list[int]) -> int:
        """X absoluto da coluna ``indice`` de uma grade."""
        return ix + sum(colunas[:indice]) + indice * folga

    zonas: list[dict] = []

    def add(
        zona_id: str, rotulo: str, x: int, y: int, largura: int, altura: int
    ) -> None:
        zonas.append(
            {
                "id": zona_id,
                "rotulo": rotulo,
                "monitor": monitor,
                "x": x,
                "y": y,
                "largura": largura,
                "altura": altura,
            }
        )

    # Metades.
    add("metade-esquerda", "Metade esquerda", x_de(0, colunas2), iy, colunas2[0], ih)
    add("metade-direita", "Metade direita", x_de(1, colunas2), iy, colunas2[1], ih)

    # Terços.
    for indice in range(3):
        add(
            f"terco-{indice + 1}",
            f"Terço {indice + 1}",
            x_de(indice, colunas3),
            iy,
            colunas3[indice],
            ih,
        )

    # Dois terços: 2/3 de largura, alinhado com a grade dos terços.
    largura_2tercos_esq = colunas3[0] + folga + colunas3[1]
    largura_2tercos_dir = colunas3[1] + folga + colunas3[2]
    add(
        "dois-tercos-esquerda",
        "Dois terços à esquerda",
        ix,
        iy,
        largura_2tercos_esq,
        ih,
    )
    add(
        "dois-tercos-direita",
        "Dois terços à direita",
        x_de(1, colunas3),
        iy,
        largura_2tercos_dir,
        ih,
    )

    # Quatro quartos.
    add(
        "quarto-sup-esq",
        "Quarto superior esquerdo",
        x_de(0, colunas2),
        iy,
        colunas2[0],
        linhas2[0],
    )
    add(
        "quarto-sup-dir",
        "Quarto superior direito",
        x_de(1, colunas2),
        iy,
        colunas2[1],
        linhas2[0],
    )
    add(
        "quarto-inf-esq",
        "Quarto inferior esquerdo",
        x_de(0, colunas2),
        iy + linhas2[0] + folga,
        colunas2[0],
        linhas2[1],
    )
    add(
        "quarto-inf-dir",
        "Quarto inferior direito",
        x_de(1, colunas2),
        iy + linhas2[0] + folga,
        colunas2[1],
        linhas2[1],
    )

    # Centro: 64% da largura e 78% da altura, centralizado.
    largura_centro = max(1, int(iw * 0.64))
    altura_centro = max(1, int(ih * 0.78))
    add(
        "centro",
        "Centralizar",
        ix + (iw - largura_centro) // 2,
        iy + (ih - altura_centro) // 2,
        largura_centro,
        altura_centro,
    )

    # Maximizar não tem retângulo: vira a ação ``maximizar``.
    add("maximizar", "Maximizar", 0, 0, 0, 0)
    return zonas


# ---------------------------------------------------------------------------
# Ícones
# ---------------------------------------------------------------------------


def _icone_para_png(dados: list[int]) -> bytes | None:
    """Converte ``_NET_WM_ICON`` (ARGB) em PNG.

    O formato é uma sequência de blocos ``[largura, altura, ARGB...]``. Cada
    pixel é um CARDINAL com A no byte mais significativo. Os valores não são
    pré-multiplicados, o que torna a conversão para RGBA direta.

    Escolhemos o menor ícone com lado >= 64; se não houver nenhum, o maior
    disponível. Ícones acima de 1024x1024 são ignorados por segurança.
    """
    try:
        from PIL import Image
    except ImportError:
        return None
    if not dados:
        return None

    # Percorre os blocos e guarda os candidatos válidos.
    candidatos: list[tuple[int, int, list[int]]] = []
    indice = 0
    total = len(dados)
    while indice + 1 < total:
        largura = _sem_borda(dados[indice])
        altura = _sem_borda(dados[indice + 1])
        indice += 2
        if largura <= 0 or altura <= 0:
            break
        if largura > TAMANHO_ICONE_MAXIMO or altura > TAMANHO_ICONE_MAXIMO:
            # Ícone absurdo: aborta em vez de alocar memória.
            break
        quantidade = largura * altura
        if indice + quantidade > total:
            break
        candidatos.append(
            (largura, altura, dados[indice : indice + quantidade])
        )
        indice += quantidade
    if not candidatos:
        return None

    def lado(candidato: tuple[int, int, list[int]]) -> int:
        return max(candidato[0], candidato[1])

    grandes = [c for c in candidatos if lado(c) >= TAMANHO_ICONE_MINIMO]
    if grandes:
        escolhido = min(grandes, key=lambda c: (lado(c), c[0] * c[1]))
    else:
        escolhido = max(candidatos, key=lambda c: (lado(c), c[0] * c[1]))

    largura, altura, pixels = escolhido
    rgba = bytearray(largura * altura * 4)
    for posicao, valor in enumerate(pixels):
        valor = _sem_borda(valor)
        destino = posicao * 4
        rgba[destino] = (valor >> 16) & 0xFF
        rgba[destino + 1] = (valor >> 8) & 0xFF
        rgba[destino + 2] = valor & 0xFF
        rgba[destino + 3] = (valor >> 24) & 0xFF
    try:
        import io

        imagem = Image.frombytes("RGBA", (largura, altura), bytes(rgba))
        buffer = io.BytesIO()
        imagem.save(buffer, format="PNG")
        return buffer.getvalue()
    except Exception:
        log.exception("falha ao converter ícone para PNG")
        return None
