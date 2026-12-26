# as páginas novas das Configurações no sistema de verdade, a memória gasta e o que só dá para ver com a placa de vídeo
preparar()
exec(open(os.path.dirname(os.path.realpath(ROT)) + "/f-comum.py").read())
diz("memória parado:", sh("free -m | sed -n 2,3p")[1]); diz(root("ps -eo rss,args --sort=-rss | head -24 | cut -c1-120"))
ok(not sh("pgrep -x krunner")[1], "sem krunner"); diz("kded:", sh("busctl --user call org.kde.kded6 /kded org.kde.kded6 loadedModules")[1])
ok("networkmanagement" not in sh("busctl --user call org.kde.kded6 /kded org.kde.kded6 loadedModules")[1], "o agente de rede do KDE não carrega"); r = root("journalctl -b -o cat -u NetworkManager | grep -i agent | tail -4"); ok("org.athena.redes" in r, "o NetworkManager registrou o agente da Athena: " + r)
for p in "atalhos rede bluetooth impressoras permissoes contas idioma mouse energia telas som acessibilidade privacidade".split(): cfg(p, "p-" + p); fechar_tudo(); espera(.6)
# regiões
cfg("idioma"); rolar(4); foto("10-idioma-embaixo"); diz(sh("locale -a | tr '\\n' ' '")[1]); ok(int(sh("locale -a | grep -c utf8")[1].strip() or 0) >= 11, "as outras regiões estão no sistema"); fechar_tudo()
# trocar janelas com Alt+Tab: miniaturas e vidro
sh("mkdir -p ~/Imagens; for i in 1 2 3 4; do cp /usr/share/wallpapers/*/contents/images/*.jpg ~/Imagens/ 2>/dev/null; done"); amostras()
sessao("athena-fotos"); espera(7); sessao("athena-calculadora"); espera(3); sessao("athena-notas"); espera(4); sessao("athena-arquivos ~/A"); espera(5); janela("fotos", 60, 60, 1160, 760); janela("rquivos", 700, 260, 1100, 700)
ev({"type": "key", "data": {"key": {"type": "qcode", "data": "alt"}, "down": True}}); time.sleep(.1); tecla("tab"); espera(1.2); foto("11-alt-tab"); tecla("tab"); espera(.8); foto("12-alt-tab-2"); ev({"type": "key", "data": {"key": {"type": "qcode", "data": "alt"}, "down": False}}); espera(1); foto("13-trocou")
foto("14-pasta"); fechar_tudo()
# senha na sessão do pendrive: criar, bloquear e entrar com ela
cfg("privacidade"); rolar(60); foto("15-privacidade-fim"); fechar_tudo()
# impressora de rede de verdade, vista através do firewall: uma impressora de mentira do outro lado de um cabo
diz(root("apt-get update -q >/dev/null 2>&1; DEBIAN_FRONTEND=noninteractive apt-get install -y -q --no-install-recommends cups-ipp-utils avahi-utils 2>&1 | tail -1; which ippeveprinter", 300))
root("ip netns add im; ip link add vi0 type veth peer name vi1; ip link set vi1 netns im; ip netns exec im ip link set lo up; ip netns exec im ip addr add 10.55.0.1/24 dev vi1; ip netns exec im ip link set vi1 up; nmcli con add type ethernet ifname vi0 con-name Impressora ip4 10.55.0.2/24 >/dev/null; nmcli --wait 10 con up Impressora")
root("mkdir -p /tmp/im; cd /tmp/im; cat > av.conf <<X\n[server]\nhost-name=impressora\nenable-dbus=no\n[publish]\npublish-workstation=no\nX\n(ip netns exec im unshare -m sh -c 'mkdir -p /run/avahi-daemon; mount -t tmpfs none /run/avahi-daemon; mkdir -p /etc/avahi/services; mount -t tmpfs none /etc/avahi/services; cat > /etc/avahi/services/i.service <<Y\n<service-group><name>HP Sala</name><service><type>_ipp._tcp</type><subtype>_universal._sub._ipp._tcp</subtype><port>8631</port><txt-record>rp=ipp/print</txt-record><txt-record>ty=HP Sala</txt-record><txt-record>pdl=application/pdf,image/pwg-raster,image/urf</txt-record><txt-record>URF=V1.4,CP1,W8,SRGB24,RS300,DM1</txt-record><txt-record>UUID=11111111-2222-3333-4444-555555555555</txt-record></service></service-group>\nY\nexec avahi-daemon --no-drop-root --no-chroot -f /tmp/im/av.conf' >/tmp/im/av.log 2>&1 &); (ip netns exec im ippeveprinter -p 8631 -r off -v -n 10.55.0.1 'HP Sala' >/tmp/im/ipp.log 2>&1 &); sleep 4; tail -3 av.log ipp.log")
cfg("impressoras"); espera(8); foto("20-impressoras"); diz(sh("timeout 8 avahi-browse -rt _ipp._tcp | tail -8")[1]); fechar_tudo()
# menu dos ícones da área de trabalho: o da Athena, com os itens do Arquivos
sh("D=$(xdg-user-dir DESKTOP); cp ~/Imagens/$(ls ~/Imagens | head -1) \"$D/praia.jpg\"; echo oi > \"$D/nota.txt\"; mkdir -p \"$D/Projetos\""); espera(3); fechar_tudo(); espera(1); foto("29-icones"); arrastar(1848, 84, 1560, 500); espera(2); foto("29b-arrastou"); P = posicoes(); diz(P)      # (o lugar de todos só é gravado quando um é movido)
ok("praia.jpg" in P, "os ícones aparecem na área de trabalho")
if "praia.jpg" in P:
    x, y = P["praia.jpg"]; clique(x, y, "right"); espera(2); foto("30-menu-do-icone"); mover(x - 128, y + 61); espera(1); foto("31-abrir-com"); tecla("esc"); espera(.5)
    clique(x, y, "right"); espera(1.5); [tecla("down", .12) for _ in range(5)]; tecla("ret"); espera(3); r = sh("ls \"$(xdg-user-dir DESKTOP)\"")[1]; ok("praia (cópia).jpg" in r, "Duplicar pelo menu do ícone: " + r)
    P = posicoes(); x, y = P["praia.jpg"]; clique(x, y, "right"); espera(1.5); [tecla("down", .12) for _ in range(3)]; tecla("ret"); espera(6); foto("32-informacoes"); fechar_tudo()
    x, y = P.get("nota.txt", (x, y)); clique(x, y, "right"); espera(1.5); tecla("up"); foto("33-lixeira"); tecla("ret"); espera(2.5); ok("nota.txt" not in sh("ls \"$(xdg-user-dir DESKTOP)\"")[1], "Mover para a Lixeira pelo menu do ícone")
    x, y = P.get("Projetos", (x, y)); clique(x, y, "right"); espera(1.5); foto("34-menu-da-pasta"); tecla("esc")
diz(erros("-30min"))
