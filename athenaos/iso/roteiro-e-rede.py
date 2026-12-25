# O símbolo da rede na barra segue a rede de verdade: cabo, procurando, conectando, conectado, sem internet, desligado e avião;
# a lista de redes pela barra (senha errada, senha certa, rede aberta), religar sozinho e a bateria
preparar()
import base64
def por(f, d): sh("echo %s | base64 -d > %s; chmod +x %s" % (base64.b64encode(open(AQ + "/" + f, "rb").read()).decode(), d, d))
AQ = os.path.dirname(os.path.realpath(ROT)); por("roteadores-falsos.sh", "/tmp/rf.sh")
def root(c, l=90): return sh(f"echo | sudo -S -p '' sh -c {q(c)}", l)[1]
def rf(o, l=120): r = root("bash /tmp/rf.sh " + o, l); diz("roteadores", o + ":", r); return r
def estado(): return (sh("journalctl --user -b --no-pager -o cat | grep -a 'athena-barra: rede ' | tail -1")[1] or "").strip()
def item(n):
    l = sh("journalctl --user -b --no-pager -o cat | grep -a 'athena-barra: itens' | tail -1")[1]; m = re.search(n + r"=(-?\d+)", l); return int(m[1]) if m else -1
def aguarda(e, t, lim=45, mais=""):
    f = time.time() + lim
    while time.time() < f:
        a = estado()
        if f"rede {e} " in a and mais in a: break
        espera(1)
    espera(.6); return ok(f"rede {e} " in a and mais in a, f"{t}: {a}")
def aberta(): return "aberta" in sh("journalctl --user -b --no-pager -o cat | grep -aoE 'athena-barra: Central (aberta|fechada)' | tail -1")[1]
def fecha():
    for _ in range(4):
        if not aberta(): return
        tecla("esc"); espera(.9)
    ok(False, "o Esc fecha a Central"); clique(300, 700); espera(1)
def lista(rede=""):
    fecha(); clique(item("rede"), 15); espera(2)
    if not aberta(): ok(False, "clicar no símbolo abre a lista")
    f = time.time() + 40
    while rede and time.time() < f and rede not in sh("nmcli -t -f SSID dev wifi list --rescan no")[1]: espera(2)
    espera(1.2)
def senha(s): clique(*linha(0)); espera(1); digitar(s); espera(.4)
def linha(i): return 1700, 105 + 42 * i          # a linha i da lista de redes da Central
L = lambda n: foto(n)
diz(estado()); diz(sh("journalctl --user -b --no-pager -o cat | grep -a 'athena-barra: itens' | tail -1")[1])
aguarda("cabo", "ligado no cabo"); L("01-cabo"); lista(); L("02-clique-sem-wifi"); fecha()
r = rf("preparar", 300)
if "SEM hwsim" in r or "endereços prontos" not in r or "roteador Casa" not in r: ok(False, "não deu para simular o Wi-Fi"); raise SystemExit
espera(6); L("03-cabo-com-wifi"); rf("tirar-cabo"); aguarda("procurando", "sem o cabo, Wi-Fi ligado e sem rede"); L("04-procurando")
lista(); L("05-lista-procurando"); lista("Casa da Luisa"); L("05b-lista")
# senha curta, senha errada
senha("curta"); L("06-senha-curta"); tecla("ret"); espera(.6); L("06b-muito-curta"); tecla("esc"); espera(.6); ok(aberta(), "o Esc na senha volta para a lista"); tecla("esc"); espera(1); ok(not aberta(), "outro Esc fecha a lista")
lista("Casa da Luisa"); senha("senha-errada"); tecla("ret"); espera(1.2); L("07-conectando"); diz(estado())
for i, s in enumerate((5, 8, 12, 15)): espera(s); L(f"08-senha-errada-{i}"); diz(estado(), janelas())
diz(root("journalctl -b --no-pager -o cat -u NetworkManager | tail -14")); fecha(); [tecla("esc", .8) for _ in range(2)]; L("09-depois-do-esc"); diz(janelas(), estado()); fechar_tudo()
diz(sh("nmcli -t -f NAME,TYPE,AUTOCONNECT con")[1])
# clicar de novo na rede com a senha errada guardada
lista("Casa da Luisa"); L("10-lista-de-novo"); clique(*linha(0)); espera(4); L("11-clicar-de-novo"); espera(14); L("11b-clicar-de-novo"); diz(janelas(), estado()); fecha(); [tecla("esc", .8) for _ in range(2)]; fechar_tudo()
root("nmcli con delete 'Casa da Luisa'"); espera(3)
# senha certa, mas o roteador ainda não tem internet
lista("Casa da Luisa"); senha("senha-da-casa"); tecla("ret"); espera(.4); [(L(f"12-conectando-{i}"), espera(.1)) for i in range(5)]
aguarda("wifi", "conectado na rede de casa", 60); diz(estado(), root("nmcli -s -f connection.permissions,802-11-wireless-security.psk-flags con show 'Casa da Luisa'")); aguarda("wifi", "roteador sem internet", 60, "internet false"); L("13-sem-internet"); lista("Casa da Luisa"); L("14-lista-conectada"); fecha()
rf("internet"); aguarda("wifi", "a internet voltou", 330, "internet true"); L("15-conectado"); diz(sh("nmcli -t g; ping -c1 -W3 deb.debian.org | tail -2; ip -br a")[1])
rf("mais-redes"); lista("Vizinho"); espera(2); L("16-lista-com-tres")
clique(1868, 67); aguarda("desligado", "Wi-Fi desligado pela chave da lista", 15); L("17-desligado"); espera(.5); clique(1868, 67); espera(1); rf("religar"); aguarda("wifi", "ligou de novo e entrou sozinho na rede de casa", 60); L("18-ligou-de-novo"); fecha()
clique(item("central"), 15); espera(2); L("19-central"); fecha()
# modo avião pelas Configurações; o clique no avião abre a página onde ele se desliga (e religa o Wi-Fi mesmo em outra janela)
AV = (1414, 307)
def pagina(): espera(6); janela("athena-configuracoes", 430, 140, 1060, 700); espera(1.5)
sessao("athena-configuracoes --pagina wifi"); pagina(); L("20-pagina-wifi"); clique(*AV); aguarda("aviao", "modo avião", 15); L("21-aviao"); fechar_tudo(); espera(1)
clique(item("central"), 15); espera(2); L("22-central-no-aviao"); fecha()
clique(item("rede"), 15); pagina(); L("23-clique-no-aviao"); ok(any("onfigura" in j for j in janelas()), "clicar no avião abre a página do Wi-Fi"); clique(*AV); espera(1.5); L("23b-saiu-do-aviao"); rf("religar"); aguarda("wifi", "saiu do modo avião e voltou para a rede", 60); L("24-voltou")
clique(*AV); aguarda("aviao", "modo avião de novo", 15); root("nmcli radio wifi on"); espera(1); rf("religar"); aguarda("wifi", "Wi-Fi ligado por outro lugar: o avião some", 60); espera(1); L("25-desmarcou-sozinho"); diz(sh("grep -A1 '^.Rede' ~/.config/athenarc")[1]); ok("false" in sh("grep -A1 '^.Rede' ~/.config/athenarc")[1], "o modo avião se desmarca sozinho"); fechar_tudo()
# rede aberta, e o roteador que some
lista("Padaria"); L("26-lista"); n = sh("nmcli -t -f SSID,SIGNAL,IN-USE dev wifi list")[1]; diz(n)
fecha(); rf("desligar-roteador"); aguarda("procurando", "o roteador saiu do ar", 90); L("27-roteador-saiu"); rf("ligar-roteador"); aguarda("wifi", "o roteador voltou e o computador entrou sozinho", 150); L("28-roteador-voltou")
# bateria de mentira do núcleo, se este núcleo tiver
b = root("modprobe test_power && sleep 3; ls /sys/class/power_supply"); diz("bateria:", b)
if "test_battery" in b:
    for n, (c, l) in enumerate(((80, "off"), (45, "off"), (15, "off"), (15, "on"), (100, "on"))):
        root(f"echo {c} > /sys/module/test_power/parameters/battery_capacity; echo {l} > /sys/module/test_power/parameters/ac_online; echo {'charging' if l == 'on' else 'discharging'} > /sys/module/test_power/parameters/battery_status"); espera(4); L(f"30-bateria-{n}-{c}-{l}")
    clique(item("bateria"), 15); espera(6); L("31-clique-na-bateria"); fechar_tudo()
diz(sh("for p in $(pgrep -x plasmashell); do awk '/^Pss:/{s+=$2}END{printf \"plasmashell %d MB\", s/1024}' /proc/$p/smaps_rollup; done")[1])
diz(sh("journalctl --user -b --no-pager -o cat | grep -aE 'org.athena.barra.*(rror|Unable|undefined)' | sort | uniq -c | head")[1])
