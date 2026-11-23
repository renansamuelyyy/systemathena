#!/usr/bin/env python3
"""
Teste de persistência de verdade: o athena-os.iso gravado num "pendrive" virtual (USB numa máquina virtual QEMU),
como o Senhor grava com o Rufus/Etcher. Dois boots:

  1º boot (sem persistência): liga "Guardar tudo no pendrive" pela própria Athena (a API que a tela usa), deixa
     marcas (arquivo, memória da Athena, opção dos Ajustes), configura e liga a VPN com a trava. Desliga.
  2º boot: confere que a persistência entrou sozinha e que tudo continua lá — inclusive a trava da VPN carregada
     ANTES da rede (nada sai sem a VPN). Desliga a VPN e confere que a internet volta.

Prints da tela (Athena rodando na máquina virtual) em cada boot. Uso: persistencia.py <iso> <saida>
"""
import json
import os
import re
import socket
import subprocess
import sys
import time

ISO, SAIDA = sys.argv[1], sys.argv[2]
os.makedirs(SAIDA, exist_ok=True)
USB = os.path.join(SAIDA, "pendrive.img")
OK, FALHA = [], []
LOG = open(os.path.join(SAIDA, "serial.log"), "a", buffering=1, encoding="utf-8", errors="replace")


def passa(t):
    OK.append(t)
    print("PASSOU ", t, flush=True)


def falha(t):
    FALHA.append(t)
    print("FALHOU ", t, flush=True)


def confere(cond, t):
    (passa if cond else falha)(t)


# ---------------------------------------------------------------- máquina virtual
def kernel():
    """vmlinuz e initrd de dentro do ISO (boot direto: a linha de comando é a mesma do menu do pendrive)."""
    lst = subprocess.run(["xorriso", "-indev", ISO, "-find", "/live", "-type", "f"], capture_output=True, text=True).stdout
    vm = sorted(re.findall(r"'(/live/vmlinuz[^']*)'", lst))[0]
    ini = sorted(re.findall(r"'(/live/initrd[^']*)'", lst))[0]
    for de, para in ((vm, "vmlinuz"), (ini, "initrd")):
        subprocess.run(["xorriso", "-osirrox", "on", "-indev", ISO, "-extract", de, os.path.join(SAIDA, para)], capture_output=True, check=True)
    # o menu de boot de verdade tem que pedir a persistência
    cfgs = subprocess.run(["xorriso", "-osirrox", "on", "-indev", ISO, "-extract", "/boot/grub/grub.cfg", os.path.join(SAIDA, "grub.cfg")],
                          capture_output=True)
    try:
        g = open(os.path.join(SAIDA, "grub.cfg"), encoding="utf-8", errors="replace").read()
        confere("persistence" in g and "persistence-media=removable-usb" in g, "o menu de boot do ISO liga a persistência")
    except OSError:
        print("(sem grub.cfg no ISO para conferir)", cfgs.returncode)
    return os.path.join(SAIDA, "vmlinuz"), os.path.join(SAIDA, "initrd")


CMDLINE = ("boot=live components persistence persistence-media=removable-usb username=athena hostname=athena-os "
           "locales=pt_BR.UTF-8 keyboard-layouts=br timezone=America/Sao_Paulo console=tty0 console=ttyS0,115200")


class VM:
    def __init__(self, n):
        self.n = n
        vm, ini = KER
        self.sock = f"/tmp/serial{n}.sock"
        self.mon = f"/tmp/mon{n}.sock"
        for f in (self.sock, self.mon):
            if os.path.exists(f):
                os.remove(f)
        kvm = ["-enable-kvm", "-cpu", "host"] if os.access("/dev/kvm", os.W_OK) else []
        self.p = subprocess.Popen(["qemu-system-x86_64", *kvm, "-m", "4096", "-smp", "2", "-no-reboot",
                                   "-kernel", vm, "-initrd", ini, "-append", CMDLINE,
                                   "-device", "qemu-xhci", "-drive", f"if=none,id=usb,file={USB},format=raw",
                                   "-device", "usb-storage,drive=usb,removable=on",
                                   "-netdev", "user,id=n0", "-device", "virtio-net-pci,netdev=n0",
                                   "-vga", "std", "-display", "none",
                                   "-serial", f"unix:{self.sock},server=on,wait=off", "-monitor", f"unix:{self.mon},server=on,wait=off"],
                                  stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        for _ in range(100):
            if os.path.exists(self.sock):
                break
            time.sleep(0.1)
        self.s = socket.socket(socket.AF_UNIX)
        self.s.connect(self.sock)
        self.s.settimeout(1)
        self.buf = ""

    def le(self, padrao, tempo):
        fim = time.time() + tempo
        while time.time() < fim:
            m = re.search(padrao, self.buf)
            if m:
                pedaco = self.buf[:m.end()]
                self.buf = self.buf[m.end():]
                return pedaco
            try:
                d = self.s.recv(65536).decode("utf-8", "replace")
                if not d:
                    break
                LOG.write(d)
                self.buf = (self.buf + d)[-400000:]
            except socket.timeout:
                if self.p.poll() is not None:
                    break
        return None

    def manda(self, t):
        self.s.sendall(t.encode())

    def entra(self):
        t0 = time.time()
        if self.le(r"athena-os login: ?$|login: ?$", 420) is None:
            return False
        print(f"  boot {self.n}: tela de login em {time.time() - t0:.0f} s", flush=True)
        self.manda("athena\n")
        if self.le(r"[Pp]assword: ?$|[Ss]enha: ?$", 30) is None:
            return False
        self.manda("live\n")
        if self.le(r"\$ ?$", 60) is None:
            return False
        self.manda("bind 'set enable-bracketed-paste off' 2>/dev/null; sudo dmesg -n 1; export PS1='PRONTO# '; stty -echo cols 250\n")
        self.le(r"PRONTO# ?$", 20)
        return True

    def cmd(self, c, tempo=120):
        """Roda um comando no PC virtual; devolve a saída."""
        marca = f"FIM{int(time.time() * 1000) % 10**8}"
        self.manda(f"{c}; echo {marca}:$?\n")
        out = self.le(rf"{marca}:(\d+)", tempo)
        if out is None:
            return "", 999
        m = re.search(rf"{marca}:(\d+)", out)
        txt = re.sub(r"\x1b\[[0-9;?]*[A-Za-z]|\r", "", out[:m.start()]).strip()
        self.le(r"PRONTO# ?$", 5)
        return txt, int(m.group(1))

    def tela(self, nome):
        try:
            mon = socket.socket(socket.AF_UNIX)
            mon.connect(self.mon)
            mon.sendall(f"screendump /tmp/{nome}.ppm\n".encode())
            time.sleep(2)
            mon.close()
            subprocess.run(["convert", f"/tmp/{nome}.ppm", os.path.join(SAIDA, nome + ".png")], check=False)
        except OSError as e:
            print("print falhou:", e)

    def desliga(self):
        self.manda("sync; sudo poweroff\n")
        try:
            self.p.wait(timeout=180)
        except subprocess.TimeoutExpired:
            self.p.kill()


def espera_athena(vm, tempo=240):
    fim = time.time() + tempo
    while time.time() < fim:
        out, c = vm.cmd("curl -s -m 3 http://127.0.0.1:8080/api/os/estado", 20)
        if c == 0 and "{" in out:
            try:
                return json.loads(out[out.index("{"):])
            except ValueError:
                pass
        time.sleep(4)
    return None


def api(vm, rota, corpo=None):
    if corpo is None:
        out, c = vm.cmd(f"curl -s -m 20 http://127.0.0.1:8080{rota}", 60)
    else:
        dados = json.dumps(corpo).replace("'", "'\\''")
        out, c = vm.cmd(f"curl -s -m 60 -X POST -H 'Content-Type: application/json' -d '{dados}' http://127.0.0.1:8080{rota}", 120)
    try:
        return json.loads(out[out.index("{"):])
    except (ValueError, IndexError):
        print("   resposta estranha:", out[:300])
        return {}


CONF_VPN = """[Interface]
PrivateKey = kL8ab1rT0ZpCwEQx9d4n3yUhZ0bQ8x7mT6fV2sJ1HmU=
Address = 10.2.0.2/32
DNS = 10.2.0.1

[Peer]
PublicKey = AFsjBzDwHjm0oYQ1yRrQ2W9bL3l6R5q1t0b5V9k8xXg=
AllowedIPs = 0.0.0.0/0, ::/0
Endpoint = 185.107.56.90:51820
"""

# ----------------------------------------------------------------
print("================ preparando o pendrive virtual (8 GB, o ISO gravado como o Rufus/Etcher em modo DD)", flush=True)
subprocess.run(["truncate", "-s", "8G", USB], check=True)
subprocess.run(["dd", f"if={ISO}", f"of={USB}", "bs=4M", "conv=notrunc", "status=none"], check=True)
KER = kernel()
print("kvm:", os.access("/dev/kvm", os.W_OK), flush=True)

print("\n================ 1º boot: pendrive sem persistência (o Senhor já mexe em coisas antes de ligar)", flush=True)
vm = VM(1)
if not vm.entra():
    falha("1º boot: não chegou na tela de login pelo serial")
    vm.p.kill()
    print(f"\n================ RESULTADO: {len(OK)} passaram, {len(FALHA)} falharam")
    sys.exit(1)
passa("1º boot: o sistema ligou do pendrive")
# os ajudantes de root na versão do repositório (o ISO pode ser da montagem anterior)
import base64 as _b
for nome in ("athena-persistencia", "athena-vpn"):
    cam = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "raiz", "usr", "local", "bin", nome)
    b = _b.b64encode(open(cam, "rb").read()).decode()
    vm.cmd(f"rm -f /tmp/{nome}.b64")
    for k in range(0, len(b), 2000):
        vm.cmd(f"echo -n {b[k:k + 2000]} >> /tmp/{nome}.b64", 20)
    out, c = vm.cmd(f"base64 -d /tmp/{nome}.b64 | sudo tee /usr/local/bin/{nome} >/dev/null && sudo chmod 755 /usr/local/bin/{nome} && sha256sum /usr/local/bin/{nome}")
    print("   versão do repositório:", nome, out[:16])
out, c = vm.cmd("findmnt -rn /run/live/persistence/* >/dev/null 2>&1")
confere(c != 0, "1º boot: ainda sem persistência (como sai do ISO)")
out, c = vm.cmd("sudo athena-persistencia estado")
print("   estado:", out[-400:])
try:
    est = json.loads(out[out.index("{"):])
except ValueError:
    est = {}
confere(est.get("pendrive") is True and est.get("livre_gb", 0) > 4, f"o pendrive foi reconhecido ({est.get('livre_gb')} GB vazios)")
e = espera_athena(vm)
confere(bool(e), "a Athena ligou (servidor respondendo)")
vm.tela("1-primeiro-boot")
# o que o Senhor faz ANTES de ligar a persistência (tem que ir junto para o pendrive)
vm.cmd("echo 'Athena lembra disto' > ~/marca-do-senhor.txt")
vm.cmd("mkdir -p ~/athena/dados && echo '{\"teste\": \"persistencia\"}' > ~/athena/dados/teste-persistencia.json")
r = api(vm, "/api/os/opcoes", {"tamanho": "maior", "janelas": "cheias"})
import base64
vm.cmd("echo " + base64.b64encode(CONF_VPN.encode()).decode() + " | base64 -d > /tmp/vpn.conf")
out, c = vm.cmd("( echo '#NOME: Teste NL'; cat /tmp/vpn.conf ) | sudo athena-vpn importar 2>&1 | tail -1", 120)
confere(out.strip().startswith("OK"), f"VPN importada ({out.strip()[-80:]})")
out, c = vm.cmd("sudo athena-vpn ligar 2>&1 | tail -1", 120)
confere(out.strip().startswith("OK"), "VPN ligada (com a trava)")
out, c = vm.cmd("curl -s -m 8 -o /dev/null -w '%{http_code}' https://www.google.com/generate_204")
confere(not out.strip().endswith("204"), "com a VPN sem conectar (servidor de teste), a internet fica bloqueada: nada vaza")
# agora liga a persistência pela Athena (a mesma API do botão)
pd = api(vm, "/api/os/pendrive")
confere(pd.get("pendrive") is True and not pd.get("persistente"), "a tela da Athena vê o pendrive e a persistência desligada")
r = api(vm, "/api/os/pendrive", {"acao": "criar", "tamanho": "3072"})
confere(r.get("ok") is True, "pedir para ligar a persistência (pela Athena)")
fim = time.time() + 400
while time.time() < fim:
    pd = api(vm, "/api/os/pendrive")
    if not pd.get("rodando"):
        break
    time.sleep(3)
confere(pd.get("pronto") is True and not pd.get("erro"), f"persistência criada: {pd.get('texto') or pd.get('erro')}")
out, c = vm.cmd("lsblk -o NAME,SIZE,LABEL,FSTYPE /dev/sda")
print(out)
out2, c2 = vm.cmd("lsblk -nro LABEL,FSTYPE /dev/sda | grep -qx 'persistence ext4'")
confere(c2 == 0, "a partição 'persistence' (ext4) existe no pendrive")
vm.tela("2-persistencia-ligada")
vm.desliga()
passa("desligou")

print("\n================ 2º boot: o que o Senhor fez antes tem que estar lá", flush=True)
vm = VM(2)
if not vm.entra():
    falha("2º boot: não chegou na tela de login")
    vm.p.kill()
    print(f"\n================ RESULTADO: {len(OK)} passaram, {len(FALHA)} falharam")
    sys.exit(1)
passa("2º boot: ligou")
out, c = vm.cmd("findmnt -rn -o TARGET,SOURCE /run/live/persistence/* 2>/dev/null; sudo ls /run/live/persistence/*/")
print("  ", out)
confere(c == 0 and "/run/live/persistence" in out, "a persistência entrou sozinha no boot")
out, c = vm.cmd("cat ~/marca-do-senhor.txt")
confere(c == 0 and "Athena lembra disto" in out, "o arquivo que o Senhor fez ANTES de ligar continua lá")
out, c = vm.cmd("cat ~/athena/dados/teste-persistencia.json")
confere(c == 0 and '"teste": "persistencia"' in out, "a memória da Athena continua lá")
out, c = vm.cmd("sudo nft list table inet athena_vpn >/dev/null")
confere(c == 0, "a trava da VPN carregou no boot (antes da rede)")
out, c = vm.cmd("systemctl is-active athena-vpn-trava.service")
confere(out.strip() == "active", "o serviço da trava rodou no boot")
out, c = vm.cmd("curl -s -m 8 -o /dev/null -w '%{http_code}' https://www.google.com/generate_204")
confere(not out.strip().endswith("204"), "2º boot: sem a VPN conectar, nada sai (desde o começo)")
e = espera_athena(vm)
confere(bool(e) and e.get("persistente") is True, "a Athena sabe que está com persistência")
confere(bool(e) and e.get("tamanho") == "maior" and e.get("janelas") == "cheias", "as opções dos Ajustes continuam como o Senhor deixou")
v = api(vm, "/api/os/vpn")
confere(bool(v.get("configurada") and v.get("ligada") and v.get("trava")), "a VPN continua configurada e ligada")
pd = api(vm, "/api/os/pendrive")
confere(pd.get("persistente") is True, "Ajustes → Guardar tudo no pendrive mostra 'Ligado'")
s = api(vm, "/api/os/seguranca")
confere(s.get("ao_vivo") is False, "com persistência, as correções de segurança passam a valer no pendrive")
vm.tela("3-segundo-boot")
# coisas feitas COM a persistência ligada
vm.cmd("echo 'segunda marca' > ~/marca-2.txt")
out, c = vm.cmd("sudo athena-vpn desligar 2>&1 | tail -1", 60)
time.sleep(6)
out, c = vm.cmd("curl -s -m 12 -o /dev/null -w '%{http_code}' https://www.google.com/generate_204")
confere(out.strip().endswith("204"), "VPN desligada pelo Senhor: a internet volta")
vm.desliga()

print("\n================ 3º boot: o que foi feito com a persistência ligada também fica", flush=True)
vm = VM(3)
if not vm.entra():
    falha("3º boot: não chegou na tela de login")
    vm.p.kill()
else:
    passa("3º boot: ligou")
    out, c = vm.cmd("cat ~/marca-2.txt ~/marca-do-senhor.txt")
    confere(c == 0 and "segunda marca" in out and "Athena lembra disto" in out, "as duas marcas continuam lá")
    out, c = vm.cmd("sudo nft list table inet athena_vpn >/dev/null 2>&1")
    confere(c != 0, "a VPN continua desligada (como o Senhor deixou): sem trava")
    out, c = vm.cmd("curl -s -m 12 -o /dev/null -w '%{http_code}' https://www.google.com/generate_204")
    confere(out.strip().endswith("204"), "internet normal no 3º boot")
    e = espera_athena(vm)
    confere(bool(e) and e.get("persistente") is True and e.get("tamanho") == "maior", "a Athena continua com tudo")
    vm.tela("4-terceiro-boot")
    vm.desliga()

print(f"\n================ RESULTADO: {len(OK)} passaram, {len(FALHA)} falharam", flush=True)
for f in FALHA:
    print("  falhou:", f)
sys.exit(1 if FALHA else 0)
