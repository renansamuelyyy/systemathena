"""Testes extras da revisão (Claude): o que o WM falso original não cobria.

* WM com MOLDURA (reparenting), como Openbox e xfwm4 de verdade.
* Popups override-redirect (menus, dicas) não entram na barra.
* O X cai e volta: o processo sobrevive e o motor reconecta.
* CPU parada perto de zero.
* Importação como módulo de topo (é assim que a Athena carrega).
"""

from __future__ import annotations

import ctypes
import os
import subprocess
import sys
import threading
import time

import pytest

from ferramentas import x11
from ferramentas.ambiente import Ambiente

X = x11.X11
X.XReparentWindow.argtypes = [ctypes.c_void_p, ctypes.c_ulong, ctypes.c_ulong, ctypes.c_int, ctypes.c_int]
X.XMoveResizeWindow.argtypes = [ctypes.c_void_p, ctypes.c_ulong, ctypes.c_int, ctypes.c_int, ctypes.c_uint, ctypes.c_uint]


class _XSetWindowAttributes(ctypes.Structure):
    _fields_ = [("background_pixmap", ctypes.c_ulong), ("background_pixel", ctypes.c_ulong),
                ("border_pixmap", ctypes.c_ulong), ("border_pixel", ctypes.c_ulong),
                ("bit_gravity", ctypes.c_int), ("win_gravity", ctypes.c_int), ("backing_store", ctypes.c_int),
                ("backing_planes", ctypes.c_ulong), ("backing_pixel", ctypes.c_ulong), ("save_under", ctypes.c_int),
                ("event_mask", ctypes.c_long), ("do_not_propagate_mask", ctypes.c_long),
                ("override_redirect", ctypes.c_int), ("colormap", ctypes.c_ulong), ("cursor", ctypes.c_ulong)]


X.XUnmapWindow.argtypes = [ctypes.c_void_p, ctypes.c_ulong]
X.XDestroyWindow.argtypes = [ctypes.c_void_p, ctypes.c_ulong]
X.XChangeWindowAttributes.argtypes = [ctypes.c_void_p, ctypes.c_ulong, ctypes.c_ulong, ctypes.POINTER(_XSetWindowAttributes)]
CWOverrideRedirect = 1 << 9
MOLDURA = (4, 4, 24, 4)   # esquerda, direita, cima, baixo


class WMComMoldura:
    """WM mínimo que REPARENTA cada cliente numa moldura (como Openbox/xfwm4)."""

    def __init__(self):
        self.d = x11.Display.abrir()
        self.raiz = self.d.raiz
        self.clientes: list[int] = []
        self.molduras: dict[int, int] = {}
        self.ativa = 0
        self._parar = threading.Event()
        self._t = threading.Thread(target=self._laco, daemon=True)

    def iniciar(self):
        self.d.selecionar_eventos(self.raiz, x11.SubstructureRedirectMask | x11.SubstructureNotifyMask)
        self.d.mudar_propriedade(self.raiz, "_NET_WORKAREA", x11.XA_CARDINAL, 32, [0, 52, 1366, 716])
        self._publicar()
        self._t.start()

    def parar(self):
        self._parar.set()
        self._t.join(2)
        self.d.fechar()

    def _publicar(self):
        self.d.mudar_propriedade(self.raiz, "_NET_CLIENT_LIST", x11.XA_WINDOW, 32, list(self.clientes))
        self.d.mudar_propriedade(self.raiz, "_NET_CLIENT_LIST_STACKING", x11.XA_WINDOW, 32, list(self.clientes))
        self.d.mudar_propriedade(self.raiz, "_NET_ACTIVE_WINDOW", x11.XA_WINDOW, 32, [self.ativa])
        self.d.sincronizar()

    def _colocar(self, c: int, x: int, y: int, w: int, h: int):
        """Cliente com retângulo do CLIENTE (x, y, w, h): moldura em volta."""
        l, r, t, b = MOLDURA
        f = self.molduras[c]
        X.XMoveResizeWindow(self.d._ptr, f, x - l, y - t, w + l + r, h + t + b)
        X.XMoveResizeWindow(self.d._ptr, c, l, t, w, h)
        self.d.sincronizar()

    def _laco(self):
        while not self._parar.is_set():
            try:
                ev = self.d.proximo_evento(0.1)
            except x11.ConexaoPerdida:
                return
            except x11.ErroX11:
                continue        # erro assíncrono de uma janela que já morreu: um WM de verdade segue em frente
            if ev is None:
                continue
            try:
                self._tratar(ev)
            except x11.ErroX11:
                pass

    def _tratar(self, ev):
        if ev.tipo == "map_request" and ev.janela not in self.molduras:
            c = ev.janela
            l, r, t, b = MOLDURA
            f = self.d.criar_janela_simples(0, 0, 10, 10)
            self.molduras[c] = f
            self.d.selecionar_eventos(f, x11.SubstructureNotifyMask)   # o DestroyNotify do cliente chega pela moldura
            X.XReparentWindow(self.d._ptr, c, f, l, t)
            self.d.mudar_propriedade(c, "_NET_FRAME_EXTENTS", x11.XA_CARDINAL, 32, list(MOLDURA))
            self.d.mudar_propriedade(c, "_NET_WM_WINDOW_TYPE", x11.XA_ATOM, 32, [self.d.atom("_NET_WM_WINDOW_TYPE_NORMAL")])
            self._colocar(c, 200, 150, 400, 300)
            self.d.mapear_e_elevar(f)       # a MOLDURA é mapeada na raiz (é ela que gera MapNotify na raiz)
            self.d.mapear_e_elevar(c)
            self.clientes.append(c)
            self._publicar()
        elif ev.tipo == "destroy" and ev.janela in self.molduras:
            # o programa fechou (ou morreu): tira da lista e desfaz a moldura, como o xfwm4
            f = self.molduras.pop(ev.janela)
            if ev.janela in self.clientes:
                self.clientes.remove(ev.janela)
            if self.ativa == ev.janela:
                self.ativa = self.clientes[-1] if self.clientes else 0
            X.XDestroyWindow(self.d._ptr, f)
            self._publicar()
        elif ev.tipo == "client_message" and ev.message_type == self.d.atom("_NET_MOVERESIZE_WINDOW"):
            fl, x, y, w, h = ev.dados
            self._colocar(ev.janela, x, y, w, h)   # gravidade estática: x/y do CLIENTE
        elif ev.tipo == "client_message" and ev.message_type == self.d.atom("_NET_ACTIVE_WINDOW"):
            if self.d.atom("_NET_WM_STATE_HIDDEN") in self.d.prop_atomos(ev.janela, "_NET_WM_STATE"):
                self._estado_oculto(ev.janela, False)
            self.ativa = ev.janela
            self._publicar()
        elif ev.tipo == "client_message" and ev.message_type == self.d.atom("WM_CHANGE_STATE"):
            if ev.dados and ev.dados[0] == x11.IconicState:       # minimizar, como o Openbox: some da tela, fica na lista
                self._estado_oculto(ev.janela, True)
                if self.ativa == ev.janela:
                    self.ativa = 0
                self._publicar()
        elif ev.tipo == "client_message" and ev.message_type == self.d.atom("_NET_WM_STATE"):
            acao, p1, p2 = ev.dados[0], ev.dados[1], ev.dados[2]
            if self.d.atom("_NET_WM_STATE_HIDDEN") in (p1, p2) and acao == x11.NetWMStateRemove:
                self._estado_oculto(ev.janela, False)
                self._publicar()

    def _estado_oculto(self, c: int, oculto: bool):
        f = self.molduras.get(c)
        if f is None:
            return
        if oculto:
            X.XUnmapWindow(self.d._ptr, f)
            self.d.mudar_propriedade(c, "_NET_WM_STATE", x11.XA_ATOM, 32, [self.d.atom("_NET_WM_STATE_HIDDEN")])
        else:
            self.d.mapear_e_elevar(f)
            self.d.mudar_propriedade(c, "_NET_WM_STATE", x11.XA_ATOM, 32, [])
        self.d.sincronizar()


def _sem_display():
    return not os.environ.get("DISPLAY")


@pytest.fixture
def com_moldura():
    if _sem_display():
        pytest.skip("sem DISPLAY")
    wm = WMComMoldura()
    wm.iniciar()
    app = x11.Display.abrir()
    motor = Ambiente(display=os.environ["DISPLAY"])
    motor.iniciar()
    fim = time.monotonic() + 5
    while not motor.disponivel and time.monotonic() < fim:
        time.sleep(0.05)
    try:
        yield wm, app, motor
    finally:
        motor.parar()
        app.fechar()
        wm.parar()


def _esperar(cond, t=3.0):
    fim = time.monotonic() + t
    while time.monotonic() < fim:
        if cond():
            return True
        time.sleep(0.03)
    return cond()


def _abrir(app):
    j = app.criar_janela_simples(10, 10, 400, 300)
    app.mudar_propriedade(j, "WM_CLASS", x11.XA_STRING, 8, b"Navigator\0firefox-esr\0")
    app.mudar_propriedade(j, "_NET_WM_NAME", x11.XA_STRING, 8, b"Firefox\0")
    app.mapear_e_elevar(j)
    app.sincronizar()
    return j


def test_moldura_nao_vira_app_e_geometria_externa_certa(com_moldura):
    wm, app, motor = com_moldura
    j = _abrir(app)
    assert _esperar(lambda: len(motor.janelas()) == 1)
    time.sleep(0.4)   # as molduras foram mapeadas na raiz: nenhuma pode entrar na lista
    lista = motor.janelas()
    assert [x["id"] for x in lista] == [f"0x{j:08x}"], lista
    l, r, t, b = MOLDURA
    assert _esperar(lambda: motor.janelas()[0]["x"] == 200 - l and motor.janelas()[0]["y"] == 150 - t)
    w = motor.janelas()[0]
    assert (w["x"], w["y"], w["largura"], w["altura"]) == (200 - l, 150 - t, 400 + l + r, 300 + t + b)


def test_encaixe_com_moldura_poe_o_retangulo_externo_na_zona(com_moldura):
    wm, app, motor = com_moldura
    j = _abrir(app)
    assert _esperar(lambda: len(motor.janelas()) == 1)
    zona = next(z for z in motor.zonas(0) if z["id"] == "metade-direita")
    r = motor.acao_janela("encaixar", f"0x{j:08x}", zona="metade-direita")
    assert r["ok"], r
    alvo = (zona["x"], zona["y"], zona["largura"], zona["altura"])
    assert _esperar(lambda: tuple(motor.janelas()[0][k] for k in ("x", "y", "largura", "altura")) == alvo), motor.janelas()[0]


def test_popup_override_redirect_nao_entra(com_moldura):
    wm, app, motor = com_moldura
    _abrir(app)
    assert _esperar(lambda: len(motor.janelas()) == 1)
    pop = app.criar_janela_simples(300, 300, 120, 80)
    at = _XSetWindowAttributes(); at.override_redirect = 1
    X.XChangeWindowAttributes(app._ptr, pop, CWOverrideRedirect, ctypes.byref(at))
    app.mudar_propriedade(pop, "WM_CLASS", x11.XA_STRING, 8, b"menu\0Firefox\0")
    app.mapear_e_elevar(pop)
    app.sincronizar()
    time.sleep(0.5)
    assert len(motor.janelas()) == 1


def test_clique_no_app_nao_considera_janela_fora_da_barra(com_moldura):
    wm, app, motor = com_moldura
    j = _abrir(app)
    assert _esperar(lambda: len(motor.janelas()) == 1)
    r = motor.acao_app("clique", "firefox-esr")
    assert r["ok"] and r["id"] == f"0x{j:08x}"


def test_cpu_parada_perto_de_zero(com_moldura):
    wm, app, motor = com_moldura
    _abrir(app)
    assert _esperar(lambda: len(motor.janelas()) == 1)
    time.sleep(0.5)
    t0 = time.process_time()
    time.sleep(3.0)
    gasto = time.process_time() - t0   # processo inteiro (motor + WM de teste), 3 s parado
    assert gasto < 0.25, gasto


def test_x_cai_e_volta_processo_sobrevive_e_reconecta(tmp_path):
    """Mata o Xvfb com o motor conectado: o processo NÃO pode morrer (exit do Xlib) e reconecta."""
    script = tmp_path / "queda.py"
    script.write_text(f'''
import os, subprocess, sys, time
sys.path.insert(0, {repr(os.path.join(os.path.dirname(os.path.dirname(__file__)), "ferramentas"))})
os.environ.pop("ATHENA_SISTEMA_SIMULA", None)
xv = subprocess.Popen(["Xvfb", ":77", "-screen", "0", "800x600x24"], stderr=subprocess.DEVNULL)
time.sleep(1.0)
import ambiente                      # como módulo de topo, igual à Athena
m = ambiente.Ambiente(display=":77"); m.iniciar()
fim = time.time() + 5
while not m.disponivel and time.time() < fim: time.sleep(0.05)
print("conectou", m.disponivel, flush=True)
xv.kill(); xv.wait()
fim = time.time() + 6
while m.disponivel and time.time() < fim: time.sleep(0.05)
print("caiu", not m.disponivel, flush=True)
r = m.acao_janela("ativar", "0x00000001")       # ação com o X fora: não pode derrubar
print("acao", r.get("ok"), flush=True)
xv = subprocess.Popen(["Xvfb", ":77", "-screen", "0", "800x600x24"], stderr=subprocess.DEVNULL)
fim = time.time() + 12
while not m.disponivel and time.time() < fim: time.sleep(0.1)
print("voltou", m.disponivel, flush=True)
m.parar(); xv.kill(); xv.wait()
print("fim", flush=True)
''')
    r = subprocess.run([sys.executable, str(script)], capture_output=True, text=True, timeout=60)
    saida = r.stdout
    assert r.returncode == 0, (r.returncode, saida, r.stderr[-800:])
    assert "conectou True" in saida
    assert "caiu True" in saida
    assert "acao False" in saida
    assert "voltou True" in saida
    assert "fim" in saida


def test_importa_como_modulo_de_topo():
    pasta = os.path.join(os.path.dirname(os.path.dirname(__file__)), "ferramentas")
    r = subprocess.run([sys.executable, "-c", f"import sys; sys.path.insert(0, {pasta!r}); import ambiente, ambiente_rotas, x11; "
                        "a = ambiente.Ambiente(simulado=True); print(len(a.janelas()))"],
                       capture_output=True, text=True, timeout=30, env={**os.environ, "DISPLAY": os.environ.get("DISPLAY", "")})
    assert r.returncode == 0, r.stderr[-800:]
    assert r.stdout.strip() == "3"


def test_minimizar_com_moldura_continua_na_barra_e_volta(com_moldura):
    """O defeito que o Senhor viu: minimizado sumia da barra. Com WM de moldura (como o Openbox)."""
    wm, app, motor = com_moldura
    j = _abrir(app)
    assert _esperar(lambda: len(motor.janelas()) == 1)
    wid = f"0x{j:08x}"
    assert motor.acao_janela("minimizar", wid)["ok"]
    assert _esperar(lambda: motor.janelas() and motor.janelas()[0]["minimizada"] is True)
    time.sleep(0.3)
    assert [x["id"] for x in motor.janelas()] == [wid]          # continua na barra
    assert motor.acao_janela("ativar", wid)["ok"]
    assert _esperar(lambda: motor.janelas()[0]["minimizada"] is False and motor.estado()["ativa"] == wid)


def test_programa_morre_e_outro_abre_o_motor_acompanha(com_moldura):
    """Um programa que morre (kill) some da barra, e o próximo que abrir aparece normalmente."""
    wm, app, motor = com_moldura
    outro = x11.Display.abrir()          # o "programa" é uma conexão própria: fechar = o programa sair
    j = outro.criar_janela_simples(10, 10, 300, 200)
    outro.mudar_propriedade(j, "WM_CLASS", x11.XA_STRING, 8, b"Thunar\0Thunar\0")
    outro.mapear_e_elevar(j)
    outro.sincronizar()
    assert _esperar(lambda: len(motor.janelas()) == 1)
    outro.fechar()
    assert _esperar(lambda: motor.janelas() == []), motor.janelas()
    k = _abrir(app)
    assert _esperar(lambda: [x["id"] for x in motor.janelas()] == [f"0x{k:08x}"]), motor.janelas()
