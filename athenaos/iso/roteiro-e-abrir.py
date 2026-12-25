# cada tipo de arquivo com dois cliques: quem abre e como fica
preparar(); amostras()
arqs = sh("ls ~/A")[1].split(); diz(len(arqs), "arquivos")
for i, a in enumerate(arqs):
    sessao(f"xdg-open ~/A/{a}"); espera(16 if a.split(".")[-1] in ("docx", "odt", "xlsx", "pptx", "csv") else 7); foto(f"{i:02d}-{a}")
    j = janelas(); ok(j and not any("Erro" in x for x in j), f"abre {a}: {j}"); fechar_tudo(); sh("pkill soffice.bin; pkill falkon; pkill haruna; pkill athena-musica"); espera(1)
diz("script:", existe("~/script-rodou"))
diz(sh("fc-list | wc -l")[1])
