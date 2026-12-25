# os 8 apps novos da Athena, um por um, pelo teclado e mouse de verdade: abrir, usar, salvar e conferir o que ficou gravado
preparar(); amostras(); sh("mkdir -p ~/Documentos ~/Músicas; cp ~/A/documento.pdf ~/Documentos/papel.pdf; cp ~/A/musica.mp3 ~/A/som.flac ~/Músicas/; cp ~/A/script.py ~/Documentos/; printf 'Lista de casa\\n\\nleite e pão\\n' > ~/Documentos/lista.txt", 60)
def pss(n): return sh(f"for p in $(pgrep -f '^/usr/bin/{n}|^{n}'); do awk '/^Pss:/{{s+=$2}}END{{printf \"%d MB \", s/1024}}' /proc/$p/smaps_rollup; done")[1]
def abre(cmd, classe, n, s=6): sessao(cmd); espera(s); foto(n); j = [w for w in janelas() if classe in w]; diz(n, j, "memória:", pss(classe)); ok(j, f"{classe} abre"); return j
def fecha(): fechar_tudo(); espera(1)
# ─── Calculadora
abre("athena-calculadora", "athena-calculadora", "01-calculadora"); digitar("12"); tecla("kp_add"); digitar("30"); tecla("ret"); espera(1); foto("02-conta"); fecha()
# ─── Notas: escreve com acento pelo teclado brasileiro (tecla morta), tarefa, fecha e abre
abre("athena-notas --nova", "athena-notas", "03-notas"); digitar("Nota do teste"); tecla("ret"); digitar("caf"); tecla("bracket_left"); digitar("e com p"); tecla("apostrophe"); digitar("ao"); espera(2.5); foto("04-nota-escrita"); fecha()
r = sh("cat ~/.local/share/athena/notas/*.md")[1]; diz(r); ok("Nota do teste" in r, "Notas: guardou sozinha"); ok("café com pão" in r, "Notas: acento pela tecla morta do teclado brasileiro")
abre("athena-notas", "athena-notas", "05-notas-de-novo"); fecha()
# ─── Calendário: evento novo pelo teclado, e abrir um .ics
abre("athena-calendario --novo", "athena-calendario", "06-calendario-novo", 7); digitar("Dentista do teste"); espera(.5); foto("07-evento"); tecla("ret"); espera(2); foto("08-evento-salvo"); fecha()
r = sh("grep -h SUMMARY ~/.local/share/athena/calendario/*.ics; head -c 600 ~/.cache/athena/agenda.json")[1]; diz(r); ok("Dentista do teste" in r, "Calendário: o evento ficou no arquivo")
abre("xdg-open ~/A/agenda.ics", "athena-calendario", "09-ics"); tecla("esc"); fecha()
# ─── Música: abre um arquivo e a biblioteca; barra e Central conversam com ela
abre("xdg-open ~/A/musica.mp3", "athena-musica", "10-musica-arquivo"); espera(3); r = sh("s=$(busctl --user list --no-legend | grep -o 'org.mpris.MediaPlayer2.[a-zA-Z._-]*' | grep -iv browser | head -1); echo $s; busctl --user get-property $s /org/mpris/MediaPlayer2 org.mpris.MediaPlayer2.Player PlaybackStatus; pactl list sink-inputs short")[1]; diz(r); ok("Playing" in r, "Música: toca o arquivo com dois cliques")
clique(1740, 15); espera(2); foto("11-na-central"); tecla("esc"); espera(.6); fecha(); sh("pkill -x athena-musica"); abre("athena-musica", "athena-musica", "12-biblioteca", 9); fecha(); sh("pkill -x athena-musica")
# ─── Editor: abre pelo tipo, muda, salva; texto novo sem salvar volta depois
abre("xdg-open ~/Documentos/lista.txt", "athena-editor", "13-editor"); tecla("ctrl-end"); digitar("ma"); tecla("semicolon"); digitar("as e queijo errradissimo"); espera(1.5); foto("14-editor-corretor"); tecla("ctrl-s"); espera(1); r = sh("cat ~/Documentos/lista.txt")[1]; diz(r); ok("queijo" in r, "Editor: Ctrl+S salvou"); tecla("ctrl-f"); espera(.6); digitar("leite"); espera(.8); foto("15-procurar"); tecla("esc"); fecha()
abre("xdg-open ~/Documentos/script.py", "athena-editor", "16-codigo"); tecla("ctrl-n"); espera(.6); digitar("rascunho que volta"); espera(3); sh("pkill -9 -x athena-editor"); espera(1); abre("athena-editor", "athena-editor", "17-rascunho-voltou"); r = sh("cat ~/.local/share/athena/editor/rascunhos/*.json")[1]; ok("rascunho que volta" in r, "Editor: o que não foi salvo volta depois de uma queda"); tecla("ctrl-w"); espera(1); foto("18-salvar-mudancas"); clique(960 - 200 + 52, 540 + 40); espera(1); sh("pkill -x athena-editor; rm -f ~/.local/share/athena/editor/rascunhos/*"); fecha()
# ─── Leitor: abre pelo tipo, marca, escreve, salva no próprio PDF
abre("xdg-open ~/Documentos/papel.pdf", "athena-leitor", "19-leitor"); janela("athena-leitor", 280, 95, 1360, 832); foto("20-leitor-no-lugar"); tecla("ctrl-a"); espera(.4); tecla("ctrl-c"); espera(.6); diz("texto do pdf:", sh("wl-paste | head -c 300")[1]); tecla("esc")
clique(862, 877); espera(.4); arrastar(720, 330, 1150, 330); espera(1); foto("21-marcado"); tecla("ctrl-s"); espera(1.5); foto("22-salvo"); r = sh("grep -ac '/Highlight' ~/Documentos/papel.pdf; python3 - <<'E'\nd=open('/home/athena/Documentos/papel.pdf','rb').read(); print(d[:5], d.count(b'/Highlight'), len(d))\nE")[1]; diz(r); ok("%PDF" in r and not r.startswith("0"), "Leitor: a marca foi salva no PDF"); fecha()
# ─── Monitor
abre("athena-notas", "athena-notas", "23a"); abre("athena-monitor", "athena-monitor", "23-monitor", 7); tecla("ctrl-2"); espera(2.5); foto("24-tudo-rodando"); tecla("ctrl-3"); espera(1); foto("25-abre-ao-ligar"); tecla("ctrl-1"); espera(1); tecla("ret"); espera(1); foto("26-detalhes"); tecla("esc"); fecha()
# ─── Terminal: prompt, cores, acento, programa de tela cheia, comando demorado
abre("athena-terminal", "athena-terminal", "27-terminal"); digitar("ls"); tecla("ret"); espera(.6); digitar("echo a"); tecla("semicolon"); tecla("apostrophe"); digitar("ao"); tecla("ret"); espera(.6); digitar("sleep 9"); tecla("ret"); espera(5); foto("28-terminal-demora"); espera(6); foto("29-terminou"); digitar("htop"); tecla("ret"); espera(2.5); foto("30-htop"); digitar("q"); espera(.6)
tecla("ctrl-shift-t"); espera(1); foto("31-duas-abas"); tecla("ctrl-shift-d"); espera(1); foto("32-dividido"); sh("cat > /tmp/s.sh <<'E'\ncat ~/A/simbolos.txt; sleep 30\nE"); fecha(); espera(.5); tecla("ret"); espera(1); sessao("athena-terminal -e bash /tmp/s.sh"); espera(4); foto("33-simbolos"); sh("pkill -x athena-terminal"); fecha()
# ─── os atalhos e o menu chamam os da Athena
tecla("ctrl-alt-t"); espera(4); ok(any("athena-terminal" in j for j in janelas()), "Ctrl+Alt+T abre o Terminal da Athena"); fecha(); tecla("ctrl-shift-esc"); espera(4); ok(any("athena-monitor" in j for j in janelas()), "Ctrl+Shift+Esc abre o Monitor da Athena"); fecha()
menu_apps(); foto("40-menu"); tecla("esc"); espera(1); procurar_no_menu("pdf", "41-menu-pdf"); tecla("esc"); espera(.5); tecla("esc")
r = sh("dpkg -l konsole okular kwrite kcalc elisa marknote knotes merkuro plasma-systemmonitor akonadi-server 2>/dev/null | grep ^ii")[1]; diz("KDE que sobrou:", r); ok(not r.strip(), "os apps antigos do KDE saíram do sistema")
sh("cp ~/A/foto.jpg ~/T.jpg 2>/dev/null"); sessao("athena-configuracoes sistema"); espera(6); foto("42-placa-de-video"); fecha()
for t in ("escuro", "claro"):
    sh(f"busctl --user call org.athena.Tema /org/athena/Tema org.athena.Tema Mudar s {t} 2>/dev/null || plasma-apply-colorscheme Athena{t.capitalize()}"); espera(4)
    if t == "escuro":
        for c, n in (("athena-notas", "notas"), ("athena-calendario", "calendario"), ("athena-musica", "musica"), ("athena-editor ~/Documentos/lista.txt", "editor"), ("athena-leitor ~/Documentos/papel.pdf", "leitor"), ("athena-monitor", "monitor")): sessao(c); espera(6); foto(f"50-escuro-{n}"); fecha(); sh("pkill -x athena-musica")
diz(sh("free -m | sed -n 2,3p")[1]); r = sh("coredumpctl list --no-pager 2>/dev/null | tail -5; ls /var/lib/systemd/coredump 2>/dev/null; journalctl -b -o cat | grep -aiE 'segfault|dumped core' | tail -5")[1]; diz("quedas:", r); ok("athena" not in r, "nenhum app novo caiu"); diz(erros("-40min"))
