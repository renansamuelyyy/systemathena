# Athena — assistente de terminal via web

Um agente de propósito geral (pesquisa, organização, produtividade),
com interface web e backend de LLM 100% configurável — aponte para
qualquer API compatível com `/v1/chat/completions` (OpenAI, OpenRouter,
um modelo local via Ollama/LM Studio/vLLM, ou qualquer outro provedor).

## Estrutura

```
athena/
├── web_ui.py            ← liga a Athena:  python web_ui.py   (servidor Flask, todas as rotas /api)
├── .env                 ← suas chaves e opções (nunca vai em zip de atualização)
├── nucleo/              ← o cérebro
│   ├── caminhos.py      ← onde fica cada coisa (um lugar só para todos os caminhos)
│   ├── agent.py         ← personalidade, histórico, comandos
│   ├── llm_client.py    ← corrente de provedores (principal → Groq → Gemini → OpenRouter)
│   ├── gerente.py       ← entende pedidos escritos de qualquer jeito
│   ├── director.py      ← Cérebro Athena (apresentações no globo)
│   ├── memoria.py · habitos.py · padroes.py   ← a memória (fases 1, 2 e 3)
│   ├── anonimo.py       ← modo anônimo (o que NÃO vai para a IA)
│   ├── modelos.py       ← seletor de modelo (Automático, corrente, BeaverAI)
│   └── skills.py · attachments.py
├── ferramentas/         ← o que ela sabe fazer
│   ├── clima · gps · mapas · music · iss · satellites · flights · quakes · news · sites · tasks
│   ├── holograma · corpo · sintomas · decide · protocols · gallery · tts · voice · image_gen …
│   └── atlas/           ← dados geográficos que vêm com a Athena (contornos, cidades, países)
├── web/                 ← a interface
│   ├── paginas/         ← index.html (só a estrutura da tela) e mapa_teste.html
│   ├── css/             ← o visual, separado por assunto (01_base.css … 14_modelo.css)
│   └── js/              ← o código da tela, separado por assunto (01_base.js … 19_modelo.js) + athena_mapa.js
├── personalidade/       ← o jeito dela falar (dá para editar)
├── skills/              ← instruções extras em Markdown (dá para editar)
├── dados/               ← TUDO que é do Senhor (criada sozinha)
│   ├── memoria/         ← fatos, diário, hábitos, padrões
│   ├── galeria/         ← imagens geradas e editadas (+ miniaturas/)
│   ├── mapas/           ← mapas offline baixados
│   ├── vozes/           ← a voz Kokoro baixada (sem internet) e a lista de vozes online
│   ├── voz.json · tarefas.json · states.json · iss_tle.json · plates.json
│   └── holo_cache/ · tts_cache/ · sat_cache/   ← caches (podem ser apagados; voltam sozinhos)
├── requirements.txt
└── .env.example
```

### Organização das pastas (como atualizar sem perder nada)

- **Para atualizar a Athena:** extraia a versão nova **por cima** da pasta atual. A pasta `dados/`, o `.env`
  e a `.venv` nunca vêm no zip, então nada do Senhor é substituído.
- **Vindo da organização antiga** (arquivos `.py` soltos e `templates/`): na primeira vez que liga, a Athena
  move sozinha `memoria/`, `galeria/`, `mapas/`, `tarefas.json`, os caches e o `atlas/states.json` para `dados/`,
  e guarda os `.py`, `templates/`, `static/` e `atlas/` velhos em `_antigo/` (para nunca serem carregados no lugar
  dos novos). O terminal mostra o que foi movido. Se um arquivo estiver preso (antivírus, OneDrive), ela copia em vez
  de mover — nada se perde. Depois de conferir que está tudo certo, a pasta `_antigo/` pode ser apagada.
- **CSS e JS separados, mas entregues juntos:** os arquivos de `web/css/` e `web/js/` que começam com número são
  juntados pelo servidor, na ordem dos números, em `/css/athena.css` e `/js/athena.js`. Assim o navegador roda o código
  exatamente como antes (um script só: quando a primeira animação começa, todas as partes já existem). Para criar uma
  parte nova, basta um arquivo `16_algo.js` (ou `11_algo.css`) — entra sozinho, depois dos outros.
- **Atualização na hora:** o endereço desses arquivos leva uma versão (`?v=…`) que muda sempre que algum deles muda,
  então o navegador nunca fica com o visual velho guardado.
- **Os valores do `.env` que a tela usa** (nome, cidade do clima, Spotify, chave do CARTO, shell) ficam num bloco
  pequeno no fim do `index.html`; todo o resto do código fica em `web/js/`.
- `ATHENA_DADOS` (opcional, no `.env`): guarda os dados do Senhor em outra pasta (por exemplo, em outro disco).

## Setup

```bash
python -m venv .venv
source .venv/bin/activate        # Windows: .venv\Scripts\activate
pip install -r requirements.txt

cp .env.example .env
# edite o .env: LLM_API_BASE, LLM_API_KEY, LLM_MODEL
```

## Rodando

```bash
python web_ui.py
```

Acesse `http://127.0.0.1:8080`.

## Decisões de design (e como mudar)

- **Comandos de shell nunca rodam sozinhos.** O agente só sugere;
  cada execução exige um clique em "Executar" na interface, e só
  funciona se `ALLOW_SHELL=true` no `.env`. Não há loop autônomo.
- **Sem persona de "bypass de guardrails".** O prompt de sistema em
  `agent.py` é só uma persona de assistente direto — edite
  `build_system_prompt()` à vontade para ajustar tom e estilo.
- **Skills são arquivos Markdown** em `skills/`: qualquer `.md` que
  você colocar lá é injetado automaticamente no contexto do agente.
  Para skills que viram código executável (não só texto), dá pra
  expandir `skills.py` para carregar funções Python também — mas isso
  fica a seu critério implementar.
- **Backend de LLM é só configuração.** O `llm_client.py` não sabe
  (nem precisa saber) qual provedor você está usando — só fala HTTP
  com o endpoint do `.env`.

## Painéis do dashboard

- **Sistema**: CPU/RAM/disco reais, lidos via `psutil` a cada poucos
  segundos (`/api/stats`).
- **Clima**: busca de verdade via Open-Meteo (sem chave de API),
  configurada pela variável `WEATHER_CITY` no `.env`.
- **Atividade**: log estilo terminal com tudo que a Athena faz —
  mensagens recebidas, modelo usado, tempo de resposta, tokens gastos,
  comandos sugeridos/executados e erros.
- **Microfone**: clique no microfone (ou Ctrl+Espaço) e fale. A Athena percebe
  sozinha quando você parou de falar, transcreve com o Whisper do Groq (usa a
  mesma `GROQ_API_KEY`, gratuito, ~2.000 transcrições/dia) e envia a mensagem.
  Funciona com tudo: "toca Numb", "pesquisa...", "cria uma imagem...". Enquanto
  ouve, a esfera pulsa com a sua voz e a música abaixa. Clique de novo para
  enviar na hora; Esc cancela. Em Configurações → Voz dá para desligar o envio
  automático (o texto fica na caixa para revisar). Sem chave do Groq, usa o
  reconhecimento do navegador (só Chrome/Edge).
- **Sessão**: uptime do servidor e contador de mensagens trocadas.
- **Exportar conversa**: baixa o histórico da sessão atual como
  `.txt`.
- **Tema de cor**: o ícone de engrenagem abre um painel com cores
  predefinidas e um seletor de cor personalizada — a escolha fica
  salva no navegador (`localStorage`).

## Anexos e busca na web

- **Anexos (📎)**: clique no clipe ou arraste arquivos para a conversa.
  Lê PDF (com texto selecionável), Word (.docx), Excel (.xlsx), CSV,
  texto, Markdown, JSON e código. Imagens só funcionam com modelos que
  enxergam imagens; nos outros, a Athena avisa e responde só com o texto.
- **Busca na web (🌐)**: com o botão ligado, a Athena pesquisa (via
  DuckDuckGo, sem chave de API), responde citando as fontes numeradas e
  mostra as imagens encontradas como cartões flutuantes ao redor da
  esfera. Os cartões podem ser arrastados, ampliados com um clique ou
  fechados no ✕. A região da busca é configurada por `SEARCH_REGION`.

## Clima, cotações e links

- **Previsão da semana**: o painel de clima mostra os próximos 7 dias com
  máxima, mínima e chance de chuva (passe o mouse num dia para detalhes).
- **Cotações**: painel com dólar, euro, bitcoin e ethereum em reais, variação
  do dia e mini gráfico das últimas semanas. Fonte principal AwesomeAPI, com
  Frankfurter e CoinGecko como reserva. Perguntas sobre câmbio ou cripto no
  chat recebem os valores atuais automaticamente.
- **Ler links**: cole até 3 links na mensagem e a Athena abre, lê e usa o
  conteúdo (ou resume, se você só mandar o link). Páginas que dependem de
  JavaScript ou exigem login podem não ser lidas.

## Personalidade, imagens geradas e desempenho

- **Personalidade por modo**: os arquivos `personalidade/bom.md`,
  `personalidade/medio.md` e `personalidade/evil.md` descrevem o jeito de
  falar de cada modo. Edite à vontade: a Athena relê o arquivo a cada
  mensagem, sem precisar reiniciar.
- **Gerar imagens**: peça "cria uma imagem de...", "desenha...", "gera um
  wallpaper de...". O modelo escreve a descrição e o servidor gera a imagem nos
  Spaces gratuitos da Hugging Face, nesta ordem: **Z-Image Turbo** (Alibaba,
  foto realista e texto dentro da imagem, 9 passos), **FLUX.1-schnell**,
  **Qwen-Image** e FLUX.1-dev; se todos estiverem lotados ou sem cota, o
  Pollinations. Em Configurações → Imagens o Senhor escolhe qual vai primeiro
  (os outros ficam de reserva). Os parâmetros de cada Space são lidos da API
  dele (`hf_spaces.py`), então outro Space entra só pondo o nome em `HF_SPACES`.
  No modo Evil, quem escreve a descrição é o DeepSeek (BeaverAI, sem censura),
  se estiver configurado e o anônimo estiver desligado (`EVIL_PROMPT_DEEPSEEK=off` desliga).
- **Editar fotos**: veja "🖼️ Estúdio de fotos" logo abaixo.
- **Imagens da busca**: a pergunta é limpa antes de pesquisar, imagens sem
  relação com os termos são descartadas, e perguntas não visuais (preço,
  explicações, "quanto", "quando"...) não abrem imagens.
- **Modo leve**: na engrenagem, em Desempenho.

## Notícias, sites e tarefas

- **Briefing de notícias**: 6 segundos depois de abrir, aparece uma faixa de
  saudação no topo (com o clima) e 6 cartões holográficos saem da esfera, 3 de
  cada lado: a manchete principal de Brasil, Política, Economia, Mundo,
  Tecnologia e Esportes, com foto. As manchetes vêm do Google Notícias (vários
  veículos; o g1 é a reserva) e as fotos, da busca de notícias do DuckDuckGo
  (se não achar ou o site bloquear, o cartão fica só com o texto). Clique num
  cartão para ampliar e abrir a matéria. "[ TODAS AS NOTÍCIAS ]" ou o botão de
  jornal no topo mostram a lista completa por categoria. Dá para desligar em
  Configurações → Notícias. No chat, "quais as notícias de economia?" faz a IA
  resumir as manchetes citando as fontes (com a busca na web desligada).
- **Abrir sites**: "abre o YouTube", "entra no WhatsApp", "vai no g1", "abre
  github.com", "pesquisa notebook gamer no Mercado Livre". Sem IA, abre numa
  aba nova; se o navegador bloquear, a resposta traz um botão para abrir. A
  lista de sites fica em `sites.py`.
- **Tarefas**: painel na coluna esquerda, salvo em `dados/tarefas.json`. Digite no
  painel ou peça no chat/voz: "anota: comprar pão", "adiciona X na lista",
  "nova tarefa X", "marca X como feito", "terminei X", "remove X da lista",
  "o que falta fazer?", "limpa as concluídas". Clique duplo edita.

## Mapa holográfico

Pergunte "onde fica o Cristo Redentor?", "mostra Tóquio no mapa", "mapa de
Lisboa" ou "qual a distância entre Recife e Lisboa?". A esfera vira um globo
terrestre de partículas (continentes do Natural Earth, baixados uma vez e
guardados no navegador), gira até o lugar ficar de frente e marca o ponto; em
distâncias, liga os dois lugares com um arco. Um pop-up de mapa sai do globo e
faz um zoom cinematográfico até o local, com mira, coordenadas, distância da
sua cidade (`WEATHER_CITY`), hora local, clima de lá e botão para o Google
Maps. Arraste o mapa, use a roda do mouse ou os botões +/−/◎. Nomes no mapa:
afastado (continentes e países inteiros) não aparecem; ao aproximar além do
zoom 4,6 eles surgem com um fade até o brilho médio (55%) e ficam um pouco mais
nítidos bem de perto. O botão "Aa" alterna entre automático, sempre visíveis e
desligado (ajuste fino: LABELS_START, LABEL_OP_MID e LABEL_OP_NEAR). Fechar o mapa
devolve a esfera. A IA responde com uma curiosidade sobre o lugar.
Mapa: desde 2026 a CARTO exige uma chave gratuita (`CARTO_KEY` no `.env`, pedida
em carto.com/basemaps/apikey). Sem ela, a Athena usa o mapa escuro da Esri; se a
Esri falhar, passa sozinha para o OpenStreetMap escurecido. Quando a pergunta é
de mapa, as imagens da busca na web não substituem o mapa.
Fontes: endereços do OpenStreetMap (Nominatim, 1 busca por segundo), mapas da
CARTO/Esri/OSM e clima/fuso do Open-Meteo. (O código também
tem um estilo de satélite da Esri pronto: mude `mapStyle` para 'sat'.) O motor do mapa é
próprio (`HoloMap` em `index.html`), sem bibliotecas externas.

**CEP no mapa:** "qual o endereço do CEP 50030-230?" ou "mostra no mapa o CEP
...". Busca na BrasilAPI (com o ViaCEP de reserva), responde rua, bairro, cidade
e estado, e mostra o local no globo e no mapa (cartão CEP_01). Se o serviço não
trouxer coordenadas, a Athena procura o endereço no OpenStreetMap.

## Decisões holográficas

"joga um dado", "joga 3 dados", "rola um d20", "dado de 12 lados", "cara ou
coroa", "sorteia um número de 1 a 100", "escolhe entre pizza, sushi ou açaí".
O resultado é sorteado no servidor (gerador seguro `secrets`), sem IA; a esfera
entra em modo sorteio e um cartão mostra o dado rolando, a moeda girando em 3D,
os números girando ou a roleta passando pelas opções até parar. Cada modo tem
suas falas (o Evil zoa a indecisão). Arquivo: `decide.py`.

## Estação Espacial ao vivo (ISS)

"onde está a ISS?", "mostra a estação espacial", "ISS ao vivo", "quantos
astronautas tem na ISS?", "quando a ISS passa aqui?". Resolvido sem IA.

A esfera vira o globo e segue a estação: órbita (passado em linha cheia, próxima
volta tracejada), a área da Terra que enxerga a ISS, o lado da noite apagado e
a linha dia/noite. O cartão mostra sobre qual país/oceano ela está, latitude e
longitude andando ao vivo, altitude, velocidade, nº da volta, distância até a
sua cidade (WEATHER_CITY), um mapa plano com a órbita, a tripulação e as
próximas passagens sobre a sua cidade (com as visíveis a olho nu marcadas).

A posição é calculada no seu PC com o modelo SGP4 (`pip install sgp4`, já no
requirements.txt) a partir dos elementos orbitais do CelesTrak, renovados a
cada 6 h e guardados em `iss_tle.json`. Sem o sgp4, usa a API do
wheretheiss.at (sem previsão de passagens). Tripulação: corquaid.github.io
(reserva: open-notify). Arquivo: `iss.py`.

## Rastreio de satélites (Starlink)

"mostra os satélites Starlink", "constelação starlink", "o que está passando
sobre mim agora?", "que satélites estão em cima de Recife?". Resolvido sem IA.

O globo mostra 1.000 satélites Starlink (400 no modo leve) orbitando em tempo
real: uma amostra espalhada por todas as camadas e planos de órbita, porque os
~9 mil de verdade virariam uma nuvem embolada e pesariam no PC. Os que estão na
sombra da Terra ficam apagados. Os que estão bem no alto da sua cidade (acima de
25°) ganham destaque e uma linha até ela; Hubble, Tiangong e ISS aparecem em
dourado. O cartão mostra as contagens reais, a altitude média, as inclinações
das órbitas e um radar do céu da sua cidade (centro = em cima da sua cabeça,
borda = horizonte) com a lista dos mais altos, atualizando sozinho.

Os cálculos (SGP4) ficam no servidor; o navegador recebe a posição de cada
satélite agora e daqui a 60 s e anda entre as duas, pedindo dados novos a cada
30 s. Os elementos orbitais do CelesTrak ficam em `dados/sat_cache/` e só são baixados
de novo depois de 8 h. Arquivo: `satellites.py`.

## Cérebro Athena (a Athena "pensando em imagens")

Depois de cada resposta, um segundo cérebro, o **Diretor**, decide se a pergunta
fica melhor com uma animação no globo. Se fica, ele escreve um roteiro e a
Athena apresenta como um documentário: o globo cresce, a câmera voa e aproxima,
as camadas aparecem cena a cena e uma legenda narra. Ninguém programou cada
pergunta: o Diretor **compõe** a cena com as peças:

| peça | o que faz |
|---|---|
| voar | gira e aproxima a câmera (do planeta inteiro até uma cidade) |
| marcar / pulsar | marcadores com nome; ondas de evento (explosão, epicentro) |
| arco / rota | ligação no céu (voo, míssil, navegação); viagem animada com 🚢 ✈️ 🚗 🚆 🚀 seguindo pelo caminho |
| países | pinta países inteiros (com valores, mais forte = maior) |
| colunas 3D | barras saindo do globo, proporcionais aos números |
| raio | círculo de X km no chão (zona de exclusão, alcance) |
| calor | manchas de intensidade |
| contornos | desertos, cordilheiras, lagos, bacias; rios desenhados do começo ao fim |
| contador de anos | o ano grande na tela, animado durante a cena |
| ferramentas reais | terremotos do USGS, ISS e Starlink ao vivo |

O cartão ao lado traz resumo, fotos, fatos, gráfico, capítulos (nas histórias),
lugares e fontes. Controles: ⏮ ⏸ ⏭, as bolinhas pulam de cena, Esc fecha, setas e
espaço também funcionam. No chat fica o botão "▶ CENA NO GLOBO" para assistir
de novo sem gastar IA. "mostra isso no globo" usa a pergunta anterior.

**Sem inventar lugares:** a IA só diz os nomes; quem acha a posição é o atlas
interno (`atlas.py` + pasta `ferramentas/atlas/`, Natural Earth, ~10 mil lugares com nomes em
português: países, cidades, montanhas, rios, lagos, desertos, mares, monumentos)
ou o OpenStreetMap. Pontos sem nome (um naufrágio) aparecem como "≈ aproximado".
Tudo passa por validação; se o roteiro falhar, fica só a resposta em texto.

**Fatos atuais:** para "onde teve um tsunami hoje?", o Diretor pesquisa na web
antes de montar a cena.

**Configuração:** em Configurações → Cérebro Athena: Automático (ela decide),
Só quando eu pedir ("mostra no globo...") ou Desligado. Cada cena gasta uma
chamada extra de IA; perguntas de conversa ("oi", piada, código) nem chamam o
Diretor. Ordem/modelos próprios: `DIRECTOR_PROVIDERS` e `DIRECTOR_MODELS` no
`.env`. Arquivos: `director.py`, `atlas.py`.

**Narração por voz 🎙️:** a Athena lê em voz alta a legenda de cada cena, com a
voz neural **pt-BR-FranciscaNeural** do Microsoft Edge (gratuita, sem chave,
biblioteca `edge-tts`, já no `requirements.txt`). Enquanto ela fala, a
legenda é digitada no mesmo ritmo, a próxima cena espera ela terminar e o halo
do globo pulsa com a voz. As frases ficam guardadas em `dados/tts_cache/` (rever não
baixa nada). Sem `edge-tts` ou sem internet, ela usa a voz pt-BR do Windows.
Liga e desliga no botão 🔊 da apresentação, na tecla **V** ou em Configurações.
A voz é a mesma escolhida no **Provador de vozes** (veja "🎙️ Voz da Athena"), com tom, velocidade e filtro IA.

**Visual:** planeta em holograma com contorno detalhado dos continentes e
ilhas (Natural Earth 1:50m), fronteiras dos países, grandes lagos, terra
preenchida e grade de latitude/longitude; abertura em que o planeta "liga" do
centro para fora; câmera que se afasta e mergulha nas viagens longas; rotas e
rios em neon com rastro de cometa, anel em cada parada, pulso de luz nos arcos,
feixe de luz nos eventos, mira de travamento quando um lugar aparece
e etiquetas que se digitam. A parte pesada do
planeta é guardada numa imagem quando a câmera para e, com a câmera em
movimento, o preenchimento é desenhado em resolução menor (sem piscar). Arquivos dos contornos: `ferramentas/atlas/coast_hd.json` (1:50m) e, quando a câmera chega
bem perto (clima, voos), `ferramentas/atlas/coast_10m.json` (1:10m: cada enseada, estuário e
ilhota; carregado só na primeira vez que precisa).
No modo ao vivo (voos no globo gigante e clima) o planeta ganha ainda os **rios**
e as **cidades** como luzes (tamanho pela população, ★ nas capitais), com os
nomes das maiores; quanto mais perto, mais cidades aparecem. Nos voos, cada
avião tem a **sombra no chão e uma haste até a altitude real** (exagerada 7×).

**Divisas dos estados/províncias** (todos os países, Natural Earth 1:10m): de
perto aparecem como um tracejado fino, e no Brasil com as siglas (PE, PB, RN...).
O arquivo não vem no pacote: na primeira vez que o globo chega perto, a Athena
baixa (~10 MB, uma vez só), simplifica e guarda em `dados/states.json` (~1–2 MB).
Se a internet falhar, ela tenta de novo depois. Fonte alternativa: `STATES_URL`
no `.env`. Arquivo: `states.py`.

**Revisão do roteiro:** antes de aparecer, o roteiro passa por um "editor":
marcações repetidas saem, cena só com texto ganha a marcação dos lugares que a
legenda cita, a câmera voa até a ação quando ela acontece do outro lado do
planeta e o globo é limpo na troca de capítulo quando fica cheio demais.

## Terremotos no globo

"mostra os terremotos", "terremotos de hoje", "teve terremoto forte essa
semana?", "qual foi o maior terremoto do mês?", "teve terremoto no Japão?".
Resolvido sem IA, com dados do USGS (grátis, sem chave, atualizado a cada minuto).

No globo, cada terremoto é um ponto com ondas pulsando: o tamanho segue a
magnitude e a cor, a profundidade (vermelho = raso, laranja = intermediário,
roxo = profundo). Os recentes pulsam mais forte. As bordas das placas
tectônicas aparecem em laranja (modelo PB2002, Bird 2003, guardado em
`plates.json`). O cartão tem abas HOJE / SEMANA / MÊS, o maior do período
(com alerta de tsunami, quantas pessoas sentiram e o nível PAGER), contagens
por magnitude, um gráfico por hora/dia, o mais perto da sua cidade e a lista
dos mais fortes: clicando num, o globo vai até ele.

Alerta automático: com a Athena aberta, ela checa a cada 5 min e avisa no topo
da tela quando acontece um terremoto M6+ em qualquer lugar do mundo (botão
"VER NO GLOBO"). Liga/desliga no próprio cartão. Arquivo: `quakes.py`.

## Protocolos

- **Protocolo festa**: "protocolo festa", "modo festa", "solta a festa". A
  esfera dança no ritmo (124 BPM), fica colorida e troca de forma a cada 8
  batidas; o HUD inteiro vai mudando de cor e toca a "Música da festa"
  (Configurações → Protocolos; se já tiver música tocando, ela continua).
  Encerre com "acabou a festa", "encerra a festa" ou o botão no topo.
- **Descanso de tela**: depois de alguns minutos parado (padrão 5; dá para
  mudar ou desligar em Configurações → Protocolos), ou ao dizer "descanso de
  tela", a esfera vai para o centro com anéis de HUD girando, saudação,
  relógio (com glitch na virada do minuto), previsão da semana, tarefas
  pendentes, faixa de notícias passando e a música tocando (com equalizador).
  Tudo se desloca alguns pixels a cada 30 s para não marcar o monitor. Mexer o
  mouse ou apertar uma tecla volta. Não entra enquanto ela ouve ou responde.

## Corrente de provedores

A Athena pode usar vários provedores gratuitos em sequência. Coloque no
`.env` a chave de cada um (`GROQ_API_KEY`, `GEMINI_API_KEY`,
`OPENROUTER_API_KEY`). Ela tenta o primeiro e, se ele estiver sem cota, fora
do ar ou recusar a chave, passa sozinha para o próximo, deixando o que falhou
em pausa por um tempo. Mensagens com imagem anexada vão só para provedores
que enxergam imagens (Gemini e OpenRouter). O painel de Atividade mostra quem
respondeu e quem foi pulado. Ordem e modelos podem ser trocados no `.env`
(`LLM_PROVIDERS`, `GROQ_MODELS`, etc.). O formato antigo (`LLM_API_BASE`...)
continua funcionando, como um provedor chamado "principal".

## Música

Peça do jeito que quiser: "toca Numb do Linkin Park", "quero ouvir Anitta",
"coloca uma música do Matuê", "pode tocar Evidências?", "dá play em Blinding
Lights", "tô a fim de ouvir Queen", "bota pra tocar Racionais"... A resposta é
sorteada entre várias frases de cada modo (edite a lista `LINES` em `music.py`). Esses pedidos não passam pela IA (não gastam cota). O player abre
como pop-up; arraste-o pela barra de cima para a coluna da esquerda (vira um
painel) ou para a barra do topo (vira uma barrinha). A música não reinicia ao
trocar de formato. Com o player aberto, "pausa", "continua" e "para a música"
controlam a reprodução. Se um vídeo não puder tocar fora do YouTube, ela tenta
outra versão sozinha, e o botão "trocar" pula para a próxima versão.

Spotify (opcional): com `SPOTIFY_CLIENT_ID` e `SPOTIFY_CLIENT_SECRET` no
`.env` (app criado em developer.spotify.com; desde 2026 o dono precisa ter
Premium), ela pergunta "YouTube ou Spotify?". Em Configurações → Música dá para
escolher a fonte padrão (Perguntar / YouTube / Spotify); "toca X no YouTube" ou
"no Spotify" sempre vale. Encaixado na coluna da esquerda, o player do Spotify
usa a versão compacta. O player do Spotify toca a música
inteira só se você estiver logado no Spotify no navegador; sem login, toca uma
prévia de 30 segundos.

### Fila, playlists e ⏮ ⏭

Quando uma música acaba, o player **não fecha mais**: toca a próxima da fila.

- **Botões**: 🔀 aleatório · ⏮ voltar · ▶ · ⏭ próxima · 🔁 repetir (tudo → só
  esta → desligado). O ⏮ volta para o começo da música se ela já passou de 3 s
  (como no Spotify); no começo, vai para a anterior. Na barrinha do topo também
  tem ⏮ e ⏭.
- **Fila** (botão com o número de músicas a seguir): lista com capa, clique para
  tocar, arraste para mudar a ordem, ✕ para tirar. A linha "A SEGUIR" mostra a
  próxima. 🗑 limpa as próximas.
- **Playlists**: "toca a playlist rock anos 2000 no spotify", "toca minha
  playlist de treino", ou **cole o link** de uma playlist/álbum do Spotify ou de
  uma playlist do YouTube. No YouTube, pedir pelo nome monta uma fila com as
  melhores músicas da busca.
- **Pela conversa**: "próxima", "pula essa", "volta a música", "aleatório",
  "adiciona Numb na fila".
- **Modo rádio** (📻 na fila, ligado por padrão): quando a fila acaba, a Athena
  busca músicas parecidas (do mesmo artista/estilo) e continua tocando. Desligado,
  o player fecha no fim da fila, como antes.
- O botão ⟳ "trocar de versão" continua: troca o vídeo/gravação da mesma música.

Playlists oficiais do Spotify (as feitas pelo próprio Spotify, tipo "Top Brasil")
não liberam a lista de músicas para apps novos. Nesse caso a Athena abre a
playlist **dentro do player do Spotify** (maior, com a lista dele): você troca de
música por lá. As playlists que você mesmo criou (públicas) entram na fila normal.

## 🫀 Corpo humano (holograma)

Diga "mostra o corpo humano", "abre a anatomia" ou "quero ver o holograma do
corpo". A esfera se carrega, desliza até o centro e se derrama, de cima para
baixo, num corpo humano 3D feito de partículas, de pé numa base holográfica.

- **Visual:** a borda do corpo brilha e o miolo é transparente, como um
  holograma de filme. O peito sobe e desce com a respiração, e o coração pulsa
  em vermelho por dentro, a 70 bpm.
- **Mouse:** arraste para girar e use a roda para aproximar no ponto do mouse.
  O duplo clique centraliza.
- **Regiões:** ao passar o mouse, a região sob ele (cabeça, tórax, braço
  esquerdo, joelho direito...) acende com uma etiqueta e uma curiosidade. O lado
  esquerdo do paciente aparece à direita da tela, como em exames.
- **Cartão:** mostra o eletrocardiograma ao vivo, os números do corpo e os
  botões ⟲ Girar 360° e ◎ Centralizar.
- **Fechar:** use Esc, o × do cartão ou diga "fecha o corpo". As partículas
  sobem em espiral e viram a esfera de novo.
- **Leveza:** o corpo é calculado em segundo plano (Web Worker) logo depois que
  a tela carrega, por isso abre na hora. São 6.800 pontos no modo normal e
  4.600 no modo leve, que também desliga o brilho difuso.

### Camadas: pele → músculos → esqueleto → órgãos

Os botões 1 a 4 do cartão (ou as teclas 1–4) trocam a camada. A troca é um
**mergulho**: a câmera entra no corpo, as partículas passam por ela e caem na
camada nova. Ela vai **direto** para a camada escolhida (de músculos para
órgãos não passa pelo esqueleto). O botão **▼ MERGULHAR** passa por todas, uma
por vez.

- **Músculos (estilo atlas de anatomia):** a camada cobre o corpo inteiro, como
  nos livros de anatomia.
  - **Divisões:** cada músculo tem o miolo claro e a divisa escura, como um
    sulco. Assim dá para separar um músculo do outro: peitoral, deltoide,
    oblíquos, os gomos do abdome, quadríceps, panturrilha etc.
  - **Fibras riscadas:** cada ponto vira um traço curto na direção das fibras.
    No peitoral as fibras convergem para o braço, no deltoide para o meio do
    braço, no reto abdominal são verticais e no oblíquo vão na diagonal.
  - **Tendões brancos:** linha alba, as faixas entre os gomos do tanquinho,
    o meio do peito e o alto da cabeça (gálea). Também os punhos, os dedos,
    os joelhos, a canela, os tornozelos e o dorso dos pés. No lado da coxa
    fica o trato iliotibial; nas costas, o "losango" da fáscia toracolombar e
    o centro do trapézio.
  - **Nomes:** são cerca de 90 regiões, de frente e de costas, e todas mostram
    o nome no mouse:
    - braço e antebraço: bíceps, tríceps, braquial, braquiorradial, flexores e
      extensores do antebraço;
    - tronco: serrátil, grande dorsal, infraespinal, eretor da espinha;
    - quadril e coxa: glúteo médio, sartório, adutores, bíceps femoral,
      semitendinoso;
    - perna: gastrocnêmio, sóleo, tibial anterior e fibulares;
    - cabeça: masseter e temporal.
  - **Camada fina:** depois que as partículas pousam, entra uma segunda camada
    com 2,4× mais pontos (só para desenhar). É ela que deixa as fibras
    contínuas. No modo leve ela tem 1,5×.
- **Esqueleto:** crânio, mandíbula, 24 vértebras, 12 pares de costelas,
  esterno, pelve, os ossos dos braços e das pernas, as mãos e os pés.
- **Órgãos:** cérebro, olhos, tireoide, traqueia, pulmões, coração, fígado,
  vesícula, estômago, baço, pâncreas, rins, intestinos e bexiga, além das
  artérias e veias principais.
  - O **coração bate**, os **pulmões enchem** e o **sangue corre**: vermelho
    nas artérias e azul nas veias.
- **Pele fantasma:** nas camadas de dentro, o contorno da pele continua como um
  fantasma, para dar a referência do corpo.
- **Nomes e dados:** ao chegar numa camada, os nomes principais aparecem por
  alguns segundos. Passar o mouse mostra o nome e uma curiosidade de cada
  músculo, osso ou órgão. O cartão também mostra os números de cada camada.
- **◐ Raio-X:** deixa ver mais o que está atrás.
- **Pelo chat:** "mostra os músculos", "mostra o esqueleto", "quero ver os
  órgãos", "mostra o corpo por dentro", "volta para a pele" e "mergulha no
  corpo". O Gerente também entende pedidos como "quero ver o esqueleto humano
  em 3d".

As 4 camadas são montadas juntas, em segundo plano, logo depois que a tela
carrega.

### 🔎 Zoom de perto

- **Como abrir:** clique em qualquer parte (um órgão, osso ou músculo) ou
  pergunte no chat: "onde fica o fígado?", "mostra o coração", "zoom no fêmur",
  "onde ficam os rins".
  - Músculos também: "onde fica o abdominal", "mostra a panturrilha",
    "onde fica o tendão de Aquiles", "zoom no antebraço", "onde ficam os
    oblíquos", "onde fica a linha alba", "posteriores da coxa", "lombar",
    "masseter", "trato iliotibial" e outros. O zoom num músculo remonta só a
    pele em cima dele, com milhares de fibras. Se o corpo estiver fechado, a esfera vira o corpo e já
  vai até a camada certa.
- **O que acontece:** a câmera voa até a parte, o resto do corpo apaga e o
  cartão sai de lado. A parte é remontada com milhares de pontos só para ela,
  então fica nítida de pertinho. O coração continua batendo.
- **A ficha:** aparece à esquerda, com o que a parte faz.
- **No chat:** a resposta explica onde a parte fica no corpo.
- **Ângulo da câmera:** a câmera escolhe o melhor ângulo. Rins, glúteos e
  coluna aparecem por trás, e o cérebro de lado.
- **Para sair:** use Esc, clique fora, use o duplo clique ou clique de novo na
  mesma parte.
- **Mais perto:** a roda do mouse chega até 16× no zoom.

Depois disso vem o modo sintomas, logo abaixo.

### 🩺 Modo sintomas (fase 3)

Diga onde dói: "tô com dor do lado direito da barriga", "minha cabeça tá doendo",
"torci o tornozelo esquerdo", "dor nas costas do lado direito", "azia", "dor de
garganta"... A Athena faz duas etapas:

1. **Onde dói (por fora):** a câmera vai até o lugar e gira para deixá-lo de
   frente. A dor aparece na pele: o centro lateja e ondas vermelhas saem dele,
   com uma mira e o nome do lugar.
2. **Por dentro:** ela mergulha direto até o que fica embaixo
   (órgãos, músculos ou ossos) e dá o zoom. As ondas continuam por dentro.

Ao lado abre uma **ficha** com:
- **O que fica aí:** cada parte é um botão que dá zoom nela.
- **Pode ser:** as causas mais comuns.
- **O que costuma ajudar.**
- **⚠ Procure atendimento se:** os sinais de alerta, com o **SAMU 192**.

Sinais de emergência na própria frase fazem a ficha abrir com um aviso vermelho
na frente: "ligue 192 agora". Por exemplo:
- dor no peito com falta de ar, suor frio ou dor no braço;
- "a pior dor de cabeça da vida";
- rosto torto ou fala enrolada (sinais de AVC);
- panturrilha doendo com falta de ar.

**Lugares:**
- **Barriga:** lado direito (em cima, embaixo ou inteiro), lado esquerdo (em
  cima, embaixo ou inteiro), boca do estômago, umbigo, pé da barriga e
  barriga em geral.
- **Tronco e cabeça:** peito, garganta, cabeça, pescoço, meio das costas,
  lombar e rins.
- **Braços e pernas:** ombro, braço/cotovelo, punho/mão, coxa, joelho,
  tornozelo/pé, panturrilha e virilha. Quando o senhor diz o lado
  (direito/esquerdo), ela mostra só aquele lado.

O sintoma é verificado antes de qualquer outra ferramenta, para "dor no peito" nunca
cair em outro lugar. O pedido de música ("toca ...") não conta como sintoma.
Esc, clique fora ou VOLTAR saem do modo sintomas.

Tudo é local (`sintomas.py`), sem IA. É informação geral: **não é diagnóstico e
não substitui um médico.**

## 🗺️ GPS no globo gigante

Peça uma rota do jeito que falaria: "como chego no Shopping Recife?", "qual o
caminho de carro para Caruaru?", "rota de moto para Olinda", "me leva até o
Marco Zero", "quanto tempo de bike até a UFPE?" ou "como ir de Olinda para Boa
Viagem a pé".

**O que acontece na tela:**

1. **Globo.** O globo gigante abre e a rota nasce nele em neon, com a mira
   travando entre a partida (verde) e a chegada (vermelho).
2. **Mergulho.** A câmera desce do país para a cidade. Quando chega perto, o
   globo vira as ruas e a rota continua desenhada no mapa.
3. **Mapa 3D.** O mapa é inclinado no estilo Waze/Google Maps. Tem a rota com
   contorno e brilho, até 2 alternativas (clique numa para trocar), faróis de
   luz na partida e na chegada, e a bússola.
   - **Visual do mapa:** o botão redondo no canto de baixo (◐) troca entre dois
     visuais. A escolha fica salva.
     - **ESCURO** (padrão): cinza sóbrio, como o Google Maps à noite, com as
       alternativas em cinza.
     - **HOLOGRAMA**: o mapa pintado na cor do tema, com as alternativas
       coloridas e tracejadas.
   - **Calibragem automática:** no visual escuro, a Athena mede o cinza dos
     primeiros quadradinhos do servidor de mapas e ajusta brilho e contraste
     sozinha, deixando o chão quase preto e as ruas legíveis.
   - Arrastar move o mapa.
   - Botão direito, ou Shift + arrastar, gira e inclina.
   - A roda do mouse dá zoom onde está o cursor.
   - Duplo clique volta a mostrar a rota inteira.
4. **Cartão.** Mostra a partida e a chegada (⇅ inverte), carro/moto/a pé/bike,
   tempo, km, horário de chegada e a via principal. Também tem as alternativas,
   o passo a passo (clique num passo e a câmera voa até a manobra) e o
   **QR code**: aponte o celular e a rota abre no Google Maps (há botões para o
   Google Maps e o Waze também).
5. **▶ PERCORRER.** Uma prévia da viagem em primeira pessoa, com a câmera atrás
   da seta e o banner de manobra ("Em 1,7 km · Vire à esquerda…"). Tem pausa,
   velocidade 1×/2×/4× e parar. Com a voz ligada, ela fala as manobras. Em
   rotas longas a câmera sobe mais.
   - **Esc** para a prévia; outro **Esc** fecha o GPS.

**Limites:**
- Não é navegação ao vivo: não segue o seu GPS real e não tem trânsito em tempo
  real. A Athena avisa "(tempo sem trânsito ao vivo)".
- Para dirigir de verdade, use o QR code.

**De onde vêm os dados** (todos gratuitos, sem chave):
- **Rotas:** Valhalla do OpenStreetMap (instruções em português e rotas
  alternativas). Se ele cair, a Athena usa o OSRM e escreve as instruções em
  português sozinha.
- **Endereços:** Nominatim (OpenStreetMap). A busca dá preferência ao que fica
  perto de você.
- **Mapa:** CARTO escuro (com `CARTO_KEY`); sem a chave, Esri Dark Gray; por
  último, OSM.
- **QR code:** feito pela própria Athena (`qrcode_svg.py`), sem biblioteca.

### 📍 Sua localização (Configurações → GPS)

A rota sai de onde você está. Em Configurações → **GPS**, digite o seu endereço
e clique em **Salvar**, ou use "◎ Usar a localização do navegador". Fica
guardado só neste navegador, e "apagar a localização" tira. Sem localização, a
rota sai do centro da sua cidade (`WEATHER_CITY`) e a Athena avisa.

**Desempenho (PC de 4 GB):**
- Enquanto o mapa está na tela, o globo para de desenhar.
- O mapa tem teto de pixels (~7 Mpx) e usa um zoom a menos no fundo inclinado.
- Pinta no máximo 6 quadradinhos por quadro e guarda até ~300 na memória.

**Arquivos:** `gps.py` (entende o pedido, busca endereços e calcula a rota),
`qrcode_svg.py`, rotas `/api/gps/*` em `web_ui.py`, e a classe `GpsMap` em
`web/js/` (por assunto).

## 🐷 Holograma de qualquer coisa

Peça do seu jeito: "holograma de um porco", "faz um holograma de uma vaca",
"me mostra uma guitarra em 3D", "modelo 3D da Torre Eiffel". A esfera vira o
objeto em pontinhos de luz, no mesmo palco do corpo humano.

**De onde vem o modelo 3D** (nessa ordem):
1. **Sketchfab:** milhões de modelos, mas só com `SKETCHFAB_TOKEN` no `.env`.
   A conta é gratuita: sketchfab.com → Settings → Password & API → API token.
2. **Objaverse-LVIS:** cerca de 46 mil modelos em 1.100 categorias (animais,
   veículos, móveis, comida, instrumentos…), sem chave.
   - Na primeira vez, a Athena baixa o catálogo (~20 MB) e guarda em
     `dados/holo_cache/`. Depois disso, é na hora.
3. **A IA esculpe:** quando não existe modelo pronto (um dragão, por exemplo),
   a IA monta o objeto com formas simples, "de massinha", com as partes e as
   cores reais.

Antes de usar um modelo, a Athena confere se ele tem a ver com o pedido. No
Sketchfab, o nome ou as tags precisam bater com o que foi pedido, e os mais
parecidos vêm primeiro. No Objaverse, se a categoria encontrada não for
exatamente a pedida, a IA confirma se serve. Se nada servir, a IA esculpe, em
vez de mostrar outra coisa (antes, "torre Eiffel" podia virar um telefone).

A Athena traduz o pedido para o inglês (os catálogos são em inglês), baixa o
`.glb`, lê a malha com um leitor próprio (sem bibliotecas) e espalha 12 mil
pontos pela superfície, com a cor de verdade, tirada da textura. Em seguida
busca na Wikipédia o que é aquilo.

**Na tela:**
- **Chegada:** a esfera se derrama no objeto, os nomes das partes maiores
  aparecem por alguns segundos e a base holográfica acompanha o tamanho dele.
- **Interação:** arraste para girar e use a roda do mouse para aproximar. Passe
  o mouse numa parte para ver o nome; clique para ver de pertinho. A parte é
  remontada com 9 mil pontos, só ela, para ficar nítida.
- **Cartão:** traz a explicação da Wikipédia, os pontos, os triângulos, as
  partes e a proporção.
  - **◈ SÓ HOLOGRAMA / 🎨 CORES REAIS:** a escolha fica salva.
  - **↻ OUTRO MODELO:** passa pelos modelos encontrados; o último da lista é a
    versão esculpida pela IA. Também dá para pedir "mostra outro modelo".
  - **⟲ GIRAR 360°**, **◎ CENTRALIZAR**, **◐ RAIO-X**.
- **Troca de objeto:** pedir outra coisa com um holograma aberto faz as
  partículas voarem de um objeto para o outro.
- **Esc** ou o **✕** fecham. Ao fechar, os modelos baixados naquela visita
  são apagados do disco: malha, texturas, camadas e anatomia. O registro de
  atividade mostra quanto espaço foi liberado. Abrir o mesmo objeto de novo
  baixa tudo outra vez. O catálogo do Objaverse (~20 MB) continua guardado,
  para a busca seguir rápida.

Os modelos do Objaverse e do Sketchfab têm licenças Creative Commons. O cartão
mostra a licença e o link do original.

### Camadas (teclas 1 a 5)

No cartão, a linha **CAMADAS** troca o modo de ver o objeto. As partículas
mergulham de uma camada para a outra, como no corpo humano.
- **◉ Superfície (1):** os pontos com as cores reais.
- **⌗ Estrutura (2):** o objeto vira uma gaiola de linhas de luz, com fatias
  na horizontal e na vertical. As linhas são calculadas cortando a malha 3D de
  verdade, com a cor do lugar.
- **◧ Corte (3):** um plano atravessa o objeto pelo lado mais fino e mostra o
  perfil por dentro. A borda tem a cor real e o miolo, cor de material cortado.
  A parte da frente vira um fantasma.
  - Mova o corte pela barra **POSIÇÃO DO CORTE** ou com as setas ← →.
- **✷ Explodir (4):** as partes se separam, como num manual de montagem, cada
  uma com o nome. Clicar numa delas aproxima. Modelos que vêm numa peça só não
  explodem, e o botão fica apagado.

Também funciona falando ou escrevendo, com um holograma aberto: "mostra a
estrutura", "corta ao meio", "mostra por dentro", "explode o violão", "junta
de novo".

**Por baixo:**
- A estrutura e os cortes são calculados uma vez e guardados em `dados/holo_cache/`.
  São 17 posições de corte, ou 11 nos objetos esculpidos pela IA.
- A explosão é calculada na hora, no navegador.

### 🫀 Por dentro: esqueleto e órgãos (tecla 5)

Nos bichos (e nos personagens, como o dragão), aparece um quinto botão:
**🫀 POR DENTRO · ESQUELETO E ÓRGÃOS**. A pele vira um fantasma e, dentro
dela, surgem o esqueleto e os órgãos, no lugar certo do corpo daquele modelo.
- **Esqueleto:** é montado pela forma do próprio modelo. A Athena acha a
  barriga, as patas, o tronco, a cabeça e o rabo e, a partir disso, monta a
  coluna, as costelas, a bacia, o crânio, os ossos das patas e as vértebras do
  rabo.
- **Órgãos:** a IA diz quais órgãos aquele animal tem, onde ficam e de que cor
  são. A vaca, por exemplo, tem os 4 estômagos e a ave tem moela. Cada órgão
  tem uma forma: o intestino é um tubo enrolado, o coração é uma gota e o
  cérebro tem dois lados.
  - O coração bate no ritmo do animal e os pulmões enchem.
  - Sem IA, entra um modelo de mamífero, e o cartão avisa.
- **Cartão:** mostra o resumo, os batimentos por minuto e os chips de
  **ESQUELETO** e **ÓRGÃOS**. Clicar num chip aproxima e mostra uma curiosidade
  daquela parte. De pertinho, a parte é refeita com milhares de pontos, para
  dar para ver o tubo do intestino e as costelas uma a uma.
- **⇄ CABEÇA DO OUTRO LADO:** se a Athena errar o lado da cabeça, este botão
  vira o esqueleto e os órgãos.
- **Falando:** "mostra por dentro", "anatomia", "mostra os órgãos", "mostra o
  esqueleto", "raio-x". Num objeto (um violão, um carro), "mostra por dentro"
  abre o corte.

A anatomia é calculada uma vez por modelo e guardada em `dados/holo_cache/`.

## 🧭 Gerente: pedidos escritos de qualquer jeito

Os comandos locais (música, voos, clima, ISS, terremotos, satélites, GPS, holograma) reconhecem
frases conhecidas. Quando a frase foge do padrão, o Gerente (`gerente.py`)
decide em 3 camadas:

1. **Palavras-chave com pontos**, que funcionam até com a IA fora do ar. Um
   verbo de ação, uma palavra do assunto e um lugar ou nome somam pontos. Com
   pontuação alta, ele age direto. Exemplos: "tô curioso pra saber que avião tá
   em cima de Manaus", "coloca aí aquela do Linkin Park", "será que preciso de
   guarda-chuva amanhã em São Paulo?", "pula essa aí" (com o player aberto),
   "bora chegar no Marco Zero de bike".
2. **Zona cinza ou frase com jeito de conversa**: o Gerente não age nem gasta uma chamada só para decidir.
   A mensagem vai para a IA principal, que tem as ferramentas e o contexto: ela age, conversa ou pergunta
   (veja "🛠 Agente"). "Como os aviões voam?" e "o avião do Tony Stark era incrível" viram conversa normal.

O Gerente também barra alarmes falsos dos comandos exatos. Por exemplo, "qual a
temperatura ideal da água do café?" não abre o clima. Quando ele age, a resposta
mostra a etiqueta 🧭 GERENTE.

### 🗺️ Mapa novo do GPS: vetorial, offline e em 3D

O GPS ganhou um segundo motor de mapa. O clássico (imagens pela internet)
continua existindo e é a reserva automática. O novo é melhor em quatro pontos:

- **Abre na hora.** Pernambuco inteiro (com Fernando de Noronha) fica guardado
  no PC, com todas as ruas. Dentro do estado o GPS funciona até sem internet.
- **Nítido em qualquer zoom.** O mapa é desenhado em vetores (linhas), não em
  fotos. Não aparecem mais os quadradinhos borrados nem o "carregando".
- **Prédios em 3D.** De perto, os prédios sobem do chão, e a câmera inclina
  como no Waze.
- **Leve.** O arquivo fica no disco e a Athena lê só o pedaço da tela. O
  desenho é feito pela placa de vídeo e só acontece quando algo muda. Com o
  GPS fechado, o mapa solta toda a memória.

### Como ligar (uma vez só)

1. Abra as **Configurações** (engrenagem) e ache **Mapa do GPS**.
2. Clique em **📥 BAIXAR MAPA OFFLINE**. A Athena mede o tamanho e mostra
   quanto vai ocupar e quanto espaço livre há no disco.
3. Confirme em **BAIXAR**. A barra mostra o progresso.

Pronto: a próxima rota já usa o mapa novo. O botão vira **🔄 ATUALIZAR MAPA**,
para baixar uma versão mais recente quando quiser (de poucos em poucos meses
já está ótimo).

O que é baixado:

| O quê | Para quê |
|---|---|
| Motor do mapa (MapLibre GL JS, ~1 MB) | desenhar o mapa pela placa de vídeo |
| Mundo em pouco detalhe (zoom 0 a 6) | o começo de qualquer viagem |
| Pernambuco com todas as ruas (zoom 7 a 15) | o GPS do dia a dia |
| Fernando de Noronha | idem, sem baixar o oceano no meio |

Tudo fica na pasta `dados/mapas/`. Os dados são do
OpenStreetMap, no formato do Protomaps (PMTiles), tirados do mapa do planeta
que o Protomaps publica todo dia. A Athena baixa só os pedaços da região.

### De onde vem cada pedaço do mapa

1. do arquivo da região, no PC;
2. do cache em disco (rotas de fora que já foram vistas);
3. da internet, e aí fica guardado no cache (até `MAPA_CACHE_MB`, 500 MB).

Em rotas **fora de Pernambuco**, a Athena prepara o caminho antes: enquanto o
globo gira até a cidade, ela baixa de uma vez os pedaços do percurso. Se o
Senhor clicar em PERCORRER antes de terminar, aparece "PREPARANDO O CAMINHO"
por alguns segundos e o carro sai em seguida.

### Na tela do GPS

- **◐ / ◈** troca entre o mapa escuro e o holograma (como antes).
- **◇ LEVE / ◆ COMPLETO** troca a qualidade:
  - **Leve** (padrão): prédios 3D só de perto, sem relevo. Feito para o PC
    de 4 GB.
  - **Completo**: prédios 3D desde mais longe, relevo (morros) e nomes de
    lugares. O relevo vem pela internet e pesa mais. Fica para o próximo PC.
- Arrastar, roda do mouse, Shift+arrastar para girar e inclinar: igual.
- A rota, as alternativas, os faróis de partida e chegada, as manobras, o
  percurso e o cartão continuam os mesmos.

### Se algo der errado

O mapa novo nunca derruba o GPS. Se o motor não carregar, se a placa de vídeo
não tiver WebGL, se o mapa demorar a abrir ou se não chegar nenhum pedaço, a
Athena avisa no registro de atividade e **volta sozinha para o mapa clássico**,
no mesmo lugar e com a mesma rota. Se só um detalhe do desenho falhar (uma
camada), o mapa abre sem ele e o registro diz qual foi.

Nas Configurações dá para escolher o **motor** (Novo ou Clássico) à mão.

### Teste lado a lado

Abra **http://localhost:8080/mapa-teste** (ou o link nas Configurações). A
página mostra o mapa novo e a técnica do mapa clássico com a mesma câmera, voa
um percurso Recife → Olinda e mede os dois. O painel da direita lista o estado
de cada peça e tem o botão **COPIAR DIAGNÓSTICO**: se algo sair estranho, é só
colar esse texto para descobrir a causa.

### Limites, para não ter surpresa

- Os prédios são blocos com a forma real, sem as fotos das fachadas.
- Onde o OpenStreetMap não tem a altura do prédio, a Athena estima (casas e
  sobrados, de 5 a 12 m).
- Fora de Pernambuco e sem internet, o mapa aparece só em pouco detalhe.
- O arquivo não se atualiza sozinho: use o **🔄 ATUALIZAR MAPA**.

### Opções no `.env` (todas opcionais)

| Variável | Para quê |
|---|---|
| `MAPA_CACHE_MB` | tamanho máximo do cache de rotas de fora (padrão 500) |
| `MAPLIBRE_VERSAO` | versões do motor a tentar, em ordem |
| `MAPA_BUILD_URL` | endereço de um arquivo PMTiles do planeta, se quiser fixar um |
| `ATHENA_MAPAS_DIR` | outra pasta para guardar os mapas |

## 💬 Cartões de pergunta

Tudo que a Athena pergunta usa o mesmo cartão: um cabeçalho com o assunto, o
ícone, a pergunta e botões em forma de pílula. Cada assunto tem a sua cor.
- 🧭 **Gerente:** "Abrir os voos ao vivo em Manaus?" → Sim / Não, só estou
  conversando.
- 🎵 **Música:** YouTube ou Spotify, com "lembrar a escolha" (vale também em
  Configurações). Sem o Spotify configurado, o botão dele aparece apagado.
- ✈️ **Voos:** globo gigante ou mapa + globo. Depois de escolher, o cartão
  continua servindo para trocar de visão.
- 🩺 **Sintomas:** "tô com dor" mostra os lugares mais comuns (cabeça,
  garganta, peito, barriga, costas, ombro, joelho) a um clique.
- ⛈️ 🌋 **Alertas de chuva e terremoto:** flutuam no topo com "✓ Ver no globo" e
  "✕ Agora não", e uma barrinha embaixo mostra o tempo até sumirem.

Para criar uma pergunta nova no código, use `askCard({...})` em
`web/js/` (por assunto).

Para desligar, use Configurações → Gerente, ou `GERENTE=off` no `.env`.
Opcionais no `.env`:
- `GERENTE_PROVIDERS=groq,gemini,openrouter`: a ordem dos provedores; o Groq é o
  mais rápido.
- `GERENTE_MODELS=groq:llama-3.1-8b-instant`: um modelo pequeno basta.
- `GERENTE_TIMEOUT=6`: quantos segundos esperar pela IA.

## Animações de "pensando"

- **Respostas em tempo real**: o texto aparece enquanto o modelo escreve
  (rota `/chat/stream`, Server-Sent Events), com um cursor no fim.
- **Etapas na conversa**: uma caixa estilo terminal mostra o que a Athena está
  fazendo (lendo links, pesquisando, qual provedor respondeu). Quando a
  resposta começa, ela recolhe num resumo clicável ("✓ 4 etapas · 1,2s").
- **Esfera**: enquanto pensa, alterna entre anéis de Saturno, implosão/explosão,
  ondas, cubo, vórtice e toro, com transições suaves; explode quando a
  resposta começa e volta a ser esfera. Cada modo tem seu ritmo (Evil é o mais
  rápido). A esfera é desenhada numa camada com 240 px de raio útil; a forma
  que vai mais longe (os anéis) chega a ~197 px, então nada é cortado.

### Biblioteca de animações: a base refinada (fase 1)

Vale para tudo o que a esfera faz (pensar, explodir, virar globo, festa):

- **Movimento com mola.** Cada ponto vai para a forma nova preso a uma mola:
  sai devagar, ganha velocidade e freia ao chegar. Antes ele já saía na
  velocidade máxima. Voltar à esfera tem um leve "elástico".
- **Troca em onda.** A transformação passa pela esfera como uma onda, vinda de
  um lado sorteado, em vez de todos os pontos mudarem ao mesmo tempo.
- **Formas mais nítidas.** Depois que a forma assenta, a mola aperta: os anéis
  e as ondas ficam definidos, sem o "atraso" de antes.
- **Rastro de velocidade.** Quem está se transformando rápido deixa um risco
  curto. O giro normal não deixa rastro.
- **Vida parada.** A esfera respira bem de leve, os pontos cintilam e os da
  frente ganham um halo suave. No globo isso desliga, para o mapa ficar limpo.
- **Globo com inércia.** Mirar um lugar e soltar o globo agora acelera e freia
  suave. A ida da esfera para o centro (Cérebro Athena) também.
- **Sem piscar.** Quando a quantidade de pontos muda (a esfera vira o globo
  grande), os pontos novos nascem de onde os antigos estavam.
- **Desenho em lotes.** Os pontos são pintados em 14 grupos de brilho, em vez de
  um por um (de ~760 pinturas por quadro para ~15), e nada é criado na memória
  a cada quadro. Na festa, as cores vêm de uma tabela pronta.

### Acabamento de cada animação (fase 2)

**Formas da esfera**

- **Anéis de Saturno:** cada anel tem três faixas com uma falha entre elas, quem
  orbita mais perto gira mais rápido, os anéis balançam de leve e o núcleo
  ficou achatado e respira.
- **Implosão/explosão:** encolhe devagar, estoura de uma vez e assenta. A onda
  corre de um polo ao outro.
- **Ondas:** duas ondulações que se cruzam e uma crista maior dando a volta.
- **Cubo:** respira entre arredondado e de quinas vivas.
- **Vórtice:** virou um redemoinho em forma de ampulheta. Cada altura gira numa
  velocidade, e os pontos preenchem o funil (antes era a esfera torcida).
- **Toro:** os pontos correm em volta do tubo e ao longo do anel, o tubo
  respira e o anel balança.
- **Explosão da resposta:** uma casca de choque e faíscas que vão mais longe.

**Cenas do Cérebro Athena**

- **Saída suave:** quando uma cena limpa o globo (ou você volta uma cena), o
  que estava desenhado apaga em meio segundo. Antes sumia de uma vez.
- **Entrada suave:** tudo o que nasce aparece com aceleração e freada (curva
  cúbica), e não mais em linha reta.
- **Pontos marcados:** nascem pequenos, passam um pouco do tamanho e assentam,
  cada um na sua vez.
- **Colunas 3D:** sobem, passam um pouco da altura e assentam.

### Fluidez: as animações acompanham o monitor

- **Taxa do monitor.** A Athena mede o monitor ao abrir e as animações rodam
  na taxa dele: 60, 75, 120 ou 144 quadros por segundo. Antes o teto era 60,
  mesmo num monitor de 144 Hz.
- **Ritmo sempre igual.** Ela desenha um quadro a cada 1, 2 ou 3 do monitor,
  nunca num número quebrado. É isso que evita o "soluço".
- **Proteção automática.** Se o PC ficar ocupado e não der conta, ela desce um
  degrau sozinha (por exemplo, de 144 para 72) e volta quando folgar. O
  registro de atividade avisa.
- **Borrão de movimento.** Quem se move rápido deixa um risco curto no sentido
  do movimento. É o que dá a sensação de taxa alta mesmo num monitor de 60 Hz.
- **Onde ajustar:** Configurações → Desempenho → **Fluidez das animações**
  (Automática ou No máximo 60). O **Modo leve** continua valendo: 30 quadros.

Um monitor de 60 Hz mostra no máximo 60 quadros por segundo: isso é do
aparelho, e nenhum programa passa disso. Nele, o ganho vem do ritmo igual e
do borrão de movimento.

### Pontos acesos (todas as formas)

Cada forma agora diz onde ela "acende", e esses pontos ganham miolo branco e
um halo maior: as quinas e arestas do cubo (que também tomba devagar), as
cristas das ondas, a cintura do vórtice e um fio de luz subindo em espiral,
um clarão dando a volta no toro, contas de luz correndo pelos anéis, o
estouro da implosão e as faíscas da explosão.

## Animações do globo (Cérebro Athena) 🌍

Tudo o que a Athena desenha em cima do planeta quando explica algo. As dez que já existiam foram refeitas e entraram oito novas.
A IA escolhe sozinha qual usar conforme o assunto; não precisa configurar nada.

**Refeitas**

| Animação | O que mudou |
|---|---|
| Marcador | virou um alfinete de luz (base no chão, haste e ponto flutuando), com a mira travando e ondas deitadas no chão |
| Evento (pulse) | clarão do impacto, ondas que correm pelo chão acompanhando a curva do planeta, feixe com faíscas subindo |
| Arco | sobe com cauda de cometa, deixa sombra no chão, anel na saída e na chegada; o míssil explode ao chegar |
| Viagem (rota) | marolas por onde o veículo passa, losango em cada parada e hodômetro com os km percorridos |
| Países | cada país entra "escaneado" por uma faixa de luz, o valor sobe contando e uma luz corre pela divisa |
| Região / rio | área escaneada com contorno andando; no rio a água fica correndo depois de desenhado |
| Colunas | sobem com impulso, valor contando, anel na base, faísca subindo e clarão no topo |
| Calor | manchas deitadas no chão (achatam na borda do globo), com curvas de nível |
| Raio | abre com impulso, ondas do centro à borda, marcas de régua e os km contando |

**Novas**

| Animação | Para quê |
|---|---|
| Onda de choque (`shock`) | explosão, erupção, tsunami: frentes de onda em km reais varrendo o chão |
| Conexões (`links`) | rede saindo de um centro, com dados trafegando pelos fios |
| Contador (`count`) | número grande subindo em cima do lugar, com medidor no chão |
| Holofote (`spotlight`) | o resto do planeta escurece, o país acende, é escaneado e a câmera enquadra sozinha |
| Fluxos (`flow`) | correntes de partículas entre lugares; quanto maior o valor, mais cheia a corrente |
| Espalhamento (`spread`) | focos acendendo de dentro para fora, ligados em rede |
| Farol (`beacon`) | coluna de luz subindo ao céu |
| Radar (`scan`) | leque de luz girando, com ecos acendendo quando a varredura passa |

No modo leve todas continuam funcionando, com menos partículas e sem os brilhos mais caros.

## Estilo dos cartões (novo × clássico)

Os cartões que abrem sobre o globo (fotos, notícias, clima, GPS, voos, ISS, terremotos, holograma) ganharam um visual novo:
cantos arredondados, fundo em vidro com brilho no topo e botões e molduras arredondados.
Entrada: o cartão nasce da esfera e assenta com uma mola de verdade (física de mola convertida numa curva `linear()`),
e o conteúdo de dentro entra em cascata, faixa por faixa. Saída no estilo do Mac:
o cartão dá um respiro, inclina e é recolhido pela esfera (vários fecham em cascata). A saída usa só `transform` e `opacity`
pela Web Animations API, então roda na placa de vídeo, na taxa do monitor (144 Hz ou mais), mesmo com a página ocupada.

Para alternar: **Configurações → Aparência → Estilo dos cartões** (`Novo` ou `Clássico`). A escolha fica salva no navegador.
O visual clássico não foi alterado; o novo é uma camada de CSS que só vale com a classe `pop-novo` no `<body>`.

## Fluidez da página inteira

Todas as animações da página foram revisadas para rodar na placa de vídeo (só `transform` e `opacity`), sem obrigar o navegador
a recalcular o layout a cada quadro. Assim elas acompanham a taxa do monitor (144 Hz ou mais).

- Barras (CPU/RAM, música, GPS, holograma, Cérebro): deslizam por `transform`; a da música anda lisa entre as leituras.
- Equalizadores, faixas de varredura e brilhos pulsando: viraram `scaleY`, `translate` e camadas de luz que só mudam de opacidade.
- Configurações: o painel desliza com mola em vez de mexer na posição `right`.
- Mensagens do chat, painéis que abrem, foto ampliada, interruptores e tarefas: entradas novas e suaves.
- Botões: `transition: all` trocado pelas propriedades que mudam de verdade.

Medido no navegador de testes, com 6 cartões de notícia abertos e parados: recálculos de layout de 43 para 1 por segundo
e tempo de rasterização de 134 ms para 45 ms por segundo.

## Personalidade: devoção ao Senhor e respostas sempre diferentes

- `personalidade/geral.md`: a Athena existe para servir e proteger o Senhor, com a devoção evidente em toda resposta,
  sem frases prontas, avisando antes de qualquer coisa que possa prejudicar o Senhor e sendo sincera quando ele estiver errado.
  Cada modo (Bom, Médio, Evil) muda só o tom dessa devoção.
- Temperatura: conversa solta usa `CHAT_TEMPERATURE` (0.95, respostas mais variadas); busca na web, anexos, código e contas
  usam `PRECISE_TEMPERATURE` (0.6). As duas dá para mudar no `.env`.
- Anti-repetição: a cada mensagem ela recebe o começo das 3 últimas respostas dela e é instruída a começar diferente.

## 🧠 Memória da Athena (Fase 1: o que o Senhor diz)

A Athena aprende sobre o Senhor com as conversas, dos detalhes grandes aos mínimos (manias, gostos, implicâncias, rotina,
pessoas, escola, projetos, metas, datas, piadas internas, como ele gosta de ser tratado).

- **Aprende sozinha:** depois de algumas mensagens (ou 45 s sem conversa), um "aprendiz" lê o trecho e guarda os detalhes
  em `dados/memoria/fatos.json`, um por linha, em terceira pessoa. Repetidos são juntados (aparece "3× MENCIONADO"), o que mudou
  é atualizado. O que fizemos juntos vai para o diário (`dados/memoria/diario.json`). Um aviso "🧠 A ATHENA APRENDEU" aparece embaixo (no máximo 1 a cada 45 min; o resto fica na Atividade).
- **Usa na hora certa:** a cada pergunta, só as lembranças que têm a ver com o pedido vão junto para a IA (mais o "núcleo":
  quem o Senhor é e como gosta de ser tratado). O painel de Atividade mostra quantas foram.
- **Comandos:** "lembra que…" / "guarda que…" (grava na hora, com o selo 📌), "esquece que…" / "esquece isso" (com botão de
  desfazer), "o que você sabe sobre mim?" (responde e abre o painel), "para de aprender" / "volta a aprender".
  "anota: …" e "anota que preciso…" continuam indo para a lista de tarefas.
- **Painel** (ícone 🧠 no topo, ou Configurações → Memória): detalhes por categoria, busca, filtros, corrigir (duplo clique
  ou ✎), esquecer com desfazer, ensinar algo novo, diário em linha do tempo, exportar e apagar tudo.
- **Segurança:** senhas, números de cartão, CPF, tokens e chaves nunca são guardados. Tudo fica só no PC do Senhor.
- **Espaço:** cerca de 1 KB por dia de conversa.

## 🧠 Memória da Athena (Fase 2: o que o Senhor faz)

A Athena observa como o Senhor usa ela e monta o retrato dos hábitos dele (`dados/memoria/habitos.json`):

- **🎵 Música:** cada música tocada, ouvida até o fim, repetida ou pulada (antes de 60%) conta pontos para o artista, separado
  por manhã, tarde, noite e madrugada. "gostei dessa" / "amei essa" com uma música tocando vale muito; "odeio essa" / "não toca
  mais isso" pula na hora e ela **nunca mais toca sozinha** (se a música aparecer no rádio, ela pula).
- **"Toca qualquer coisa" / "toca algo que eu goste" / "toca uma música":** ela escolhe do gosto do Senhor, dando preferência ao
  que ele costuma ouvir naquela hora do dia, às vezes uma favorita, evitando o que tocou agora há pouco e o que ele não curte.
  O modo rádio continua com músicas parecidas, que é onde entram as descobertas.
- **📍 GPS:** destinos, horário e se vai a pé, de carro, de moto ou de bike.
- **📰 Notícias:** as categorias que ele abre. **💬 Assuntos:** sobre o que ele puxa conversa. **⚡ Recursos:** o que mais usa.
- **🕒 Horário:** quando ele usa a Athena (dia da semana × hora).
- A IA recebe um resumo curto só do que interessa ao pedido (música num pedido de música, lugares num pedido de rota…).
- No painel da memória, a aba **Hábitos** mostra tudo: ranking de artistas, o que ele ouve em cada parte do dia, favoritas,
  o que ele odeia, lugares, assuntos, notícias, recursos e o mapa de calor da semana.
- "Para de aprender" pausa também a observação. "Apagar tudo" apaga os hábitos junto.
- Espaço: os 6.000 eventos mais recentes ficam completos; os mais antigos viram só contagem (o gosto fica, o detalhe some).

## 🧠 Memória da Athena (Fase 3: os padrões)

Ela cruza o que o Senhor **diz** com o que ele **faz** e percebe coisas que ele talvez nunca tenha notado
(`padroes.py`, `dados/memoria/padroes.json`). A cada 10 minutos, em segundo plano:

- **Padrões percebidos (sem IA, só estatística):** o que ele ouve em cada parte do dia, o que ouve quando chove, o que pula
  em certo horário, rotinas de lugar (dias de semana × fim de semana × horário × a pé/de carro), quando ele mais usa a Athena,
  o dia mais movimentado, como os assuntos mudam com a hora, a "descoberta da semana" na música e as notícias que ele prefere.
- **Tudo é palpite até o Senhor confirmar.** De vez em quando (no máximo 1 por dia, com 20 h de intervalo), depois de uma conversa,
  aparece "🤔 Percebi uma coisa sobre o Senhor… Acertei?". **Acertou** → vira um detalhe da memória (selo 🔎 PERCEBIDO E
  CONFIRMADO) e passa a ser usado nas respostas. **Errou** → ela não volta a sugerir aquilo. Palpites nunca vão para a IA como
  verdade.
- **Ela se adianta:** se o Senhor costuma ir a um lugar a pé (ou de bike/moto) daqui a pouco e a previsão mostra chuva nesse
  horário, ela avisa para levar o guarda-chuva (no máximo 1 por dia). Na parte do dia em que o Senhor mais ouve música, ela sugere
  tocar algo do gosto dele (no máximo a cada 3 dias, com botão). Cada aviso sai uma vez só.
- **Relatório do Senhor (a cada 2 semanas, escrito pela IA no tom do modo):** o que ela percebeu, cruzando o que ele diz × faz, mais
  até 3 palpites novos de intuição (💡). Fica na aba **Padrões** do painel da memória, com os anteriores e o botão de gerar agora.
  Também por chat: "o que você percebeu sobre mim?" / "me faz o relatório".
- Sem diagnóstico de saúde ou humor e sem rótulo de personalidade: ela percebe padrões de uso, não rotula o Senhor.

### Fluidez das ferramentas da memória (144 Hz)

O painel da memória, as abas, os avisos e o "acertei?" do chat usam só `transform` e `opacity` (rodam na placa de vídeo):
o painel abre com mola, a pílula das abas desliza sem mexer na largura, os números dão um "pulinho" em vez de contar quadro a
quadro, o mapa de calor entra como um bloco só, e o fundo não usa desfoque ao vivo. Enquanto o painel está aberto, o globo e as
animações da página por trás ficam pausados — a placa de vídeo fica toda para o painel.

## 🎙️ Voz da Athena (Provador de vozes)

Em **Configurações → Voz da Athena → Provador**. Clique numa voz e ela fala na hora; o Senhor compara,
ajusta e só troca quando apertar **USAR ESTA VOZ**.

- **Online · Microsoft** (grátis, precisa de internet): Thalita (jovem, leve e expressiva), Francisca, Antonio.
  A lista vem do próprio Edge, então vozes novas aparecem sozinhas.
- **No PC · Kokoro** (sem internet): Dora (jovem e natural), Alex e Santa. O botão **INSTALAR** faz tudo:
  instala o programa (`pip install kokoro-onnx`, precisa do Python 3.10 a 3.13), baixa o modelo leve (~115 MB,
  uma vez só, em `dados/vozes/kokoro/`) e testa. Ela só ocupa memória enquanto fala e sai sozinha depois de
  10 minutos parada (o PC tem 4 GB). Se a Kokoro falhar, a fala vai pela Thalita online, sem o Senhor perceber.
- **Online · multilíngues**: vozes femininas que falam português com um leve sotaque.
- **Do Windows**: as vozes instaladas no Windows/navegador (o filtro IA não vale para elas).

**Ajustes:** *Tom* (−5 a +5, mais grave ↔ mais agudo), *Velocidade* (70% a 140%) e *Filtro IA* (0% humana ↔ 100%
IA total). O filtro é feito no navegador e muda na hora, até no meio da frase: um brilho metálico (modulação em anel),
a voz levemente dobrada (coro curto), uma sala metálica sintética e mais presença nos agudos, com o volume
compensado para não ficar mais alto. O mesmo filtro vale para a narração do Cérebro e do GPS.

**Falar as respostas** (no Provador ou nas Configurações): ela lê em voz alta o que responde no chat, em pedaços
(a próxima frase já vem chegando enquanto ela fala), e a esfera pulsa no ritmo da voz. Um botão ⏹ aparece ao lado
do microfone; **Esc**, o microfone ou uma mensagem nova também calam. Código, links e emojis não são lidos. Música,
GPS e protocolos não são falados (eles já têm o jeito deles); se uma apresentação do Cérebro começar, a narração
assume.

**A esfera "fala" junto com a voz, no ritmo exato do som.** Antes de tocar, cada frase é decodificada e analisada a
cada 5 ms: volume, graves (o corpo da voz), médios (as vogais), agudos (s, x, ch, f) e o começo de cada sílaba, tudo
suavizado sem atraso. A cada quadro, a esfera pergunta qual pedaço está saindo no alto-falante *agora*, já descontando o
atraso da placa de som (`getOutputTimestamp`), e reage:
- **volume e graves** → a esfera inteira expande (até 14%) e acende;
- **vogais** → duas ondas cruzadas correm pela superfície, como uma membrana vibrando (mais rápidas quando a vogal é forte);
- **cada sílaba** → um anel de luz nasce no centro, de frente para o Senhor, e corre até a borda empurrando os pontos;
- **agudos** → alguns pontos saltam para fora e cintilam;
- **enquanto ela fala** → a esfera gira um pouco mais rápido.

Os pedaços são emendados no relógio do áudio (pausa curta entre frases), a entrada e a saída de cada pedaço são macias
(70 ms) e, ao calar, ela volta em ~0,1 s, com as últimas ondas terminando de correr. O borrão de movimento ignora o que
a voz move (sem riscos). Tudo dentro do desenho que a esfera já fazia: nenhum recálculo de página, ~1 ms por quadro, a
144 Hz ou mais. Com as vozes do Windows (que o navegador não deixa medir), cada palavra vira uma sílaba de luz. No
globo e nas apresentações ela não deforma (o mapa fica parado).

Tudo fica em `dados/voz.json`. Arquivos: `ferramentas/tts.py`, `web/js/16_voz.js`, `web/css/11_voz.css`.
Opcional no `.env`: `KOKORO_URL` (outro endereço para baixar o modelo, se o do GitHub mudar).

### ⚡ Voz rápida: ela começa a falar antes de terminar a resposta

Com **Falar as respostas** ligado (ou no Modo conversa), a IA escreve primeiro a linha que ela vai **dizer** (`@@fala`,
curta e natural) e só depois o texto da tela. A página recebe essa linha palavra por palavra e solta a voz **frase por
frase**: a primeira sai no primeiro respiro (vírgula ou ponto) e começa a tocar enquanto o resto ainda está sendo
escrito; a próxima já vem sendo gerada enquanto a atual toca. Nos testes aqui (IA e voz com atrasos parecidos com os
reais: 0,35 s para a IA começar, ~0,5 s para a voz), a voz começou em **~1,1 s** depois do envio, quando antes só
começava depois da resposta inteira. O tempo real depende do provedor (Groq costuma ser o mais rápido) e da voz
(as do Edge precisam de internet).
- **Ação demorada** (pesquisar, ler um link, Tor, criar ou editar imagem): ela solta na hora uma reação curta que
  combina com o pedido ("Deixa eu procurar, Senhor."), no tom do modo atual, e depois conta o resultado. Pergunta
  simples vai direto. Ela nunca diz que já fez antes de fazer.
- O tempo até a primeira palavra aparece no registro de atividade ("voz: começou a falar 1,1 s depois do envio").

**Os arquivos de voz somem depois da fala.** Cada frase vira um arquivo em `dados/tts_cache/` só enquanto ela fala:
quando a frase termina (ou é interrompida), o arquivo é apagado **2 segundos depois**. Se a página fechar no meio,
a faxina apaga as sobras em até 5 minutos, e ao abrir a Athena tudo o que sobrou da vez anterior some. Só as
**reações curtas** ficam guardadas (`dados/tts_cache/reacoes/`, poucos KB): é isso que as faz tocar sem espera.

### 🗨️ Modo conversa (falar sem apertar nada)

Botão com o balão no dock, ao lado do microfone (ou **Ctrl+Shift+Espaço**). Com ele ligado:
- o microfone fica aberto; o que o Senhor fala aparece embaixo da esfera enquanto ele fala, e uma pausa curta
  (~0,6 s) basta para ela entender que terminou e responder **por voz** (mesmo com "Falar as respostas" desligado);
- **o Senhor pode interromper**: falou por cima, ela para na hora e escuta. O que o microfone captar da própria voz
  dela é reconhecido como eco e ignorado;
- a música abaixa enquanto o Senhor fala.

Quem transforma a fala em texto: o **reconhecimento do Chrome** (escreve enquanto o Senhor fala; o áudio passa
pelo Google). No **modo anônimo** é sempre o **Whisper** (Groq), com detecção de fala e de silêncio na própria página.
Sem internet para o Chrome, ela troca sozinha para o Whisper.

### 🗣 Athena tagarela (ela puxa assunto)

Em **Configurações → Jeito da Athena**. Ela fala com o Senhor **sem ele pedir, sempre por voz e nada no chat**,
quando tem um motivo de verdade:

| Nível | O que ela faz |
|---|---|
| **Quieta** | só responde |
| **Atenta** | só avisos: chuva chegando (até 1 h antes), o PC no limite (CPU, memória, disco) |
| **Companheira** | também: o Senhor voltou depois de um tempo, a música acabou, bom dia, já é tarde, continuar um assunto, as tarefas pendentes, os hábitos (de vez em quando, intervalo mínimo de 20 min) |
| **Tagarela** | conversa bastante: comenta a música tocando, uma notícia, uma curiosidade, pergunta do dia, piada (intervalo mínimo de 6 min) |

- Quem decide **quando** são as regras; quem escreve **o que dizer** é a IA, com o motivo e os dados na mão, no jeito
  do modo atual. Se não houver nada que valha a pena, ela responde "NADA" e fica quieta. Frase parecida com uma
  recente é descartada.
- **Nunca** fala com o Senhor digitando, falando ou com ela respondendo, nem no **horário de silêncio** (padrão 23h–7h).
- Se o Senhor não responde, ela espera o dobro até a próxima; depois de 3 sem resposta, só avisos até ele falar.
- **"fica quieta"** (ou "para de puxar assunto") silencia na hora; **"pode falar"** libera. Sem gastar IA.
- No Windows ela sabe se o Senhor está mexendo em **qualquer programa** (não só na Athena): é assim que ela percebe
  que ele voltou e não fala por cima de quem está digitando em outro lugar.
- O que ela disse entra no histórico da conversa (o Senhor pode responder "por quê?" e ela sabe do que falou).
- No **modo anônimo** só os avisos (chuva, PC), nada pessoal.
- Assuntos com liga/desliga: Clima e chuva, Música, Tarefas, Hábitos, Notícias, O PC, Papo livre.
- O navegador só deixa tocar som depois de um clique na página: se a Athena acabou de abrir e ninguém clicou, ela
  espera.
- O botão **Ouvir ela puxar assunto agora** testa na hora.

Arquivos: `nucleo/iniciativa.py`, `web/js/22_conversa.js`, `web/js/23_tagarela.js`, `web/css/18_conversa.css`,
configuração em `dados/tagarela.json`.

## Centro da tela: "só a esfera"

Em **Configurações → Aparência → Centro da tela**: *Completo* (nome, status e botões) ou *Só a esfera*. No modo só a
esfera, o nome ATHENA, o "Pronta", o "Modo" e os botões somem (só opacidade, sem mexer no layout) e a esfera desliza
com uma mola até o meio da coluna (transform, na placa de vídeo, em qualquer Hz). Os cartões passam a orbitar a esfera
nessa posição nova. A própria esfera vira o botão: **clique para falar** (o mesmo que o microfone; Ctrl+Espaço também
funciona) e **clique enquanto ela fala para calar**. O que antes estava escrito no status aparece pela própria esfera:
ela muda de forma pensando, explode ao responder e "fala" com a voz. A escolha fica guardada no navegador.

## 🧅 Modo Tor (pesquisar e ler sites .onion)

Desligado por padrão. Liga pelo botão da cebola no topo, em Configurações → Modo Tor ou dizendo
"liga o modo Tor". Não precisa do Tor Browser.

**Na primeira vez** a Athena baixa o Tor Expert Bundle oficial (torproject.org, uns 20 MB) para
`dados/tor/`, confere o SHA-256 publicado e liga o Tor escondido numa porta local. O selo embaixo da
esfera mostra a conexão em %. Quem já tem um Tor aberto pode usar `TOR_SOCKS=127.0.0.1:9150`
(Tor Browser) ou `TOR_EXE=caminho\tor.exe`.

**Como pedir**
- `abre http://….onion/` → abre direto, sem gastar IA; o texto aparece no **leitor** ao lado da esfera.
- `vá no torch e procure por x`, `pesquisa x na dark web`, `entra nesse link e me diz do que se trata`
  → a IA usa as ferramentas do Tor (até 6 passos: pesquisa, abre os resultados, responde com as fontes).
- `salva http://….onion/ como torch` → guarda o buscador com um nome (também em Configurações).
  O Ahmia já vem pronto e é o padrão quando o Senhor não diz onde pesquisar.
- Qualquer buscador funciona: a Athena acha o campo de busca da página sozinha, aprende o endereço da
  busca (da segunda vez é uma viagem só) e tira os resultados sem depender do desenho do site.
- No leitor, clicar num resultado ou link abre a próxima página pelo Tor (com botão de voltar).
  Links .onion nas respostas do chat também abrem pelo Tor.

**Para não dizer "não consegui" à toa** (`ferramentas/tor.py`)
- espera o Tor terminar de conectar antes de pedir qualquer coisa;
- até 90 s por página (site .onion é lento);
- falhou? tenta por **outro caminho** da rede (circuito novo), até 3 vezes;
- quando falha de verdade, diz o motivo que o próprio Tor devolveu: endereço que não existe mais,
  site sobrecarregado, site privado (exige chave), endereço com erro de digitação, endereço antigo de
  16 letras (desligado em 2021), página que abriu mas veio vazia.

**Imagens: trancadas.** Abrir uma página não baixa nenhuma imagem. Cada uma vira um cartão trancado
(com a legenda, o nome do arquivo e de qual página veio). Só quando o Senhor clica em "Abrir imagem"
ela é baixada pelo Tor, direto para a memória (`Cache-Control: no-store`): nada vai para o disco nem
para a galeria. "Trancar" tira da memória. Desligar o Modo Tor descarta tudo.

**Só texto.** Nenhum JavaScript das páginas roda. Sites que dependem de JavaScript aparecem vazios
(a Athena avisa).

**Login, captcha e formulários: quem preenche é o Senhor.** Os formulários do site aparecem no leitor
como campos de verdade (usuário, senha com o olhinho para mostrar, caixas, listas). O que o Senhor digita
vai **direto para o site pelo Tor**: não passa pela IA, não entra no histórico nem no registro. A IA só
fica sabendo que "o Senhor enviou um formulário" e lê a página que voltou.
- **Sessão:** o cookie de login fica só na memória, por site, e o site é visitado sempre pelo mesmo
  caminho da rede enquanto o Senhor estiver logado (muitos fóruns derrubam a sessão se o caminho muda).
  A chave verde na barra do leitor mostra que há sessão; dois cliques nela esquecem o login. Em
  Configurações → Modo Tor há a lista de sites logados. Desligar o Modo Tor esquece todos.
- **Captcha:** a Athena reconhece a página de verificação, mostra o aviso e o formulário. A imagem do
  captcha só vem com o clique em "Mostrar captcha" (para a memória, como as outras imagens). O Senhor
  digita a resposta, Enter, e ela segue no mesmo caminho e na mesma sessão.
- **Fila anti-DDoS** ("you are in the queue, wait 5 seconds"): ela espera sozinha o que o site pede
  (até 25 s por vez, 4 vezes). Fila mais longa aparece como aviso no leitor, com "Recarregar a página".

**Downloads: só com a confirmação do Senhor.** Links de arquivo (PDF, EPUB, ZIP, vídeo…) ficam numa
lista própria no leitor. Clicar abre um **cartão de confirmação** (nome, tamanho, site). Só em
**Baixar** o arquivo vem, pelo Tor, para `dados/tor/downloads/`, com progresso, velocidade e Cancelar.
- Executáveis (.exe, .msi, .bat, .apk…) aparecem marcados como perigosos. A Athena **nunca abre** um
  arquivo baixado: o botão "Abrir a pasta" só abre a pasta.
- Arquivo com o mesmo nome não é sobrescrito (`livro (1).pdf`); download pela metade não fica no disco.
- Limite de 2 GB por arquivo (`TOR_DOWNLOAD_MAX_MB` no `.env`).
- A IA também pode preparar um download ("baixa esse PDF pra mim"), mas quem confirma é o Senhor.

**Travas**
- `dados/tor/bloqueados.txt`: a lista pública do Ahmia (ahmia.fi/blacklist) com os endereços de abuso
  infantil já identificados, em MD5. Esses endereços nunca são abertos nem aparecem em resultados ou
  textos. A lista é baixada pelo Tor e renovada a cada 7 dias; sem ela, nenhum .onion abre.
  É a única trava que vem pronta.
- `dados/tor/filtros.py`: os filtros **do Senhor** (`link`, `texto`, `imagem`, `arquivo`). Nasce deixando tudo
  passar; mudou o arquivo, vale na hora. Fica em `dados/`, então as atualizações não mexem nele.

**O que o Tor não esconde:** a IA que responde (Groq, OpenRouter…) lê o pedido e o texto das páginas;
o provedor de internet vê que o Senhor usa o Tor (não o que acessa).

## 🖼️ Estúdio de fotos (editar fotos)

**Como a foto chega:** pelo 📎, arrastando para a conversa, **colando (Ctrl+V)** uma imagem copiada, pela
**Galeria** (botão "Editar esta foto" ou a tecla **E** no visualizador) ou de uma edição pronta
("Editar de novo" / "Outro estilo").

**O painel de edição** abre em cima da caixa de mensagem: a foto, os estilos, um detalhe opcional
("luz de pôr do sol") e **EDITAR**. O detalhe em português vira uma instrução em inglês (DeepSeek no
Evil, o modelo pequeno nos outros modos). Também dá para escrever o pedido na mensagem
("deixa essa foto estilo anime"): aí a IA escolhe o estilo.

| Estilo | O que faz | Modos |
|---|---|---|
| Anime · Outro ângulo · Restaurar luz · Nova iluminação · Luz direcional · Pele · Próxima cena · Cor de cinema · Pontilhado | os LoRAs do editor | só Evil |
| Melhorar nitidez · Ampliar 2K | mais detalhe e resolução | todos |

**O cartão ao lado da esfera** mostra a fila de verdade do Space (posição, tempo estimado, passos da
GPU), com uma varredura de luz sobre a foto. Pronto: o "depois" passa por cima da foto e para no meio,
com uma barra para **arrastar e comparar** (setas ← → também). Botões: Baixar, Editar de novo, Outro
estilo, Tela cheia (clique duplo também abre). Falhou: diz o motivo (cota acabou e quando volta,
editor dormindo...) e oferece Tentar de novo. Dá para cancelar enquanto está na fila. Toda edição
pronta vai para a Galeria (menos no modo anônimo).

**Por baixo:** o Space `prithivMLmods/Qwen-Image-Edit-2509-LoRAs-Fast` agora recebe a foto em base64
pela função `edit_image`; a Athena usa a mesma fila da página do Space (é ela que dá a posição e os
passos) e, se a fila não estiver disponível, a chamada simples. Fotos grandes são reduzidas para
1536 px antes de subir (com Pillow; o editor trabalha em 1024 px). O resultado sai com o lado maior
em 1024 px, inclusive no "Ampliar 2K": é o limite do Space gratuito, e o cartão mostra o tamanho real.

## 🛠 Agente: ela age de verdade (e só quando o Senhor pede)

**Ordem ou conversa?** Antes, bastava a frase ter "ouvir", "música" ou "clima" para abrir o player ou um cartão.
Agora cada mensagem passa por três degraus:

1. **Ordem clara** ("toca Legião Urbana", "abre o YouTube", "como está o tempo?") → resolvida na hora, **sem IA**
   (zero cota), como sempre.
2. **Jeito de conversa** (opinião, lembrança, história, pergunta sobre o assunto: "ouvir música me acalma",
   "o clima na reunião tava pesado") → **nenhum atalho age**; vai para a IA. Quem decide isso é `nucleo/intencao.py`.
3. **Todo o resto** (pedido escrito de um jeito diferente, dúvida) → a IA decide, e ela tem **ferramentas**.

**Ferramentas** (`nucleo/ferramentas_ia.py`): tocar e controlar música, abrir sites, pesquisar na web, clima, voos,
GPS, ISS, satélites, terremotos, corpo humano, holograma, tarefas, sortear e **repetir**. O ciclo é:

    a IA escreve  @@musica {"busca": "Tim Maia"}   →   a Athena executa de verdade   →
    devolve "OK: achei …" ou "FALHA: sem conexão"  →   só então a IA responde ao Senhor

- **Ela não finge mais.** Sem ferramenta usada, a IA não consegue tocar/abrir nada — e se mesmo assim responder
  "já está tocando", a Athena percebe, manda fazer de verdade e, se ela insistir, avisa o Senhor na própria resposta.
- **Falhou? Ela diz que falhou** (e o motivo). A busca da música é conferida *antes* de responder.
- **"De novo", "tenta outra vez", "a mesma"** → repete a última ação (vale por 45 min), sem gastar IA.
- A ação aparece na tela **antes** do texto terminar, e a resposta ganha a etiqueta **FEITO** ou **NÃO DEU**.
- Funciona em qualquer modelo (Groq, OpenRouter, Gemma, DeepSeek…): é texto simples, não depende de "function calling".
- Abrir **programas do computador** ainda não: isso chega com o "Acesso total ao PC".

### Voz: ela conversa, não lê
Com **Falar as respostas** ligado, a IA escreve a resposta da tela e, junto, uma **versão falada** (1 a 3 frases,
natural, sem listas nem símbolos). A tela mostra o texto completo; a voz diz o essencial ("o resto está na tela").
Sem versão falada e com texto comprido, a voz fala só o começo, em frases inteiras.
Corrigido: a fala **não é mais cortada na primeira frase** — a cena do globo (Cérebro Athena) agora espera a Athena
terminar de falar, e um trecho de áudio que falha é pulado em vez de calar o resto.

### Economia de cota (o que mudou por baixo)
| O quê | Como |
|---|---|
| Cada tarefa no modelo certo | Aprender com a conversa, resumir o histórico e os relatórios usam modelos **pequenos** (`openai/gpt-oss-20b`, cota separada). "ok", "valeu", "kkk" também. Troque com `AUX_MODELS`. |
| Começo do pedido fixo | Personalidade, regras e ferramentas vão sempre iguais no início; o que muda (memória, avisos) vai no fim. O Groq guarda o início em **cache** e esses tokens **não contam no limite**. |
| Histórico enxuto | Passou de ~26 mensagens, as mais antigas viram um resumo curto (em segundo plano). `HISTORICO_MAX` muda o ponto. |
| Busca enxuta | Cada resultado da web vai para a IA com até 320 caracteres. |
| Diretor só quando vale | Sem lugar na pergunta/resposta (checagem local com o atlas), o Diretor nem é chamado. |
| Gerente sem IA | A "zona cinza" não gasta mais uma chamada só para decidir: a IA principal decide e já age. |
| Aprendiz | Ignora mensagens que não ensinam nada ("ok", "kkk"). |
| Modelo que saiu do ar (404) | Pausado por 6 h, em vez de ser tentado a cada mensagem. |

Medição (a mesma sessão de 32 mensagens, antes × depois, com um provedor de teste que conta tudo):
chamadas ao modelo principal **42 → 24**; tokens enviados a ele **87 mil → 65 mil**; contando o cache do Groq,
**19 mil → 11 mil**. O modelo pequeno recebeu 14 chamadas (17 mil tokens) da cota dele.
E 3 ações indevidas na versão antiga (player e clima abrindo em conversa) viraram 0.

## 📄 Arquivos (a Athena cria e mostra documentos)

Peça do jeito que falaria com uma pessoa: *"faz um PDF com o resumo da nossa conversa"*, *"monta uma planilha dos meus gastos com total"*,
*"cria uma apresentação sobre o GTA 6"*, *"faz um site de uma página para a minha loja"*, *"salva um código python de calculadora"*.

**O que ela faz:** PDF · Word (.docx) · Excel (.xlsx) · CSV · PowerPoint (.pptx) · página HTML · site em .zip (vários arquivos) ·
Markdown · texto · SVG · código (Python, JavaScript, JSON…).

**Como funciona:**
- A Athena chama a ferramenta `@@arquivo {"tipo", "nome", "pedido"}`. Uma segunda IA, a *escritora*, escreve o conteúdo (Markdown, JSON da
  planilha ou dos slides, HTML, código) e a Athena monta o arquivo de verdade (`ferramentas/arquivos_formatos.py`). Se a escritora errar o
  formato, tenta de novo uma vez sozinha; se a resposta for cortada no meio, ela continua de onde parou.
- Enquanto escreve, o **visualizador** abre no centro e mostra o andamento (quantos caracteres, em que parte está); a esfera encolhe e vai
  para o canto do cabeçalho. Fecha com **Esc** ou no **✕**, e a esfera volta.
- **Visualização de documento** para quase tudo: PDF paginado, Word como folha, planilha em grade com as fórmulas calculadas (clique na
  célula e veja a fórmula), slides 16:9 com miniaturas e setas ← →, código com cores e números de linha, zip com a árvore de arquivos.
- **Sites rodam isolados:** dentro de um `iframe` com `sandbox` e um cabeçalho CSP. O site não consegue mexer na Athena, nem ler os dados
  dela, nem falar com o servidor do PC (127.0.0.1); só a internet normal. Botões de computador/celular para ver o tamanho de tela.
- **Versões:** *"no arquivo X: troca o título"* (ou a caixinha embaixo do visualizador) cria a v2, v3… O botão de versões mostra todas e
  deixa voltar a qualquer uma.
- **Lista de arquivos:** botão com o ícone de documento, no topo. Busca pelo nome ou pelo tipo ("planilha", "apresentação"…). Apagar manda para
  `dados/arquivos/_lixeira` e lá fica 30 dias antes de sumir.
- **PDF:** o Chrome ou o Edge do PC "imprime" o documento (o Edge sempre existe no Windows). Outro navegador: `ATHENA_CHROME` no `.env`.
- **Faltou pacote?** Word, Excel e PowerPoint precisam de `python-docx`, `openpyxl` e `python-pptx` (estão no `requirements.txt`). Se faltar,
  o visualizador mostra o botão **Instalar**, que instala no `.venv` da própria Athena.
- **Modo anônimo:** os arquivos ficam **só na memória** (nada vai para o disco); dá para baixar normalmente. Sair do modo anônimo apaga tudo.
- Onde ficam: `dados/arquivos/<id>/` (cada versão é um arquivo, mais a fonte que a escritora escreveu).

## 🖥️ Athena System (a Athena como sistema do PC, num pendrive)

A Athena liga direto do pendrive, em tela cheia, sem Windows por baixo (Debian 13 mínimo + Openbox + Google Chrome em
quiosque). O Windows do PC não é tocado. **Passo a passo completo: `sistema/LEIA-ME.md`.**

- `sistema/instalar.sh` transforma um Debian recém-instalado no pendrive na Athena System: acha a pasta da Athena no
  disco do Windows (só leitura) ou no pendrive do instalador, copia com a memória e o `.env`, prepara o Python, liga
  sozinho em tela cheia e deixa o boot só no pendrive. Pode rodar de novo (opção de atualizar só o código).
- No sistema (`ATHENA_SISTEMA=1`, o instalador põe sozinho no `.env`):
  - sites que a Athena abre (e links do chat) vão para o **Firefox**, numa janela ao lado (`ATHENA_NAVEGADOR`);
  - **desligar/reiniciar** por voz/texto ("desliga o PC", "reinicia daqui a 20 minutos", "cancela") ou pelo botão nas
    Configurações: contagem de 10 s com Cancelar; agendado vira um aviso fixo com Cancelar;
  - a Athena tagarela sabe quando o Senhor está mexendo no PC (`xprintidle`);
  - a tela é o Google Chrome (o player do Spotify e a voz do Google funcionam); se ele não instalar, abre no Chromium,
    e aí o Spotify não toca e o modo conversa usa o Whisper.
- Atalhos: `Super+A` Athena · `Super+B` Firefox · `Super+T` terminal · `Super+E` arquivos · `Super+V` som · `Alt+Tab`.

## 🧠 Seletor de modelo

Embaixo da caixa de mensagem fica o chip do modelo (como no Claude: "Automático Alto"). Clicando nele:

- **o modelo atual** (✓), e um atalho para voltar ao **Automático**;
- **Esforço ›** — Padrão, Baixo, Médio ou Alto (quanto o modelo pensa antes de responder). Só aparece ajustável nos
  modelos que entendem (GPT-OSS, Gemini, DeepSeek); se algum recusar, a Athena tenta de novo sem e não manda mais
  para ele. O esforço escolhido fica lembrado;
- **Mais modelos ›** — a lista com etiquetas ⓘ: o **Automático**, cada modelo da corrente sozinho (ex.: GPT-OSS 120B ·
  Groq) e os do **BeaverAI**:

| Modelo | Modos | Observação |
|---|---|---|
| Gemma 4 31B | todos | o Gemma 4 do Google, lê imagens |
| Nemotron 3.5 Super | todos | NVIDIA, lê imagens, contexto enorme |
| DeepSeek V4.1 Flash | **só Evil** | o mais inteligente, sem censura — **liga o modo anônimo** |
| MeroMero 26B | **só Evil** | para conversa e histórias, sem censura — **liga o modo anônimo** |

Regras:
- **Ao abrir a Athena, sempre começa no Automático** (a corrente de sempre). O BeaverAI só entra quando o Senhor escolhe.
- DeepSeek e MeroMero **somem fora do Evil**: trocando de modo com um deles escolhido, volta para o Automático.
- Escolhendo DeepSeek ou MeroMero, o **modo anônimo liga sozinho**; voltando para outro modelo, desliga (se foi ligado
  por causa dele — se o Senhor tinha ligado na mão, continua). Desligar o anônimo na mão com um deles escolhido volta
  para o Automático.
- **Modelo escolhido que falha não é trocado escondido**: aparece o erro com "Voltar para o Automático" e
  "Repetir no Automático".
- Teclado: ↑/↓ no chip abre, setas navegam, ← → abrem/fecham o lado, Enter escolhe, Esc fecha.

**O DeepSeek do BeaverAI tem regras** (de quem hospeda): nada de pedidos grandes (mais de ~4 mil tokens numa rodada
sem histórico) e o cache tem que ficar acima de 90% depois da 2ª mensagem — senão a chave pode ser bloqueada. Com ele
escolhido, a Athena se ajusta sozinha: o começo do pedido (personalidade e regras) fica sempre igual, o que muda
(memória, "não se repita") vai no fim junto com a mensagem, o histórico guarda exatamente o que foi enviado, e o
contexto extra (busca, arquivos) é cortado para caber — a mensagem do Senhor nunca. Pedido grande demais é barrado
antes de sair, com a sugestão de usar o Automático. O Gerente, o Diretor e o holograma nunca usam o DeepSeek.

Configuração: `BEAVERAI_API_KEY` no `.env` (o endereço `https://net.beaverai.org/v1` já é o padrão). Sem a chave,
os modelos do BeaverAI aparecem apagados com a etiqueta "coloque BEAVERAI_API_KEY no .env".

Arquivos: `nucleo/modelos.py`, `web/js/19_modelo.js`, `web/css/14_modelo.css`.

## 🎭 Modo anônimo

Um botão de **máscara** no topo (ou **Ctrl+Shift+X**, ou Configurações → Modo anônimo) faz a Athena conversar sem
entregar nada do que sabe sobre o Senhor. Ligado, aparece uma moldura fina na tela inteira com a aba "MODO ANÔNIMO"
embaixo (continua visível no modo "só a esfera"), o selo **ANÔNIMO** ao lado do "Modo: Bom" e a máscara acesa no topo.
(O atalho é Ctrl+Shift+X porque o Ctrl+Shift+A o Chrome usa para buscar abas.)

**Com ele ligado, nada disso vai para a IA:**
- a memória (fatos, hábitos, padrões) — e "o que você sabe sobre mim?", "lembra que…" e o relatório são respondidos
  sem IA, dizendo que está no anônimo;
- o nome, a cidade (WEATHER_CITY: a "distância da sua casa" no mapa some) e o perfil;
- as conversas de antes: a conversa anônima tem um histórico só dela, que é apagado ao ligar e ao desligar
  (e as mensagens anônimas somem da tela e do "Exportar" ao desligar).

**E nada é aprendido nem guardado:** o aprendiz da memória e o observador de padrões ficam **pausados** (eles mandam
dados para a IA em segundo plano), os hábitos não registram nada, o áudio das respostas não vai para o cache
(`dados/tts_cache`) e as imagens geradas ou editadas não vão para a galeria.

**Qual IA responde no anônimo** (Configurações → Modo anônimo → Cérebro; se um modelo estiver escolhido no
seletor, vale o do seletor):
- *Provedor próprio do anônimo* (padrão): um serviço só dele, configurado no `.env` e que **nunca** entra na corrente
  normal — ex.: BeaverAI:
  ```
  ANONIMO_API_BASE=https://.../v1
  ANONIMO_API_KEY=sua-chave
  ANONIMO_MODELS=nome-do-modelo
  ```
- *A corrente normal* ou *só um provedor* (Groq, Gemini…): os dados do Senhor continuam sem ir junto.
Se o escolhido não estiver configurado, a Athena **avisa e não responde** — nunca manda escondido para outro.
O Gerente, o Cérebro Athena (apresentações) e o holograma também usam só o provedor do anônimo.

**Ao abrir a Athena:** começa desligado (padrão), sempre ligado, ou lembra como estava (`dados/anonimo.json`).

**O que nenhum botão esconde:** o que o Senhor digitar ou falar (se escrever o nome, ele vai junto), o IP (o provedor
vê de onde veio o pedido — o modo Tor, quando existir, resolve isso), o texto que as vozes online (Microsoft) leem e
o áudio do microfone (transcrição). Os caches públicos (mapas, modelos 3D) continuam funcionando normalmente.

Arquivos: `nucleo/anonimo.py`, `web/js/18_anonimo.js`, `web/css/13_anonimo.css`.

## Próximos passos possíveis

- Streaming de resposta (Server-Sent Events) em vez de resposta única.
- Histórico persistente em disco/SQLite entre sessões.
- Upload de arquivos para o contexto da conversa.
- Autenticação simples se for expor a interface além de localhost.

## Compare no globo (tamanho real)

Pergunte "compare o Brasil com a Rússia", "Brasil x Rússia", "qual é maior,
Canadá ou China?" ou "o tamanho real da Groenlândia". O Cérebro Athena pinta o
1º país e faz o 2º (e um 3º, se houver) **se soltar e deslizar pelo globo até
pousar em cima dele, em tamanho real**, sem a distorção dos mapas comuns e
mantendo o norte para cima. No pouso aparece "2× menor que Rússia". O cartão
mostra área, população, PIB e habitantes por km² lado a lado, com barras.

A área vem do contorno 1:10m (calculada na esfera); população e PIB são do
Natural Earth (estimativas de 2019), em `ferramentas/atlas/country_stats.json`.

## Voos ao vivo ✈️

"Aviões sobre Recife agora", "voos ao vivo perto de São Paulo", "o que está
voando em cima de mim?" → no estilo da ISS: o globo vira a Terra e mostra a
região com um farol e os aviões; o cartão traz um **mapa de verdade** (mapa
escuro com cidades, estradas e litoral; arrastar e roda do mouse para zoom)
com cada avião desenhado na direção em que voa, colorido pela altitude, com
rastro, a varredura de radar e o raio de ~300 km. Os aviões andam suavemente
entre as atualizações (a cada 15 s). Clique num avião (no mapa ou na lista)
para ver companhia, rota com progresso e tempo até chegar, altitude,
velocidade, subida/descida, rumo e matrícula; "◎ seguir" faz o mapa
acompanhar o avião. A rota aparece no mapa e também como um arco no globo.

**Duas visões:** 🌍 *Globo gigante* (o próprio globo cresce na coluna do meio e
mergulha até a região, com os aviões em cima dele) e 🗺️ *Mapa + globo* (estilo
ISS, com o mapa de verdade no cartão). A Athena pergunta no chat qual o Senhor
quer; marque "lembrar a minha escolha" para ela abrir direto, e os botões
continuam no chat para trocar. Também dá para escolher em Configurações → Voos
ao vivo.

"Onde está o voo LA3456?", "rastreia o voo G3 1234" → acha o avião pelo número
do voo (converte o código do bilhete, LA/G3/AD..., para o indicativo do rádio,
TAM/GLO/AZU...) e mostra a rota inteira no globo. Se o voo não estiver no ar,
mostra só a rota.

Fontes, todas grátis e sem chave: adsb.lol (posições ADS-B), OpenSky (reserva)
e adsbdb (rotas). Rota nem sempre é conhecida para todo voo. Esc fecha.
Arquivo: `flights.py`.

## Clima ao vivo + alerta de chuva ⛈️

"Como está o tempo em São Paulo?", "vai chover hoje?", "mostra a chuva em
Recife", "tem tempestade em Manaus?", "previsão do tempo para amanhã" → o globo
cresce e mergulha até a cidade e o céu ganha vida, como numa **imagem de
satélite**: as nuvens são uma textura contínua (ruído fractal com "dobras", que
dá os fiapos e redemoinhos), mais densas e brilhantes onde chove forte (o topo
das torres de tempestade), e andam com o vento; chuva caindo (riscos inclinados
pelo vento e respingos), **relâmpagos** com raios em zigue-zague e clarão nas
células de tempestade, partículas de vento e, com céu limpo de dia, o sol. O
**◉ radar** é no estilo dos meteorologistas: faixas azul → verde → amarelo →
vermelho → vinho (→ magenta no extremo), com bordas irregulares. Botões para
ligar e desligar ☁ nuvens, ◉ radar e ≋ vento.

O cartão mostra a temperatura, sensação, máxima/mínima, o aviso de chuva
("~45 min · chuva forte chegando, com raios"), as barras de chuva das próximas
2 horas de 15 em 15 minutos, umidade, vento (com seta), rajadas, nuvens,
pressão, nascer/pôr do sol, o gráfico das próximas 24 h (temperatura e chance
de chuva) e o resumo de amanhã. Atualiza a cada 5 minutos.

**Alerta de chuva:** a cada 10 minutos a Athena olha a previsão de 15 em 15
minutos da sua cidade (WEATHER_CITY) e, se vai chover nas próximas 1h30, avisa
no topo da tela (azul para chuva, âmbar para tempestade), com o tempo que falta,
a hora e o pico; "VER NO GLOBO" abre a animação. Liga/desliga em Configurações →
Clima. Tudo pelo Open-Meteo (grátis, sem chave), com uma grade de 7×7 pontos
(~420 km) para saber onde está chovendo em volta. Arquivo: `clima.py`.

## Galeria de imagens

Toda imagem que a Athena gera ou edita fica guardada na pasta `dados/galeria/`
(com um índice `dados/galeria/index.json`: descrição, origem, tipo e data). Abra pelo
botão da moldura no topo, ao lado das configurações, ou pela tecla **G**.

- **Grade por dia** (Hoje, Ontem, dias da semana, datas), com a contagem de cada um.
- **Abas** com a quantidade: Todas · Geradas · Editadas · Favoritas, e **busca** pela
  descrição (acentos não importam; a tecla **/** vai direto para a busca).
- **Tamanho das miniaturas**: pequenas ou grandes (o botão à direita; fica lembrado).
- Passando o mouse numa imagem: a descrição, a estrela de favorita e os botões
  "gerar outra com esta descrição", baixar e apagar (apagar pede confirmação na
  própria imagem).
- **Visualizador** (clique numa imagem): a imagem cresce do quadradinho até a tela,
  com setas (← →), tira de miniaturas embaixo, **zoom** (clique na imagem e passeie
  com o mouse) e, ao lado, a descrição completa, tamanho, modelo, semente, peso do
  arquivo e as ações (favoritar com **F**, copiar a descrição, baixar, apagar).
  **Esc** volta para a grade.
- Um pontinho aceso no botão avisa quando chegou imagem nova.
- **Miniaturas leves**: com o Pillow instalado (`pip install Pillow`, já está no
  `requirements.txt`), a grade carrega versões pequenas das imagens
  (`dados/galeria/miniaturas/`, feitas na primeira vez). Sem o Pillow tudo funciona
  igual, só usa as imagens originais.
- Limite: 500 imagens (`GALLERY_MAX` no `.env`); as mais antigas saem primeiro,
  as favoritas nunca.

Arquivos: `ferramentas/gallery.py`, `web/js/17_galeria.js`, `web/css/12_galeria.css`.

## Gráfico detalhado das cotações

Toque (ou clique) em qualquer cotação do painel para abrir o gráfico grande:
períodos 24H · 7D · 30D · 90D · 1A, linha verde/vermelha conforme está acima ou
abaixo da abertura (tracejada), área com degradê, faixa de máxima–mínima de cada
dia (dólar e euro), volume negociado (cripto), máxima e mínima marcadas, ponto
atual pulsando e uma mira que mostra data, valor, variação desde a abertura e a
máxima/mínima do dia em cada ponto. Embaixo: variação, abertura, máxima, mínima,
média e volatilidade do período. Fontes: AwesomeAPI (com Frankfurter de
reserva) e CoinGecko. Esc ou clique fora fecha.

## Cotações: moedas, Bolsa e economia

O painel de cotações tem 3 abas:
- **MOEDAS:** dólar, euro, libra, peso argentino, iene, bitcoin e ethereum.
- **BOLSA:** Ibovespa no topo e as suas ações (padrão: Petrobras, Vale, Itaú,
  Banco do Brasil e Caixa Seguridade). Digite um código (ex.: WEGE3) em
  "+ ação" para adicionar; passe o mouse e clique no × para tirar. Dados do
  Yahoo Finance (grátis, sem chave, ~15 min de atraso).
- **ECONOMIA:** Selic (meta), CDI e IPCA 12 meses, direto do Banco Central
  (SGS), com a mudança em pontos percentuais.

Toque em qualquer linha para o gráfico detalhado (com volume nas ações e
degraus na Selic). Observação: a Caixa Econômica Federal não tem ações na
Bolsa; a que existe é a Caixa Seguridade (CXSE3).

