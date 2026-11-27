"""Binding mínimo e seguro de ``libX11.so.6`` via ``ctypes``.

Por que ctypes e não python-xlib/xcffib: o projeto roda numa sessão Debian 13
sem garantia de acesso ao pip, e a ``libX11`` está sempre presente quando há
servidor X. Tudo aqui é apenas um bindings fino -- nenhuma política de
gerenciamento de janelas vive aqui.

Decisões de projeto que valem um comentário porque não são óbvias:

* **Propriedades em formato 32 ocupam 8 bytes por item.** O Xlib converte
  propriedades ``format=32`` para uma lista de ``long`` na memória do cliente
  (64 bits em x86_64), e não para ``int`` de 4 bytes. Ler com ``c_uint32``
  embaralha os valores silenciosamente, e *escrever* com ``c_uint32`` também:
  o Xlib lê o buffer de origem como ``long`` e descarta a metade alta. Por
  isso todo acesso a formato 32 neste módulo passa por ``c_long`` e mascara
  com ``0xFFFFFFFF`` na leitura. (Verificado empiricamente contra o Xorg.)
* **Erros do X nunca derrubam o processo.** ``BadWindow``/``BadMatch``/
  ``BadDrawable`` acontecem o tempo todo quando uma janela fecha no meio de
  uma leitura. O tratador próprio registra o último erro e devolve 0.
* **Erro de E/S é raro e fatal para a conexão.** O tratador de E/S do Xlib
  padrão chama ``exit()``. Aqui ele apenas marca a conexão como perdida; as
  funções de alto nível conferem a marca depois de cada chamada e levantam
  ``ConexaoPerdida``. Detalhe importante: o Xlib **não** permite que o
  tratador de E/S volte ao chamador de forma segura, então a técnica "flag +
  verificação posterior" é a que sobra -- e por isso a flag é conferida em
  *todas* as operações que passam pela conexão.
* **Um ``Display`` por thread.** O Xlib só é thread-safe no sentido de
  ``XInitThreads``; ainda assim, misturar threads sobre a mesma conexão é
  fonte de corrupção silenciosa. O motor do projeto mantém uma conexão
  exclusiva para a escuta e outra para as ações.
"""

from __future__ import annotations

import ctypes
import ctypes.util
import logging
import os
import select
import socket
import threading
from collections import deque
from dataclasses import dataclass, field
from typing import Iterable, Sequence

log = logging.getLogger("athena.ambiente")


# ---------------------------------------------------------------------------
# Erros
# ---------------------------------------------------------------------------


class ErroX11(Exception):
    """Erro genérico envolvendo o servidor X."""


class ConexaoPerdida(ErroX11):
    """A conexão com o servidor X foi perdida (servidor caiu, socket fechado)."""


# ---------------------------------------------------------------------------
# Carregamento da biblioteca
# ---------------------------------------------------------------------------


def _carregar_lib(nomes: Sequence[str]) -> ctypes.CDLL:
    """Carrega a primeira biblioteca disponível da lista de nomes."""
    for nome in nomes:
        try:
            return ctypes.CDLL(nome)
        except OSError:
            continue
    encontrado = ctypes.util.find_library("X11")
    if encontrado:
        try:
            return ctypes.CDLL(encontrado)
        except OSError:
            pass
    raise ErroX11(
        "não foi possível carregar libX11.so.6; a sessão X precisa estar ativa"
    )


X11 = _carregar_lib(("libX11.so.6", "libX11.so"))
Xrandr: ctypes.CDLL | None
try:
    Xrandr = ctypes.CDLL("libXrandr.so.2")
except OSError:  # pragma: no cover - depende do ambiente
    Xrandr = None


# ---------------------------------------------------------------------------
# Constantes do protocolo
# ---------------------------------------------------------------------------

Success = 0

# ``XGetGeometry`` e ``XTranslateCoordinates`` não seguem a convenção do
# resto da API: devolvem 1 em caso de sucesso e 0 em caso de falha. A
# confusão entre os dois é sutil e produz geometria zerada sem erro visível.
GeometriaOk = 1

# Máscaras de evento (X.h).
NoEventMask = 0
KeyPressMask = 1 << 0
ButtonPressMask = 1 << 2
EnterWindowMask = 1 << 4
LeaveWindowMask = 1 << 5
ExposureMask = 1 << 15
StructureNotifyMask = 1 << 17
SubstructureNotifyMask = 1 << 19
SubstructureRedirectMask = 1 << 20
FocusChangeMask = 1 << 21
PropertyChangeMask = 1 << 22

# Tipos de evento.
CreateNotify = 16
DestroyNotify = 17
UnmapNotify = 18
MapNotify = 19
MapRequest = 20
ReparentNotify = 21
ConfigureNotify = 22
ConfigureRequest = 23
PropertyNotify = 28
ClientMessage = 33

# Estados de PropertyNotify.
PropertyNewValue = 0
PropertyDelete = 1

# Modos de alteração de propriedade.
PropModeReplace = 0
PropModePrepend = 1
PropModeAppend = 2

# Modos de ``XEventsQueued``.
QueuedAlready = 0
QueuedAfterReading = 1

AnyPropertyType = 0

# Valores especiais de tempo.
CurrentTime = 0

# Modos de foco (X.h).
RevertToParent = 2

# Gravidade estática (EWMH, seção 4.2): o WM posiciona a janela pela
# coordenada absoluta pedida, sem "encaixe" em bordas.
StaticGravity = 10

# Bits de fonte (EWMH, seção 9.11): 1 = aplicação, 2 = pager/barra.
FonteAplicacao = 1
FontePager = 2

# RrandR (randr.h).
RRScreenChangeNotifyMask = 1 << 0

# Bits de presença em _NET_MOVERESIZE_WINDOW (EWMH, seção 4.2).
MOVERESIZE_PRESENTE_X = 1 << 8
MOVERESIZE_PRESENTE_Y = 1 << 9
MOVERESIZE_PRESENTE_LARGURA = 1 << 10
MOVERESIZE_PRESENTE_ALTURA = 1 << 11
MOVERESIZE_FONTE = 1 << 12

# Átomos pré-definidos (Xatom.h).
XA_STRING = 31
XA_ATOM = 4
XA_CARDINAL = 6
XA_WINDOW = 33
XA_WM_CLASS = 67

# Estados de janela do ICCCM (used em WM_CHANGE_STATE).
NormalState = 1
IconicState = 3

# Ações de _NET_WM_STATE (EWMH, seção 5.7).
NetWMStateRemove = 0
NetWMStateAdd = 1
NetWMStateToggle = 2


# ---------------------------------------------------------------------------
# Estruturas -- conferidas byte a byte contra o compilador C.
#
# Os offsets abaixo foram medidos com offsetof() em <X11/Xlib.h> e comparados
# com os que o ctypes produz no mesmo código. They batem exatamente, o que
# importa porque um único deslocamento errado desalinha a leitura de todos os
# eventos seguintes.
# ---------------------------------------------------------------------------


class XAnyEvent(ctypes.Structure):
    _fields_ = [
        ("type", ctypes.c_int),
        ("serial", ctypes.c_ulong),
        ("send_event", ctypes.c_int),
        ("display", ctypes.c_void_p),
        ("window", ctypes.c_ulong),
    ]


class XConfigureEvent(ctypes.Structure):
    _fields_ = [
        ("type", ctypes.c_int),
        ("serial", ctypes.c_ulong),
        ("send_event", ctypes.c_int),
        ("display", ctypes.c_void_p),
        ("event", ctypes.c_ulong),
        ("window", ctypes.c_ulong),
        ("x", ctypes.c_int),
        ("y", ctypes.c_int),
        ("width", ctypes.c_int),
        ("height", ctypes.c_int),
        ("border_width", ctypes.c_int),
        ("above", ctypes.c_ulong),
        ("override_redirect", ctypes.c_int),
    ]


class XCreateWindowEvent(ctypes.Structure):
    _fields_ = [
        ("type", ctypes.c_int),
        ("serial", ctypes.c_ulong),
        ("send_event", ctypes.c_int),
        ("display", ctypes.c_void_p),
        ("parent", ctypes.c_ulong),
        ("window", ctypes.c_ulong),
        ("x", ctypes.c_int),
        ("y", ctypes.c_int),
        ("width", ctypes.c_int),
        ("height", ctypes.c_int),
        ("border_width", ctypes.c_int),
        ("override_redirect", ctypes.c_int),
    ]


class XDestroyWindowEvent(ctypes.Structure):
    _fields_ = [
        ("type", ctypes.c_int),
        ("serial", ctypes.c_ulong),
        ("send_event", ctypes.c_int),
        ("display", ctypes.c_void_p),
        ("event", ctypes.c_ulong),
        ("window", ctypes.c_ulong),
    ]


class XMapEvent(ctypes.Structure):
    _fields_ = [
        ("type", ctypes.c_int),
        ("serial", ctypes.c_ulong),
        ("send_event", ctypes.c_int),
        ("display", ctypes.c_void_p),
        ("event", ctypes.c_ulong),
        ("window", ctypes.c_ulong),
        ("override_redirect", ctypes.c_int),
    ]


class XMapRequestEvent(ctypes.Structure):
    """``MapRequest``: pedido de mapear, entregue ao WM (SubstructureRedirect).

    O layout difere do ``MapNotify`` a partir do quinto campo: aqui o
    quinto é o *pai* da janela e vêm as dimensões pedidas.
    """

    _fields_ = [
        ("type", ctypes.c_int),
        ("serial", ctypes.c_ulong),
        ("send_event", ctypes.c_int),
        ("display", ctypes.c_void_p),
        ("parent", ctypes.c_ulong),
        ("window", ctypes.c_ulong),
        ("x", ctypes.c_int),
        ("y", ctypes.c_int),
        ("largura", ctypes.c_int),
        ("altura", ctypes.c_int),
        ("border_width", ctypes.c_int),
        ("override_redirect", ctypes.c_int),
    ]


class XConfigureRequestEvent(ctypes.Structure):
    """``ConfigureRequest``: pedido de mover/redimensionar, entregue ao WM."""

    _fields_ = [
        ("type", ctypes.c_int),
        ("serial", ctypes.c_ulong),
        ("send_event", ctypes.c_int),
        ("display", ctypes.c_void_p),
        ("event", ctypes.c_ulong),
        ("window", ctypes.c_ulong),
        ("x", ctypes.c_int),
        ("y", ctypes.c_int),
        ("largura", ctypes.c_int),
        ("altura", ctypes.c_int),
        ("border_width", ctypes.c_int),
        ("above", ctypes.c_ulong),
        ("override_redirect", ctypes.c_int),
    ]


class XUnmapEvent(ctypes.Structure):
    _fields_ = [
        ("type", ctypes.c_int),
        ("serial", ctypes.c_ulong),
        ("send_event", ctypes.c_int),
        ("display", ctypes.c_void_p),
        ("event", ctypes.c_ulong),
        ("window", ctypes.c_ulong),
        ("from_configure", ctypes.c_int),
    ]


class XPropertyEvent(ctypes.Structure):
    _fields_ = [
        ("type", ctypes.c_int),
        ("serial", ctypes.c_ulong),
        ("send_event", ctypes.c_int),
        ("display", ctypes.c_void_p),
        ("window", ctypes.c_ulong),
        ("atom", ctypes.c_ulong),
        ("time", ctypes.c_ulong),
        ("state", ctypes.c_int),
    ]


class XClientMessageData(ctypes.Union):
    _fields_ = [
        ("b", ctypes.c_char * 20),
        ("s", ctypes.c_short * 10),
        ("l", ctypes.c_long * 5),
    ]


class XClientMessageEvent(ctypes.Structure):
    _fields_ = [
        ("type", ctypes.c_int),
        ("serial", ctypes.c_ulong),
        ("send_event", ctypes.c_int),
        ("display", ctypes.c_void_p),
        ("window", ctypes.c_ulong),
        ("message_type", ctypes.c_ulong),
        ("format", ctypes.c_int),
        ("data", XClientMessageData),
    ]


class XEvent(ctypes.Union):
    """União de 24 ``long`` (192 bytes em 64 bits), como manda o Xlib."""

    _fields_ = [
        ("type", ctypes.c_int),
        ("xany", XAnyEvent),
        ("xconfigure", XConfigureEvent),
        ("xcreatewindow", XCreateWindowEvent),
        ("xdestroywindow", XDestroyWindowEvent),
        ("xmap", XMapEvent),
        ("xmaprequest", XMapRequestEvent),
        ("xconfigurerequest", XConfigureRequestEvent),
        ("xunmap", XUnmapEvent),
        ("xproperty", XPropertyEvent),
        ("xclient", XClientMessageEvent),
        ("pad", ctypes.c_long * 24),
    ]


class XErrorEvent(ctypes.Structure):
    _fields_ = [
        ("type", ctypes.c_int),
        ("display", ctypes.c_void_p),
        ("resourceid", ctypes.c_ulong),
        ("serial", ctypes.c_ulong),
        ("error_code", ctypes.c_ubyte),
        ("request_code", ctypes.c_ubyte),
        ("minor_code", ctypes.c_ubyte),
    ]


class XRRMonitorInfo(ctypes.Structure):
    _fields_ = [
        ("name", ctypes.c_ulong),
        ("primary", ctypes.c_int),
        ("automatic", ctypes.c_int),
        ("noutput", ctypes.c_int),
        ("x", ctypes.c_int),
        ("y", ctypes.c_int),
        ("width", ctypes.c_int),
        ("height", ctypes.c_int),
        ("mwidth", ctypes.c_int),
        ("mheight", ctypes.c_int),
        ("outputs", ctypes.c_void_p),
    ]


# ---------------------------------------------------------------------------
# Protótipos
# ---------------------------------------------------------------------------

_ERRO_HANDLER = ctypes.CFUNCTYPE(
    ctypes.c_int, ctypes.c_void_p, ctypes.POINTER(XErrorEvent)
)
_IO_HANDLER = ctypes.CFUNCTYPE(ctypes.c_int, ctypes.c_void_p)

X11.XInitThreads.restype = ctypes.c_int
X11.XOpenDisplay.argtypes = [ctypes.c_char_p]
X11.XOpenDisplay.restype = ctypes.c_void_p
X11.XCloseDisplay.argtypes = [ctypes.c_void_p]
X11.XCloseDisplay.restype = ctypes.c_int
X11.XConnectionNumber.argtypes = [ctypes.c_void_p]
X11.XConnectionNumber.restype = ctypes.c_int
X11.XDefaultRootWindow.argtypes = [ctypes.c_void_p]
X11.XDefaultRootWindow.restype = ctypes.c_ulong
X11.XDefaultScreen.argtypes = [ctypes.c_void_p]
X11.XDefaultScreen.restype = ctypes.c_int
X11.XDisplayWidth.argtypes = [ctypes.c_void_p, ctypes.c_int]
X11.XDisplayWidth.restype = ctypes.c_int
X11.XDisplayHeight.argtypes = [ctypes.c_void_p, ctypes.c_int]
X11.XDisplayHeight.restype = ctypes.c_int
X11.XInternAtom.argtypes = [ctypes.c_void_p, ctypes.c_char_p, ctypes.c_int]
X11.XInternAtom.restype = ctypes.c_ulong
X11.XGetAtomName.argtypes = [ctypes.c_void_p, ctypes.c_ulong]
X11.XGetAtomName.restype = ctypes.c_void_p
X11.XFree.argtypes = [ctypes.c_void_p]
X11.XFree.restype = ctypes.c_int
X11.XGetWindowProperty.argtypes = [
    ctypes.c_void_p,
    ctypes.c_ulong,
    ctypes.c_ulong,
    ctypes.c_long,
    ctypes.c_long,
    ctypes.c_int,
    ctypes.c_ulong,
    ctypes.POINTER(ctypes.c_ulong),
    ctypes.POINTER(ctypes.c_int),
    ctypes.POINTER(ctypes.c_ulong),
    ctypes.POINTER(ctypes.c_ulong),
    ctypes.POINTER(ctypes.c_void_p),
]
X11.XGetWindowProperty.restype = ctypes.c_int
X11.XChangeProperty.argtypes = [
    ctypes.c_void_p,
    ctypes.c_ulong,
    ctypes.c_ulong,
    ctypes.c_ulong,
    ctypes.c_int,
    ctypes.c_int,
    ctypes.c_void_p,
    ctypes.c_int,
]
X11.XChangeProperty.restype = ctypes.c_int
X11.XSelectInput.argtypes = [ctypes.c_void_p, ctypes.c_ulong, ctypes.c_long]
X11.XEventsQueued.argtypes = [ctypes.c_void_p, ctypes.c_int]
X11.XEventsQueued.restype = ctypes.c_int
X11.XSelectInput.restype = ctypes.c_int
X11.XNextEvent.argtypes = [ctypes.c_void_p, ctypes.c_void_p]
X11.XNextEvent.restype = ctypes.c_int
X11.XPending.argtypes = [ctypes.c_void_p]
X11.XPending.restype = ctypes.c_int
X11.XSendEvent.argtypes = [
    ctypes.c_void_p,
    ctypes.c_ulong,
    ctypes.c_int,
    ctypes.c_long,
    ctypes.c_void_p,
]
X11.XSendEvent.restype = ctypes.c_int
X11.XIconifyWindow.argtypes = [ctypes.c_void_p, ctypes.c_ulong, ctypes.c_int]
X11.XIconifyWindow.restype = ctypes.c_int
X11.XMapRaised.argtypes = [ctypes.c_void_p, ctypes.c_ulong]
X11.XMapRaised.restype = ctypes.c_int
X11.XMoveResizeWindow.argtypes = [
    ctypes.c_void_p,
    ctypes.c_ulong,
    ctypes.c_int,
    ctypes.c_int,
    ctypes.c_int,
    ctypes.c_int,
]
X11.XMoveResizeWindow.restype = ctypes.c_int
X11.XMapWindow.argtypes = [ctypes.c_void_p, ctypes.c_ulong]
X11.XMapWindow.restype = ctypes.c_int
X11.XSetInputFocus.argtypes = [
    ctypes.c_void_p,
    ctypes.c_ulong,
    ctypes.c_int,
    ctypes.c_ulong,
]
X11.XSetInputFocus.restype = ctypes.c_int
X11.XGetGeometry.argtypes = [
    ctypes.c_void_p,
    ctypes.c_ulong,
    ctypes.POINTER(ctypes.c_ulong),
    ctypes.POINTER(ctypes.c_int),
    ctypes.POINTER(ctypes.c_int),
    ctypes.POINTER(ctypes.c_int),
    ctypes.POINTER(ctypes.c_int),
    ctypes.POINTER(ctypes.c_int),
    ctypes.POINTER(ctypes.c_int),
]
X11.XGetGeometry.restype = ctypes.c_int
X11.XTranslateCoordinates.argtypes = [
    ctypes.c_void_p,
    ctypes.c_ulong,
    ctypes.c_ulong,
    ctypes.c_int,
    ctypes.c_int,
    ctypes.POINTER(ctypes.c_int),
    ctypes.POINTER(ctypes.c_int),
    ctypes.POINTER(ctypes.c_ulong),
]
X11.XTranslateCoordinates.restype = ctypes.c_int
X11.XCreateSimpleWindow.argtypes = [
    ctypes.c_void_p,
    ctypes.c_ulong,
    ctypes.c_int,
    ctypes.c_int,
    ctypes.c_int,
    ctypes.c_int,
    ctypes.c_int,
    ctypes.c_ulong,
    ctypes.c_ulong,
]
X11.XCreateSimpleWindow.restype = ctypes.c_ulong
X11.XDestroyWindow.argtypes = [ctypes.c_void_p, ctypes.c_ulong]
X11.XDestroyWindow.restype = ctypes.c_int
X11.XSync.argtypes = [ctypes.c_void_p, ctypes.c_int]
X11.XSync.restype = ctypes.c_int
X11.XFlush.argtypes = [ctypes.c_void_p]
X11.XFlush.restype = ctypes.c_int
X11.XSetErrorHandler.argtypes = [_ERRO_HANDLER]
X11.XSetErrorHandler.restype = ctypes.c_void_p
X11.XSetIOErrorHandler.argtypes = [_IO_HANDLER]
X11.XSetIOErrorHandler.restype = ctypes.c_void_p

if Xrandr is not None:
    Xrandr.XRRGetMonitors.argtypes = [
        ctypes.c_void_p,
        ctypes.c_ulong,
        ctypes.c_int,
        ctypes.POINTER(ctypes.c_int),
    ]
    Xrandr.XRRGetMonitors.restype = ctypes.POINTER(XRRMonitorInfo)
    Xrandr.XRRFreeMonitors.argtypes = [ctypes.POINTER(XRRMonitorInfo)]
    Xrandr.XRRFreeMonitors.restype = None
    Xrandr.XRRSelectInput.argtypes = [ctypes.c_void_p, ctypes.c_ulong, ctypes.c_int]
    Xrandr.XRRSelectInput.restype = ctypes.c_int
    Xrandr.XRRQueryExtension.argtypes = [
        ctypes.c_void_p,
        ctypes.POINTER(ctypes.c_int),
        ctypes.POINTER(ctypes.c_int),
        ctypes.POINTER(ctypes.c_int),
    ]
    Xrandr.XRRQueryExtension.restype = ctypes.c_int


# ---------------------------------------------------------------------------
# Tratadores de erro
#
# O XSetErrorHandler é *global* ao processo, não por display. O tratador
# recebe o Display* como primeiro argumento, o que permite registrar o erro
# na conexão certa.
# ---------------------------------------------------------------------------

#: Referências aos callbacks -- o coletor de lixo do Python coletaria o
#: objeto ctypes e o Xlib passaria a chamar memória liberada.
_handlers: list[object] = []

_registro_displays: "dict[int, Display]" = {}
_registro_lock = threading.Lock()


def _tratador_erro(display_ptr, evento_ptr) -> int:
    """Registra o último erro do X e devolve 0 (nunca aborta o processo)."""
    try:
        evento = evento_ptr.contents
        with _registro_lock:
            registro = _registro_displays.get(display_ptr or 0)
        if registro is not None:
            registro.registrar_erro(
                codigo=int(evento.error_code),
                requisicao=int(evento.request_code),
                recurso=int(evento.resourceid),
            )
        else:
            log.debug(
                "erro X não atribuído: codigo=%d requisicao=%d recurso=0x%x",
                evento.error_code,
                evento.request_code,
                evento.resourceid,
            )
    except Exception:  # pragma: no cover - nunca propagar de um callback C
        log.debug("falha ao tratar erro do X", exc_info=True)
    return 0


def _tratador_erro_io(display_ptr) -> int:
    """Marca a conexão como perdida em vez de chamar ``exit()``."""
    try:
        with _registro_lock:
            registro = _registro_displays.get(display_ptr or 0)
        if registro is not None:
            registro.marcar_perdida()
        else:
            log.error("erro de E/S do X em uma conexão não registrada")
    except Exception:  # pragma: no cover
        log.debug("falha ao tratar erro de E/S do X", exc_info=True)
    # O Xlib não tolera o retorno do tratador de E/S; Returning is the best
    # we can do -- a flag faz as chamadas seguintes falharem com
    # ConexaoPerdida em vez de o processo morrer.
    return 0


# libX11 >= 1.7 (o Debian 13 tem 1.8): XSetIOErrorExitHandler troca o exit(1) que o Xlib faz
# DEPOIS do tratador de E/S. Com um tratador de saída que só marca e retorna, o Xlib marca a
# conexão como morta e as chamadas seguintes falham rápido; o motor reconecta sozinho. Sem isso,
# uma queda do X (ou o fim da sessão) encerrava o servidor inteiro da Athena.
_SAIDA_HANDLER = ctypes.CFUNCTYPE(None, ctypes.c_void_p, ctypes.c_void_p)
_tem_saida_io = hasattr(X11, "XSetIOErrorExitHandler")
if _tem_saida_io:
    X11.XSetIOErrorExitHandler.argtypes = [ctypes.c_void_p, _SAIDA_HANDLER, ctypes.c_void_p]
    X11.XSetIOErrorExitHandler.restype = None


def _tratador_saida_io(display_ptr, _dados) -> None:
    """Substitui o exit(1) do Xlib: só marca a conexão (já marcada pelo tratador de E/S)."""
    try:
        with _registro_lock:
            registro = _registro_displays.get(display_ptr or 0)
        if registro is not None:
            registro.marcar_perdida()
    except Exception:  # pragma: no cover
        pass


_saida_io = _SAIDA_HANDLER(_tratador_saida_io)
_handlers.append(_saida_io)

_tratador_erro_c = _ERRO_HANDLER(_tratador_erro)
_tratador_erro_io_c = _IO_HANDLER(_tratador_erro_io)
_handlers.extend([_tratador_erro_c, _tratador_erro_io_c])
X11.XSetErrorHandler(_tratador_erro_c)
X11.XSetIOErrorHandler(_tratador_erro_io_c)

# XInitThreads precisa acontecer antes de qualquer XOpenDisplay. Executar no
# import do módulo garante isso mesmo que a primeira conexão venha depois.
X11.XInitThreads()


# ---------------------------------------------------------------------------
# Modelo de evento
# ---------------------------------------------------------------------------


@dataclass(slots=True)
class Evento:
    """Evento do X já decodificado, com os campos relevantes ao motor."""

    tipo: str
    """``property``, ``configure``, ``create``, ``destroy``, ``map``,
    ``unmap``, ``client_message`` ou ``outro``."""

    janela: int = 0
    """Janela à qual o evento se refere."""

    # PropertyNotify
    atom: int = 0
    estado: int = PropertyNewValue

    # ClientMessage
    message_type: int = 0
    formato: int = 0
    dados: tuple[int, ...] = ()

    # ConfigureNotify
    x: int = 0
    y: int = 0
    largura: int = 0
    altura: int = 0

    # CreateNotify
    pai: int = 0

    tempo: int = 0
    """Timestamp do servidor, quando o evento o carrega."""

    codigo: int = 0
    """Código bruto do evento (``e.type``). Útil para eventos de extensão,
    como os do RandR, que não têm estrutura própria no Xlib."""

    @property
    def removido(self) -> bool:
        """``True`` quando a propriedade foi apagada, não alterada."""
        return self.estado == PropertyDelete


@dataclass(slots=True)
class ErroRegistrado:
    """Último erro do X observado numa conexão."""

    codigo: int = 0
    requisicao: int = 0
    recurso: int = 0


#: Quantos longs ler por bloco numa propriedade longa.
BLOCO_LEITURA = 2048


# ---------------------------------------------------------------------------
# Display
# ---------------------------------------------------------------------------


class Display:
    """Conexão com o servidor X. Uma instância por thread, sempre."""

    def __init__(self, ponteiro: int) -> None:
        self._ptr = ctypes.c_void_p(ponteiro)
        self._fechado = False
        self._perdido = False
        self._erro = ErroRegistrado()
        self._atomos: dict[str, int] = {}
        self._nomes_atom: dict[int, str] = {}
        self._fila: deque[Evento] = deque()
        self._ultimo_timestamp = 0
        self._mascaras: dict[int, int] = {}
        self._lock = threading.RLock()
        # Cópia do socket só para "espiar" (MSG_PEEK) se o servidor fechou a conexão. Quando o X cai,
        # entregar a conexão morta ao Xlib (XNextEvent, XSync...) faz ele ler memória já liberada e o
        # processo quebra (falha de segmentação). Espiando antes, a conexão é dada como perdida sem
        # o Xlib tocar nela de novo.
        try:
            self._espia: socket.socket | None = socket.socket(fileno=os.dup(int(X11.XConnectionNumber(self._ptr))))
            self._espia.setblocking(False)
        except OSError:
            self._espia = None
        with _registro_lock:
            _registro_displays[ponteiro] = self

    # -- ciclo de vida -----------------------------------------------------

    @classmethod
    def abrir(cls, nome: str | None = None) -> "Display":
        """Abre uma conexão. ``nome`` é o display (``":0"``); ``None`` usa ``$DISPLAY``."""
        bruto = nome.encode() if nome else None
        ponteiro = X11.XOpenDisplay(bruto)
        if not ponteiro:
            raise ErroX11(f"não foi possível abrir o display {nome or '$DISPLAY'}")
        if _tem_saida_io:
            X11.XSetIOErrorExitHandler(ponteiro, _saida_io, None)
        return cls(ponteiro)

    def fechar(self) -> None:
        """Fecha a conexão. Idempotente."""
        with self._lock:
            if self._fechado:
                return
            self._fechado = True
            if self._espia is not None:
                try:
                    self._espia.close()
                except OSError:
                    pass
            if self._perdido or self._socket_morto():
                # Conexão morta: o XCloseDisplay faria E/S (XSync) e o Xlib quebraria. A estrutura do
                # Display fica sem liberar: acontece uma vez por queda do X, e é o preço de não cair.
                self._perdido = True
            else:
                try:
                    X11.XCloseDisplay(self._ptr)
                except Exception:  # pragma: no cover
                    log.debug("falha ao fechar a conexão X", exc_info=True)
            with _registro_lock:
                _registro_displays.pop(self._ptr.value or 0, None)

    def __enter__(self) -> "Display":
        return self

    def __exit__(self, *_exc) -> None:
        self.fechar()

    # -- estado ------------------------------------------------------------

    @property
    def perdido(self) -> bool:
        """``True`` quando a conexão foi perdida (Erro de E/S)."""
        return self._perdido

    @property
    def ultimo_erro(self) -> ErroRegistrado:
        """Último erro registrado pelo tratador de erros do X."""
        return self._erro

    @property
    def ultimo_timestamp(self) -> int:
        """Timestamp do servidor no último evento recebido.

        Serve como origem de tempo "atual" para as mensagens que o EWMH
        exige com carimbo (por exemplo ``_NET_ACTIVE_WINDOW``). Quando
        nenhum evento chegou ainda, devolve ``CurrentTime``.
        """
        with self._lock:
            return self._ultimo_timestamp or CurrentTime

    def registrar_erro(self, codigo: int, requisicao: int, recurso: int) -> None:
        """Chamado pelo tratador global de erros."""
        self._erro = ErroRegistrado(codigo, requisicao, recurso)

    def marcar_perdida(self) -> None:
        """Chamado pelo tratador global de erros de E/S."""
        self._perdido = True
        log.error("conexão X perdida (erro de E/S)")

    def _socket_morto(self) -> bool:
        """``True`` se o servidor fechou a conexão (EOF) ou o socket deu erro."""
        if self._espia is None or self._fechado and self._espia.fileno() < 0:
            return False
        try:
            return self._espia.recv(1, socket.MSG_PEEK) == b""
        except (BlockingIOError, InterruptedError):
            return False      # vivo, só sem dado novo
        except OSError:
            return True

    def _conferir_vivo(self) -> None:
        if not self._perdido and self._socket_morto():
            self._perdido = True
            log.warning("conexão X encerrada pelo servidor")
        if self._perdido:
            raise ConexaoPerdida("a conexão com o servidor X foi perdida")
        if self._fechado:
            raise ErroX11("a conexão X já foi fechada")

    # -- informações básicas ------------------------------------------------

    @property
    def fd(self) -> int:
        """Descritor do socket, para uso com ``select()``."""
        self._conferir_vivo()
        return int(X11.XConnectionNumber(self._ptr))

    @property
    def raiz(self) -> int:
        """Janela raiz da tela padrão."""
        self._conferir_vivo()
        return int(X11.XDefaultRootWindow(self._ptr))

    @property
    def tela_largura(self) -> int:
        self._conferir_vivo()
        tela = int(X11.XDefaultScreen(self._ptr))
        return int(X11.XDisplayWidth(self._ptr, tela))

    @property
    def tela_altura(self) -> int:
        self._conferir_vivo()
        tela = int(X11.XDefaultScreen(self._ptr))
        return int(X11.XDisplayHeight(self._ptr, tela))

    # -- átomos -------------------------------------------------------------

    def atom(self, nome: str) -> int:
        """Interna um átomo, com cache por conexão."""
        with self._lock:
            achado = self._atomos.get(nome)
            if achado is not None:
                return achado
            self._conferir_vivo()
            valor = int(X11.XInternAtom(self._ptr, nome.encode(), False))
            self._atomos[nome] = valor
            return valor

    def nome_atomo(self, atom: int) -> str:
        """Nome de um átomo (string vazia se não existir)."""
        with self._lock:
            achado = self._nomes_atom.get(atom)
            if achado is not None:
                return achado
            self._conferir_vivo()
            ponteiro = X11.XGetAtomName(self._ptr, atom)
            if not ponteiro:
                return ""
            try:
                nome = ctypes.string_at(ponteiro).decode("utf-8", "replace")
            finally:
                X11.XFree(ponteiro)
            self._nomes_atom[atom] = nome
            return nome

    # -- propriedades -------------------------------------------------------

    def _prop_bruta(
        self,
        janela: int,
        nome: str,
        tipo_requerido: int = AnyPropertyType,
    ) -> tuple[int, int, bytes]:
        """Lê uma propriedade inteira.

        Devolve ``(tipo, formato, dados)``. O formato segue o X11: 8, 16 ou 32.
        Para o formato 32 os dados são *bytes crus* de 8 bytes por item (o
        Xlib entrega ``long``), e a decodificação fica a cargo do chamador.
        """
        with self._lock:
            self._conferir_vivo()
            atom = self.atom(nome)
            deslocamento = 0
            partes: list[bytes] = []
            tipo = 0
            formato = 0
            while True:
                tipo_real = ctypes.c_ulong()
                formato_real = ctypes.c_int()
                nitems = ctypes.c_ulong()
                depois = ctypes.c_ulong()
                ponteiro = ctypes.c_void_p()
                codigo = X11.XGetWindowProperty(
                    self._ptr,
                    janela,
                    atom,
                    deslocamento,
                    BLOCO_LEITURA,
                    0,
                    tipo_requerido,
                    ctypes.byref(tipo_real),
                    ctypes.byref(formato_real),
                    ctypes.byref(nitems),
                    ctypes.byref(depois),
                    ctypes.byref(ponteiro),
                )
                self._conferir_vivo()
                if codigo != Success:
                    # Erro síncrono (por exemplo BadWindow para uma janela
                    # que fechou): o tratador global já absorveu o erro.
                    return tipo, formato, b""
                if not ponteiro or not nitems.value:
                    break
                try:
                    if formato_real.value == 32:
                        # O Xlib devolve longs de 8 bytes por item de 32 bits.
                        tamanho = nitems.value * ctypes.sizeof(ctypes.c_long)
                    elif formato_real.value == 16:
                        tamanho = nitems.value * 2
                    else:
                        tamanho = nitems.value
                    if tamanho:
                        partes.append(ctypes.string_at(ponteiro, tamanho))
                finally:
                    X11.XFree(ponteiro)
                tipo = tipo_real.value
                formato = formato_real.value
                if depois.value == 0:
                    break
                # O deslocamento é contado em unidades de 32 bits, enquanto
                # ``nitems`` conta itens do formato da propriedade. Para os
                # formatos 8 e 16 é preciso converter.
                if formato_real.value == 32:
                    unidades = nitems.value
                elif formato_real.value == 16:
                    unidades = (nitems.value * 2 + 3) // 4
                else:
                    unidades = (nitems.value + 3) // 4
                deslocamento += unidades
            return tipo, formato, b"".join(partes)

    def prop_cardinais(self, janela: int, nome: str) -> list[int]:
        """Valores de uma propriedade formato 32 (CARDINAL, ATOM, WINDOW...)."""
        _tipo, formato, dados = self._prop_bruta(janela, nome)
        if formato != 32 or not dados:
            return []
        quantidade = len(dados) // ctypes.sizeof(ctypes.c_long)
        valores = (ctypes.c_long * quantidade).from_buffer_copy(dados)
        return [int(v) & 0xFFFFFFFF for v in valores]

    def prop_janelas(self, janela: int, nome: str) -> list[int]:
        """Identificadores de janela de uma propriedade formato 32."""
        return self.prop_cardinais(janela, nome)

    def prop_atomos(self, janela: int, nome: str) -> list[int]:
        """Átomos de uma propriedade formato 32."""
        return self.prop_cardinais(janela, nome)

    def prop_texto(self, janela: int, nome: str) -> str | None:
        """Texto de uma propriedade de string.

        ``_NET_WM_NAME``/``WM_NAME`` chegam como UTF-8; ``WM_CLASS`` e
        ``STRING`` chegam em Latin-1. Como ``UTF8_STRING`` e ``STRING`` são o
        mesmo átomo (31), a distinção não pode vir do tipo: tenta-se UTF-8
        estrito e, se falhar, cai para Latin-1 -- que nunca perde bytes.
        """
        _tipo, formato, dados = self._prop_bruta(janela, nome)
        if not dados:
            return None
        if formato == 8:
            bruto = dados
        elif formato == 16:
            bruto = b"".join(
                int(v).to_bytes(2, "little") for v in _valores_u16(dados)
            )
        else:
            bruto = b"".join(
                (int(v) & 0xFFFFFFFF).to_bytes(4, "little")
                for v in _valores_u32(dados)
            )
        bruto = bruto.split(b"\x00", 1)[0]
        try:
            return bruto.decode("utf-8")
        except UnicodeDecodeError:
            return bruto.decode("latin-1")

    def wm_class(self, janela: int) -> tuple[str, str]:
        """Classe da janela no formato ``(res_name, res_class)``.

        A propriedade ``WM_CLASS`` traz os dois nomes separados por NUL.
        """
        _tipo, _formato, dados = self._prop_bruta(janela, "WM_CLASS")
        if not dados:
            return "", ""
        partes = dados.split(b"\x00")
        res_name = partes[0].decode("utf-8", "replace") if partes else ""
        res_class = partes[1].decode("utf-8", "replace") if len(partes) > 1 else ""
        return res_name, res_class

    # -- eventos ------------------------------------------------------------

    def selecionar_eventos(self, janela: int, mascara: int) -> None:
        """Pede eventos para uma janela.

        A máscara é *somada* às já pedidas para a janela. O ``XSelectInput``
        do X substitui a máscara em vez de somar, então quem chamar
        ``XRRSelectInput`` depois apagaria os eventos que já estavam
       pedidos -- e é exatamente o que acontecia com o RandR.
        """
        with self._lock:
            self._conferir_vivo()
            total = self._mascaras.get(janela, 0) | mascara
            X11.XSelectInput(self._ptr, janela, total)
            self._mascaras[janela] = total
            self._conferir_vivo()
            # O Xlib agrupa as requisições num buffer de saída e só as
            # manda ao servidor quando o buffer enche. Sem este flush, o
            # XSelectInput ficava preso no buffer, o servidor nunca recebia
            # a máscara e a conexão passava a ignorar todo evento -- o
            # motor "não via" janela nenhuma.
            X11.XFlush(self._ptr)

    def proximo_evento(
        self, timeout: float = 1.0, despertar: int | None = None
    ) -> Evento | None:
        """Próximo evento, ou ``None`` se nada aconteceu dentro do tempo.

        Não bloqueia além de ``timeout``. ``despertar`` é um descritor extra
        (tipicamente o de um pipe) a ser vigiado junto, para que a thread
        possa ser interrompida imediatamente.
        """
        with self._lock:
            if self._fila:
                return self._fila.popleft()
            self._conferir_vivo()
            # O Xlib guarda os eventos lidos num buffer interno. Esse
            # buffer não aparece no ``select()``, que só enxerga o socket.
            # Sem esta checagem, um evento que já estava no buffer
            # (porque o ``XNextEvent`` anterior leu vários de uma vez)
            # ficaria preso até chegar mais dado no socket -- e como o
            # servidor não manda mais nada, o evento se perde.
            if X11.XEventsQueued(self._ptr, QueuedAlready) == 0:
                vigiados: list[int] = [self.fd]
                if despertar is not None:
                    vigiados.append(despertar)
                try:
                    prontos, _, _ = select.select(vigiados, [], [], max(0.0, timeout))
                except (OSError, ValueError) as exc:
                    raise ConexaoPerdida(
                        f"falha ao esperar por eventos X: {exc}"
                    ) from exc
                if not prontos:
                    return None
                if self.fd not in prontos:
                    # Só o pipe de despertar ficou pronto: não há evento X.
                    return None
            while True:
                self._conferir_vivo()      # o select acorda também com o EOF do servidor caído
                bruto = ctypes.create_string_buffer(ctypes.sizeof(XEvent))
                X11.XNextEvent(self._ptr, bruto)
                self._conferir_vivo()
                evento = self._decodificar(bruto)
                if evento is not None:
                    return evento

    def _decodificar(self, bruto) -> Evento | None:
        evento = XEvent.from_buffer_copy(bruto.raw)
        tipo = evento.type
        if tipo == PropertyNotify:
            p = evento.xproperty
            self._ultimo_timestamp = int(p.time)
            return Evento(
                tipo="property",
                janela=int(p.window),
                atom=int(p.atom),
                estado=int(p.state),
                tempo=int(p.time),
                codigo=tipo,
            )
        if tipo == ConfigureNotify:
            c = evento.xconfigure
            return Evento(
                tipo="configure",
                janela=int(c.window),
                x=int(c.x),
                y=int(c.y),
                largura=int(c.width),
                altura=int(c.height),
                codigo=tipo,
            )
        if tipo == CreateNotify:
            c = evento.xcreatewindow
            return Evento(
                tipo="create",
                janela=int(c.window),
                pai=int(c.parent),
                x=int(c.x),
                y=int(c.y),
                largura=int(c.width),
                altura=int(c.height),
                codigo=tipo,
            )
        if tipo == DestroyNotify:
            return Evento(
                tipo="destroy",
                janela=int(evento.xdestroywindow.window),
                codigo=tipo,
            )
        if tipo == MapNotify:
            return Evento(tipo="map", janela=int(evento.xmap.window), codigo=tipo)
        if tipo == MapRequest:
            m = evento.xmaprequest
            return Evento(
                tipo="map_request",
                janela=int(m.window),
                pai=int(m.parent),
                x=int(m.x),
                y=int(m.y),
                largura=int(m.largura),
                altura=int(m.altura),
                codigo=tipo,
            )
        if tipo == ConfigureRequest:
            c = evento.xconfigurerequest
            return Evento(
                tipo="configure_request",
                janela=int(c.window),
                x=int(c.x),
                y=int(c.y),
                largura=int(c.largura),
                altura=int(c.altura),
                codigo=tipo,
            )
        if tipo == UnmapNotify:
            return Evento(tipo="unmap", janela=int(evento.xunmap.window), codigo=tipo)
        if tipo == ClientMessage:
            m = evento.xclient
            dados = tuple(int(v) & 0xFFFFFFFF for v in m.data.l)
            return Evento(
                tipo="client_message",
                janela=int(m.window),
                message_type=int(m.message_type),
                formato=int(m.format),
                dados=dados,
                codigo=tipo,
            )
        # Eventos de extensão (RandR, por exemplo) não têm estrutura no
        # Xlib; o código bruto basta para identificá-los.
        return Evento(tipo="outro", codigo=tipo)

    # -- ações --------------------------------------------------------------

    def enviar_mensagem(
        self,
        janela_alvo: int,
        tipo: str,
        dados: Sequence[int],
        mascara: int = SubstructureRedirectMask | SubstructureNotifyMask,
        destino: int | None = None,
    ) -> bool:
        """Envia um ``ClientMessage`` formato 32.

        Seguindo a EWMH (seção 3), a mensagem é enviada *para a raiz* com a
        máscara ``SubstructureRedirect|SubstructureNotify`` e ``propagate``
        desligado; o campo ``window`` do ``ClientMessage`` é que aponta para a
        janela alvo, e é por ele que o WM descobre de que janela se trata.

        ``destino`` permite exceptionalmente enviar direto a outra janela
        (usado no ``WM_CHANGE_STATE`` do ICCCM).
        """
        with self._lock:
            self._conferir_vivo()
            evento = XEvent()
            evento.type = ClientMessage
            evento.xclient.window = janela_alvo
            evento.xclient.message_type = self.atom(tipo)
            evento.xclient.format = 32
            for indice, valor in enumerate(list(dados)[:5]):
                evento.xclient.data.l[indice] = int(valor)
            alvo = self.raiz if destino is None else destino
            ok = X11.XSendEvent(
                self._ptr, alvo, False, mascara, ctypes.byref(evento)
            )
            X11.XFlush(self._ptr)
            return bool(ok)

    def iconificar(self, janela: int) -> None:
        """Pede ao WM que iconifique a janela (ICCCM ``WM_CHANGE_STATE``)."""
        with self._lock:
            self._conferir_vivo()
            tela = int(X11.XDefaultScreen(self._ptr))
            X11.XIconifyWindow(self._ptr, janela, tela)
            X11.XFlush(self._ptr)

    def mapear_e_elevar(self, janela: int) -> None:
        """Mapeia a janela e a coloca no topo da pilha."""
        with self._lock:
            self._conferir_vivo()
            X11.XMapRaised(self._ptr, janela)
            X11.XFlush(self._ptr)

    def mover_redimensionar(
        self, janela: int, x: int, y: int, largura: int, altura: int
    ) -> None:
        """``XMoveResizeWindow``.

        Cuidado: sob um WM que reparentou o cliente, a janela ``janela`` é
        filha da moldura. O pedido vira um ``ConfigureRequest`` que o WM
        interpreta -- com gravidade estática, ``x``/``y`` são a origem do
        *retângulo externo* e ``largura``/``altura`` o tamanho do cliente.
        """
        with self._lock:
            self._conferir_vivo()
            X11.XMoveResizeWindow(self._ptr, janela, int(x), int(y), int(largura), int(altura))
            X11.XFlush(self._ptr)

    def foco(self, janela: int) -> None:
        """Move o foco de entrada para a janela."""
        with self._lock:
            self._conferir_vivo()
            X11.XSetInputFocus(self._ptr, janela, RevertToParent, CurrentTime)
            X11.XFlush(self._ptr)

    def geometria(self, janela: int) -> tuple[int, int, int, int]:
        """Retângulo absoluto da janela: ``(x, y, largura, altura)``.

        Combina ``XGetGeometry`` (tamanho) com ``XTranslateCoordinates``
        (posição absoluta). A posição devolvida por ``XGetGeometry`` é
        relativa ao pai, e sob um WM com moldura o pai não é a raiz.
        """
        with self._lock:
            self._conferir_vivo()
            raiz = ctypes.c_ulong()
            x = ctypes.c_int()
            y = ctypes.c_int()
            largura = ctypes.c_int()
            altura = ctypes.c_int()
            borda = ctypes.c_int()
            profundidade = ctypes.c_int()
            codigo = X11.XGetGeometry(
                self._ptr,
                janela,
                ctypes.byref(raiz),
                ctypes.byref(x),
                ctypes.byref(y),
                ctypes.byref(largura),
                ctypes.byref(altura),
                ctypes.byref(borda),
                ctypes.byref(profundidade),
            )
            self._conferir_vivo()
            if codigo != GeometriaOk:
                return (0, 0, 0, 0)
            destino_x = ctypes.c_int()
            destino_y = ctypes.c_int()
            filho = ctypes.c_ulong()
            X11.XTranslateCoordinates(
                self._ptr,
                janela,
                self.raiz,
                0,
                0,
                ctypes.byref(destino_x),
                ctypes.byref(destino_y),
                ctypes.byref(filho),
            )
            self._conferir_vivo()
            return (int(destino_x.value), int(destino_y.value),
                    int(largura.value), int(altura.value))

    def mudar_propriedade(
        self,
        janela: int,
        nome: str,
        tipo: int,
        formato: int,
        dados: Sequence[int] | bytes,
    ) -> None:
        """Define uma propriedade.

        Para ``formato=32`` os valores são convertidos para ``long`` porque
        é assim que o Xlib lê o buffer -- passar ``int`` de 4 bytes corrompe
        os dados silenciosamente.
        """
        with self._lock:
            self._conferir_vivo()
            atom = self.atom(nome)
            if formato == 32:
                valores = (ctypes.c_long * len(list(dados)))(
                    *(int(v) for v in dados)
                )
                ponteiro = ctypes.cast(valores, ctypes.c_void_p)
                quantidade = len(valores)
            elif formato == 16:
                valores = (ctypes.c_ushort * len(list(dados)))(
                    *(int(v) & 0xFFFF for v in dados)
                )
                ponteiro = ctypes.cast(valores, ctypes.c_void_p)
                quantidade = len(valores)
            else:
                bruto = dados if isinstance(dados, (bytes, bytearray)) else bytes(dados)
                ponteiro = ctypes.cast(ctypes.c_char_p(bytes(bruto)), ctypes.c_void_p)
                quantidade = len(bruto)
            X11.XChangeProperty(
                self._ptr, janela, atom, tipo, formato, PropModeReplace,
                ponteiro, quantidade,
            )
            self._conferir_vivo()

    def criar_janela_simples(
        self,
        x: int = 0,
        y: int = 0,
        largura: int = 100,
        altura: int = 100,
        pai: int | None = None,
    ) -> int:
        """Cria uma janela simples (usada pelo WM falso dos testes)."""
        with self._lock:
            self._conferir_vivo()
            janela = int(
                X11.XCreateSimpleWindow(
                    self._ptr,
                    self.raiz if pai is None else pai,
                    x,
                    y,
                    largura,
                    altura,
                    0,
                    0,
                    0,
                )
            )
            self._conferir_vivo()
            return janela

    def destruir_janela(self, janela: int) -> None:
        """Destrói uma janela."""
        with self._lock:
            self._conferir_vivo()
            X11.XDestroyWindow(self._ptr, janela)
            self._conferir_vivo()

    def sincronizar(self) -> None:
        """``XSync``: força o servidor a processar o que foi enviado."""
        with self._lock:
            self._conferir_vivo()
            X11.XSync(self._ptr, False)
            self._conferir_vivo()

    def flush(self) -> None:
        """``XFlush``: envia o que está na fila sem esperar resposta."""
        with self._lock:
            self._conferir_vivo()
            X11.XFlush(self._ptr)

    # -- RandR --------------------------------------------------------------

    def monitores(self) -> list[dict]:
        """Monitores ativos via RandR.

        Sem a extensão (ou se a chamada falhar), devolve um único monitor do
        tamanho da tela -- o comportamento seguro para o resto do motor.
        """
        with self._lock:
            self._conferir_vivo()
            if Xrandr is None:
                return self._monitor_unico()
            try:
                quantidade = ctypes.c_int()
                ponteiro = Xrandr.XRRGetMonitors(
                    self._ptr, self.raiz, True, ctypes.byref(quantidade)
                )
                self._conferir_vivo()
            except Exception:
                log.debug("XRRGetMonitors falhou", exc_info=True)
                return self._monitor_unico()
            if not ponteiro or quantidade.value <= 0:
                if ponteiro:
                    Xrandr.XRRFreeMonitors(ponteiro)
                return self._monitor_unico()
            saida: list[dict] = []
            try:
                for indice in range(quantidade.value):
                    info = ponteiro[indice]
                    saida.append(
                        {
                            "indice": indice,
                            "x": int(info.x),
                            "y": int(info.y),
                            "largura": int(info.width),
                            "altura": int(info.height),
                            "nome": self.nome_atomo(int(info.name)) or f"monitor-{indice}",
                            "principal": bool(info.primary),
                        }
                    )
            finally:
                Xrandr.XRRFreeMonitors(ponteiro)
            if not saida:
                return self._monitor_unico()
            # Alguns servidores (e o Xvfb) não marcam nenhum monitor como
            # principal. Sem isso a interface ficaria sem monitor principal.
            if not any(m["principal"] for m in saida):
                saida[0]["principal"] = True
            return saida

    def _monitor_unico(self) -> list[dict]:
        return [
            {
                "indice": 0,
                "x": 0,
                "y": 0,
                "largura": self.tela_largura,
                "altura": self.tela_altura,
                "nome": "tela",
                "principal": True,
            }
        ]

    def _reaplicar_mascara(self, janela: int) -> None:
        """Reaplica a máscara acumulada de uma janela.

        O ``XRRSelectInput`` do RandR chama ``XSelectInput`` por baixo dos
        panos com a máscara dos eventos RandR -- que é zero, porque os
        eventos da extensão não têm máscara no núcleo. O efeito é
        *apagar* tudo o que já estava selecionado na janela. Como o RandR
        assina a janela raiz, isso apagaria justamente o
        ``PropertyChangeMask`` de que o motor depende para ver o
        ``_NET_CLIENT_LIST``.
        """
        mascara = self._mascaras.get(janela, 0)
        if mascara:
            X11.XSelectInput(self._ptr, janela, mascara)
            X11.XFlush(self._ptr)

    def assinar_mudancas_de_monitor(self) -> int:
        """Pede a notificação de mudança de tela (RandR).

        Devolve o código do primeiro evento da extensão, ou 0 se a extensão
        não estiver disponível.
        """
        if Xrandr is None:
            return 0
        with self._lock:
            try:
                evento = ctypes.c_int()
                erro = ctypes.c_int()
                primeiro = ctypes.c_int()
                if not Xrandr.XRRQueryExtension(
                    self._ptr,
                    ctypes.byref(evento),
                    ctypes.byref(erro),
                    ctypes.byref(primeiro),
                ):
                    return 0
                Xrandr.XRRSelectInput(self._ptr, self.raiz, RRScreenChangeNotifyMask)
                # O XRRSelectInput apaga a máscara anterior; devolvemos.
                self._reaplicar_mascara(self.raiz)
                return primeiro.value
            except Exception:
                log.debug("não foi possível assinar mudanças de monitor", exc_info=True)
                return 0


# ---------------------------------------------------------------------------
# Auxiliares de decodificação
# ---------------------------------------------------------------------------


def _valores_u32(dados: bytes) -> list[int]:
    quantidade = len(dados) // ctypes.sizeof(ctypes.c_long)
    valores = (ctypes.c_long * quantidade).from_buffer_copy(dados)
    return [int(v) & 0xFFFFFFFF for v in valores]


def _valores_u16(dados: bytes) -> list[int]:
    quantidade = len(dados) // 2
    valores = (ctypes.c_ushort * quantidade).from_buffer_copy(dados)
    return [int(v) for v in valores]
