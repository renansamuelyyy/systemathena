# Athena Shell (peça 03) — notas de integração

## Arquivos

```
web/shell/barra.html        ?parte=tarefas (estilo Athena) | topo | doca (estilo macOS); &vidro=1 quando a janela puder ser transparente
web/shell/camada.html       janela dos pop-ups
web/shell/demo.html         demonstração sem servidor (?autoteste=1 roda as verificações)
web/shell/css/{shell,barra,camada}.css
web/shell/js/ponte.js       API, SSE, canal, posicionar(), aplicarAcento(), Simulador (demonstração)
web/shell/js/estado.js      store + regras puras (casarApp, itensBarra, decidirClique, nomeBonito)
web/shell/js/barra.js       Windows, topo e doca do macOS
web/shell/js/arrastar.js    arrastar com FLIP (barra, doca, grade do Iniciar)
web/shell/js/camada.js      roteador da camada
web/shell/js/menu_iniciar.js, lista_janelas.js, menu_contexto.js, encaixe.js, visao_tarefas.js, calendario.js, central.js
web/shell/js/autoteste.js   12 baterias (≈185 verificações)
```

Demonstração: `/static/shell/demo.html?estilo=windows&tamanho=m&abrir=menu_iniciar`
(`abrir` = menu_iniciar | central | calendario | encaixe | visao_tarefas | lista_janelas | contexto_app | contexto_barra | menu_athena;
também `largura`, `altura`, `acento=FF0000`, `rotulos=1`, `alinhamento=esquerda`).

## Estilos

- `athena` (antes "windows"): cápsulas de vidro flutuando 8 px acima da borda, a esfera (Iniciar) no centro saindo 14 px
  por cima, fixados à esquerda dela e abertos à direita, busca à esquerda, bandeja à direita. Janela da barra: largura da
  tela × (altura da cápsula + 22); strut = altura da cápsula + 8. Cápsulas 42/50/58 (p/m/g).
- `mac`: barra de cima de vidro (30 px, só o nome do app ativo) e doca de vidro com ícones coloridos, lançador "Apps",
  Downloads e Lixeira. Prefs aceita `icones: "cor" | "linha"` (padrão: cor no mac, linha na Athena).

## Tema, janelas próprias, clima

- `prefs.tema`: `"claro"` (padrão) ou `"escuro"`; as páginas aplicam `html[data-tema]`. As janelas dos apps (GTK) devem
  seguir o mesmo tema (tema GTK claro/escuro escolhido pelo sistema quando o tema muda).
- `sobre.html` ("Sobre este sistema") e `loja.html` (Loja) são janelas normais de app (gerenciadas pelo xfwm4).
  Abrir com `acao: "sobre"` e `acao: "abrir_loja"`; `fechar_sobre` fecha a do Sobre. O app `athena:loja` do catálogo
  abre a Loja.
- `GET /api/os/shell/sistema` → `{nome, versao, base, kernel, sessao, maquina, cpu, ram_total, ram_livre, gpu,
  disco_total, disco_livre, resolucao, ip, uptime, usuario, navegador, athena}` (textos prontos para mostrar).
- `status.clima = {temp, condicao: sol|parcial|nublado|chuva|tempestade|neblina|noite, descricao, cidade}`.
- Lançador: "Todos os apps" em grade com abas por categoria (XDG); o botão "Apps" da doca abre direto nele.
- Busca com seções: Aplicativos, Configurações do sistema, Informações do sistema (valores de `/api/os/shell/sistema`).

## Vidro (transparência real)

O shell pinta só o tom (rgba). Para o vidro aparecer no sistema:
1. a janela precisa ser transparente (ARGB). O Chrome `--app` desenha fundo opaco; o caminho previsto é abrir as páginas
   do shell num WebKitGTK com fundo transparente (python3-gi + gir1.2-webkit2-4.1, um processo só para as janelas do shell,
   mesma origem: BroadcastChannel funciona entre elas). Abrir com `&vidro=1`. Sem isso, as páginas ficam opacas e bonitas.
2. `POST /api/os/superficie {acao:"forma", parte, retangulos:[{x,y,largura,altura,raio}], escondida}` → aplicar XShape
   (cliques fora das cápsulas passam para o app de baixo) e o picom faz `blur-background` (dual_kawase) e o fade.

## Vidro líquido ("Liquid Glass")

- Módulo `web/js/29_vidro_liquido.js` (`window.VidroLiquido`, também entra no `athena.js` das Configurações) e
  `web/css/29_vidro_liquido.css` (luz nas bordas: `.lg`, `.lg-aro`, `.lg-toque`). Estilos do shell em `css/liquido.css`.
- A lente: para cada tamanho/raio, um mapa de deslocamento (SDF do retângulo arredondado → normal da borda × perfil;
  R = x, G = y, amostra para dentro) num `<filter>` com 3 `feDisplacementMap` (R/G/B com forças um pouco diferentes =
  separação das cores na borda). Usado como `backdrop-filter: url(#lg-…) blur() saturate() brightness()`.
  Mapas e filtros em cache por tamanho. Só o Chromium desenha filtro SVG no backdrop; nos outros fica só desfoque + brilho.
- Prefs: `vidro` translucido|tonalizado (tom do vidro), `liquido` true|false (refração; desligar em PC fraco),
  `tema` claro|escuro|auto (auto = escuro das 18 h às 6 h; a escolha fica em `tema_escolhido`).
- Pop-ups de peças soltas (a central): `inst.forma()` devolve os retângulos das peças (relativos ao pop-up); a camada manda
  em `superficie({acao:"abrir", …, forma})` e `superficie({acao:"forma", parte:"camada", retangulos})` (null = janela
  inteira). O sistema deve aplicar XShape com esses retângulos (o picom desenha sombra e desfoque por peça).
- **Sistema instalado (sem enxergar atrás da janela)**: `barra.html?…&fundo=<url do papel de parede>&x=&y=&tw=&th=`
  → a barra desenha o próprio papel de parede alinhado com a tela e passa a lente nele (`VidroLiquido.espelho`, filtro
  normal, funciona no WebKitGTK). Como os apps não entram embaixo da barra (struts), atrás dela sempre está o fundo.
  Testado na demonstração com `demo.html?espelho=1` (fica igual ao backdrop). A camada (pop-ups sobre janelas) continua
  com o desfoque do picom + a luz das bordas.
- Alt+Tab: comando `alternador` (Alt+Shift+Tab: `alternador_voltar`); cada Alt+Tab com ele aberto anda um; soltar o Alt
  vai para a janela. `{"comando":"alternador","alt":false}` quando aberto sem o Alt (ex.: botão).
- Central: ações novas `midia_alternar|midia_anterior|midia_proxima` (MPRIS/playerctl) e `captura_tela`;
  `status.midia = {tem, tocando, titulo, artista, app, cor}`.

## O que o backend precisa fazer

1. **Janelas do Chrome** (`--app`, mesmo perfil, mesma origem):
   - Windows: `barra.html?parte=tarefas` na borda de baixo, altura 40/48/56 (p/m/g), `_NET_WM_STRUT_PARTIAL` com essa altura.
   - macOS: `barra.html?parte=topo` (30 px, strut em cima) e `barra.html?parte=doca` (strut = `faixa` informada pela doca, ver abaixo).
   - `camada.html`: começa escondida (unmapped). Todas: sem moldura, acima dos apps, `_NET_WM_STATE_SKIP_TASKBAR/SKIP_PAGER`, fora de `_NET_CLIENT_LIST` do catálogo (o motor já ignora classes da Athena).
2. **`POST /api/os/superficie`**
   - `{acao:"abrir", tipo, largura, altura, ancora:{x,y,largura,altura}|null, lado:"cima|baixo|esquerda|direita|centro", alinhar, sem_foco, tela}` → calcular com a mesma regra de `ponte.posicionar()` (folga 8 px, vira de lado se não couber, encolhe se maior que a tela; `centro` = monitor inteiro), mover/redimensionar a janela da camada, mapear, elevar e — **só se `sem_foco` for falso** — dar o foco. Responder `{ok, x, y}`.
   - `{acao:"ajustar", largura, altura}` → reposicionar com a última âncora.
   - `{acao:"fechar"}` → esconder (unmap) a camada.
   - `{acao:"barra", parte:"doca", largura, altura, faixa}` → redimensionar e centralizar a janela da doca; strut = `faixa`. Com `doca_ampliar`, a janela tem uma folga em cima (os ícones crescem para cima): aplicar uma máscara XShape no retângulo da doca para essa folga não cobrir os apps.
3. **`GET/POST /api/os/shell/prefs`** → `{estilo, tamanho, alinhamento, rotulos, agrupar, doca_ampliar, doca_ocultar, mostrar_busca, segundos_relogio}`; ao salvar, emitir `event: prefs` em `/api/os/shell/eventos`; se mudou `estilo` ou `tamanho`, recriar/redimensionar as janelas da barra.
4. **`GET /api/os/shell/status`** e **SSE `GET /api/os/shell/eventos`** com `event: status` (formato do contrato), `event: prefs` e `event: comando` (`{comando: menu_iniciar | menu_iniciar_busca(texto) | encaixe | visao_tarefas | central | calendario | fechar}`).
5. **`POST /api/os/shell/acao {acao, valor?}`**: as do contrato + duas a mais usadas aqui: `ouvir_alternar` (botão "Athena ouvindo" da central) e `abrir_tarefas`, `abrir_loja`, `forcar_encerrar`, `sobre` (menus). `mostrar_area_trabalho` recebe `valor: "previa"`/`"fim_previa"` (prévia ao passar o mouse) ou nada (alternar). Modo avião = o shell chama `wifi_alternar`/`bt_alternar`.
6. **`app_id` das janelas**: o ideal é o motor devolver o id do catálogo (`athena:navegador`, `athena-torbrowser.desktop`) em `app_id`. O shell também casa por id sem `.desktop` e por `classe_janela` × `res_class`, mas os embutidos da Athena vêm com `classe_janela: null`.
7. Canal entre as páginas: `BroadcastChannel("athena-shell")` (mesma origem/perfil). Mensagem `{tipo:"destacar", id}` sai da lista de janelas (para "espiar" a janela, opcional).

## No sistema de verdade (athena-shell)

- `/usr/local/bin/athena-shell` (Python + GTK3 + WebKit2 4.1): janelas override-redirect transparentes para
  `barra.html?parte=tarefas` (com `fundo=` → vidro líquido "espelho"), `topo`, `doca` e `camada.html`. Cada uma tem uma
  janela "vidro" embaixo (classe `AthenaVidro`), recortada por XShape no formato exato das peças (cantos linha a linha):
  só ela é desfocada pelo picom. Espaço reservado por uma janelinha dock invisível (`AthenaReserva`) com struts.
  Cada WebView tem a sua sessão de rede (3 SSE por página: numa sessão só o limite de ~6 conexões travaria tudo).
- Ponte: `window.webkit.messageHandlers.athenaShell` (`NO_HOST` em ponte.js). A camada calcula a posição aqui mesmo
  (`posicionar`) e manda `{acao:"camada", x, y, largura, altura, abrir, foco, lado, forma}`; o canal entre janelas é
  repassado pelo host (`window.__athenaCanal`). O host injeta `__athenaOrigem`, `__athenaMonitores` e `__athenaEscala`
  (px CSS; a janela tem zoom = escala da Athena). Com foco, o host segura o teclado (grab) e avisa o clique fora
  (`window.__athenaFora`).
- Backend: `/api/os/shell/status` (+ SSE `status`), `/acao`, `/host` (pid em `~/.cache/athena-shell.estado`; ao mudar,
  o Openbox ganha margens 0 e os atalhos novos: Super(xcape)=menu, Super+A central, Super+J JARVIS, Super+Z encaixe,
  Super+Tab visão, Alt+Tab alternador), `/athena` (a página conta modo, cor, falando/ouvindo).
- Área de trabalho: `shell/mesa.html` (papel de parede + widgets de vidro: clima, sistema, tarefas, notícias) numa janela
  do tipo desktop do host (`AthenaMesa`), atrás de tudo. Clicar num widget pergunta à Athena.
- Painel da Athena (`web/js/35_mesa.js` + `web/css/35_mesa.css`): com o host ativo, a janela do Chrome da Athena deixa
  de ser a tela inteira e vira o painel — compacto (440×640, acima da esfera, por cima dos apps, claro/escuro, esfera
  num palco escuro + conversa) ou grande (ferramentas, Configurações, Tarefas, boas-vindas: o visual de sempre).
  A página pede o lugar/tamanho em `POST /api/os/shell/painel` (wmctrl; escondido = fora da tela, para a voz seguir
  ouvindo); nesse modo a `camada()` antiga não mexe na janela. A esfera da barra / Super+J / "Athena" (voz) abrem;
  Esc, a esfera ou clicar fora escondem. Sem o host fica tudo clássico (`estado: tela`).
- Prévia num Debian 13 de verdade: `os/previa/shell.sh` (workflow `previa-shell`).

## Movimento (molas estilo macOS)

- Curvas: `web/css/30_movimento.css` (`--m-suave|viva|quica|rapida|lenta` = `linear()` gerado de um oscilador amortecido,
  com `--m-*-d` = duração até assentar; `--m-sai` para sumir). `--saida` e `--mola` do shell agora apontam para elas.
- Motor: `web/js/30_movimento.js` (`window.Movimento`): `animar` (WAAPI, só transform/opacity → compositor, 60/144 Hz),
  `escalonar` (cascata), `flip`, `Mola` numérica (o que segue o ponteiro: ampliação da doca), `laco` (rAF só enquanto mexe),
  `transicao` (View Transitions: troca de tema com fade cruzado), `apertavel` (aperto com volta de mola).
- Pop-ups: **quem anima a janela inteira é o compositor** (vidro + conteúdo juntos). A página não anima o `.pp` inteiro
  (o conteúdo escorregaria em cima do vidro parado); só detalhes por dentro (`inst.entrar(Movimento)`: cascata do menu,
  das peças da central, dos dias do calendário). Ao fechar, a camada manda `superficie fechar` na hora e mantém o
  conteúdo desenhado 420 ms (o picom anima a última imagem; na demonstração, a página-mãe).
- Sistema: regras do picom para `WM_CLASS AthenaCamada` (cresce com mola da âncora; `WM_WINDOW_ROLE` = `cima|baixo|centro`
  diz de onde) e `AthenaBarra` (parada). Aplicar a classe e o role quando a camada virar janela de verdade.
- Opacidade num pai corta o `backdrop-filter` dos filhos (vira "backdrop root"): por isso a janela e o fundo das
  Configurações e cada vidro da demonstração animam a própria opacidade.
- Simulador: `/api/os/superficie` responde em 3 ms (no sistema é local); as outras rotas seguem com latência de rede.

## Decisões

- Animações só com `transform`/`opacity` (o autoteste lê as folhas de estilo e recusa transição de layout ou box-shadow). A ampliação da doca e o arrasto não fazem layout por quadro (medido no trace: 0 Layout na doca durante 120 movimentos).
- A troca de acento é por rAF e passa pelo escuro (nunca mistura vermelho com verde: nada de amarelo/laranja no meio).
- Menu Iniciar com ícones no centro abre centralizado na tela (Windows 11); com ícones à esquerda, colado ao botão.
- Pop-ups de passar o mouse (lista de janelas, rótulo da doca, aviso de falha) não pegam o foco e nunca substituem um pop-up aberto por clique.
- Os títulos de janela e nomes de arquivo entram por `textContent` ou `esc()`.
