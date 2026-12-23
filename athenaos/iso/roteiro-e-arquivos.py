# Arquivos: tudo que se faz numa pasta, pelo mouse e pelo teclado, e um pendrive de verdade
preparar(); JX, JY = 440, 110
def pasta(p, n=None):
    fechar_tudo(); sessao(f"athena-arquivos {p}"); espera(5); janela("rquivos", JX, JY, 1040, 672); espera(1)
    if n: foto(n)
def cel(i, cols=6): return JX + 260 + 126 * (i % cols) + 63, JY + 74 + 142 * (i // cols) + 45
VAZIO = (1300, 700)
sh("mkdir -p ~/t1/dentro ~/t2; cd ~/t1; echo um > um.txt; echo dois > dois.txt; echo tres > 'nome com espaço e ç.txt'; touch 'um nome extremamente comprido que não cabe de jeito nenhum em uma linha só do Arquivos da Athena.pdf'; cd ~")
pasta("~/t1", "01-pasta"); clique(*VAZIO, b="right"); espera(1); foto("02-menu-do-vazio"); [tecla("down", .15) for _ in range(2)]; tecla("right"); espera(.4); foto("02b-novo-documento"); tecla("esc"); espera(.4); foto("02c-esc-fechou")
clique(*VAZIO, b="right"); espera(.6); [tecla("down", .15) for _ in range(2)]; tecla("right"); tecla("down"); tecla("ret"); espera(2); foto("02d-documento-criado"); tecla("ctrl-a"); digitar("trabalho.docx"); tecla("ret"); espera(1); ok(existe("~/t1/trabalho.docx"), "Arquivos: documento novo pelo teclado"); sh("rm -f ~/t1/trabalho.docx"); espera(1)
tecla("ctrl-shift-n"); espera(1); foto("03-pasta-nova"); digitar("minha pasta"); tecla("ret"); espera(1); foto("04-pasta-nomeada"); ok(existe("'/home/athena/t1/minha pasta'"), "pasta nova com nome pelo teclado")
clique(*cel(2)); tecla("f2"); espera(.5); foto("05-renomeando"); tecla("ctrl-a"); digitar("renomeado.txt"); tecla("ret"); espera(1); diz(sh("ls ~/t1")[1])
tecla("ctrl-z"); espera(2); diz("depois do desfazer:", sh("ls ~/t1")[1]); foto("06-desfeito"); [tecla("ctrl-z") for _ in range(4)]; espera(1); ok(any("t1" in j for j in janelas()), "Arquivos: Ctrl+Z sem nada para desfazer não derruba"); sh("mkdir -p '/home/athena/t1/minha pasta'")
clique(*VAZIO); tecla("ctrl-a"); espera(.5); foto("07-tudo-escolhido"); tecla("ctrl-c"); pasta("~/t2"); tecla("ctrl-v"); espera(3); foto("08-colado"); ok(sh("ls ~/t2 | wc -l")[1].strip() == sh("ls ~/t1 | wc -l")[1].strip(), "copiar tudo e colar em outra pasta")
tecla("ctrl-v"); espera(3); foto("09-colar-de-novo-conflito"); diz(janelas()); tecla("esc"); espera(1); diz(sh("ls ~/t2")[1]); foto("10")
clique(*cel(2)); tecla("delete"); espera(2); foto("11-apagado"); diz("lixeira:", sh("ls ~/.local/share/Trash/files")[1]); tecla("ctrl-z"); espera(2); diz("desfeito:", sh("ls ~/t2; ls ~/.local/share/Trash/files")[1])
clique(*cel(2)); tecla("shift-delete"); espera(2); foto("12-apagar-de-vez"); diz(janelas()); tecla("esc"); espera(1); foto("13")
# escolher vários com o retângulo do mouse e com Ctrl
arrastar(1440, 330, 690, 170, foto_no_fim="14-retangulo"); foto("15-escolhidos"); tecla("ctrl-d"); espera(3); foto("16-duplicados")
clique(*VAZIO); clique(*cel(1)); tecla("spc"); espera(2); foto("17-espaco-previa"); tecla("esc")
clique(*cel(2), b="right"); espera(1); foto("18-menu-do-arquivo"); mover(JX + 600, 330); espera(1); foto("19-abrir-com"); tecla("esc"); tecla("esc")
clique(*cel(2)); tecla("alt-ret"); espera(3); foto("20-informacoes"); diz(janelas()); tecla("esc"); espera(1)
tecla("ctrl-2"); espera(1); foto("21-lista"); clique(JX + 560, 175); espera(1); foto("22-ordenar-coluna"); tecla("ctrl-1")
tecla("ctrl-f"); digitar("dois"); espera(3); foto("23-busca"); tecla("esc"); espera(1); foto("24")
tecla("ctrl-l"); espera(.5); colar("/usr/share"); tecla("ret"); espera(2); foto("25-ir-para"); clique(*VAZIO, b="right"); espera(1); foto("26-pasta-sem-permissao"); tecla("esc"); tecla("ctrl-shift-n"); espera(2); foto("27-sem-permissao")
tecla("ctrl-h"); espera(1); pasta("~"); tecla("ctrl-h"); espera(1); foto("28-ocultos"); tecla("ctrl-n"); espera(3); foto("29-nova-janela"); diz(janelas())
# pasta com 5000 arquivos
sh("mkdir -p ~/muitos; cd ~/muitos; for i in $(seq 5000); do : > arq$i.txt; done; cd ~"); t = time.time(); pasta("~/muitos"); foto("30-cinco-mil"); tecla("end"); espera(2); foto("31-fim")
# imagem copiada vira arquivo ao colar; texto também?
pasta("~/t2"); sh("f=$(find /usr/share -name '*.png' -size +20k | head -1); systemd-run --user --collect --quiet sh -c \"wl-copy -t image/png < $f\""); espera(2); clique(*VAZIO); tecla("ctrl-v"); espera(3); foto("32-imagem-colada"); diz(sh("ls -t ~/t2 | head -3")[1])
# pendrive
fechar_tudo(); amostras(); foto("40-pendrive-espetado"); diz(sh("lsblk -o NAME,LABEL,FSTYPE,MOUNTPOINT; usbguard list-devices 2>&1 | tail -4; ls /media/athena /run/media/athena 2>&1")[1]); sessao("athena-arquivos"); espera(5); janela("rquivos", JX, JY, 1040, 672); foto("41-lateral"); clique(JX + 110, 110 + 52 + 32 + 30 * 10 + 20); espera(3); foto("42-dentro-do-pendrive")
espera(1); clique(1709, 15); espera(1.5); foto("43-ejetar-na-barra"); tecla("esc")
sessao("athena-unidades"); espera(6); foto("44-unidades"); fechar_tudo()
m = sh("ls -d /media/athena/*/ /run/media/athena/*/ 2>/dev/null | head -1")[1].strip()
if m:
    pasta(q(m), "45-pendrive"); duplo(*cel(0)); espera(3); foto("46-amostras"); tecla("ctrl-a"); tecla("ctrl-c"); pasta("~/t2"); tecla("ctrl-v"); espera(6); foto("47-copiado-do-pendrive"); diz(sh("ls ~/t2 | wc -l")[1]); pasta("~/t2", "48-miniaturas"); tecla("pgdn"); espera(3); foto("49")
clique(1709, 15); espera(1.5); clique(1790, 110); espera(3); foto("50-ejetado"); diz(sh("lsblk -o NAME,LABEL,MOUNTPOINT")[1]); tirar(); espera(3); foto("51-tirado")
# lixeira
sessao("athena-arquivos trash:/"); espera(5); foto("60-lixeira"); diz(janelas()); fechar_tudo()
