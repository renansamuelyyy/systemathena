# Modo ao vivo sem guardar, num PC de 3,5 GB: navegador aberto, baixa 1 GB, tenta descompactar, depois um zip menor. Mede as paradas.
def raiz(c, l=120): return sh(f"echo | sudo -S -p '' sh -c {q(c)}", l)[1]
def estado(nome): diz(nome, sh("free -m | tail -2; df -h / | tail -1; df -B1M /run/live/overlay | tail -1; grep -E 'Shmem:|MemAvail' /proc/meminfo | tr '\\n' ' '")[1])
def baixar(o, d, mbs): sessao(f"python3 /mnt/e/baixar-devagar.py {o} {d} {mbs} > /tmp/baixou.txt 2>&1")
# o que o kwin tem de ler do disco para desenhar: páginas lidas (majflt) e quanto dos arquivos dele está na memória
def kwin(nome): diz(nome, sh("""P=$(pgrep -x kwin_wayland | head -1); echo "leituras do disco: $(awk '{print $12}' /proc/$P/stat)"; S=/sys/fs/cgroup/user.slice/user-1000.slice/user@1000.service/session.slice; echo "tela usa $(( $(cat $S/memory.current) >> 20 )) MB, protege $(( $(cat $S/memory.low) >> 20 )) MB; $(grep -E '^(anon|file|shmem) ' $S/memory.stat | awk '{printf "%s %d MB  ", $1, $2/1048576}')"
( awk '$6 ~ "^/usr/" {print $6}' /proc/$P/maps; find /usr/share/kwin/effects/athena* /usr/share/kwin/tabbox/athena -type f ) | sort -u | xargs fincore -b -n -r -o RES,SIZE,FILE 2>/dev/null | awk '{r+=$1; s+=$2; f=$2-$1; if (f>300000) print int(f/1024) " KB fora: " $3} END{print "na memoria " int(r/1048576) " de " int(s/1048576) " MB"}' | sort -rn | head -14""")[1])
preparar(); espera(15)
diz("variante", os.environ.get("VARIANTE")); diz(raiz("mkdir -p /mnt/e; mount -o ro /dev/vda /mnt/e; cp /mnt/e/travadas /tmp/; chmod 755 /tmp/travadas"))
diz(sh("grep -E ' / | /run/live' /proc/mounts | cut -c1-300; systemctl status athena-espaco-vivo --no-pager | head -8; swapon --show")[1]); estado("ao ligar")
sessao("falkon https://pt.wikipedia.org/wiki/Brasil https://g1.globo.com https://www.youtube.com"); espera(45); foto("01-navegador")
sessao("mkdir -p ~/Downloads; athena-arquivos ~/Downloads"); espera(12); foto("02-arquivos"); estado("com navegador e Arquivos")
sessao("/tmp/travadas 15 /tmp/parado.txt"); espera(18); diz("sem carga:", sh("tail -2 /tmp/parado.txt")[1])

# ── 1. baixar 1 GB com o PC em uso ──
sessao("/tmp/travadas 130 /tmp/m1.txt"); baixar("/mnt/e/projeto.zip", "/home/athena/Downloads/projeto.zip", 12); t0 = time.time()
def em(s, f): espera(max(0, s - (time.time() - t0))); f()
em(10, lambda: clique(24, 15)); em(14, lambda: tecla("esc")); em(20, lambda: tecla("alt-spc")); em(23, lambda: digitar("calcu")); em(26, lambda: tecla("ret")); em(34, lambda: foto("10-baixando"))
em(43, lambda: kwin("antes de ver as janelas")); em(45, lambda: tecla("meta_l-w")); em(48, lambda: foto("11-janelas")); em(50, lambda: tecla("esc")); em(52, lambda: kwin("depois")); em(54, lambda: tecla("alt-tab")); em(57, lambda: foto("11b-trocou")); em(60, lambda: sessao("athena-fotos")); em(80, lambda: foto("12-fotos")); em(90, lambda: estado("baixando"))
em(134, lambda: foto("13-baixou")); diz("download:", sh("cat /tmp/baixou.txt; ls -la ~/Downloads")[1]); diz(sh("cat /tmp/m1.txt")[1]); estado("depois de baixar")

# ── 2. descompactar o que não cabe ──
sessao("/tmp/travadas 120 /tmp/m2.txt"); sessao("date +%s > /tmp/ini; echo | athena-compactados extrair ~/Downloads/projeto.zip ~/Downloads > /tmp/ext.log 2>&1; date +%s > /tmp/fim"); t0 = time.time()
em(8, lambda: clique(24, 15)); em(12, lambda: (foto("20-menu"), tecla("esc"))); em(20, lambda: sessao("athena-configuracoes")); em(45, lambda: foto("21-config")); em(60, lambda: estado("descompactando")); em(70, lambda: tecla("alt-spc")); em(74, lambda: foto("22-busca")); em(76, lambda: tecla("esc"))
em(124, lambda: foto("23-fim")); diz("descompactar:", sh("tail -2 /tmp/ext.log; ls ~/Downloads")[1]); diz(sh("cat /tmp/m2.txt")[1]); estado("depois de descompactar")
diz(sh("cat /proc/swaps; journalctl -b -k --no-pager -o short | grep -iE 'hung|blocked for|oom|out of memory' | tail -5; journalctl -b -u earlyoom --no-pager -o cat | tail -4")[1])

# ── 3. pelo Arquivos, como a pessoa faz: abrir o zip grande ──
sh("pkill -x athena-fotos; pkill -x athena-configur; pkill -f athena-calculadora; pkill -x athena-arquivos"); espera(3)
sessao("athena-arquivos ~/Downloads"); espera(8); foto("30-downloads"); tecla("right"); espera(.5); tecla("ret"); espera(4); foto("31-nao-cabe")

# ── 4. um zip que cabe ──
sh("rm -r ~/Downloads/projeto* 2>/dev/null; true"); espera(4); estado("sem o zip grande")
sessao("/tmp/travadas 70 /tmp/m4.txt"); sessao("cp /mnt/e/pequeno.zip ~/Downloads/; echo | athena-compactados extrair ~/Downloads/pequeno.zip ~/Downloads > /tmp/ext4.log 2>&1"); espera(30); clique(24, 15); espera(3); tecla("esc"); espera(42)
diz("zip menor:", sh("tail -1 /tmp/ext4.log; ls ~/Downloads")[1]); diz(sh("cat /tmp/m4.txt")[1]); estado("fim"); foto("40-fim")
ok(sh("grep -q '^PASTA' /tmp/ext4.log")[0] == 0, "o zip que cabe foi descompactado")
diz(sh("journalctl -b -u earlyoom --no-pager -o cat | tail -4")[1])
