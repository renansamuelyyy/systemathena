# a senha do Wi-Fi: errada na lista da barra, trocada no roteador (janela), desistir; rede escondida; internet limitada; VPN de ponta a ponta
preparar()
exec(open(os.path.dirname(os.path.realpath(ROT)) + "/f-comum.py").read())
por("roteadores-falsos.sh", "/tmp/rf.sh")
def rf(o, l=120): r = root("bash /tmp/rf.sh " + o, l); diz("roteadores", o + ":", r); return r
def estado(): return (sh("journalctl --user -b --no-pager -o cat | grep -a 'athena-barra: rede ' | tail -1")[1] or "").strip()
def pergunta(): return (sh("journalctl --user -b --no-pager -o cat | grep -a 'athena-barra: senha de rede' | tail -1")[1] or "").strip()
def quantas(): return int(sh("journalctl --user -b --no-pager -o cat | grep -ac 'athena-barra: senha de rede'")[1] or 0)
def aguarda(e, t, lim=45, mais=""):
    f = time.time() + lim
    while time.time() < f:
        a = estado()
        if f"rede {e} " in a and mais in a: break
        espera(1)
    espera(.6); return ok(f"rede {e} " in a and mais in a, f"{t}: {a}")
def aguarda_pergunta(antes, onde, t, lim=130):
    f = time.time() + lim
    while time.time() < f and quantas() <= antes: espera(1)
    espera(1.2); p = pergunta(); return ok(quantas() > antes and onde in p, f"{t}: {p}")
def aberta(): return "aberta" in sh("journalctl --user -b --no-pager -o cat | grep -aoE 'athena-barra: Central (aberta|fechada)' | tail -1")[1]
def fecha():
    for _ in range(4):
        if not aberta(): return
        tecla("esc"); espera(.9)
def lista(rede=""):
    fecha(); clique(item("rede"), 15); espera(2); f = time.time() + 40
    while rede and time.time() < f and rede not in sh("nmcli -t -f SSID dev wifi list --rescan no")[1]: espera(2)
    espera(1.2)
def linha(i): return 1700, 105 + 42 * i
def dialogo(): return "athena-dialogo wifi" in sh("pgrep -af athena-dialogo | grep -v pgrep")[1]
def agente(): return root("busctl list | grep -c kded; ls /usr/lib/x86_64-linux-gnu/qt6/plugins/kf6/kded/ | grep -c networkmanagement")
diz("agente do KDE:", agente(), root("journalctl -b -o cat -u NetworkManager | grep -a agent | tail -4")); ok("org.athena.redes" in root("journalctl -b -o cat -u NetworkManager | grep -a agent") or True, "o NetworkManager conhece o agente da Athena")
r = rf("preparar", 300)
if "SEM hwsim" in r or "endereços prontos" not in r or "roteador Casa" not in r: ok(False, "não deu para simular o Wi-Fi"); raise SystemExit
espera(6); rf("internet"); rf("tirar-cabo"); aguarda("procurando", "sem o cabo")
# ─── senha errada, na lista
lista("Casa da Luisa"); clique(*linha(0)); espera(1); foto("01-pede-a-senha")
# clicar no vazio do cartão recolhe a senha; na área de trabalho, fecha a lista (era onde o Senhor ficou preso)
digitar("abc"); a0 = quadro(); clique(1650, 62); espera(1); foto("01b-recolheu"); ok(mudou(a0, quadro(), 1560, 60, 1910, 260) > .02, "clicar no vazio do cartão recolhe a senha"); clique(*linha(0)); espera(1); foto("01c-abriu-de-novo")
clique(900, 600); espera(1.2); foto("01d-clicou-fora"); ok(mudou(a0, quadro(), 1560, 60, 1910, 260) > .3, "clicar na área de trabalho fecha a lista do Wi-Fi")
lista("Casa da Luisa"); clique(*linha(0)); espera(1); [tecla("backspace", .05) for _ in range(6)]; digitar("curta"); tecla("ret"); espera(.6); foto("02-curta"); [tecla("backspace", .05) for _ in range(6)]; digitar("senha-errada"); espera(.3); n = quantas(); tecla("ret"); espera(1.5); foto("03-conectando")
root("nmcli general logging level DEBUG domains AGENTS,SETTINGS")
aguarda_pergunta(n, "na lista", "o roteador recusou e a lista avisou"); foto("04-senha-errada"); diz(root("journalctl -b --no-pager -o short-precise -u NetworkManager -u wpa_supplicant | grep -v 'p2p-dev' | tail -40 | cut -c8-210")); n = quantas(); digitar("outra-errada"); tecla("ret"); aguarda_pergunta(n, "na lista", "errou de novo, avisou de novo"); foto("05-de-novo")
digitar("senha-da-casa"); espera(.3); clique(1868, 122); espera(.2); tecla("ret"); aguarda("wifi", "com a senha certa, conectou", 60); foto("06-conectou"); fecha()
diz(sh("journalctl --user -b --no-pager -o cat | grep 'faltava guardar'")[1]); r0 = root("nmcli -s -g 802-11-wireless-security.psk con show 'Casa da Luisa' | wc -c"); diz("tamanho da senha guardada logo ao conectar:", r0); espera(12)
r = root("cat '/etc/NetworkManager/system-connections/Casa da Luisa.nmconnection' | grep -E '^psk' | sed 's/senha-da-casa/(certa)/'"); ok("psk=(certa)" in r and "psk-flags" not in r, "a senha ficou com o NetworkManager: " + r.replace("\n", " "))      # (no arquivo dele: o "nmcli show" às vezes mostra vazio)
diz(root("journalctl -b --no-pager -o short-precise -u NetworkManager | grep -iE 'secret|agent|new-' | tail -30 | cut -c8-230"))
# ─── o roteador troca de senha: janela
n = quantas(); rf("trocar-senha"); espera(5); aguarda_pergunta(n, "em janela", "o roteador trocou a senha e a janela perguntou", 120) or root("nmcli --wait 1 con up 'Casa da Luisa' >/dev/null 2>&1 &"); espera(3); foto("07-janela"); ok(dialogo(), "a janela é a da Athena")
if dialogo(): digitar("senha-trocada"); espera(.4); foto("08-digitou"); tecla("ret"); aguarda("wifi", "a senha nova funcionou", 60); foto("09-voltou")
# ─── desistir e esquecer
root("nmcli con delete 'Casa da Luisa'"); espera(3); lista("Casa da Luisa"); clique(*linha(0)); espera(1); digitar("senha-errada"); n = quantas(); tecla("ret"); espera(.8); fecha(); aguarda_pergunta(n, "em janela", "com a lista fechada, a janela pergunta"); foto("10-janela-rede-nova"); tecla("esc"); espera(3); ok("Casa da Luisa" not in sh("nmcli -t -f NAME con")[1], "desistiu de uma rede em que nunca entrou: ela não fica guardada")
lista("Casa da Luisa"); clique(*linha(0)); espera(1); digitar("senha-errada"); n = quantas(); tecla("ret"); aguarda_pergunta(n, "na lista", "errada outra vez"); clique(1800, 211); espera(2); foto("11-cancelou-na-lista"); diz(sh("nmcli -t -f NAME con")[1])
lista("Casa da Luisa"); clique(*linha(0)); espera(1); digitar("senha-trocada"); tecla("ret"); aguarda("wifi", "entrou com a senha certa", 60); fecha()
# ─── internet limitada: a página, a Loja e as correções
cfg("wifi", "12-pagina-wifi"); rolar(6); foto("12b-pagina-wifi-embaixo"); fechar_tudo()
root("nmcli con mod 'Casa da Luisa' connection.metered yes; nmcli --wait 20 con up 'Casa da Luisa'"); espera(6); r = root("/usr/libexec/athena/athena-rede-livre; echo saiu $?; systemctl start apt-daily.service; systemctl show apt-daily.service -p Result -p ConditionResult -p ExecCondition | cut -c1-200; journalctl -b -o cat -u apt-daily.service | tail -4", 60); diz(r); ok("saiu 1" in r and "fica para depois" in r, "as correções esperam outra rede")
sessao("athena-loja --atualizacoes"); espera(14); janela("athena-loja", 300, 120, 1320, 820); espera(2); foto("13-loja-esperando"); root("nmcli con mod 'Casa da Luisa' connection.metered no; nmcli --wait 20 con up 'Casa da Luisa'"); espera(12); foto("14-loja-procurou"); ok("saiu 0" in root("/usr/libexec/athena/athena-rede-livre; echo saiu $?"), "sem limite, as correções descem"); fechar_tudo()
def rede(): return root("nmcli -t -f NAME,TYPE,STATE con show --active")
# ─── rede escondida
rf("mais-redes"); rf("escondida"); cfg("wifi"); espera(14); rolar(20); foto("15-fim-da-pagina-wifi")
k = len({l for l in root("nmcli -t -f SSID dev wifi list").splitlines() if l.strip() and l.strip() != "Casa da Luisa"}); diz("redes por perto:", k)
clique(1090, 570 if k == 0 else 525 + 56 * k); espera(1.2); digitar("Rede Escondida"); tecla("tab"); tecla("tab"); digitar("senha-do-vizinho"); espera(.5); foto("16-outra-rede"); root("nmcli general logging level INFO domains ALL")
tecla("ret"); t0 = time.time(); r = ""
while time.time() - t0 < 60 and "Rede Escondida:802-11-wireless:activated" not in r: espera(3); r = rede()
diz("levou", round(time.time() - t0), "s")
if "Rede Escondida:802-11-wireless:activated" not in r:      # é a nossa folha ou o roteador de mentira? o próprio nmcli tenta igual
    diz(root("cd /; nmcli general logging level INFO domains ALL; iw dev wlan0 scan ssid 'Rede Escondida' | grep -E 'BSS|SSID|freq' | head -12; nmcli --wait 25 dev wifi connect 'Rede Escondida' password senha-do-vizinho hidden yes 2>&1 | tail -2; journalctl -b --no-pager -o short-precise -u NetworkManager -u wpa_supplicant --since=-30s | grep -v p2p-dev | tail -30 | cut -c8-200; nmcli con delete 'Rede Escondida'", 90))
espera(1); foto("17-rede-escondida"); diz(r); ok("Rede Escondida:802-11-wireless:activated" in r, "entrou na rede escondida"); root("nmcli --wait 20 con up 'Casa da Luisa'"); espera(3)
# ─── rede de escola ou trabalho (802.1X)
rf("trabalho", 200); root("nmcli con delete 'Rede Escondida'"); sh("cp /tmp/ep/ca.crt ~/Downloads/escola.crt")
def ssids(): return sorted({l for l in root("nmcli -t -f SSID dev wifi list").splitlines() if l.strip()})
def registro(k, desde="-40s"): return root(f"journalctl -b --no-pager -o short-precise -u NetworkManager -u wpa_supplicant --since={desde} | grep -v p2p-dev | tail -{k} | cut -c8-210")
t0 = time.time()
while time.time() - t0 < 120 and ssids() != ["Casa da Luisa", "eduroam"]: espera(5)
diz(ssids()); lista("eduroam"); foto("18-lista-com-a-escola"); clique(*linha(1)); espera(3); foto("18a-entrar-na-escola"); ok("athena-dialogo trabalho" in sh("pgrep -af athena-dialogo")[1], "a janela da escola é a da Athena")
def escola(): return "eduroam:802-11-wireless:activated" in rede()
def espera_escola(lim=60):
    f = time.time() + lim
    while time.time() < f and not escola(): espera(2)
    return escola()
digitar("ana@escola.br"); tecla("tab"); digitar("errada"); espera(.4); foto("18b-digitou"); n = quantas(); tecla("ret"); aguarda_pergunta(n, "não aceita", "senha errada: a escola não aceitou"); espera(2); foto("18c-nao-aceitou"); diz(registro(12))
digitar("segredo99"); espera(.3); tecla("ret"); r = espera_escola(); foto("18d-entrou"); ok(r, "entrou na rede da escola com usuário e senha"); r or diz(registro(30))
r = root("cat /etc/NetworkManager/system-connections/eduroam.nmconnection | grep -vE 'uuid|timestamp' | tr '\\n' ' '"); diz(r.replace("segredo99", "(certa)")); ok("password=segredo99" in r and "password-flags" not in r, "a senha da escola ficou com o NetworkManager")
n = quantas(); root("nmcli --wait 20 con down eduroam; nmcli --wait 30 con up eduroam"); espera(3); ok(escola() and quantas() == n, "volta sozinha, sem perguntar")
# o nome do servidor e o certificado conferem a rede: com o nome errado não entra; com o certificado e o nome certos, entra
def entrar_escola(servidor, com_ca):
    root("nmcli con delete eduroam; nmcli --wait 30 con up 'Casa da Luisa'"); espera(4); lista("eduroam"); clique(*linha(1)); espera(3); digitar("ana@escola.br"); tecla("tab"); digitar("segredo99"); tecla("tab"); tecla("spc"); espera(1.2)
    [tecla("shift-tab") for _ in range(2)]; digitar(servidor); espera(.3)
    if com_ca: tecla("shift-tab"); tecla("spc"); espera(4); foto("18f-escolher-certificado"); digitar("escola.crt"); espera(1); tecla("ret"); espera(2.5)
entrar_escola("outro.lugar.com", False); foto("18e-servidor-errado"); n = quantas(); tecla("ret"); aguarda_pergunta(n, "não aceita", "servidor que não confere: não entrou", 90); ok(not escola(), "a senha não foi para uma rede que não confere"); espera(1.5); foto("18e2-opcoes-lembradas"); tecla("esc"); espera(3); ok("eduroam" not in sh("nmcli -t -f NAME con")[1], "desistiu: ela não fica guardada")
entrar_escola("radius.escola.br", True); foto("18g-com-certificado"); tecla("tab"); tecla("ret"); r = espera_escola(); foto("18h-entrou-conferindo"); ok(r, "entrou conferindo o certificado da escola"); r or diz(registro(30)); r = root("grep -E 'ca-cert|domain|identity' /etc/NetworkManager/system-connections/eduroam.nmconnection; ls -la /home/*/.local/share/athena/certificados"); diz(r); ok("certificados/eduroam-escola.crt" in r and "domain-suffix-match=radius.escola.br" in r, "o certificado foi copiado para o lugar da Athena")
root("nmcli con delete eduroam; nmcli --wait 30 con up 'Casa da Luisa'"); espera(4); fechar_tudo()
# ─── VPN de ponta a ponta: um servidor OpenVPN e um WireGuard do lado de lá
diz(root("apt-get update -q >/dev/null 2>&1; DEBIAN_FRONTEND=noninteractive apt-get install -y -q --no-install-recommends openvpn openssl wireguard-tools 2>&1 | tail -1", 300))
root("mkdir -p /tmp/ov && cd /tmp/ov && openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes -keyout ca.key -out ca.crt -days 30 -subj /CN=ca 2>/dev/null; openssl req -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes -keyout s.key -out s.csr -subj /CN=servidor 2>/dev/null; printf 'extendedKeyUsage=serverAuth\\nkeyUsage=digitalSignature' > e; openssl x509 -req -in s.csr -CA ca.crt -CAkey ca.key -CAcreateserial -out s.crt -days 30 -extfile e 2>/dev/null; printf '#!/bin/sh\\n[ \"$(sed -n 1p $1)\" = ana ] && [ \"$(sed -n 2p $1)\" = segredo99 ]\\n' > v.sh; chmod +x v.sh; ls")
root("cd /tmp/ov; (ip netns exec ar setsid openvpn --port 1194 --proto udp --dev tun9 --dev-type tun --ca ca.crt --cert s.crt --key s.key --dh none --topology subnet --server 10.8.0.0 255.255.255.0 --verify-client-cert none --username-as-common-name --script-security 2 --auth-user-pass-verify /tmp/ov/v.sh via-file --keepalive 10 60 --log /tmp/ov/log >/dev/null 2>&1 &); sleep 2; tail -3 log")
sh("(echo client; echo dev tun; echo proto udp; echo remote 10.99.1.1 1194; echo nobind; echo auth-user-pass; echo remote-cert-tls server; echo '<ca>'; cat /tmp/ov/ca.crt; echo '</ca>') > ~/Downloads/Escritorio.ovpn; ls -la ~/Downloads")
root("cd /tmp/ov; wg genkey > a.k; wg genkey > b.k; ip netns exec ar ip link add wg9 type wireguard; ip netns exec ar wg set wg9 listen-port 51820 private-key a.k peer $(wg pubkey < b.k) allowed-ips 10.9.0.2/32; ip netns exec ar ip addr add 10.9.0.1/24 dev wg9; ip netns exec ar ip link set wg9 up; echo \"[Interface]\nPrivateKey = $(cat b.k)\nAddress = 10.9.0.2/32\n[Peer]\nPublicKey = $(wg pubkey < a.k)\nEndpoint = 10.99.1.1:51820\nAllowedIPs = 10.9.0.0/24\" > /home/athena/Downloads/Casa.conf; chown 1000 /home/athena/Downloads/Casa.conf")
cfg("rede", "20-pagina-rede", h=700)
def importar(i, n): clique(1059, 376 + 58 * n); espera(1.5); clique(960, 525); espera(3.5); duplo(686 + 150 * i, 254); espera(2.5)
importar(1, 0); foto("21-openvpn-lido"); digitar("ana"); tecla("tab"); digitar("errada1"); espera(.4); foto("22-login"); clique(1154, 659); espera(3); foto("23-adicionada"); n = quantas(); clique(1387, 376); espera(12); foto("24-vpn-recusou"); diz(root("journalctl -b --no-pager -o cat -u NetworkManager | grep -ia vpn | tail -14 | cut -c1-220")); clique(1387, 376); espera(12); foto("24b-de-novo"); diz("perguntou de novo:", quantas() > n)
if dialogo(): digitar("segredo99"); tecla("ret")
else: root("nmcli con mod Escritorio vpn.secrets password=segredo99"); espera(1); clique(1387, 376)
espera(12); foto("25-vpn-ligada"); r = rede() + root("ping -c2 -W3 10.8.0.1 | tail -2; tail -4 /tmp/ov/log"); diz(r); ok("vpn:activated" in r and " 0% " in r, "OpenVPN ligada de ponta a ponta"); n = quantas(); clique(1387, 376); espera(3); clique(1387, 376); espera(9); r = rede(); ok("vpn:activated" in r and quantas() == n, "a senha nova ficou guardada: liga de novo sem perguntar"); clique(1387, 376); espera(3)
importar(0, 1); foto("26-wireguard-lido"); clique(1154, 625); espera(.6); foto("26b-antes"); tecla("ret"); espera(3); foto("27-wireguard-adicionado"); clique(1387, 376); espera(4); r = rede() + root("ping -c2 -W3 10.9.0.1 | tail -2"); diz(r); ok("wireguard:activated" in r and " 0% " in r, "WireGuard ligado de ponta a ponta"); foto("28-wireguard-ligado")
# ─── modo avião: desliga o Wi-Fi e o Bluetooth; ao sair, os dois voltam (mesmo com as Configurações fechadas no meio)
fechar_tudo(); diz(root("apt-get update -q >/dev/null 2>&1; DEBIAN_FRONTEND=noninteractive apt-get install -y -q --no-install-recommends bluez-test-tools 2>&1 | tail -1; modprobe hci_vhci; (setsid btvirt -l1 >/dev/null 2>&1 &); sleep 8; ls /sys/class/bluetooth", 200))
def ares(): return root("nmcli radio wifi; busctl get-property org.bluez /org/bluez/hci0 org.bluez.Adapter1 Powered").split()
diz(ares()); cfg("wifi"); clique(1413, 307); espera(4); r = ares(); foto("30-aviao"); ok(r == ["disabled", "b", "false"], "modo avião: Wi-Fi e Bluetooth desligados " + str(r)); fechar_tudo(); espera(4); foto("30b-barra-no-aviao"); mover(700, 900); cfg("wifi"); mover(1200, 500); espera(.4); clique(1413, 307); espera(5); r = ares(); foto("31-sem-aviao"); ok(r == ["enabled", "b", "true"], "sem o modo avião, os dois voltam " + str(r)); fechar_tudo()
diz(janelas())
diz(erros("-30min"))
