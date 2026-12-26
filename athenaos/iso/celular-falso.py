#!/usr/bin/python3
# SOMENTE TESTE, dentro da máquina virtual: o "celular" (ou o teclado) do outro lado do Bluetooth. Os dois rádios são de mentira
# (btvirt), mas o núcleo, o BlueZ, o pareamento e a transferência são os de verdade.
#   celular-falso.py nome <nome>                     põe o nome e o tipo no segundo rádio
#   celular-falso.py parear <jeito> <resposta>       procura o computador e pede para parear. jeito: DisplayYesNo, NoInputNoOutput, KeyboardOnly (digita o código que a tela mostrar)
#   celular-falso.py esquecer | estado | os-dois      (os-dois: pareia sem ninguém clicar, para ver o que fica depois de reiniciar)
import dbus, dbus.service, re, sys, time
from dbus.mainloop.glib import DBusGMainLoop
from gi.repository import GLib
DBusGMainLoop(set_as_default=True); bus = dbus.SystemBus(); L = GLib.MainLoop(); P = "org.freedesktop.DBus.Properties"
def objs(): return dbus.Interface(bus.get_object("org.bluez", "/"), "org.freedesktop.DBus.ObjectManager").GetManagedObjects()
H = sorted(c for c, x in objs().items() if "org.bluez.Adapter1" in x)          # os dois rádios: o do computador e o do celular
if len(H) < 2: print("celular: faltam rádios", H); sys.exit(1)
def placa(n): return bus.get_object("org.bluez", H[n])
def prop(o, i, k, v=None): p = dbus.Interface(o, P); return p.Get(i, k) if v is None else p.Set(i, k, v)
A, D = "org.bluez.Adapter1", "org.bluez.Device1"; meu = prop(placa(0), A, "Address"); dele = prop(placa(1), A, "Address")
def achar(n, end): return next((c for c, x in objs().items() if D in x and c.startswith(H[n] + "/") and x[D]["Address"] == end), None)
class Agente(dbus.service.Object):
    resposta = "sim"
    def diz(s, *a): print("celular:", *a, flush=True)
    @dbus.service.method("org.bluez.Agent1", in_signature="ou")
    def RequestConfirmation(s, d, c):
        s.diz("mostra o código %06d" % c)
        if s.resposta != "sim": raise dbus.DBusException("nao", name="org.bluez.Error.Rejected")
    @dbus.service.method("org.bluez.Agent1", in_signature="o")
    def RequestAuthorization(s, d): s.diz("autoriza")
    @dbus.service.method("org.bluez.Agent1", in_signature="os")
    def AuthorizeService(s, d, u): s.diz("serviço", u)
    @dbus.service.method("org.bluez.Agent1", in_signature="o", out_signature="u", async_callbacks=("ok", "er"))
    def RequestPasskey(s, d, ok, er):      # o "teclado": digita o código que o computador está mostrando (o btmon vê os dois lados)
        def digita(): t = open("/tmp/btmon.txt", errors="replace").read(); c = [int(x, 16) for x in re.findall(r"Passkey: 0x([0-9a-f]+)", t)]; c = [x for x in c if x]; c or s.diz("btmon:", [l.strip() for l in t.splitlines() if "asskey" in l][-6:]); s.diz("digitou", *["%06d" % x for x in c[-1:]]); ok(dbus.UInt32(c[-1] if c else 0)); return False
        s.diz("pediram o código"); GLib.timeout_add(9000, digita)
    @dbus.service.method("org.bluez.Agent1", in_signature="ouq")
    def DisplayPasskey(s, d, c, n): s.diz("mostra %06d (%d)" % (c, n))
    @dbus.service.method("org.bluez.Agent1")
    def Cancel(s): s.diz("cancelado")
    @dbus.service.method("org.bluez.Agent1")
    def Release(s): pass
o = sys.argv[1]
if o == "nome":
    prop(placa(1), A, "Alias", sys.argv[2]); prop(placa(1), A, "Discoverable", True); prop(placa(1), A, "Pairable", True); print("nome:", prop(placa(1), A, "Alias"), "computador", meu, "celular", dele)
elif o == "estado":
    for c, x in sorted(objs().items()):
        if A in x: print(c, "ligada" if x[A]["Powered"] else "desligada", "visível" if x[A]["Discoverable"] else "invisível", x[A]["Address"])
        if D in x: print(c, x[D].get("Alias"), x[D].get("Icon", "-"), *[k for k in ("Paired", "Trusted", "Connected") if x[D][k]])
elif o == "esquecer":
    for n in (0, 1):
        for c, x in objs().items():
            if D in x and c.startswith(H[n] + "/"): dbus.Interface(placa(n), A).RemoveDevice(c)
    print("esquecidos")
elif o in ("parear", "os-dois"):
    jeito = "NoInputNoOutput" if o == "os-dois" else sys.argv[2]; ag = Agente(bus, "/celular"); ag.resposta = sys.argv[3] if len(sys.argv) > 3 else "sim"; g = dbus.Interface(bus.get_object("org.bluez", "/org/bluez"), "org.bluez.AgentManager1"); g.RegisterAgent("/celular", jeito)
    if o == "os-dois": g.RequestDefaultAgent("/celular"); prop(placa(0), A, "Pairable", True); prop(placa(0), A, "Discoverable", True)
    a = dbus.Interface(placa(1), A); le = jeito == "KeyboardOnly"; a.SetDiscoveryFilter({"Transport": "le" if le else "bredr"}); a.StartDiscovery(); t = time.time(); c = None
    def passo():
        global c
        c = achar(1, meu)
        if c is None and time.time() - t < 25: return True
        a.StopDiscovery()
        if c is None: print("celular: não achou o computador", flush=True); L.quit(); return False
        print("celular: achou", prop(bus.get_object("org.bluez", c), D, "Alias"), flush=True)
        def fim(e=None): print("celular: pareado" if e is None else "celular: não pareou " + e.get_dbus_name(), flush=True); o == "os-dois" and e is None and prop(bus.get_object("org.bluez", achar(0, dele)), D, "Trusted", True); GLib.timeout_add(1500, L.quit)
        dbus.Interface(bus.get_object("org.bluez", c), D).Pair(reply_handler=fim, error_handler=fim, timeout=90); return False
    GLib.timeout_add(700, passo); L.run()
