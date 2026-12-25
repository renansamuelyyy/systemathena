# símbolos, emojis e letras diferentes: o que falta hoje e o que resolve
preparar(); amostras()
PROVA = r'''import subprocess,unicodedata,sys
t=open('/home/athena/A/simbolos.txt').read(); f=[]
def tem(c): return subprocess.run(['fc-list',':charset=%x'%ord(c),'family'],capture_output=True,text=True).stdout.strip()
for c in sorted({c for c in t if ord(c)>0x7f and unicodedata.category(c) not in('Cf','Mn','Zs')}):
    if not tem(c): f.append(c)
print('faltam',len(f),'de',len(set(t)),':',' '.join(f))
'''
sh(f"printf '%s' {q(PROVA)} > /tmp/prova.py")
def prova(n):
    diz(n, sh("python3 /tmp/prova.py", 200)[1][:1500]); diz(sh("fc-list | wc -l; free -m | sed -n 2p; ps -eo rss,comm --sort=-rss | head -6")[1])
    sessao("falkon ~/A/simbolos.html"); espera(12); janela("alkon", 60, 60, 1500, 940); espera(2); foto(n + "-navegador"); sh("pkill falkon")
    sessao("athena-arquivos ~/A"); espera(5); janela("rquivos", 440, 110, 1040, 672); foto(n + "-arquivos"); sh("pkill -f athena-arquivos")
    sessao("xdg-open ~/A/simbolos.txt"); espera(8); foto(n + "-editor"); fechar_tudo()
    sessao("athena-terminal -e bash -c 'cat ~/A/simbolos.txt; sleep 60'"); espera(6); janela("athena-terminal", 100, 60, 1500, 940); foto(n + "-terminal"); fechar_tudo()
    sh(f"notify-send 'Mensagem de ꧁༺ Renan ༻꧂ ★' '𝓞𝓲 日本 ツ (◕ᴗ◕✿) 🫠 ⏻ ⚔'"); espera(2); foto(n + "-aviso")
prova("1-antes")
for pac in ("fonts-noto-core fonts-noto-cjk fonts-liberation fonts-crosextra-carlito fonts-crosextra-caladea fonts-comic-neue", "fonts-noto-extra", "fonts-symbola", "fonts-unifont"):
    diz("==", pac, sh(f"echo | sudo -S -p '' sh -c 'ls /var/lib/apt/lists/*Packages* >/dev/null 2>&1 || apt-get update -q; apt-get install -y -q --no-install-recommends {pac}' 2>&1 | grep -E 'disk space|MB|E:' | tail -3", 400)[1])
    diz(sh("python3 /tmp/prova.py", 200)[1][:900])
    if "core" in pac: sh("systemctl --user restart plasma-plasmashell", 40); espera(20); prova("2-noto")
