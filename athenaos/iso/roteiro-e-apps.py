# usar os apps de verdade
preparar(); plugar(); sh("mkdir -p ~/A; p=$(lsblk -rno NAME,LABEL | awk '/PEN/{print $1}'); udisksctl mount -b /dev/$p --no-user-interaction; cp -r /media/athena/*/Amostras/. ~/A/ 2>/dev/null || cp -r /run/media/athena/*/Amostras/. ~/A/; cp ~/A/foto.* ~/Imagens/; cp ~/A/musica.mp3 ~/Músicas/; cp ~/A/video.* ~/Vídeos/", 60)
def ap(cmd, n, s=7): sessao(cmd); espera(s); foto(n); diz(n, janelas())
# navegador: vídeo, formulário, baixar, imprimir, zoom, aba nova, página que pede para abrir app
ap("falkon https://www.youtube.com/watch?v=aqz-KE-bpKQ", "01-youtube", 25); clique(700, 500); espera(8); foto("02-youtube-tocando"); diz(sh("pactl list sink-inputs short; pactl list cards short; pactl list sinks short")[1])
tecla("ctrl-t"); espera(2); foto("03-aba-nova"); colar("https://www.google.com/search?q=recife"); tecla("ret"); espera(8); foto("04-google"); tecla("ctrl-t"); espera(1); colar("https://proof.ovh.net/files/1Mb.dat"); tecla("ret"); espera(6); foto("05-baixar"); diz(janelas(), sh("ls ~/Downloads")[1]); tecla("ret"); espera(4); foto("06-baixado"); diz(sh("ls ~/Downloads")[1])
tecla("ctrl-p"); espera(4); foto("07-imprimir"); tecla("esc"); fechar_tudo(); sh("pkill falkon")
# editor: escrever, salvar como
ap("xdg-open ~/A/leia.md", "10-md"); fechar_tudo(); ap("kwrite || kate", "11-editor"); colar("olá ★ 𝓡𝓮𝓷𝓪𝓷"); tecla("ctrl-s"); espera(4); foto("12-salvar-como"); diz(janelas()); tecla("ctrl-a"); digitar("meu texto.txt"); tecla("ret"); espera(2); foto("13-salvo"); diz(sh("find ~ -name 'meu texto.txt'")[1]); fechar_tudo(); espera(1); foto("14")
ap("kcalc", "15-calc", 4); digitar("12"); tecla("kp_add"); digitar("30"); tecla("ret"); espera(1); foto("16-conta"); fechar_tudo()
ap("elisa ~/A/musica.mp3", "17-musica"); espera(6); foto("18-musica-tocando"); clique(1740, 15); espera(2); foto("19-tocando-na-central"); tecla("esc"); fechar_tudo(); sh("pkill elisa"); ap("elisa", "20-musica-biblioteca", 15); fechar_tudo(); sh("pkill elisa")
ap("haruna ~/A/video.mp4", "21-video", 4); tecla("f"); espera(1.5); foto("22-video-tela-cheia"); tecla("esc"); espera(2); fechar_tudo(); sh("pkill haruna"); ap("gwenview ~/Imagens", "23-fotos"); duplo(700, 400); espera(3); foto("24-foto-aberta"); fechar_tudo()
ap("marknote", "25-notas"); fechar_tudo(); ap("merkuro-calendar", "26-calendario", 12); fechar_tudo(); ap("plasma-systemmonitor", "27-monitor", 9); fechar_tudo()
for i, a in enumerate(("athena-relogio", "athena-gravador", "athena-grafico", "athena-mensagens", "athena-criptografia", "athena-unidades", "athena-camera", "athena-mapas", "athena-emoji", "athena-copiados")): ap(a, f"3{i}-{a}", 14 if "mapas" in a else 6); tecla("esc"); fechar_tudo()
ap("libreoffice --writer", "40-documentos", 25); digitar("texto de teste"); espera(1); tecla("ctrl-s"); espera(4); foto("41-salvar-documento"); diz(janelas()); tecla("esc"); espera(1); tecla("ctrl-w"); espera(2); foto("42-fechar-sem-salvar"); sh("pkill soffice.bin"); fechar_tudo()
# print e gravação
tecla("print"); espera(4); foto("50-print"); diz(sh("ls ~/Imagens/Prints ~/Imagens | tail -8")[1]); tecla("meta_l-shift-r"); espera(8); foto("51-gravando"); tecla("meta_l-shift-r"); espera(5); foto("52-gravado"); diz(sh("ls -la ~/Vídeos")[1])
# tarefas de sistema no terminal
diz(sh("ping -c1 -W3 1.1.1.1 | tail -2; curl --version | head -1; git --version; nano --version | head -1; unzip -v | head -1; wget --version | head -1; htop --version; python3 --version; pip3 --version; man --version; which gcc make node java wine ffmpeg vim less file lsof ssh rsync zip 7z unrar")[1])
