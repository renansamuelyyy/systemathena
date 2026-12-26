# Modo ao vivo sem guardar, num PC de 3,5 GB: navegador aberto, baixa 1 GB, tenta descompactar, depois um zip menor. Mede as paradas.
def raiz(c, l=120): return sh(f"echo | sudo -S -p '' sh -c {q(c)}", l)[1]
def estado(nome): diz(nome, sh("free -m | tail -2; df -h / | tail -1; df -B1M /run/live/overlay | tail -1; grep -E 'Shmem:|MemAvail' /proc/meminfo | tr '\\n' ' '")[1])
def baixar(origem, destino, mbs):      # um download: o arquivo cresce aos poucos, na velocidade de uma internet boa; para se o disco disser que encheu
    open_ = f"""python3 - > /tmp/baixou.txt 2>&1 <<'X'
import time
a=open({origem!r},'rb'); b=open({destino!r},'wb'); t=time.time(); n=0
try:
    while True:
        c=a.read(1<<20)
        if not c: print('inteiro', n>>20, 'MB'); break
        b.write(c); n+=len(c); time.sleep(max(0, t+n/({mbs}*1e6)-time.time()))
except OSError as e: print('parou em', n>>20, 'MB:', e.strerror)
X
date +%s > /tmp/baixou.fim"""
    sessao(open_)
preparar(); espera(15)
diz("variante", os.environ.get("VARIANTE")); diz(raiz("mkdir -p /mnt/e; mount -o ro /dev/vda /mnt/e; cp /mnt/e/travadas /tmp/; chmod 755 /tmp/travadas"))
diz(sh("grep -E ' / | /run/live' /proc/mounts | cut -c1-300; systemctl status athena-espaco-vivo --no-pager | head -8; swapon --show")[1]); estado("ao ligar")
sessao("falkon https://pt.wikipedia.org/wiki/Brasil https://g1.globo.com https://www.youtube.com"); espera(45); foto("01-navegador")
sessao("mkdir -p ~/Downloads; athena-arquivos ~/Downloads"); espera(12); foto("02-arquivos"); estado("com navegador e Arquivos")
sessao("/tmp/travadas 15 /tmp/parado.txt"); espera(18); diz("sem carga:", sh("tail -2 /tmp/parado.txt")[1])

# ── 1. baixar 1 GB com o PC em uso ──
sessao("/tmp/travadas 130 /tmp/m1.txt"); baixar("/mnt/e/projeto.zip", "/home/athena/Downloads/projeto.zip", 12); t0 = time.time()
def em(s, f): espera(max(0, s - (time.time() - t0))); f()
em(10, lambda: clique(24, 15)); em(14, lambda: tecla("esc")); em(20, lambda: tecla("meta_l-spc")); em(23, lambda: digitar("calcu")); em(26, lambda: tecla("ret")); em(34, lambda: foto("10-baixando"))
em(45, lambda: tecla("meta_l-tab")); em(48, lambda: foto("11-janelas")); em(50, lambda: tecla("esc")); em(60, lambda: sessao("athena-fotos")); em(80, lambda: foto("12-fotos")); em(90, lambda: estado("baixando"))
em(134, lambda: foto("13-baixou")); diz("download:", sh("cat /tmp/baixou.txt; ls -la ~/Downloads")[1]); diz(sh("cat /tmp/m1.txt")[1]); estado("depois de baixar")

# ── 2. descompactar o que não cabe ──
sessao("/tmp/travadas 120 /tmp/m2.txt"); sessao("date +%s > /tmp/ini; echo | athena-compactados extrair ~/Downloads/projeto.zip ~/Downloads > /tmp/ext.log 2>&1; date +%s > /tmp/fim"); t0 = time.time()
em(8, lambda: clique(24, 15)); em(12, lambda: (foto("20-menu"), tecla("esc"))); em(20, lambda: sessao("athena-configuracoes")); em(45, lambda: foto("21-config")); em(60, lambda: estado("descompactando")); em(70, lambda: tecla("meta_l-spc")); em(74, lambda: foto("22-busca")); em(76, lambda: tecla("esc"))
em(124, lambda: foto("23-fim")); diz("descompactar:", sh("tail -2 /tmp/ext.log; ls ~/Downloads")[1]); diz(sh("cat /tmp/m2.txt")[1]); estado("depois de descompactar")
diz(sh("cat /proc/swaps; journalctl -b -k --no-pager -o short | grep -iE 'hung|blocked for|oom|out of memory' | tail -5; journalctl -b -u earlyoom --no-pager -o cat | tail -4")[1])

# ── 3. pelo Arquivos, como a pessoa faz: abrir o zip grande ──
sh("pkill -x athena-fotos; pkill -x athena-configur; pkill -f athena-calculadora; pkill -x athena-arquivos"); espera(3)
sessao("athena-arquivos ~/Downloads"); espera(8); foto("30-downloads"); tecla("right"); espera(.5); tecla("ret"); espera(15); foto("31-nao-cabe")

# ── 4. um zip que cabe ──
sh("rm -r ~/Downloads/projeto* 2>/dev/null; true"); espera(4); estado("sem o zip grande")
sessao("/tmp/travadas 70 /tmp/m4.txt"); sessao("cp /mnt/e/pequeno.zip ~/Downloads/; echo | athena-compactados extrair ~/Downloads/pequeno.zip ~/Downloads > /tmp/ext4.log 2>&1"); espera(30); clique(24, 15); espera(3); tecla("esc"); espera(42)
diz("zip menor:", sh("tail -1 /tmp/ext4.log; ls ~/Downloads")[1]); diz(sh("cat /tmp/m4.txt")[1]); estado("fim"); foto("40-fim")
ok(sh("grep -q '^PASTA' /tmp/ext4.log")[0] == 0, "o zip que cabe foi descompactado")
diz(sh("journalctl -b -u earlyoom --no-pager -o cat | tail -4")[1])
