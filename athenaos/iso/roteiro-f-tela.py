# compartilhar a tela, mexer no computador de longe e as perguntas de permissão, pelo portal do Linux
preparar()
exec(open(os.path.dirname(os.path.realpath(ROT)) + "/f-comum.py").read())
diz(root("apt-get update -q >/dev/null 2>&1; DEBIAN_FRONTEND=noninteractive apt-get install -y -q --no-install-recommends python3-dbus python3-gi gstreamer1.0-tools gstreamer1.0-pipewire gstreamer1.0-plugins-good gstreamer1.0-plugins-base firefox-esr 2>&1 | tail -2", 900))
por("cliente-tela.py", "/tmp/ct.py"); sh("printf '[Desktop Entry]\\nType=Application\\nName=Discord\\nExec=/usr/bin/true\\nIcon=discord\\nCategories=Network;InstantMessaging;\\n' > ~/.local/share/applications/com.teste.Discord.desktop || (mkdir -p ~/.local/share/applications; true)")
sh("mkdir -p ~/.local/share/applications; printf '[Desktop Entry]\\nType=Application\\nName=Discord\\nExec=/usr/bin/true\\nIcon=discord\\nCategories=Network;InstantMessaging;\\n' > ~/.local/share/applications/com.teste.Discord.desktop; kbuildsycoca6 2>/dev/null")
def app(cmd, log="/tmp/ct.log"):  # roda como se fosse o Discord: o portal descobre o app pelo nome da unidade
    sh(f"rm -f {log} /tmp/quadro.jpg; (systemd-run --user --scope --collect --quiet --unit=app-com.teste.Discord-{int(time.time())}.scope bash -c {q(cmd + ' > ' + log + ' 2>&1')} >/dev/null 2>&1 &)")
def log(l="/tmp/ct.log"): r = sh(f"cat {l}")[1]; diz(r); return r
def quadro(n):
    d = re.sub(r"\s", "", sh("base64 /tmp/quadro.jpg", 120)[1])
    try: open(f"{OUT}/{n}.jpg", "wb").write(base64.b64decode(d)); return len(d) > 1500
    except Exception as e: diz("sem quadro", e); return False
def pilula(): l = sh("journalctl --user -b --no-pager -o cat | grep -a 'athena-barra: itens' | tail -1")[1]; m = re.search(r"partilha=(-?\d+)", l); return int(m[1]) if m else -1
def tem(): return "compartilhar" in sh("pgrep -af athena-dialogo | grep -v pgrep")[1]
sh("mkdir -p ~/Imagens; for i in 1 2 3 4; do cp /usr/share/wallpapers/*/contents/images/*.jpg ~/Imagens/ 2>/dev/null; done")
sessao("athena-fotos"); espera(8); sessao("athena-calculadora"); espera(3); sessao("athena-notas"); espera(5); janela("fotos", 200, 90, 1360, 832); espera(2)
# ─── uma janela
app("python3 /tmp/ct.py tela 3 40"); espera(5); foto("01-janelas"); ok(tem(), "a pergunta de compartilhar é a da Athena"); espera(3); foto("01b-previas")
tecla("left"); espera(.5); foto("02-escolheu"); tecla("ret"); espera(9); foto("03-compartilhando"); r = log(); ok("resposta 0" in r and "quadro 0" in r, "o app recebeu a janela"); ok(quadro("03-o-que-o-app-viu"), "a imagem chegou"); ok(pilula() > 0, f"a pílula vermelha apareceu: {pilula()}")
if pilula() > 0: clique(pilula(), 15); espera(1.5); foto("04-painel"); clique(1163, 74); espera(2.5); foto("05-parou"); ok("FECHOU" in log(), "Parar avisa o app"); ok(pilula() < 0, "a pílula some")
# ─── a tela inteira e um pedaço
app("python3 /tmp/ct.py tela 3 6"); espera(5); clique(1183, 278); espera(1); foto("06-tela"); tecla("ret"); espera(9); r = log(); ok("quadro 0" in r and quadro("06-o-que-o-app-viu"), "a tela inteira chegou"); espera(8)
app("python3 /tmp/ct.py tela 3 6"); espera(5); clique(1272, 278); espera(1); foto("07-pedaco"); arrastar(700, 400, 1000, 560); espera(.6); foto("08-pedaco-marcado"); tecla("ret"); espera(9); r = log(); ok("quadro 0" in r and quadro("08-o-que-o-app-viu"), "o pedaço chegou"); espera(8)
# ─── lembrar; fechar a janela que está sendo vista
app("python3 /tmp/ct.py tela 3 30 2"); espera(5); tecla("left"); espera(.4); clique(616, 533); espera(.6); foto("09-lembrar"); tecla("ret"); espera(8); log(); diz(sh("grep -A3 Partilha ~/.config/athenarc | cut -c1-300")[1])
sh("pkill -f ct.py"); espera(3); ok(pilula() < 0, "o app sumiu: a pílula some junto"); app("python3 /tmp/ct.py tela 3 25 2"); espera(9); foto("10-sem-perguntar"); r = log(); ok("resposta 0" in r and not tem(), "lembrou: não pergunta de novo")
sessao("timeout 20 busctl --user monitor --match \"interface='org.freedesktop.impl.portal.Session'\" --match \"interface='org.freedesktop.portal.Session'\" > /tmp/mon.txt 2>&1"); espera(1); diz(sh("pgrep -af 'athena-partilha|ct.py'")[1])
fechar_tudo(); espera(1); diz(sh("pgrep -af 'athena-partilha|ct.py'")[1]); espera(3); foto("11-fechou-a-janela"); diz(sh("cat /tmp/mon.txt | grep -v '^$' | cut -c1-200 | head -40; journalctl --user -b --no-pager -o short --since=-40s | grep -iE 'portal|partilha|screencast|pipewire' | tail -12")[1]); ok("FECHOU" in log(), "fechar a janela acaba o compartilhamento")
# ─── cancelar
sessao("athena-fotos"); espera(5); sh("rm -f /tmp/bilhete"); app("python3 /tmp/ct.py tela 3 5 2"); espera(5); foto("12-de-novo"); tecla("esc"); espera(2); ok("resposta 1" in log(), "Esc não compartilha nada")
# ─── mexer no computador de longe
sessao("athena-editor"); espera(6); janela("athena-editor", 380, 200, 1160, 720); app("python3 /tmp/ct.py controle 3 25"); espera(5); foto("13-quer-mexer"); tecla("ret"); espera(1.5); ok("resposta" not in log(), "Enter sem escolher não permite") if "resposta 1" not in log() else diz("(Enter caiu no Não permitir, como deve ser)")
espera(1); app("python3 /tmp/ct.py controle 3 25"); espera(5); clique(1040, 520); espera(2.5); foto("14-o-que-ele-ve"); tecla("ret"); espera(9); foto("15-escreveu-de-longe"); r = log(); ok("resposta 0" in r, "deixou mexer"); ok("canal novo (EIS) True" in r, "o canal novo de entrada abriu"); espera(1); clique(pilula(), 15) if pilula() > 0 else None; espera(1); foto("16-painel-de-longe"); clique(1163, 74); espera(2); ok("FECHOU" in log(), "Parar tira o controle"); fechar_tudo(); espera(1.5); tecla("esc"); sh("pkill athena-editor")
# ─── as perguntas: câmera, localização
def pergunta(metodo, n): sh("rm -f /tmp/p.log"); app(metodo, "/tmp/p.log"); q0 = time.time(); [espera(1) for _ in range(25) if "permitir" not in sh("pgrep -af athena-dialogo | grep -v pgrep")[1]]; diz("a pergunta apareceu em", round(time.time() - q0, 1), "s"); espera(1.5); foto(n); return "permitir" in sh("pgrep -af athena-dialogo | grep -v pgrep")[1]
ok(pergunta("gdbus call --session --dest org.freedesktop.portal.Desktop --object-path /org/freedesktop/portal/desktop --method org.freedesktop.portal.Camera.AccessCamera {}", "20-camera"), "câmera: a pergunta é a da Athena"); clique(1040, 520); espera(1.5)
lc = "import dbus\nfrom dbus.mainloop.glib import DBusGMainLoop\nfrom gi.repository import GLib\nDBusGMainLoop(set_as_default=True);b=dbus.SessionBus();o=b.get_object('org.freedesktop.portal.Desktop','/org/freedesktop/portal/desktop');I=dbus.Interface(o,'org.freedesktop.portal.Location')\nb.add_signal_receiver(lambda s,l:print('LUGAR',float(l['Latitude'])!=0,float(l['Accuracy']),flush=True),'LocationUpdated','org.freedesktop.portal.Location')\nb.add_signal_receiver(lambda c,v:print('RESPOSTA',int(c),flush=True),'Response','org.freedesktop.portal.Request')\ns=I.CreateSession(dbus.Dictionary({'session_handle_token':'lx','accuracy':dbus.UInt32(5)},signature='sv'));print('sessao',flush=True)\nI.Start(s,'',dbus.Dictionary({},signature='sv'));GLib.timeout_add(25000,lambda:GLib.MainLoop().quit());GLib.MainLoop().run()\n"
sh(f"printf %s {base64.b64encode(lc.encode()).decode()} | base64 -d > /tmp/lc.py"); ok(pergunta("timeout 30 python3 /tmp/lc.py", "21-localizacao"), "localização: a pergunta é a da Athena"); clique(1040, 520); espera(20); r = log("/tmp/p.log"); ok("RESPOSTA 0" in r, "o app recebeu o sim"); diz("lugar:", "LUGAR True" in r, sh("journalctl -b -o cat -u geoclue | tail -5")[1])
sessao("athena-configuracoes --pagina privacidade"); espera(6); janela("athena-configuracoes", 430, 140, 1060, 700); espera(1); mover(1100, 600); [botao("wheel-down", v) for _ in range(14) for v in (True, False)]; espera(1); foto("22-o-que-perguntaram"); fechar_tudo()
# ─── o Firefox numa chamada de mentira: uma página que pede a tela e mostra o que recebeu
sh("mkdir -p /tmp/pg; echo '<body style=\"background:#223;color:#fff;font:20px sans-serif\"><button id=b style=\"font-size:30px;padding:30px 60px\">Compartilhar</button><p id=p></p><video id=v autoplay muted style=\"width:900px;border:2px solid #8af\"></video><script>b.onclick=async()=>{try{v.srcObject=await navigator.mediaDevices.getDisplayMedia({video:true});p.textContent=\"recebendo\"}catch(e){p.textContent=e}}</script>' > /tmp/pg/index.html; (cd /tmp/pg; setsid python3 -m http.server 8123 >/dev/null 2>&1 &)")
sessao("athena-fotos"); espera(6); janela("fotos", 900, 160, 960, 700); sessao("firefox-esr --new-window http://localhost:8123/"); espera(25); janela("irefox", 40, 60, 1100, 960); espera(2); foto("30-firefox"); clique(200, 300); espera(1)
for y in (200, 230, 260): clique(200, y); espera(.4)
espera(3); foto("31-firefox-pediu"); clique(685, 283); espera(6); foto("32-firefox-perguntou"); tecla("left"); espera(.5); tecla("ret"); espera(8); foto("33-firefox-mostrando"); ok(pilula() > 0, "o Firefox está vendo a janela: a pílula apareceu"); tecla("spc"); espera(2); foto("34-firefox-ao-vivo")
espera(35); diz("portal:", sh("pgrep -a athena-portal; pgrep -a athena-partilha; for p in $(pgrep -x athena-partilha); do awk '/^Pss:/{print $2}' /proc/$p/smaps_rollup; done")[1]); diz(erros("-30min"))
