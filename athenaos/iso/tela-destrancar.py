# Prova local da tela de destrancar (SOMENTE TESTE): liga o arranque numa máquina virtual, digita a senha com as teclas de um ABNT2 e fotografa
ini, senha, nome, extra = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4] if len(sys.argv) > 4 else ""
D = "/home/claude/raiz/tmp/dest/"; B = "/home/claude/raiz/boot/vmlinuz-6.14.0-15-generic"
for f in ("/tmp/mon", "/tmp/serial"):
    if os.path.exists(f): os.remove(f)
p = subprocess.Popen(["qemu-system-x86_64", "-m", "1500", "-smp", "2", "-cpu", "max", "-kernel", B, "-initrd", D + ini, "-append", "root=/dev/mapper/alvo quiet splash console=ttyS0 console=tty0 plymouth.ignore-serial-consoles vt.handoff=7 " + extra,
  "-drive", f"file={D}disco.img,format=raw,if=virtio,snapshot=on", "-device", "virtio-vga", "-display", "none", "-device", "qemu-xhci", "-device", "usb-kbd", "-monitor", "unix:/tmp/mon,server,nowait", "-serial", "file:/tmp/serial", "-nic", "none"])
time.sleep(2); s = socket.socket(socket.AF_UNIX); s.connect("/tmp/mon")
def m(c, t=.25): s.sendall(c.encode() + b"\n"); time.sleep(t)
def foto(n): m(f"screendump /tmp/{nome}-{n}.png -f png", 1)
K = {"ç": ["semicolon"], "/": ["ro"], "?": ["shift-ro"], ";": ["slash"], ":": ["shift-slash"], "ã": ["apostrophe", "a"], "é": ["bracket_left", "e"]}
for i in range(int(os.environ.get("ESPERA", "10"))): time.sleep(8); foto(f"boot")
foto("1")
for c in senha:
    for k in K.get(c, [c]): m("sendkey " + k, .35)
time.sleep(3); foto("2"); m("sendkey ret"); time.sleep(25); foto("3"); m("quit"); p.wait(20)
print(open("/tmp/serial", "rb").read()[-1500:].decode(errors="replace"))
