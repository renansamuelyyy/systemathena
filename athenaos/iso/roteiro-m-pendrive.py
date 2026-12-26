# Usa a Athena num pendrive lento enquanto descompacta 1 GB nele, e mede as paradas da tela e da barra
V = os.environ.get("VARIANTE", "a")
def raiz(c, l=120): return sh(f"echo | sudo -S -p '' sh -c {q(c)}", l)[1]
preparar(); espera(15)
diz("variante", V); diz(raiz("mkdir -p /mnt/e; mount -o ro /dev/vda /mnt/e; ls -la /mnt/e; cp /mnt/e/travadas /tmp/; chmod 755 /tmp/travadas"))
diz(sh("grep -E ' / | /run/live|persist' /proc/mounts; lsblk -o NAME,TYPE,SIZE,FSTYPE,MOUNTPOINT,SCHED; grep . /proc/sys/vm/dirty_*; free -m; cat /sys/fs/cgroup/user.slice/user-1000.slice/user@1000.service/cgroup.subtree_control")[1])
if V in "bc":
    diz(raiz("""for d in /sys/block/sd?; do echo bfq > $d/queue/scheduler; cat $d/queue/scheduler; done
sysctl -w vm.dirty_background_bytes=33554432 vm.dirty_bytes=100663296
for b in /sys/block/sd? /sys/block/dm-*; do echo 1 > $b/bdi/strict_limit; echo 25165824 > $b/bdi/max_bytes; echo $b $(cat $b/bdi/max_bytes $b/bdi/strict_limit); done"""))
if V == "c":
    diz(raiz("""for u in user.slice user-1000.slice user@1000.service; do systemctl set-property --runtime $u MemoryLow=700M IOWeight=500; done; systemctl set-property --runtime system.slice MemoryLow=150M
C=/sys/fs/cgroup/user.slice/user-1000.slice/user@1000.service; echo +io > $C/cgroup.subtree_control; cat $C/cgroup.subtree_control; echo 1000 > $C/session.slice/io.bfq.weight; echo 50 > $C/app.slice/io.bfq.weight; cat $C/*/io.bfq.weight; cat $C/memory.low"""))
    diz(sh("systemctl --user set-property --runtime session.slice MemoryLow=600M; cat /sys/fs/cgroup/user.slice/user-1000.slice/user@1000.service/session.slice/memory.low")[1])
if V in "de":
    diz(raiz("cat /sys/block/sda/queue/scheduler /sys/block/sda/bdi/max_bytes /sys/block/sda/bdi/strict_limit /sys/block/dm-0/bdi/max_bytes; grep . /proc/sys/vm/dirty_*bytes; C=/sys/fs/cgroup/user.slice/user-1000.slice/user@1000.service; cat $C/cgroup.subtree_control $C/memory.low $C/session.slice/memory.low $C/session.slice/io.bfq.weight $C/app.slice/io.bfq.weight"))
    diz(sh("systemctl --user status athena-aquecer.service --no-pager | head -12")[1])
# o zip já está nos Downloads há tempo: espera a gravação dele acabar
sh("mkdir -p ~/Downloads; cp /mnt/e/projeto.zip ~/Downloads/; sync", 600); espera(5)
sessao("falkon https://pt.wikipedia.org/wiki/Brasil https://g1.globo.com https://www.youtube.com"); espera(45); foto("01-navegador")
sessao("athena-arquivos ~/Downloads"); espera(12); foto("02-arquivos"); diz(sh("free -m")[1])
# como estava antes de começar (15 s) e depois durante a descompactação
sessao("/tmp/travadas 15 /tmp/parado.txt"); espera(18); diz(sh("tail -2 /tmp/parado.txt")[1])
sessao("/tmp/travadas 240 /tmp/medida.txt"); espera(1)
t0 = time.time(); if V != "e": sessao("date +%s > /tmp/ini; echo | athena-compactados extrair ~/Downloads/projeto.zip ~/Downloads > /tmp/ext.log 2>&1; date +%s > /tmp/fim")
def em(s, f): espera(max(0, s - (time.time() - t0))); f()
# mexendo no sistema como uma pessoa
em(8, lambda: (foto("10-comecou"), clique(24, 15))); em(12, lambda: foto("11-menu")); em(13, lambda: tecla("esc"))
em(18, lambda: tecla("meta_l-spc")); em(21, lambda: (digitar("calcu"), foto("12-busca"))); em(24, lambda: tecla("ret")); em(30, lambda: foto("13-calculadora")); em(40, lambda: foto("14-calculadora"))
em(45, lambda: tecla("meta_l-tab")); em(48, lambda: foto("15-janelas")); em(50, lambda: tecla("esc")); em(55, lambda: clique(700, 500)); em(58, lambda: [tecla("pgdn") for _ in range(6)]); em(62, lambda: foto("16-rolando"))
em(75, lambda: sessao("athena-fotos")); em(95, lambda: foto("17-fotos")); em(110, lambda: sessao("athena-configuracoes")); em(130, lambda: foto("18-config")); em(150, lambda: tecla("meta_l-spc")); em(154, lambda: foto("19-busca")); em(156, lambda: tecla("esc"))
em(250, lambda: foto("20-fim"))
r = sh("cat /tmp/medida.txt", 60)[1]; diz(r); diz("descompactar levou", sh("echo $(( $(cat /tmp/fim 2>/dev/null || date +%s) - $(cat /tmp/ini) )) s; tail -2 /tmp/ext.log")[1]); diz(sh("free -m; cat /proc/swaps; journalctl -b -k --no-pager -o short | grep -iE 'hung|blocked for|oom|out of memory' | tail; journalctl -b -u earlyoom --no-pager -o cat | tail -4")[1])
