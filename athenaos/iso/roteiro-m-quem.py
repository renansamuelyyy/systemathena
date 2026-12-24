exec(open(os.path.dirname(os.path.realpath(ROT)) + "/m-comum.py").read())
preparar(); espera(40)
r = sh("pgrep -a Xwayland || echo SEM X11; ls /tmp/quem-x11-* 2>/dev/null; cat /tmp/quem-x11-*.txt 2>/dev/null | cut -c1-230 | tail -330")[1]; diz(r); ok("SEM X11" in r, "nada liga o X11 com o sistema parado")
diz(root("for p in $(pgrep org_kde_powerdev) $(pgrep -x kded6); do tr '\\0' '\\n' < /proc/$p/environ | grep -c '^DISPLAY'; done; ls -la /proc/$(pgrep org_kde_powerdev)/fd | grep -c socket"))
M = "busctl --user call org.kde.kded6 /kded org.kde.kded6 loadedModules"
sh("echo a > ~/'Área de trabalho/antes.txt'"); espera(5); foto("0-antes-do-x11")
# o primeiro app X11 abre: letras certas, menus, e a área de trabalho continua vendo arquivo novo
diz(root("apt-get update -q >/dev/null 2>&1; apt-get install -y -q --no-install-recommends x11-apps 2>&1 | tail -1", 200))
sessao("xclock"); espera(9); foto("1-xclock"); diz("módulos depois do X11:", sh(M)[1]); r = sh("pgrep -a Xwayland; systemctl --user show-environment | grep -E 'DISPLAY|XAUTH' > /tmp/e; set -a; . /tmp/e; set +a; xrdb -query | head -12")[1]; diz(r); ok("Xft.dpi" in r, "app X11: letras do sistema")
sh("echo a > ~/'Área de trabalho/depois.txt'; pkill xclock"); espera(5); foto("2-depois-do-x11"); ok("desktopnotifier" in sh(M)[1], "a área de trabalho continua vendo arquivo novo")
