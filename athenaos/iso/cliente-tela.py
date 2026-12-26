# SOMENTE TESTE: um app de verdade pedindo pelo portal do Linux (não direto no da Athena) para ver a tela ou mexer no computador.
# cliente-tela.py tela|controle <tipos> [segundos] [guardar]   grava /tmp/quadro.jpg com o que recebeu
import dbus, os, subprocess, sys, time
from dbus.mainloop.glib import DBusGMainLoop
from gi.repository import GLib
DBusGMainLoop(set_as_default=True); b = dbus.SessionBus(); L = GLib.MainLoop(); eu = b.get_unique_name()[1:].replace(".", "_"); n = [0]
o = b.get_object("org.freedesktop.portal.Desktop", "/org/freedesktop/portal/desktop"); P = "org.freedesktop.portal."
modo, tipos, dura = sys.argv[1], int(sys.argv[2]), float(sys.argv[3]) if len(sys.argv) > 3 else 8; guardar = int(sys.argv[4]) if len(sys.argv) > 4 else 0
C = dbus.Interface(o, P + "ScreenCast"); M = dbus.Interface(o, P + "RemoteDesktop") if modo == "controle" else C
def diz(*a): print(*a, flush=True)
def pede(f, *a, **op):
    n[0] += 1; t = f"t{os.getpid()}_{n[0]}"; r = {}; op["handle_token"] = t
    s = b.add_signal_receiver(lambda c, v: (r.update(c=int(c), v=v), L.quit()), "Response", P + "Request", path=f"/org/freedesktop/portal/desktop/request/{eu}/{t}")
    f(*a, dbus.Dictionary(op, signature="sv")); L.run(); s.remove(); return r["c"], r["v"]
c, v = pede(M.CreateSession, session_handle_token=f"s{os.getpid()}"); S = dbus.ObjectPath(v["session_handle"]); diz("sessao", c)
b.add_signal_receiver(lambda *a: (diz("FECHOU"), os._exit(0)), "Closed", P + "Session", path=S)
if modo == "controle": diz("aparelhos", pede(M.SelectDevices, S, types=dbus.UInt32(3))[0])
op = dict(types=dbus.UInt32(tipos), cursor_mode=dbus.UInt32(2), multiple=dbus.Boolean(False))
if guardar: op["persist_mode"] = dbus.UInt32(guardar)
if guardar and os.path.exists("/tmp/bilhete"): op["restore_token"] = open("/tmp/bilhete").read()
diz("fontes", pede(C.SelectSources, S, **op)[0]); t = time.time(); c, v = pede(M.Start, S, ""); diz("resposta", c, round(time.time() - t, 1), "s", {k: str(x)[:120] for k, x in v.items()})
if c: sys.exit()
if "restore_token" in v: open("/tmp/bilhete", "w").write(str(v["restore_token"]))
no = int(v["streams"][0][0]); fd = C.OpenPipeWireRemote(S, dbus.Dictionary({}, signature="sv")).take()
if modo == "controle":
    d = dbus.Dictionary({}, signature="sv"); time.sleep(1.5); M.NotifyPointerMotionAbsolute(S, d, dbus.UInt32(no), 960.0, 560.0); time.sleep(.3)
    for e in (1, 0): M.NotifyPointerButton(S, d, dbus.Int32(272), dbus.UInt32(e)); time.sleep(.1)
    for l in "Escrito de longe: ação, café!":
        for e in (1, 0): M.NotifyKeyboardKeysym(S, d, dbus.Int32(ord(l)), dbus.UInt32(e)); time.sleep(.03)
    try: e = M.ConnectToEIS(S, d).take(); diz("canal novo (EIS)", e > 0); os.close(e)
    except Exception as x: diz("canal novo (EIS): ERRO", x)
g = subprocess.Popen(["timeout", "20", "gst-launch-1.0", "-q", "pipewiresrc", f"fd={fd}", f"path={no}", "num-buffers=1", "!", "videoconvert", "!", "jpegenc", "quality=60", "!", "filesink", "location=/tmp/quadro.jpg"], pass_fds=(fd,), stderr=subprocess.PIPE, text=True)
def viu():
    if g.poll() is None: return True
    diz("quadro", g.returncode, os.path.exists("/tmp/quadro.jpg") and os.path.getsize("/tmp/quadro.jpg"), g.stderr.read()[-300:]); return False
GLib.timeout_add(200, viu); GLib.timeout_add(int(dura * 1000), L.quit); L.run(); diz("fim")
