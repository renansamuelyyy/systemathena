#!/usr/bin/python3
# SOMENTE TESTE, na sessão da pessoa: o "celular" manda arquivos ao computador pelo obexd de verdade.   mandar-bt.py arquivo…
import dbus, sys, time
from dbus.mainloop.glib import DBusGMainLoop
from gi.repository import GLib
DBusGMainLoop(set_as_default=True); s = dbus.SystemBus(); u = dbus.SessionBus(); A = "org.bluez.Adapter1"
H = sorted((c, x[A]["Address"]) for c, x in dbus.Interface(s.get_object("org.bluez", "/"), "org.freedesktop.DBus.ObjectManager").GetManagedObjects().items() if A in x); e = [a for c, a in H]
c = dbus.Interface(u.get_object("org.bluez.obex", "/org/bluez/obex"), "org.bluez.obex.Client1")
try: ses = c.CreateSession(e[0], {"Target": "opp", "Source": e[1]}, timeout=60)
except dbus.DBusException as x: print("celular: não conectou", x); sys.exit(1)
op = dbus.Interface(u.get_object("org.bluez.obex", ses), "org.bluez.obex.ObjectPush1")
for f in sys.argv[1:]:
    t, p = op.SendFile(f, timeout=90); q = dbus.Interface(u.get_object("org.bluez.obex", t), "org.freedesktop.DBus.Properties"); t0 = time.time(); st = ""
    while time.time() - t0 < 150:
        try: st = str(q.Get("org.bluez.obex.Transfer1", "Status"))
        except dbus.DBusException: st = st if st in ("complete", "error") else "sumiu (" + st + ")"; break
        if st in ("complete", "error"): break
        time.sleep(.3)
    print("celular:", f.split("/")[-1], st, "em %.1f s" % (time.time() - t0), flush=True)
    if st == "error": break
try: c.RemoveSession(ses)
except dbus.DBusException: pass
