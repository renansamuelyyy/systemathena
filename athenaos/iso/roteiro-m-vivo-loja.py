# Modo ao vivo sem guardar, 3,5 GB: o Firefox da Loja ainda cabe, com o espaço livre de verdade? E abre?
def estado(nome): diz(nome, sh("free -m | tail -2; df -h / | tail -1; grep -E 'Shmem:|MemAvail' /proc/meminfo | tr '\\n' ' '")[1])
preparar(); espera(20); estado("ao ligar"); sessao("athena-loja"); espera(12); foto("01-loja"); estado("com a Loja aberta")
c, r = sh("timeout 1500 flatpak install -y --noninteractive flathub org.mozilla.firefox 2>&1 | tail -4; flatpak list --app --columns=application | grep firefox", 1600); diz(r); ok("org.mozilla.firefox" in r.split("\n")[-1], "o Firefox da Loja instala no modo ao vivo com 3,5 GB")
estado("depois de instalar"); foto("02-instalou"); sh("pkill -x athena-loja"); sessao("flatpak run org.mozilla.firefox https://pt.wikipedia.org/wiki/Brasil"); espera(50); foto("03-firefox"); estado("com o Firefox aberto")
ok(int(sh("pgrep -fc firefox")[1].split()[-1]) > 2, "o Firefox abre"); diz(sh("journalctl -b -u earlyoom --no-pager -o cat | tail -4; cat /proc/swaps")[1])
