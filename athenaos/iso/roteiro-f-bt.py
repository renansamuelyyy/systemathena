# Bluetooth de ponta a ponta: dois rádios de mentira (btvirt) no núcleo de verdade. Um é o computador, o outro é o "Galaxy do Renan"
preparar()
diz("memória no começo:", sh("free -m | sed -n 2p; cat /proc/$(pgrep -x plasmashell | head -1)/smaps_rollup | grep -E '^(Rss|Pss|Pss_Anon|Pss_File|Pss_Shmem)'")[1])
exec(open(os.path.dirname(os.path.realpath(ROT)) + "/f-comum.py").read())
diz(root("apt-get update -q >/dev/null 2>&1; DEBIAN_FRONTEND=noninteractive apt-get install -y -q --no-install-recommends bluez-test-tools python3-dbus python3-gi 2>&1 | tail -1; which btvirt; dpkg -l | grep -E 'bluedevil|bluez' | cut -c1-90", 300))
root("dmesg -n 1")        # (os avisos do núcleo não entram no meio das respostas)
for f in ("celular-falso.py", "mandar-bt.py"): por(f, "/tmp/" + f)
def barra(n=3): return (sh(f"journalctl --user -b --no-pager -o cat | grep -a 'athena-barra: bluetooth' | tail -{n}")[1] or "").strip()
def quantas(): return int(sh("journalctl --user -b --no-pager -o cat | grep -ac 'athena-barra: bluetooth: pergunta\\|athena-barra: bluetooth: arquivo.*pergunta'")[1] or 0)
def cel(o, l=60): r = root("python3 /tmp/celular-falso.py " + o, l); diz("celular", o + ":", r); return r
def solto(o): root(f"(setsid python3 /tmp/celular-falso.py {o} > /tmp/celular.txt 2>&1 &)")
def cartao(antes, t, lim=40):
    f = time.time() + lim
    while time.time() < f and quantas() <= antes: espera(.7)
    espera(1.6); return ok(quantas() > antes, f"{t}: {barra(1)}")
def aberto(): return "athena-dialogo" in sh("pgrep -af athena-dialogo | grep -v pgrep")[1]
ok("bluedevil" not in sh("busctl --user call org.kde.kded6 /kded org.kde.kded6 loadedModules")[1], "o módulo de Bluetooth do KDE não carrega"); ok(not sh("pgrep -x obexd")[1], "sem Bluetooth, o obexd não roda")
diz(root("modprobe hci_vhci && (setsid btvirt -l2 > /tmp/btvirt.txt 2>&1 &); sleep 6; cat /tmp/btvirt.txt; systemctl is-active bluetooth; ls /sys/class/bluetooth; btmgmt --index 1 class 2 12 2>&1 | tail -1"))
espera(4); diz(barra()); ok("agente pronto" in barra(), "a barra é o agente do BlueZ"); ok(bool(sh("pgrep -x obexd")[1]) and "receber pronto" in barra(), "o obexd subiu com a placa e a barra recebe os arquivos")
diz(root("for i in 0 1; do busctl get-property org.bluez /org/bluez/hci$i org.bluez.Adapter1 UUIDs | grep -o '00001105' || echo SEM OPP; done; journalctl -b -o cat -u bluetooth | grep -v Endpoint | tail")); ok("SEM OPP" not in root("busctl get-property org.bluez /org/bluez/hci0 org.bluez.Adapter1 UUIDs | grep -o '00001105' || echo SEM OPP"), "o computador anuncia que recebe arquivos")
cel("nome 'Galaxy do Renan'"); foto("01-barra-com-bluetooth")
# ─── parear, com a página aberta (é ela que deixa o computador visível)
cfg("bluetooth", "02-pagina"); espera(8); foto("02b-por-perto"); diz(cel("estado"))
n = quantas(); solto("parear DisplayYesNo sim"); cartao(n, "o celular pediu para parear"); foto("03-confere"); clique(1040, 588); espera(5); r = root("cat /tmp/celular.txt"); diz(r); ok("celular: pareado" in r, "pareou com o código confirmado"); e = cel("estado"); ok("hci0/dev_" in e and "Paired Trusted" in e, "ficou pareado e com permissão de conectar sozinho"); foto("04-pareado"); ok(not aberto(), "o cartão fechou")
# ─── receber: pergunta, andamento, aviso, Mostrar
sh("mkdir -p /tmp/cel; cp \"$(find /usr/share/wallpapers -name '*.jpg' -size +300k | head -1)\" /tmp/cel/IMG_2041.jpg; for i in 1 2 3; do cp /tmp/cel/IMG_2041.jpg /tmp/cel/IMG_300$i.jpg; done; head -c 160000000 /dev/urandom > /tmp/cel/VID_5.mp4; ls -la /tmp/cel"); fechar_tudo()
def manda(*f): sh("(setsid python3 /tmp/mandar-bt.py " + " ".join("/tmp/cel/" + x for x in f) + " > /tmp/manda.txt 2>&1 &)")
def fim(lim=90):
    f = time.time() + lim
    while time.time() < f and "mandar-bt" in sh("pgrep -af mandar-bt.py | grep -v pgrep")[1]: espera(1)
    r = sh("cat /tmp/manda.txt")[1]; diz(r); return r
D = sh("xdg-user-dir DOWNLOAD")[1].strip(); igual = lambda a, b: "igual" in sh(f"cmp '/tmp/cel/{a}' '{D}/{b}' && echo igual")[1]
n = quantas(); manda("IMG_2041.jpg"); cartao(n, "o celular quer mandar uma foto"); foto("05-receber"); clique(1045, 531); espera(1); foto("06-recebendo"); r = fim(); espera(1.8); foto("07-foto-recebida"); ok(igual("IMG_2041.jpg", "IMG_2041.jpg"), "a foto chegou inteira em Downloads")
clique(1855, 78); espera(6); foto("08-mostrar"); ok(any("Downloads" in j for j in janelas()), "Mostrar abre a pasta com a foto escolhida"); fechar_tudo()
# recusar
n = quantas(); manda("IMG_3001.jpg"); cartao(n, "outra foto"); clique(875, 531); r = fim(); ok("complete" not in r and not existe(D + "/IMG_3001.jpg"), "Recusar: nada chegou")
# receber sempre: três seguidas, um aviso só
n = quantas(); manda("IMG_2041.jpg", "IMG_3001.jpg", "IMG_3002.jpg"); cartao(n, "três fotos"); clique(805, 481); espera(.4); foto("09-sempre"); clique(1045, 531); r = fim(); espera(2); foto("10-tres-fotos"); ok(igual("IMG_2041.jpg", "IMG_2041 (1).jpg") and igual("IMG_3001.jpg", "IMG_3001.jpg") and igual("IMG_3002.jpg", "IMG_3002.jpg"), "as três chegaram, sem passar por cima da primeira"); ok(quantas() == n + 1, "perguntou uma vez só"); diz(sh("grep -A2 Bluetooth ~/.config/athenarc")[1])
espera(12); n = quantas(); manda("VID_5.mp4"); espera(5); foto("11-sem-perguntar"); ok(quantas() == n, "aparelho marcado: não pergunta mais"); clique(1865, 77); espera(2); foto("12-parou"); r = fim(); ok("complete" not in r and not existe(D + "/VID_5.mp4") and not sh("ls ~/.cache/obexd")[1].strip(), "Parar: não sobrou pedaço nenhum"); diz(barra(3)); diz(sh("journalctl --user -b --no-pager -o cat -u obex | grep -v Ignoring | tail -6")[1])
cfg("bluetooth"); espera(3); clique(1000, 423); espera(1.2); foto("13-ajustes-do-aparelho"); fechar_tudo()
# ─── desligar o Bluetooth no meio
n = quantas(); manda("VID_5.mp4"); espera(3); root("bluetoothctl power off >/dev/null; sleep .1"); espera(2.5); foto("14-desligou-no-meio"); fim(40); ok(not existe(D + "/VID_5.mp4"), "o vídeo cortado não ficou em Downloads"); espera(4); diz(sh("cat ~/.config/bluedevilglobalrc")[1])
# ─── lembrar: desligado continua desligado depois que o BlueZ volta; ligado volta ligado
root("systemctl restart bluetooth"); espera(8); e = cel("estado"); ok("hci0 desligada" in e, "o Bluetooth desligado continua desligado depois de voltar"); root("bluetoothctl power on"); espera(5); root("systemctl restart bluetooth"); espera(9); e = cel("estado"); ok("hci0 ligada" in e, "e ligado continua ligado"); diz(barra())
# ─── teclado: o código aparece para digitar
cel("esquecer"); diz(root("pkill btvirt; sleep 3; (setsid btvirt -L -l2 > /tmp/btvirt.txt 2>&1 &); sleep 9; ls /sys/class/bluetooth")); cel("nome 'Teclado K380'"); root("(setsid stdbuf -o0 btmon > /tmp/btmon.txt 2>&1 &)"); cfg("bluetooth"); espera(3); diz(root("btmgmt --index $(ls /sys/class/bluetooth | sort | head -1 | tr -d hci) advertising on 2>&1 | tail -1")); n = quantas(); solto("parear KeyboardOnly"); cartao(n, "o teclado pediu o código"); foto("15-digite"); diz(barra(1))
clique(960, 588); espera(3); ok(not aberto(), "Cancelar fecha o cartão"); r = root("cat /tmp/celular.txt"); diz(r); ok("celular: pareado" not in r, "e o teclado não pareou"); foto("16-cancelou")
cel("esquecer"); espera(2); n = quantas(); solto("parear KeyboardOnly"); cartao(n, "o teclado pediu o código de novo"); espera(9); foto("17-digitou"); r = root("cat /tmp/celular.txt"); diz(r); ok("celular: pareado" in r and not aberto(), "código digitado: pareou e o cartão fechou sozinho"); root("btmgmt --index $(ls /sys/class/bluetooth | sort | head -1 | tr -d hci) advertising off; pkill btmon; pkill btvirt; sleep 2; (setsid btvirt -l2 > /tmp/btvirt.txt 2>&1 &); sleep 8")
# ─── recusar o código
cel("esquecer"); cel("nome 'Galaxy do Renan'"); root("busctl set-property org.bluez /org/bluez/$(ls /sys/class/bluetooth | sort | head -1) org.bluez.Adapter1 Discoverable b true"); espera(2); diz(cel("estado")); n = quantas(); solto("parear DisplayYesNo sim"); cartao(n, "o celular pediu de novo"); clique(880, 588); espera(4); r = root("cat /tmp/celular.txt"); diz(r); ok("celular: não pareou" in r, "Não é esse: não pareou"); fechar_tudo()
diz(barra(12)); diz(root("journalctl -b -o cat -u bluetooth | tail -15 | cut -c1-200")); diz(sh("journalctl --user -b -o cat -u obex | tail -10 | cut -c1-200")[1])
diz(sh("cat /proc/$(pgrep -x plasmashell | head -1)/smaps_rollup | grep -E '^(Rss|Pss|Pss_Anon|Pss_File|Pss_Shmem)'")[1]); diz("memória:", sh("free -m | sed -n 2p; for n in plasmashell obexd; do for p in $(pgrep -x $n); do echo $n $(awk '/^Pss:/{s+=$2}END{print s/1024}' /proc/$p/smaps_rollup); done; done")[1]); diz(erros("-30min"))
