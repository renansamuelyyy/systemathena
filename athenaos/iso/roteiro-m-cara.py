# o que ainda tem cara de KDE: telas do sistema que a pessoa pode encontrar no dia a dia
preparar(); amostras()
diz(sh("cat ~/.config/kglobalshortcutsrc", 20)[1][:9000])
diz(sh("ls /usr/local/share/applications /usr/share/applications | sort -u | tr '\\n' ' '; grep -L 'NoDisplay=true' /usr/share/applications/*.desktop | xargs -n1 basename | tr '\\n' ' '")[1])
for i, t in enumerate(("meta_l-q", "meta_l-g", "meta_l-b", "ctrl-alt-a", "meta_l-ctrl-esc", "meta_l-alt-p", "ctrl-f10", "alt-f3")):
    tecla(t); espera(2.5); foto(f"01-{t}"); tecla("esc"); espera(.6); tecla("esc"); espera(1)
def ap(cmd, n, s=6): sessao(cmd); espera(s); foto(n); diz(n, janelas())
ap("pkexec true", "10-senha", 4); tecla("esc"); espera(2)
ap("kioclient openWith ~/A/leia.md; kioclient exec ~/A/arquivo.desconhecido", "11-abrir-com"); tecla("esc"); espera(1)
sh("cp ~/A/foto.jpg ~/Documentos/; echo oi > ~/A/coisa.xyzw"); ap("kioclient copy ~/A/foto.jpg ~/Documentos/", "12-ja-existe"); tecla("esc"); fechar_tudo()
ap("xdg-open ~/A/coisa.xyzw", "13-sem-programa"); tecla("esc"); fechar_tudo()
ap("kdialog --warningyesno 'Apagar?'", "14-pergunta"); tecla("esc"); ap("kdialog --getopenfilename ~", "15-abrir"); tecla("esc"); ap("kdialog --getcolor", "16-cor"); tecla("esc"); ap("kdialog --progressbar x 10", "17"); fechar_tudo()
ap("busctl --user call org.freedesktop.portal.Desktop /org/freedesktop/portal/desktop org.freedesktop.portal.FileChooser OpenFile 'ssa{sv}' '' Abrir 0", "18-portal-abrir"); tecla("esc"); fechar_tudo()
ap("busctl --user call org.freedesktop.portal.Desktop /org/freedesktop/portal/desktop org.freedesktop.portal.OpenURI OpenURI 'ssa{sv}' '' 'https://a.b' 1 ask b true", "19-portal-app"); tecla("esc"); fechar_tudo()
ap("kwalletmanager5 || kwalletmanager; kwallet-query -l kdewallet", "20-carteira"); fechar_tudo(); tecla("esc")
ap("notify-send -a Teste -i dialog-information 'Aviso' 'Texto do aviso'", "21-aviso", 2)
sh("head -c 1500M /dev/zero > /tmp/g"); ap("kioclient copy /tmp/g ~/g", "22-copiando", 1.2); espera(5); sh("rm -f ~/g /tmp/g")
# menus dos apps: Ajuda e Configurações de cada um
for i, (cmd, n) in enumerate((("athena-terminal", "terminal"), ("athena-editor", "editor"), ("athena-calculadora", "calculadora"), ("athena-musica", "musica"), ("haruna", "videos"), ("athena-notas", "notas"), ("athena-leitor ~/A/documento.pdf", "pdf"), ("falkon", "navegador"), ("athena-calendario", "calendario"), ("athena-monitor", "monitor"))):
    ap(cmd, f"3{i}-{n}", 11 if n in ("navegador", "calendario", "monitor") else 6); tecla("alt-f3"); espera(1); tecla("esc")
    if n in ("terminal", "editor", "calculadora", "pdf"): tecla("f1"); espera(3); foto(f"3{i}-{n}-f1"); tecla("ctrl-shift-comma"); espera(4); foto(f"3{i}-{n}-ajustes"); tecla("esc")
    fechar_tudo(); sh("pkill -x falkon; pkill -x athena-musica; pkill -x haruna; pkill athena-leitor; pkill athena-editor")
ap("athena-loja || plasma-discover", "40-loja", 25); clique(980, 480); espera(8); foto("41-loja-app"); fechar_tudo(); sh("pkill plasma-discover")
ap("spectacle", "42-print"); fechar_tudo(); ap("systemsettings", "43-config-kde", 9); fechar_tudo(); ap("kinfocenter", "44"); fechar_tudo(); ap("bluedevil-wizard", "45-bluetooth"); fechar_tudo()
ap("kcolorchooser; kcharselect", "46"); fechar_tudo(); ap("lp ~/A/foto.jpg; kde-add-printer --add-printer", "47-impressora", 8); fechar_tudo()
# travou
sessao("athena-calculadora"); espera(5); sh("pkill -SEGV -f athena-calculadora"); espera(8); foto("50-travou"); diz(janelas()); fechar_tudo()
sh("kill -STOP $(pgrep -x athena-terminal)"); sessao("athena-terminal"); espera(4); sh("kill -STOP $(pgrep -x athena-terminal)"); tecla("alt-f4"); espera(9); foto("51-nao-responde"); sh("kill -CONT $(pgrep -x athena-terminal)"); fechar_tudo()
diz(sh("ls /usr/share/plasma/look-and-feel /usr/share/plasma/plasmoids /usr/share/icons /usr/share/sounds /usr/share/color-schemes /usr/share/wallpapers; ls /usr/share/icons/default; cat /usr/share/icons/default/index.theme ~/.config/kcminputrc ~/.config/kdedefaults/*; ls /etc/xdg/autostart; dpkg -l | awk '/^ii/{print $2}' | tr '\\n' ' '")[1])
