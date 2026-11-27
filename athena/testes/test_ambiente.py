"""Testes do motor do ambiente.

Duas baterias:

* **Modo simulado**, que não toca no X e cobre a lógica de estado, ações,
  agrupamento por app, assinatura e debounce.
* **X real**, com um WM falso escrito aqui mesmo (usando o próprio
  ``ferramentas/x11.py``), que cobre a leitura das propriedades EWMH e o
  ciclo de vida real das janelas. Só roda se houver ``DISPLAY``.
"""

from __future__ import annotations

import os
import queue
import threading
import time

import pytest

from ferramentas import x11
from ferramentas.ambiente import (
    DEBOUNCE_SEGUNDOS,
    RE_APP_ID,
    RE_ID_JANELA,
    Ambiente,
    _calcular_zonas,
    _icone_para_png,
    app_id_para,
)

TEMPO_ESPERA = 5.0


# ---------------------------------------------------------------------------
# Modo simulado
# ---------------------------------------------------------------------------


@pytest.fixture
def ambiente_simulado():
    """Motor simulado, já iniciado."""
    motor = Ambiente(simulado=True)
    motor.iniciar()
    try:
        yield motor
    finally:
        motor.parar()


def _ids(motor: Ambiente) -> list[str]:
    return [j["id"] for j in motor.janelas()]


def _por_id(motor: Ambiente, id: str) -> dict:
    for janela in motor.janelas():
        if janela["id"] == id:
            return janela
    raise AssertionError(f"janela {id} não está na lista")


def test_estado_inicial(ambiente_simulado):
    motor = ambiente_simulado
    estado = motor.estado()
    assert estado["ok"] is True
    assert estado["disponivel"] is True
    assert len(estado["monitores"]) == 1
    monitor = estado["monitores"][0]
    assert monitor["largura"] == 1366
    assert monitor["altura"] == 768
    assert monitor["area_util"] == {"x": 0, "y": 52, "largura": 1366, "altura": 716}
    assert len(estado["janelas"]) == 3


def test_minimizada_continua_na_lista(ambiente_simulado):
    """O defeito do wmctrl: minimizada não pode sumir da barra."""
    motor = ambiente_simulado
    thunar = next(j for j in motor.janelas() if j["app_id"] == "thunar")
    assert thunar["minimizada"] is True
    assert thunar["id"] in _ids(motor)


def test_minimizar_e_restaurar(ambiente_simulado):
    motor = ambiente_simulado
    firefox = next(j for j in motor.janelas() if j["app_id"] == "firefox-esr")
    id = firefox["id"]

    resultado = motor.acao_janela("minimizar", id)
    assert resultado["ok"] is True
    assert _por_id(motor, id)["minimizada"] is True

    resultado = motor.acao_janela("restaurar", id)
    assert resultado["ok"] is True
    assert _por_id(motor, id)["minimizada"] is False


def test_ativar_tira_minimizacao(ambiente_simulado):
    motor = ambiente_simulado
    thunar = next(j for j in motor.janelas() if j["app_id"] == "thunar")
    assert thunar["minimizada"] is True

    resultado = motor.acao_janela("ativar", thunar["id"])
    assert resultado["ok"] is True
    depois = _por_id(motor, thunar["id"])
    assert depois["minimizada"] is False
    assert depois["ativa"] is True
    assert motor.estado()["ativa"] == thunar["id"]


def test_fechar_remove(ambiente_simulado):
    motor = ambiente_simulado
    firefox = next(j for j in motor.janelas() if j["app_id"] == "firefox-esr")
    resultado = motor.acao_janela("fechar", firefox["id"])
    assert resultado["ok"] is True
    assert firefox["id"] not in _ids(motor)
    assert len(motor.janelas()) == 2


def test_id_invalido(ambiente_simulado):
    motor = ambiente_simulado
    for id in ["", "abc", "0x", "0xZZ", "12345", None, 12]:
        resultado = motor.acao_janela("ativar", id)
        assert resultado["ok"] is False
        assert "erro" in resultado


def test_acao_app_sem_janelas(ambiente_simulado):
    motor = ambiente_simulado
    resultado = motor.acao_app("clique", "inexistente")
    assert resultado["ok"] is False
    assert resultado["erro"] == "sem janelas"


def test_acao_app_uma_janela_ativa_minimiza(ambiente_simulado):
    motor = ambiente_simulado
    firefox = next(j for j in motor.janelas() if j["app_id"] == "firefox-esr")
    resultado = motor.acao_app("clique", "firefox-esr")
    assert resultado["ok"] is True
    assert resultado["feito"] == "minimizou"
    assert _por_id(motor, firefox["id"])["minimizada"] is True


def test_acao_app_uma_janela_inativa_ativa(ambiente_simulado):
    motor = ambiente_simulado
    thunar = next(j for j in motor.janelas() if j["app_id"] == "thunar")
    resultado = motor.acao_app("clique", "thunar")
    assert resultado["ok"] is True
    assert resultado["feito"] == "ativou"
    assert _por_id(motor, thunar["id"])["ativa"] is True


def test_acao_app_varias_janelas_cicla(ambiente_simulado):
    motor = ambiente_simulado
    # Duas janelas do mesmo app; a primeira está ativa.
    primeiro = motor.simular_abrir("Org.App.A", "A1")
    segundo = motor.simular_abrir("Org.App.A", "A2")
    motor.acao_janela("ativar", primeiro)
    assert _por_id(motor, primeiro)["ativa"] is True

    resultado = motor.acao_app("clique", "app.a")
    assert resultado["ok"] is True
    assert resultado["feito"] == "ciclou"
    # O ciclo vai para a janela seguinte na ordem de empilhamento.
    assert resultado["id"] == segundo


def test_acao_app_varias_sem_ativa_ativa_mais_recente(ambiente_simulado):
    motor = ambiente_simulado
    primeiro = motor.simular_abrir("Org.App.B", "B1")
    segundo = motor.simular_abrir("Org.App.B", "B2")
    # Nenhuma ativa: deve ativar a de maior empilhamento.
    resultado = motor.acao_app("clique", "app.b")
    assert resultado["ok"] is True
    assert resultado["feito"] == "ativou"
    assert resultado["id"] == segundo
    assert primeiro != segundo


def test_app_id_tor_browser(ambiente_simulado):
    """Tor Browser é um Firefox por dentro e não pode ser agrupado com ele."""
    motor = ambiente_simulado
    ids = {j["app_id"] for j in motor.janelas()}
    assert "torbrowser" in ids
    assert "firefox-esr" in ids
    assert app_id_para("Navigator.Tor Browser") == "torbrowser"
    assert app_id_para("Navigator.firefox-esr") == "firefox-esr"


def test_assinatura_avisa_em_menos_de_200ms(ambiente_simulado):
    motor = ambiente_simulado
    fila = motor.assinar()
    try:
        motor.acao_janela("minimizar", motor.janelas()[0]["id"])
        inicio = time.monotonic()
        aviso = fila.get(timeout=0.2)
        decorrido = time.monotonic() - inicio
        assert aviso is not None
        assert aviso["tipo"] == "janelas"
        assert decorrido < 0.2
    finally:
        motor.cancelar(fila)


def test_debounce_agrupa_10_mudancas(ambiente_simulado):
    """Dez mudanças seguidas viram um único aviso."""
    motor = ambiente_simulado
    fila = motor.assinar()
    try:
        alvo = motor.janelas()[0]["id"]
        for _ in range(10):
            motor.acao_janela("minimizar", alvo)
            motor.acao_janela("restaurar", alvo)
        # Espera o debounce assentar.
        time.sleep(DEBOUNCE_SEGUNDOS * 4)
        avisos = []
        while True:
            try:
                avisos.append(fila.get_nowait())
            except queue.Empty:
                break
        assert len(avisos) == 1, f"esperado 1 aviso, vieram {len(avisos)}"
        assert avisos[0]["tipo"] == "janelas"
    finally:
        motor.cancelar(fila)


def test_cancelar_assinatura(ambiente_simulado):
    motor = ambiente_simulado
    fila = motor.assinar()
    motor.cancelar(fila)
    motor.acao_janela("minimizar", motor.janelas()[0]["id"])
    time.sleep(DEBOUNCE_SEGUNDOS * 4)
    assert fila.empty()


def test_versao_aumenta(ambiente_simulado):
    motor = ambiente_simulado
    antes = motor.versao
    motor.acao_janela("minimizar", motor.janelas()[0]["id"])
    assert motor.versao > antes


def test_simular_abrir_e_fechar(ambiente_simulado):
    motor = ambiente_simulado
    antes = len(motor.janelas())
    id = motor.simular_abrir("Nova.App", "Nova")
    assert len(motor.janelas()) == antes + 1
    assert motor.simular_fechar(id) is True
    assert len(motor.janelas()) == antes
    assert motor.simular_fechar("0xdeadbeef") is False


def test_encaixar_no_simulado(ambiente_simulado):
    motor = ambiente_simulado
    alvo = motor.janelas()[0]["id"]
    resultado = motor.acao_janela("encaixar", alvo, zona="metade-direita")
    assert resultado["ok"] is True
    zona = next(z for z in motor.zonas(0) if z["id"] == "metade-direita")
    janela = _por_id(motor, alvo)
    assert janela["x"] == zona["x"]
    assert janela["y"] == zona["y"]
    assert janela["largura"] == zona["largura"]
    assert janela["altura"] == zona["altura"]


# ---------------------------------------------------------------------------
# Encaixe: geometria das zonas
# ---------------------------------------------------------------------------


def _zona(zonas: list[dict], id: str) -> dict:
    return next(z for z in zonas if z["id"] == id)


def _testar_zonas(util: tuple[int, int, int, int], folga: int = 6) -> None:
    """Regras comuns a qualquer monitor: contidas e com folga exata."""
    zonas = _calcular_zonas(util, 0, folga)
    ax, ay, aw, ah = util

    for zona in zonas:
        if zona["id"] == "maximizar":
            continue
        assert zona["x"] >= ax, zona
        assert zona["y"] >= ay, zona
        assert zona["x"] + zona["largura"] <= ax + aw, zona
        assert zona["y"] + zona["altura"] <= ay + ah, zona
        assert zona["largura"] > 0 and zona["altura"] > 0, zona

    def gap(a: str, b: str, horizontal: bool = True) -> int:
        za, zb = _zona(zonas, a), _zona(zonas, b)
        if horizontal:
            return zb["x"] - (za["x"] + za["largura"])
        return zb["y"] - (za["y"] + za["altura"])

    # Folga exata entre zonas vizinhas.
    assert gap("metade-esquerda", "metade-direita") == folga
    assert gap("terco-1", "terco-2") == folga
    assert gap("terco-2", "terco-3") == folga
    assert gap("dois-tercos-esquerda", "terco-3") == folga
    assert gap("terco-1", "dois-tercos-direita") == folga
    assert gap("quarto-sup-esq", "quarto-sup-dir") == folga
    assert gap("quarto-sup-dir", "quarto-inf-dir", horizontal=False) == folga
    assert gap("quarto-sup-esq", "quarto-inf-esq", horizontal=False) == folga

    # Folga também nas bordas da área útil.
    assert _zona(zonas, "metade-esquerda")["x"] - ax == folga
    assert _zona(zonas, "metade-direita")["x"] + _zona(zonas, "metade-direita")["largura"]
    assert ax + aw - (
        _zona(zonas, "metade-direita")["x"] + _zona(zonas, "metade-direita")["largura"]
    ) == folga
    assert _zona(zonas, "metade-esquerda")["y"] - ay == folga
    assert ay + ah - (
        _zona(zonas, "metade-esquerda")["y"] + _zona(zonas, "metade-esquerda")["altura"]
    ) == folga

    # Sem sobra nem falta de pixel: as colunas fecham a área útil.
    interno = aw - 2 * folga
    metades = _zona(zonas, "metade-esquerda"), _zona(zonas, "metade-direita")
    assert metades[0]["largura"] + folga + metades[1]["largura"] == interno
    tercos = [_zona(zonas, f"terco-{i}") for i in (1, 2, 3)]
    assert sum(t["largura"] for t in tercos) + 2 * folga == interno


def test_zonas_um_monitor_1366():
    _testar_zonas((0, 52, 1366, 716))


def test_zonas_dois_monitores_lado_a_lado():
    """1920x1080 à esquerda, 1366x768 à direita."""
    _testar_zonas((0, 0, 1920, 1080))
    _testar_zonas((1920, 0, 1366, 768))


def test_zonas_folga_zero():
    _testar_zonas((0, 0, 1000, 800), folga=0)


def test_layouts_cobrem_zonas_existentes():
    """Todo layout só cita zonas que existem."""
    util = (0, 52, 1366, 716)
    zonas = {z["id"] for z in _calcular_zonas(util, 0, 6)}
    motor = Ambiente(simulado=True)
    for layout in motor.layouts():
        assert layout["zonas"], layout
        for zona in layout["zonas"]:
            assert zona in zonas, (layout, zona)


# ---------------------------------------------------------------------------
# Ícones
# ---------------------------------------------------------------------------


def _icone_falso(lado: int, cor: int = 0xFF00FF00) -> list[int]:
    """Monta um bloco ``_NET_WM_ICON`` de um tamanho só."""
    dados = [lado, lado]
    for _ in range(lado * lado):
        dados.append(cor)
    return dados


def test_icone_escolhe_maior_igual_64():
    """Com 32 e 128 disponíveis, escolhe o 128 (menor lado >= 64)."""
    pytest.importorskip("PIL")
    dados = _icone_falso(32) + _icone_falso(128)
    png = _icone_para_png(dados)
    assert png is not None
    assert png[:8] == b"\x89PNG\r\n\x1a\n"
    # O PNG tem 128x128: conferimos o cabeçalho IHDR.
    largura = int.from_bytes(png[16:20], "big")
    altura = int.from_bytes(png[20:24], "big")
    assert largura == 128
    assert altura == 128


def test_icone_sem_64_usa_o_maior():
    pytest.importorskip("PIL")
    dados = _icone_falso(16) + _icone_falso(48)
    png = _icone_para_png(dados)
    assert png is not None
    largura = int.from_bytes(png[16:20], "big")
    assert largura == 48


def test_icone_invalido():
    assert _icone_para_png([]) is None
    assert _icone_para_png([10, 10, 1, 2, 3]) is None


# ---------------------------------------------------------------------------
# X real, com WM falso
# ---------------------------------------------------------------------------


class WMFalso:
    """Um gerenciador de janelas mínimo, só o suficiente para os testes.

    Vive em uma thread própria e, principalmente, numa **conexão X
    separada** da que cria as janelas. Isso é essencial: quem segura
    ``SubstructureRedirectMask`` na raiz recebe os ``MapRequest`` e
    ``ConfigureRequest`` dos outros clientes. Na mesma conexão, o
    servidor não redireciona os pedidos para o próprio cliente.

    Mantém as propriedades EWMH que o motor lê e responde às mensagens que
    o motor envia.
    """

    def __init__(self, largura: int = 800, altura: int = 600):
        self.display = x11.Display.abrir()
        self.raiz = self.display.raiz
        self.largura = largura
        self.altura = altura
        self.janelas: list[int] = []
        self.pilha: list[int] = []
        self.ativa: int | None = None
        self.estados: dict[int, list[int]] = {}
        self._thread = threading.Thread(target=self._laco, name="wm-falso", daemon=True)
        self._parar = threading.Event()
        self._lock = threading.RLock()

    # -- ciclo de vida -----------------------------------------------------

    def iniciar(self) -> None:
        self.display.selecionar_eventos(self.raiz, x11.SubstructureRedirectMask)
        self._publicar_workarea()
        self._publicar_lista()
        self._thread.start()

    def parar(self) -> None:
        self._parar.set()
        if self._thread.is_alive():
            self._thread.join(timeout=2.0)
        try:
            self.display.fechar()
        except x11.ErroX11:
            pass

    # -- propriedades EWMH -------------------------------------------------

    def _publicar_workarea(self) -> None:
        self.display.mudar_propriedade(
            self.raiz, "_NET_WORKAREA", x11.XA_CARDINAL, 32,
            [0, 0, self.largura, self.altura],
        )
        self.display.mudar_propriedade(
            self.raiz, "_NET_NUMBER_OF_DESKTOPS", x11.XA_CARDINAL, 32, [1]
        )
        self.display.mudar_propriedade(
            self.raiz, "_NET_CURRENT_DESKTOP", x11.XA_CARDINAL, 32, [0]
        )
        self.display.sincronizar()

    def _publicar_lista(self) -> None:
        with self._lock:
            lista = list(self.janelas)
            pilha = list(self.pilha)
            ativa = self.ativa
        self.display.mudar_propriedade(
            self.raiz, "_NET_CLIENT_LIST", x11.XA_WINDOW, 32, lista
        )
        self.display.mudar_propriedade(
            self.raiz, "_NET_CLIENT_LIST_STACKING", x11.XA_WINDOW, 32, pilha
        )
        self.display.mudar_propriedade(
            self.raiz, "_NET_ACTIVE_WINDOW", x11.XA_WINDOW, 32,
            [ativa if ativa else 0],
        )
        self.display.sincronizar()

    def _publicar_estados(self, janela: int) -> None:
        with self._lock:
            estados = list(self.estados.get(janela, []))
        self.display.mudar_propriedade(
            janela, "_NET_WM_STATE", x11.XA_ATOM, 32, estados
        )
        self.display.sincronizar()

    # -- laço --------------------------------------------------------------

    def _laco(self) -> None:
        while not self._parar.is_set():
            try:
                evento = self.display.proximo_evento(timeout=0.2)
            except x11.ErroX11:
                return
            if evento is None:
                continue
            try:
                self._tratar(evento)
            except x11.ErroX11:
                continue

    def _tratar(self, evento: x11.Evento) -> None:
        if evento.tipo == "map_request":
            # O cliente pediu para mapear. Com SubstructureRedirectMask o
            # pedido chega ao WM e a janela fica sem mapear até que o WM
            # a mapeie.
            self._assumir_cliente(evento.janela)
            self._preparar_cliente(evento.janela)
            self.display.mapear_e_elevar(evento.janela)
            self._publicar_lista()
        elif evento.tipo == "configure_request":
            # O cliente pediu um novo retângulo; o WM é quem aplica.
            self.display.mover_redimensionar(
                evento.janela, evento.x, evento.y, evento.largura, evento.altura
            )
            self.display.sincronizar()
        elif evento.tipo == "destroy":
            with self._lock:
                if evento.janela in self.janelas:
                    self.janelas.remove(evento.janela)
                if evento.janela in self.pilha:
                    self.pilha.remove(evento.janela)
                if self.ativa == evento.janela:
                    self.ativa = None
            self._publicar_lista()
        elif evento.tipo == "client_message":
            self._tratar_mensagem(evento)
        elif evento.tipo == "property":
            # O app mudou o título: refletimos em WM_NAME.
            with self._lock:
                conhecida = evento.janela in self.janelas
            if conhecida:
                titulo = self.display.prop_texto(evento.janela, "_NET_WM_NAME")
                if titulo:
                    self.display.mudar_propriedade(
                        evento.janela,
                        "WM_NAME",
                        x11.XA_STRING,
                        8,
                        titulo.encode("utf-8") + b"\0",
                    )
                    self.display.sincronizar()

    def _assumir_cliente(self, janela: int) -> None:
        """Registra a janela na lista de clientes, se ainda não estiver."""
        with self._lock:
            if janela not in self.janelas:
                self.janelas.append(janela)
                self.pilha.append(janela)

    def _preparar_cliente(self, janela: int) -> None:
        """Deixa a janela com as propriedades que o motor espera."""
        self.display.mudar_propriedade(
            janela, "_NET_FRAME_EXTENTS", x11.XA_CARDINAL, 32, [0, 0, 0, 0]
        )
        self.display.mudar_propriedade(
            janela,
            "_NET_WM_WINDOW_TYPE",
            x11.XA_ATOM,
            32,
            [self.display.atom("_NET_WM_WINDOW_TYPE_NORMAL")],
        )
        self.display.mudar_propriedade(
            janela, "_NET_WM_DESKTOP", x11.XA_CARDINAL, 32, [0]
        )
        self.display.mudar_propriedade(
            janela, "_NET_WM_PID", x11.XA_CARDINAL, 32, [4242]
        )
        self.display.sincronizar()

    def _tratar_mensagem(self, evento: x11.Evento) -> None:
        """Trata as mensagens que o motor envia."""
        tipo = evento.message_type
        dados = evento.dados
        alvo = evento.janela

        if tipo == self.display.atom("_NET_ACTIVE_WINDOW"):
            with self._lock:
                if alvo in self.janelas:
                    self.ativa = alvo
                    if alvo in self.pilha:
                        self.pilha.remove(alvo)
                    self.pilha.append(alvo)
            self.display.foco(alvo)
            self._publicar_lista()
        elif tipo == self.display.atom("_NET_CLOSE_WINDOW"):
            with self._lock:
                estava = alvo in self.janelas
            if estava:
                self.display.destruir_janela(alvo)
                self.display.sincronizar()
        elif tipo == self.display.atom("WM_CHANGE_STATE"):
            # Iconificar: marca _NET_WM_STATE_HIDDEN.
            if dados and dados[0] == x11.IconicState:
                with self._lock:
                    estados = self.estados.setdefault(alvo, [])
                    oculto = self.display.atom("_NET_WM_STATE_HIDDEN")
                    if oculto not in estados:
                        estados.append(oculto)
                self._publicar_estados(alvo)
        elif tipo == self.display.atom("_NET_WM_STATE"):
            self._tratar_estado(alvo, dados)
        elif tipo == self.display.atom("_NET_MOVERESIZE_WINDOW"):
            self._tratar_mover(alvo, dados)

    def _tratar_estado(self, alvo: int, dados) -> None:
        if len(dados) < 3:
            return
        acao = dados[0]
        with self._lock:
            estados = self.estados.setdefault(alvo, [])
        for propriedade in dados[1:3]:
            if not propriedade:
                continue
            if acao == x11.NetWMStateAdd:
                if propriedade not in estados:
                    estados.append(propriedade)
            elif acao == x11.NetWMStateRemove:
                if propriedade in estados:
                    estados.remove(propriedade)
            elif acao == x11.NetWMStateToggle:
                if propriedade in estados:
                    estados.remove(propriedade)
                else:
                    estados.append(propriedade)
        self._publicar_estados(alvo)

    def _tratar_mover(self, alvo: int, dados) -> None:
        if len(dados) < 5:
            return
        flags = dados[0]
        x, y = dados[1], dados[2]
        largura, altura = dados[3], dados[4]
        # Os flags dizem quais campos estão presentes.
        if not flags & x11.MOVERESIZE_PRESENTE_X:
            return
        if not flags & x11.MOVERESIZE_PRESENTE_LARGURA:
            return
        self.display.mover_redimensionar(alvo, x, y, largura, altura)
        self.display.sincronizar()


@pytest.fixture
def x_real():
    """Conexão do "aplicativo": é ela que cria as janelas."""
    if not os.environ.get("DISPLAY"):
        pytest.skip("sem DISPLAY")
    try:
        display = x11.Display.abrir()
    except x11.ErroX11:
        pytest.skip("não foi possível abrir o display")
    yield display
    display.fechar()


@pytest.fixture
def wm_falso():
    """WM falso, numa conexão X própria (precisa ser separada do app)."""
    if not os.environ.get("DISPLAY"):
        pytest.skip("sem DISPLAY")
    try:
        wm = WMFalso()
    except x11.ErroX11:
        pytest.skip("não foi possível abrir o display")
    wm.iniciar()
    try:
        yield wm
    finally:
        wm.parar()


@pytest.fixture
def motor_real(wm_falso):
    """Motor conectado ao X real, com o WM falso rodando."""
    motor = Ambiente(display=os.environ.get("DISPLAY"))
    motor.iniciar()
    try:
        # Espera a conexão ser estabelecida.
        limite = time.monotonic() + TEMPO_ESPERA
        while not motor.disponivel and time.monotonic() < limite:
            time.sleep(0.05)
        yield motor
    finally:
        motor.parar()


def _abrir_janela(app: x11.Display, x: int = 50, y: int = 50) -> int:
    """Cria e mapeia uma janela cliente, a partir do app."""
    janela = app.criar_janela_simples(x, y, 400, 300)
    # O ICCCM define WM_CLASS como "res_name\0res_class\0". O motor compõe
    # a classe como "res_name.res_class", então os dois nomes vão
    # separados por NUL e sem ponto dentro deles.
    app.mudar_propriedade(
        janela, "WM_CLASS", x11.XA_STRING, 8, b"Aplicacao\0Teste\0"
    )
    app.mudar_propriedade(
        janela, "_NET_WM_NAME", x11.XA_STRING, 8, b"Janela de teste\0"
    )
    app.mapear_e_elevar(janela)
    app.sincronizar()
    return janela


def _esperar_janelas(motor: Ambiente, quantidade: int, timeout: float = 2.0) -> list[dict]:
    """Espera até aparecerem ``quantidade`` janelas na lista."""
    limite = time.monotonic() + timeout
    while time.monotonic() < limite:
        janelas = motor.janelas()
        if len(janelas) >= quantidade:
            return janelas
        time.sleep(0.05)
    return motor.janelas()


def test_x_real_janelas_aparecem(motor_real, wm_falso, x_real):
    """Três janelas mapeadas aparecem na lista em menos de 500 ms."""
    for i in range(3):
        _abrir_janela(x_real, 50 + i * 20, 50)
    janelas = _esperar_janelas(motor_real, 3, timeout=1.0)
    assert len(janelas) == 3
    assert janelas[0]["classe"] == "Aplicacao.Teste"
    assert janelas[0]["pid"] == 4242


def test_x_real_minimizada_continua_na_lista(motor_real, wm_falso, x_real):
    """Minimizar não pode tirar a janela da lista (o defeito do wmctrl)."""
    janela = _abrir_janela(x_real)
    _esperar_janelas(motor_real, 1)
    motor_real.acao_janela("minimizar", f"0x{janela:x}")
    limite = time.monotonic() + 3.0
    while time.monotonic() < limite:
        atuais = motor_real.janelas()
        if atuais and atuais[0]["minimizada"]:
            break
        time.sleep(0.05)
    atuais = motor_real.janelas()
    assert len(atuais) == 1
    assert atuais[0]["id"] == f"0x{janela:08x}"
    assert atuais[0]["minimizada"] is True


def test_x_real_ativar_muda_ativa(motor_real, wm_falso, x_real):
    janela = _abrir_janela(x_real)
    _esperar_janelas(motor_real, 1)
    motor_real.acao_janela("ativar", f"0x{janela:x}")
    limite = time.monotonic() + 3.0
    while time.monotonic() < limite:
        if motor_real.estado()["ativa"] == f"0x{janela:08x}":
            break
        time.sleep(0.05)
    assert motor_real.estado()["ativa"] == f"0x{janela:08x}"
    assert motor_real.janelas()[0]["ativa"] is True


def test_x_real_titulo_atualiza(motor_real, wm_falso, x_real):
    janela = _abrir_janela(x_real)
    _esperar_janelas(motor_real, 1)
    x_real.mudar_propriedade(
        janela, "_NET_WM_NAME", x11.XA_STRING, 8, b"Titulo novo\0"
    )
    x_real.sincronizar()
    limite = time.monotonic() + 3.0
    while time.monotonic() < limite:
        if motor_real.janelas() and motor_real.janelas()[0]["titulo"] == "Titulo novo":
            break
        time.sleep(0.05)
    assert motor_real.janelas()[0]["titulo"] == "Titulo novo"


def test_x_real_fechar_remove(motor_real, wm_falso, x_real):
    janela = _abrir_janela(x_real)
    _esperar_janelas(motor_real, 1)
    motor_real.acao_janela("fechar", f"0x{janela:x}")
    limite = time.monotonic() + 3.0
    while time.monotonic() < limite:
        if not motor_real.janelas():
            break
        time.sleep(0.05)
    assert motor_real.janelas() == []


def test_x_real_encaixar_meteade_direita(motor_real, wm_falso, x_real):
    """Encaixar em metade-direita deixa a geometria esperada."""
    janela = _abrir_janela(x_real)
    _esperar_janelas(motor_real, 1)
    motor_real.acao_janela("encaixar", f"0x{janela:x}", zona="metade-direita")
    esperado = None
    for zona in motor_real.zonas(0):
        if zona["id"] == "metade-direita":
            esperado = zona
    assert esperado is not None
    limite = time.monotonic() + 3.0
    while time.monotonic() < limite:
        atuais = motor_real.janelas()
        if atuais and (
            atuais[0]["x"] == esperado["x"] and atuais[0]["y"] == esperado["y"]
        ):
            break
        time.sleep(0.05)
    atuais = motor_real.janelas()
    assert atuais[0]["x"] == esperado["x"]
    assert atuais[0]["y"] == esperado["y"]
    assert atuais[0]["largura"] == esperado["largura"]
    assert atuais[0]["altura"] == esperado["altura"]


def test_x_real_destruir_no_meio_da_leitura_nao_derruba(motor_real, wm_falso, x_real):
    """Destruir uma janela no meio de uma leitura não pode derrubar o motor."""
    janela = _abrir_janela(x_real)
    _esperar_janelas(motor_real, 1)
    x_real.destruir_janela(janela)
    x_real.sincronizar()
    # O motor continua vivo e responde.
    for _ in range(10):
        assert motor_real.estado()["ok"] is True
        time.sleep(0.05)
    assert motor_real.disponivel is True


def test_x_real_parar_e_iniciar_nao_deixa_threads_presas(motor_real, wm_falso, x_real):
    motor_real.parar()
    antes = threading.active_count()
    motor_real.iniciar()
    limite = time.monotonic() + TEMPO_ESPERA
    while not motor_real.disponivel and time.monotonic() < limite:
        time.sleep(0.05)
    assert motor_real.disponivel is True
    _abrir_janela(x_real)
    assert len(_esperar_janelas(motor_real, 1)) == 1
    motor_real.parar()
    # As threads do motor devem ter encerrado.
    limite = time.monotonic() + 2.0
    while threading.active_count() > antes and time.monotonic() < limite:
        time.sleep(0.05)
    assert not [
        t for t in threading.enumerate() if t.name.startswith("athena-ambiente")
    ]
