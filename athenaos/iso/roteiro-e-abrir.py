# cada tipo de arquivo com dois cliques: quem abre e como fica
preparar(); plugar(); espera(3)
sh("mkdir -p ~/A; p=$(lsblk -rno NAME,LABEL | awk '/PEN/{print $1}'); udisksctl mount -b /dev/$p --no-user-interaction; cp -r /media/athena/*/Amostras/. ~/A/ 2>/dev/null || cp -r /run/media/athena/*/Amostras/. ~/A/", 40)
arqs = sh("ls ~/A")[1].split(); diz(len(arqs), "arquivos")
for i, a in enumerate(arqs):
    sessao(f"kioclient exec ~/A/{a}"); espera(16 if a.split(".")[-1] in ("docx", "odt", "xlsx", "pptx", "csv") else 7); foto(f"{i:02d}-{a}")
    j = janelas(); diz(a, "→", j or "NADA ABRIU"); fechar_tudo(); sh("pkill soffice.bin; pkill falkon; pkill haruna; pkill elisa"); espera(1)
diz("script:", existe("~/script-rodou"))
diz(sh("fc-list | wc -l")[1])
