# por que a captura de uma janela só não apareceu na segunda vez (diagnóstico, SOMENTE TESTE)
preparar(); exec(open(os.path.dirname(os.path.realpath(ROT)) + "/f-comum.py").read())
def vive(q): r = sh("date +%T.%N | cut -c1-12; pgrep -a athena-captura; echo ---; journalctl --user -b -q --no-pager -o short-precise --since=-40s | grep -aiE 'captura|kglobalaccel|ScreenShot|org.athena' | tail -12 | cut -c1-300; sudo -n journalctl -b -q --no-pager --since=-60s 2>/dev/null | grep -aiE 'captura|dumped|segf' | tail -8 | cut -c1-300")[1]; diz("::", q); diz(r); return r
sessao("athena-arquivos"); espera(6)
# 1) como a pessoa faz: atalho, área, guardar, atalho de novo
tecla("meta_l-shift-s"); espera(3); foto("01-primeira"); vive("primeira"); arrastar(500, 300, 1200, 760); espera(.8); tecla("ctrl-s"); espera(1); vive("logo depois de guardar"); espera(4); vive("5 s depois de guardar")
tecla("meta_l-shift-s"); [(espera(1), foto(f"02-segunda-{i}s")) for i in range(1, 7)]; vive("segunda"); clique(620, 990); espera(1); foto("03-modo-janela"); vive("modo janela"); mover(850, 480); espera(.4); mover(900, 500); espera(1); foto("04-em-cima"); clique(900, 500); espera(2.5); foto("05-escolhida"); vive("escolhida"); tecla("ctrl-s"); espera(3); foto("06-guardou"); diz(sh("ls -la ~/Imagens/Prints; identify ~/Imagens/Prints/*")[1]); tecla("esc"); espera(2)
# 2) direto, com o que ela escreve
sessao("athena-captura --modo janela > /tmp/cap.log 2>&1; echo saiu $? >> /tmp/cap.log"); espera(5); foto("10-direto"); mover(850, 480); espera(.4); mover(900, 500); espera(1); foto("11-em-cima"); clique(900, 500); espera(2.5); foto("12-escolhida"); tecla("ctrl-s"); espera(3); foto("13-guardou"); diz(sh("cat /tmp/cap.log; ls -la ~/Imagens/Prints; identify ~/Imagens/Prints/*")[1]); vive("fim"); tecla("esc")
# 3) três vezes seguidas o atalho
for i in range(3): tecla("meta_l-shift-s"); espera(3.5); foto(f"2{i}-atalho"); vive(f"atalho {i}"); tecla("esc"); espera(1.5); vive(f"depois do Esc {i}")
