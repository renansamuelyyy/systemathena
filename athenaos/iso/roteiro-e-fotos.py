# o app Fotos: abrir pela doca, passear, editar e salvar, álbum, apagar e desfazer, tipos de imagem, widget, papel de parede
preparar(); amostras(); D0 = 50   # no teste local a janela fica 50 px mais embaixo
diz(sh("tar xf ~/A/fotos.tar -C ~ && find ~/Imagens ~/Vídeos -type f | wc -l; rm ~/A/fotos.tar; which gwenview; ls /usr/share/applications | grep -i fotos; xdg-mime query default image/jpeg; xdg-mime query default image/heic; xdg-mime query default x-scheme-handler/athena-fotos")[1])
ok("athena-fotos.desktop" in sh("xdg-mime query default image/jpeg")[1], "imagens abrem no Fotos"); ok(sh("which gwenview")[0] != 0, "o app antigo saiu")
foto("01-area"); antes = int(sh("free -m | awk '/^Mem/{print $3}'")[1])
# pela doca (o ícone da flor é o 4º)
x, y = doca(3); clique(x, y); espera(6); foto("02-aberto-pela-doca"); j = janelas(); diz(j); ok(any("|athena-fotos|" in w and w.startswith("Fotos") for w in j), "abre pela doca")
if not any("|athena-fotos|" in w for w in j): sessao("athena-fotos"); espera(5)
diz("lugar:", janelas()); mover(1500, 900 - D0); espera(3); foto("03-biblioteca")
def pss(): return sh("for p in $(pgrep -x athena-fotos); do awk '/^Pss:/{print int($2/1024)}' /proc/$p/smaps_rollup; done")[1]
diz(sh("(athena-relogio >/dev/null 2>&1 &); sleep 5; awk '/^Pss:/{print \"só para comparar, o Relógio (MB):\", int($2/1024)}' /proc/$(pgrep -x athena-relogio)/smaps_rollup; pkill -x athena-relogio")[1]); diz("memória do app (MB):", pss(), "sistema:", int(sh("free -m | awk '/^Mem/{print $3}'")[1]) - antes)
for k in range(12): qmp("input-send-event", events=[{"type": "btn", "data": {"button": "wheel-down", "down": True}}, {"type": "btn", "data": {"button": "wheel-down", "down": False}}]); espera(.05)
espera(1); foto("04-rolando"); tecla("home"); espera(1)
clique(640, 310 - D0); espera(1.5); foto("05-foto-aberta"); tecla("i"); espera(1.2); foto("06-informacoes"); tecla("i")
tecla("e"); espera(2.5); clique(1500, 212 - D0); espera(1.5); foto("07-melhorar"); s0 = sh("md5sum < ~/Imagens/arco_de_pedra.jpg")[1]; tecla("ctrl-s"); espera(4); foto("08-salva")
ok(sh("md5sum < ~/Imagens/arco_de_pedra.jpg")[1] != s0 and s0 in sh("md5sum < ~/.local/share/athena/fotos/originais/*")[1], "salvou a edição e guardou a original")
tecla("f11"); espera(2); foto("09-tela-cheia"); espera(3); foto("10-tela-cheia-limpa"); tecla("esc"); espera(1); tecla("esc"); espera(1)
clique(1040, 152 - D0); espera(2); foto("11-meses"); clique(970, 152 - D0); espera(1.5); foto("12-anos"); clique(1168, 152 - D0); espera(1.5); foto("13-tudo"); clique(1106, 152 - D0); espera(1)
clique(365, 226 - D0); espera(2.5); foto("14-lembrancas"); clique(1530, 574 - D0); espera(2); foto("15-assistindo"); espera(4); foto("16-assistindo-2"); tecla("esc"); espera(1)
clique(365, 194 - D0); espera(1); mover(640, 330 - D0); espera(.5); clique(762, 245 - D0); espera(1); foto("17-escolhida"); n0 = int(sh("find ~/Imagens -type f | wc -l")[1]); tecla("delete"); espera(1.5); foto("18-apagada")
ok(int(sh("find ~/Imagens -type f | wc -l")[1]) == n0 - 1 and int(sh("ls ~/.local/share/Trash/files | wc -l")[1]) == 1, "apagar leva para a Lixeira"); tecla("ctrl-z"); espera(1.5); ok(int(sh("find ~/Imagens -type f | wc -l")[1]) == n0, "desfazer traz de volta")
arrastar(640, 330 - D0, 380, 425 - D0, foto_no_fim="19-arrastando-para-novo-album"); foto("20-novo-album"); digitar("Viagem"); tecla("ret"); espera(1.5); foto("21-album"); ok("Viagem" in sh("cat ~/.local/share/athena/fotos/dados.json")[1], "arrastar para Novo álbum cria o álbum")
clique(365, 290 - D0); espera(1.5); clique(640, 300 - D0); espera(1.5); clique(960, 510 - D0); espera(5); foto("22-video-tocando"); diz("memória com vídeo:", pss()); tecla("esc"); espera(1)
clique(365, 520 - D0); espera(4); foto("23-repetidas"); clique(365, 194 - D0); espera(1)
clique(365, 580 - D0); espera(1); foto("23b-pastas"); clique(830, 616 - D0); espera(3); foto("23c-escolher-pasta"); diz(janelas()); tecla("esc"); espera(1); clique(1120, 616 - D0); espera(1); foto("23d")
tecla("ctrl-f"); digitar("serra"); espera(1.5); foto("24-busca"); tecla("esc"); espera(1)
clique(640, 310 - D0, "right"); espera(1); foto("25-menu"); tecla("esc")
# papel de parede, mostrar no Arquivos, copiar
clique(640, 310 - D0); espera(1.5); tecla("ctrl-c"); espera(1); diz(sh("wl-paste -l | head")[1]); ok("image/png" in sh("wl-paste -l")[1], "copiar leva a imagem para a área de transferência")
tecla("i"); espera(1); foto("26-painel"); clique(1500, 600); espera(1); tecla("esc"); espera(1); fechar_tudo(); ok(sh("pgrep -x athena-fotos")[0] != 0, "fechou de vez (nada fica na memória)")
# cada tipo de imagem com dois cliques
for a in sh("ls ~/A | grep -E '^(foto|animado|desenho)'")[1].split() + ["../Imagens/iphone.heic", "../Imagens/pinheiros.webp"]:
    sessao(f"xdg-open ~/A/{a}"); espera(4); foto("30-" + a.split("/")[-1]); j = janelas(); ok(any("|athena-fotos|" in w for w in j), f"abre {a} no Fotos"); tecla("esc"); espera(1.5) if a.startswith("foto.a") else None
foto("31-voltar-leva-a-biblioteca"); fechar_tudo()
sessao("athena-arquivos ~/Imagens"); espera(5); foto("32-arquivos"); fechar_tudo()
# widget: a lembrança do dia
sh("systemctl --user start athena-lembrancas.service", 60); espera(45); diz(sh("systemctl --user list-timers --no-pager | grep -i lembr; ls ~/.local/share/athena/fotos/lembrancas; systemctl --user status athena-lembrancas.service --no-pager | tail -5")[1]); ok(sh("ls ~/.local/share/athena/fotos/lembrancas | wc -l")[1].strip() not in ("0", ""), "o serviço escolhe as lembranças do dia"); espera(3); foto("33-widget")
clique(200, 310); espera(6); foto("34-lembranca-pelo-widget"); diz(janelas()); ok(any("|athena-fotos|" in w for w in janelas()), "clicar no widget abre a lembrança no Fotos"); fechar_tudo()
# escuro
sh("lookandfeeltool -l; plasma-apply-colorscheme AthenaEscuro", 30); espera(3); sessao("athena-fotos"); espera(5); foto("35-escuro"); clique(640, 310 - D0); espera(1.5); tecla("e"); espera(2.5); foto("36-escuro-editar"); fechar_tudo(); foto("37"); sh("plasma-apply-colorscheme AthenaClaro")
diz("erros:", erros())
