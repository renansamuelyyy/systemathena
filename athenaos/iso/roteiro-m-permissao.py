# diagnóstico: pedir permissão numa conta sem senha (pendrive) e numa com senha
import base64
preparar(); LJ = (280, 95, 1360, 832)
def raiz(c, l=60): return sh(f"echo segredo1 | sudo -S -p '' sh -c {q(c)}", l)[1]
def diario(t): diz(t, raiz("journalctl -b --no-pager -o short-precise | grep -iE 'polkit|packagekit|agente|dialogo|pkexec' | tail -25"))
diz(sh("getent passwd athena; loginctl list-sessions --no-pager; loginctl show-user athena -p Display; for s in $(loginctl list-sessions --no-legend | awk '{print $1}'); do loginctl show-session $s -p Id -p Type -p Class -p Active -p State -p Remote -p Seat -p Leader; done; systemctl --user show plasma-polkit-agent -p Environment -p MainPID; tr '\\0' '\\n' < /proc/$(pgrep -x athena-agente)/environ | grep XDG")[1])
diz("shadow:", raiz("grep ^athena /etc/shadow | cut -c1-12; cat /etc/pam.d/polkit-1 /usr/lib/pam.d/polkit-1; grep -v '^#' /etc/pam.d/common-auth"))
# 1. sem senha, pkexec
sessao("pkexec id > /tmp/r1 2>&1; echo saiu $? >> /tmp/r1"); 
for k in range(6): espera(.5); diz(k, sh("pgrep -af athena-dialogo; cat /tmp/r1")[1])
foto("01-pkexec-sem-senha"); tecla("ret"); espera(2); foto("02-depois-do-enter"); diz(sh("cat /tmp/r1")[1]); diario("DIARIO 1")
sh("pkill athena-dialogo")
# 2. pelo PackageKit, sem senha
sessao("pkcon -y -p remove xterm > /tmp/r2 2>&1; echo saiu $? >> /tmp/r2"); espera(4); foto("03-pkcon-remover"); diz(sh("tail -5 /tmp/r2")[1]); tecla("esc"); espera(1); diario("DIARIO 2")
# 3. com a regra nova
sh("echo %s | base64 -d > /tmp/n.rules" % base64.b64encode(open("/w/athenaos/iso/ao-vivo.rules", "rb").read()).decode()); raiz("cp /tmp/n.rules /etc/polkit-1/rules.d/49-athena-ao-vivo.rules; sleep 2")
raiz("apt-get update -q", 200); sh("echo %s | base64 -d > /tmp/pa.sh" % base64.b64encode(open("/w/athenaos/iso/pacotes-antigos.sh", "rb").read()).decode())
v = sh("bash /tmp/pa.sh", 240)[1].strip().splitlines()[-1].split(); diz("voltar:", v); VELHO = "env DEBIAN_FRONTEND=noninteractive apt-get install -y -q --allow-downgrades " + " ".join(x + "/trixie" for x in v)
def conta(): return sh("apt-get -s dist-upgrade 2>/dev/null | grep ^Inst")[1]
def loja_atualiza(n, senha=None):
    raiz(VELHO + " 2>&1 | tail -2", 240); antes = conta(); sh("pkill -x athena-loja"); espera(1); sessao("athena-loja --atualizacoes"); espera(6); janela("athena-loja", *LJ); espera(1); clique(1540, 176)
    for _ in range(12):
        espera(5); acorda()
    foto(f"{n}-1-tem-novidade"); clique(1567, 273); espera(4); foto(f"{n}-2-clicou"); d = sh("pgrep -af athena-dialogo")[1]; diz("janela:", d)
    if senha: ok("senha" in d, "com senha: a janela de senha aparece"); digitar(senha); tecla("ret"); espera(2); foto(f"{n}-3-senha")
    for _ in range(40):
        espera(4); acorda()
        if not any(x + " " in conta() for x in v): break
    espera(3); foto(f"{n}-4-fim"); depois = conta(); ok(bool(antes) and not any(x + " " in depois for x in v), f"{n}: a Loja atualiza o sistema"); diario("DIARIO " + n)
loja_atualiza("10-sem-senha")
sessao("pkcon -y -p install xboard > /tmp/r3 2>&1"); espera(25); sessao("athena-loja --procurar xboard"); espera(5); tecla("ret"); espera(3); foto("20-xboard"); clique(1479, 306); espera(1.5); tecla("ret"); espera(12); foto("21-xboard-tirado"); ok("ii" not in sh("dpkg -l xboard 2>/dev/null | grep xboard | cut -c1-2")[1], "sem senha: a Loja tira o app do Debian")
# 4. com senha na conta
raiz("echo athena:segredo1 | chpasswd; touch /etc/athena/ao-vivo-com-senha"); loja_atualiza("30-com-senha", "segredo1")
sh("pkill -x athena-loja"); sessao("pkexec id > /tmp/r4 2>&1; echo saiu $? >> /tmp/r4"); espera(3); foto("40-pkexec-com-senha"); digitar("segredo1"); tecla("ret"); espera(3); diz(sh("cat /tmp/r4")[1]); ok("uid=0" in sh("cat /tmp/r4")[1], "com senha: pkexec funciona")
# 5. errou e já foi digitando a certa, sem esperar: nada se perde
sh("rm -f /tmp/r5"); sessao("pkexec id > /tmp/r5 2>&1; echo saiu $? >> /tmp/r5"); espera(3); digitar("nao"); tecla("ret"); espera(.3); digitar("segredo1"); foto("50-digitando-enquanto-confere"); tecla("ret"); espera(9); foto("51-errada-e-certa"); r = sh("cat /tmp/r5")[1]; diz(r); ok("uid=0" in r, "errou e digitou a certa logo depois: a permissão sai"); tecla("esc"); espera(1)
