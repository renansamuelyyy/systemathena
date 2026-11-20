"""
🩺 Modo sintomas do holograma do corpo (fase 3).

"tô com dor do lado direito da barriga", "minha cabeça está doendo", "torci o tornozelo esquerdo"...
A Athena acha o LUGAR no corpo, mostra a dor pulsando no holograma, mergulha até o que fica
embaixo (órgãos, músculos ou ossos) e abre uma ficha com:
  · o que fica ali · o que pode ser (causas comuns) · o que costuma ajudar
  · ⚠ quando procurar atendimento (sinais de alerta) · SAMU 192
Se a própria frase já tiver um sinal de emergência (dor no peito com falta de ar, rosto torto,
"a pior dor da minha vida"...), a ficha abre com o aviso de emergência na frente.

Tudo local, sem IA. É informação geral: não é diagnóstico e não substitui um médico.
Convenção do modelo 3D: x > 0 = lado ESQUERDO do paciente (como nos exames).
"""
import re
import unicodedata

EMERG = "SAMU 192"

# ---------------------------------------------------------------- tipos de dor (o conteúdo da ficha)
# causes: o que pode ser · tips: o que costuma ajudar · red: procure atendimento se...
KINDS = {
    "abd_dir": {
        "causes": ["Gases ou intestino preso (o mais comum)", "Pedra na vesícula: dor em cima, à direita, depois de comida gordurosa",
                   "Apendicite: costuma começar perto do umbigo e descer para baixo, à direita", "Pedra no rim: cólica forte que vai para as costas ou a virilha"],
        "tips": ["Repouso e comida leve por algumas horas", "Beber água aos poucos", "Bolsa morna na barriga pode aliviar cólica de gases",
                 "Observar se a dor muda de lugar, piora ou vem com febre"],
        "red": ["Dor forte que piora com as horas ou não passa", "Febre, vômitos repetidos ou barriga dura", "Dor que piora ao andar, tossir ou soltar a mão apertada",
                "Pele ou olhos amarelados", "Sangue nas fezes ou no vômito · possibilidade de gravidez"],
    },
    "apendice": {
        "causes": ["Gases ou intestino preso", "Apendicite: dor que começa no umbigo e desce para cá, com enjoo e perda de apetite",
                   "Pedra no rim ou infecção urinária", "Em mulheres: ovário (cisto) ou cólica menstrual"],
        "tips": ["Não tomar laxante enquanto a dor não for explicada", "Repouso e comida leve", "Observar febre, enjoo e se a dor piora ao andar ou pular"],
        "red": ["Dor que fica cada vez mais forte em poucas horas", "Febre, vômitos ou falta de apetite junto", "Dor ao andar, tossir ou ao soltar a mão apertada",
                "Barriga dura · possibilidade de gravidez"],
    },
    "abd_esq": {
        "causes": ["Gases ou intestino preso (o mais comum)", "Gastrite: quando a dor é mais em cima",
                   "Diverticulite: mais comum depois dos 40, embaixo à esquerda", "Pedra no rim: cólica forte que vai para as costas ou a virilha"],
        "tips": ["Comida leve, sem fritura, por algumas horas", "Beber água aos poucos", "Bolsa morna pode aliviar cólica de gases", "Caminhar devagar ajuda a soltar os gases"],
        "red": ["Dor forte que não passa ou piora", "Febre ou vômitos repetidos", "Sangue nas fezes ou fezes pretas", "Barriga dura ou inchada · possibilidade de gravidez"],
    },
    "epigastrio": {
        "causes": ["Azia e refluxo (queimação que sobe)", "Gastrite ou má digestão", "Úlcera no estômago", "Às vezes é o coração: dor aqui com falta de ar ou suor frio é emergência"],
        "tips": ["Refeições menores, mais vezes", "Evitar fritura, café, álcool e refrigerante por uns dias", "Não deitar logo depois de comer (esperar 2–3 h)",
                 "Elevar a cabeceira da cama se piora deitado"],
        "red": ["Dor com falta de ar, suor frio, enjoo ou que vai para o braço ou a mandíbula", "Vômito com sangue ou parecendo borra de café",
                "Fezes pretas (como piche)", "Dor muito forte em faixa, indo para as costas"],
    },
    "umbigo": {
        "causes": ["Gases e cólica intestinal", "Virose (gastroenterite): com diarreia ou vômito", "Começo de apendicite (a dor depois desce para a direita)", "Hérnia no umbigo (um caroço que aparece)"],
        "tips": ["Hidratar bem: água ou soro caseiro aos poucos", "Comida leve", "Bolsa morna para cólica de gases"],
        "red": ["A dor desce para baixo, à direita, e piora", "Febre alta ou vômitos que não param", "Sinais de desidratação: boca seca, pouco xixi, tontura",
                "Caroço no umbigo duro e dolorido que não volta"],
    },
    "hipogastrio": {
        "causes": ["Infecção urinária: ardência e vontade de fazer xixi toda hora", "Cólica menstrual", "Intestino preso ou gases", "Bexiga cheia ou irritada"],
        "tips": ["Beber bastante água", "Não segurar o xixi", "Bolsa morna no pé da barriga (cólica)"],
        "red": ["Febre ou dor nas costas junto (pode ter subido para o rim)", "Sangue na urina", "Não consegue fazer xixi", "Possibilidade de gravidez · dor muito forte de um lado só"],
    },
    "barriga": {
        "causes": ["Gases ou má digestão", "Virose (gastroenterite): com diarreia ou vômito", "Intestino preso", "Algo que fez mal (comida)"],
        "tips": ["Comida leve e pouca quantidade", "Hidratar bem, aos poucos", "Bolsa morna para cólica", "Observar onde a dor fica mais forte"],
        "red": ["Dor forte que não passa ou fica num lugar só (principalmente embaixo, à direita)", "Febre, vômitos que não param ou barriga dura",
                "Sangue nas fezes ou no vômito", "Sinais de desidratação: boca seca, pouco xixi, tontura"],
    },
    "peito": {
        "causes": ["Muscular ou das costelas: piora ao apertar o lugar ou ao se mexer", "Refluxo ou azia: queimação atrás do osso do peito",
                   "Ansiedade: aperto com respiração rápida", "O coração: aperto ou peso no peito — isso precisa ser avaliado"],
        "tips": ["Na dúvida, dor no peito sempre merece avaliação", "Se piora só ao apertar o local ou mexer o braço, tende a ser muscular: repouso",
                 "Não dirigir sozinho se a dor for forte"],
        "red": ["Aperto, peso ou queimação no peito por mais de alguns minutos", "Dor que vai para o braço, a mandíbula ou as costas",
                "Falta de ar, suor frio, enjoo ou desmaio", "Batimento muito rápido ou irregular"],
        "alert": "Dor no peito com aperto, falta de ar ou suor frio é emergência: ligue 192.",
    },
    "cabeca": {
        "causes": ["Dor de cabeça tensional: estresse, postura, tela demais", "Enxaqueca: latejante, com enjoo e incômodo com a luz",
                   "Pouca água, pouco sono ou ficar muito tempo sem comer", "Sinusite: pressão na testa e no rosto"],
        "tips": ["Beber água", "Descansar num lugar escuro e silencioso", "Compressa fria na testa ou morna na nuca",
                 "Se já usa um analgésico comum e não tem contraindicação, seguir a bula"],
        "red": ["A pior dor de cabeça da vida ou que começou de repente, muito forte", "Febre com pescoço duro",
                "Fraqueza ou dormência de um lado, fala enrolada, rosto torto ou confusão", "Depois de uma pancada na cabeça", "Visão dupla ou desmaio"],
    },
    "garganta": {
        "causes": ["Resfriado ou gripe (o mais comum)", "Faringite ou amigdalite", "Refluxo (pior de manhã)", "Ar seco ou falar muito"],
        "tips": ["Gargarejo com água morna e sal", "Bastante líquido; chá morno com mel (não dar mel para bebê)", "Descanso da voz"],
        "red": ["Dificuldade para respirar ou para engolir a própria saliva", "Voz abafada ou babando", "Febre alta por mais de 3 dias", "Inchaço no pescoço"],
    },
    "pescoco": {
        "causes": ["Tensão muscular e postura (celular, computador)", "Torcicolo: dormir de mau jeito", "Estresse"],
        "tips": ["Calor no local por 15–20 minutos", "Alongamento leve, sem forçar", "Pausas na tela; tela na altura dos olhos"],
        "red": ["Pescoço duro com febre e dor de cabeça", "Depois de queda ou acidente", "Formigamento ou fraqueza nos braços", "Dor que não melhora em 1–2 semanas"],
    },
    "lombar": {
        "causes": ["Muscular: esforço, peso ou postura (o mais comum)", "Hérnia de disco: a dor desce pela perna", "Pedra no rim: cólica forte de um lado, indo para a virilha",
                   "Infecção no rim: com febre e ardência ao urinar"],
        "tips": ["Continuar se mexendo de leve: ficar muito parado na cama piora", "Calor no local", "Alongamento leve", "Evitar pegar peso até melhorar"],
        "red": ["Dormência na virilha ou entre as pernas", "Perder o controle do xixi ou das fezes", "Fraqueza nas pernas", "Febre, ou depois de queda forte",
                "Dor que não melhora em repouso, à noite"],
    },
    "costas": {
        "causes": ["Tensão muscular e postura", "Esforço ou mau jeito", "Estresse"],
        "tips": ["Calor no local", "Alongar os ombros e o peito", "Pausas para se mexer"],
        "red": ["Dor nas costas com dor no peito ou falta de ar", "Febre", "Depois de queda forte", "Dor que não melhora em repouso"],
    },
    "rim": {
        "causes": ["Pedra no rim: cólica muito forte que vem em ondas e vai para a virilha", "Infecção no rim: febre, calafrio e ardência ao urinar",
                   "Muscular: piora ao se mexer, melhora em repouso"],
        "tips": ["Beber bastante água", "Calor no local alivia a dor muscular", "Observar a cor da urina"],
        "red": ["Febre ou calafrio", "Sangue na urina", "Vômitos que não deixam beber água", "Dor insuportável"],
    },
    "ombro": {
        "causes": ["Tendinite (manguito rotador): dói ao levantar o braço", "Esforço ou mau jeito", "Postura"],
        "tips": ["Repouso relativo: evitar o movimento que dói", "Gelo 15–20 min nas primeiras 48 h; depois, calor", "Movimentos leves para não travar"],
        "red": ["Ombro esquerdo doendo junto com dor no peito ou falta de ar", "Depois de queda, com deformidade", "Não consegue levantar o braço", "Inchaço, calor e febre"],
    },
    "braco": {
        "causes": ["Esforço muscular", "Tendinite", "Pancada"],
        "tips": ["Repouso relativo", "Gelo 15–20 min nas primeiras 48 h", "Alongamento leve"],
        "red": ["Braço esquerdo doendo com dor no peito, falta de ar ou suor frio", "Fraqueza ou dormência de um lado do corpo", "Deformidade depois de queda"],
    },
    "punho": {
        "causes": ["Tendinite por esforço repetido (teclado, celular)", "Túnel do carpo: formigamento nos dedos, pior à noite", "Entorse (mau jeito)"],
        "tips": ["Pausas e alongamento das mãos", "Gelo 15–20 min", "Punho reto ao digitar"],
        "red": ["Deformidade ou inchaço grande depois de queda", "Dormência que não passa ou perda de força", "Pele fria ou roxa"],
    },
    "joelho": {
        "causes": ["Sobrecarga: escada, agachar, corrida", "Tendinite patelar (abaixo da patela)", "Entorse ou menisco (depois de torcer)", "Desgaste (artrose), mais comum com a idade"],
        "tips": ["Repouso relativo: evitar escada e agachar", "Gelo 15–20 min, 3 vezes ao dia", "Elevar a perna", "Fortalecer a coxa quando melhorar"],
        "red": ["Inchaço grande e rápido depois de uma torção", "Não consegue apoiar o peso", "Joelho travado", "Vermelho e quente, com febre"],
    },
    "tornozelo": {
        "causes": ["Entorse (torção) — o mais comum", "Tendinite", "Pancada"],
        "tips": ["Repouso e gelo 15–20 min a cada 2–3 h", "Perna elevada", "Faixa de compressão leve (sem apertar demais)"],
        "red": ["Não consegue dar 4 passos", "Deformidade ou osso aparente", "Dormência, pé frio ou roxo", "Dor forte no osso do lado do tornozelo"],
    },
    "panturrilha": {
        "causes": ["Câimbra", "Esforço ou distensão muscular", "Trombose (TVP): inchada, quente e vermelha — precisa ser avaliada"],
        "tips": ["Alongar a panturrilha devagar (câimbra)", "Beber água", "Massagem leve se for câimbra"],
        "red": ["Panturrilha inchada, quente ou vermelha de um lado só", "Depois de viagem longa, cirurgia ou repouso prolongado", "Falta de ar junto: emergência"],
    },
    "virilha": {
        "causes": ["Distensão muscular (esporte)", "Hérnia inguinal: caroço que aparece ao fazer força", "Pedra no rim (a dor desce para a virilha)"],
        "tips": ["Repouso relativo", "Gelo nos primeiros dias", "Evitar pegar peso"],
        "red": ["Caroço duro e dolorido que não volta", "Vômitos junto", "Dor muito forte de repente"],
    },
}

# ---------------------------------------------------------------- lugares (onde fica no corpo)
# rx: como a pessoa fala do lugar · side: 'r'/'l'/None (lado do paciente) · kind: o conteúdo da ficha
# pts: pontos na pele (x>0 = esquerda) · r: tamanho da área · view: giro da câmera · layer/names: o que fica embaixo
_R, _L = "direito", "esquerdo"
AREAS = [
    # barriga: lado direito
    dict(key="abd_dir_sup", rx=r"(?:lado\s+direito|direita).{0,30}(?:em\s+cima|de\s+cima|parte\s+de\s+cima|alto)|(?:em\s+cima|parte\s+de\s+cima).{0,25}(?:lado\s+direito|direit)|(?:debaixo|embaixo|abaixo)\s+das\s+costelas.{0,20}direit|costela\s+direita|f[íi]gado|ves[íi]cula",
         kind="abd_dir", title="Dor em cima, do lado direito da barriga", where="Logo abaixo das costelas, à direita", pts=[[-0.08, 1.15, 0.092]], r=0.065, view=-0.4,
         layer="orgaos", names=["Fígado", "Vesícula biliar"], under="o fígado e a vesícula biliar"),
    dict(key="abd_dir_inf", rx=r"(?:lado\s+direito|direita).{0,30}(?:embaixo|em\s+baixo|de\s+baixo|parte\s+de\s+baixo|p[ée]\s+da\s+barriga)|(?:embaixo|parte\s+de\s+baixo).{0,25}direit|ap[êe]ndice|virilha\s+direita.{0,20}barriga",
         kind="apendice", title="Dor embaixo, do lado direito da barriga", where="Embaixo, à direita, entre o umbigo e o osso do quadril", pts=[[-0.085, 0.955, 0.088]], r=0.06, view=-0.3,
         layer="orgaos", names=["Apêndice", "Intestino grosso"], under="o apêndice e o começo do intestino grosso"),
    dict(key="abd_dir", rx=r"(?:lado\s+direito|direita)\s+(?:da|de|do)\s+(?:minha\s+)?(?:barriga|abd[ôo]men|abdome|ventre|est[ôo]mago)|(?:barriga|abd[ôo]men|abdome)\s+(?:do\s+lado\s+)?direit",
         kind="abd_dir", title="Dor do lado direito da barriga", where="No lado direito do abdome", pts=[[-0.085, 1.06, 0.093]], r=0.085, view=-0.35,
         layer="orgaos", names=["Fígado", "Vesícula biliar", "Apêndice", "Intestino grosso"], under="o fígado, a vesícula, o intestino grosso e o apêndice"),
    # barriga: lado esquerdo
    dict(key="abd_esq_inf", rx=r"(?:lado\s+esquerdo|esquerda).{0,30}(?:embaixo|em\s+baixo|de\s+baixo|parte\s+de\s+baixo|p[ée]\s+da\s+barriga)|(?:embaixo|parte\s+de\s+baixo).{0,25}esquerd",
         kind="abd_esq", title="Dor embaixo, do lado esquerdo da barriga", where="Embaixo, à esquerda, acima do osso do quadril", pts=[[0.085, 0.955, 0.088]], r=0.06, view=0.3,
         layer="orgaos", names=["Intestino grosso", "Intestino delgado"], under="o intestino grosso (cólon) e o delgado"),
    dict(key="abd_esq_sup", rx=r"(?:lado\s+esquerdo|esquerda).{0,30}(?:em\s+cima|de\s+cima|parte\s+de\s+cima|alto)|(?:em\s+cima|parte\s+de\s+cima).{0,25}(?:lado\s+esquerdo|esquerd)|(?:debaixo|embaixo|abaixo)\s+das\s+costelas.{0,20}esquerd|costela\s+esquerda|ba[çc]o",
         kind="abd_esq", title="Dor em cima, do lado esquerdo da barriga", where="Logo abaixo das costelas, à esquerda", pts=[[0.08, 1.15, 0.092]], r=0.065, view=0.4,
         layer="orgaos", names=["Estômago", "Baço", "Pâncreas"], under="o estômago, o baço e a cauda do pâncreas"),
    dict(key="abd_esq", rx=r"(?:lado\s+esquerdo|esquerda)\s+(?:da|de|do)\s+(?:minha\s+)?(?:barriga|abd[ôo]men|abdome|ventre)|(?:barriga|abd[ôo]men|abdome)\s+(?:do\s+lado\s+)?esquerd",
         kind="abd_esq", title="Dor do lado esquerdo da barriga", where="No lado esquerdo do abdome", pts=[[0.085, 1.06, 0.093]], r=0.085, view=0.35,
         layer="orgaos", names=["Estômago", "Baço", "Intestino grosso"], under="o estômago, o baço e o intestino grosso"),
    # barriga: meio
    dict(key="umbigo", rx=r"umbigo|meio\s+da\s+barriga",
         kind="umbigo", title="Dor em volta do umbigo", where="No meio da barriga, em volta do umbigo", pts=[[0.0, 1.04, 0.114]], r=0.06, view=0.0,
         layer="orgaos", names=["Intestino delgado"], under="o intestino delgado"),
    dict(key="hipogastrio", rx=r"p[ée]\s+da\s+barriga|baixo\s+ventre|embaixo\s+do\s+umbigo|abaixo\s+do\s+umbigo|bexiga|c[óo]lica\s+menstrual|ao\s+(?:fazer\s+xixi|urinar)|xixi",
         kind="hipogastrio", title="Dor no pé da barriga", where="Embaixo do umbigo, acima do púbis", pts=[[0.0, 0.925, 0.093]], r=0.06, view=0.0,
         layer="orgaos", names=["Bexiga", "Intestino grosso"], under="a bexiga e o fim do intestino grosso"),
    dict(key="epigastrio", rx=r"boca\s+do\s+est[ôo]mago|est[ôo]mago|azia|queima[çc][ãa]o|em\s+cima\s+do\s+umbigo|acima\s+do\s+umbigo|gastrite|refluxo",
         kind="epigastrio", title="Dor na boca do estômago", where="No meio, logo abaixo do osso do peito (epigástrio)", pts=[[0.0, 1.165, 0.11]], r=0.065, view=0.15,
         layer="orgaos", names=["Estômago", "Pâncreas"], under="o estômago e o pâncreas (logo acima fica o coração)"),
    dict(key="barriga", rx=r"barriga|abd[ôo]men|abdome|abdominal|c[óo]lica|ventre|gases",
         kind="barriga", title="Dor de barriga", where="No abdome, entre as costelas e o quadril", pts=[[0.0, 1.06, 0.112]], r=0.11, view=0.0,
         layer="orgaos", names=["Estômago", "Intestino delgado", "Intestino grosso"], under="o estômago e os intestinos"),
    # tronco de cima
    dict(key="peito", rx=r"peito|t[óo]rax|cora[çc][ãa]o|esterno",
         kind="peito", title="Dor no peito", where="No meio do peito, atrás do esterno", pts=[[0.02, 1.29, 0.104]], r=0.08, view=0.2,
         layer="orgaos", names=["Coração", "Pulmão direito", "Pulmão esquerdo"], under="o coração e os pulmões", sidepts={"r": [[-0.07, 1.29, 0.099]], "l": [[0.065, 1.29, 0.1]]}),
    dict(key="garganta", rx=r"garganta|engolir|am[íi]gdala",
         kind="garganta", title="Dor de garganta", where="Na frente do pescoço", pts=[[0.0, 1.475, 0.052]], r=0.04, view=-0.3,
         layer="orgaos", names=["Traqueia e brônquios", "Esôfago", "Tireoide"], under="a traqueia, o esôfago e a tireoide"),
    dict(key="cabeca", rx=r"cabe[çc]a|enxaqueca|t[êe]mpora|testa|cr[âa]nio",
         kind="cabeca", title="Dor de cabeça", where="Na cabeça", pts=[[0.0, 1.68, 0.083]], r=0.085, view=-0.6,
         layer="orgaos", names=["Cérebro"], under="o cérebro (ele mesmo não sente dor: dói o que fica em volta)"),
    dict(key="pescoco", rx=r"nuca|pesco[çc]o|torcicolo|cervical",
         kind="pescoco", title="Dor no pescoço", where="Na nuca e no pescoço", pts=[[0.0, 1.5, -0.064]], r=0.06, view=3.1416,
         layer="musculos", names=["Trapézio direito", "Trapézio esquerdo", "Esternocleidomastoideo direito", "Esternocleidomastoideo esquerdo"], under="o trapézio e os músculos do pescoço"),
    # costas
    dict(key="rim", rx=r"\brim\b|\brins\b|renal|(?:costas|lombar).{0,20}(?:lado\s+)?(?:direit|esquerd)|(?:lado\s+)?(?:direit|esquerd)\w*\s+(?:das|da)\s+(?:costas|lombar)",
         kind="rim", title="Dor nas costas, de um lado", where="Nas costas, na altura das últimas costelas", pts=[[-0.085, 1.09, -0.066], [0.085, 1.09, -0.066]], r=0.06, view=3.1416,
         layer="orgaos", names=["Rim direito", "Rim esquerdo"], under="o rim", side_names=True),
    dict(key="costas", rx=r"(?:meio|alto|parte\s+de\s+cima)\s+das\s+costas|entre\s+as\s+esc[áa]pulas|omoplata|esc[áa]pula",
         kind="costas", title="Dor no meio das costas", where="Entre as escápulas", pts=[[0.0, 1.3, -0.105]], r=0.08, view=3.1416,
         layer="musculos", names=["Trapézio direito", "Trapézio esquerdo", "Infraespinal direito", "Infraespinal esquerdo"], under="o trapézio e os músculos das escápulas"),
    dict(key="lombar", rx=r"lombar|fim\s+das\s+costas|parte\s+de\s+baixo\s+das\s+costas|costas\s+embaixo|coluna|ci[áa]tico|dor\s+nas\s+costas|costas",
         kind="lombar", title="Dor nas costas (lombar)", where="Na parte de baixo das costas", pts=[[0.0, 1.0, -0.102]], r=0.08, view=3.1416,
         layer="musculos", names=["Eretor da espinha direito", "Eretor da espinha esquerdo", "Fáscia toracolombar"], under="os músculos eretores da espinha e a fáscia toracolombar (mais fundo: a coluna e os rins)"),
    # membros (com lado)
    dict(key="ombro", rx=r"ombros?", kind="ombro", title="Dor no ombro", where="No ombro", pts=[[-0.19, 1.385, 0.055], [0.19, 1.385, 0.055]], r=0.06, view=0.0,
         layer="musculos", names=["Deltoide direito", "Deltoide esquerdo"], under="o deltoide (e, por dentro, o manguito rotador)", side_names=True, sideview={"r": -0.6, "l": 0.6}),
    dict(key="punho", rx=r"punhos?|pulsos?|m[ãa]os?|dedos?\s+da\s+m[ãa]o", kind="punho", title="Dor no punho", where="No punho", pts=[[-0.272, 0.905, 0.028], [0.272, 0.905, 0.028]], r=0.045, view=0.0,
         titles=[(r"m[ãa]os?|dedos?", "Dor na mão")], layer="musculos", names=["Tendões do punho direito", "Tendões do punho esquerdo", "Flexores do antebraço direito", "Flexores do antebraço esquerdo"], under="os tendões do punho e os flexores do antebraço", side_names=True,
         sideview={"r": -0.35, "l": 0.35}),
    dict(key="braco", rx=r"bra[çc]os?|cotovelos?|antebra[çc]o", kind="braco", title="Dor no braço", titles=[(r"cotovelos?", "Dor no cotovelo"), (r"antebra[çc]o", "Dor no antebraço")], where="No braço", pts=[[-0.215, 1.25, 0.042], [0.215, 1.25, 0.042]], r=0.07, view=0.0,
         layer="musculos", names=["Bíceps direito", "Bíceps esquerdo", "Tríceps direito", "Tríceps esquerdo"], under="o bíceps e o tríceps", side_names=True, sideview={"r": -0.45, "l": 0.45}),
    dict(key="joelho", rx=r"joelhos?|patela|menisco", kind="joelho", title="Dor no joelho", where="No joelho", pts=[[-0.098, 0.5, 0.065], [0.098, 0.5, 0.065]], r=0.055, view=0.0,
         layer="esqueleto", names=["Patela direita", "Patela esquerda", "Fêmur direito", "Fêmur esquerdo", "Tíbia direita", "Tíbia esquerda"], under="a patela, o fim do fêmur e o começo da tíbia",
         side_names=True, sideview={"r": -0.25, "l": 0.25}, focus_names=["Patela direita", "Patela esquerda"]),
    dict(key="tornozelo", rx=r"tornozelos?|torci\s+o\s+p[ée]|p[ée]\s+torcido|torcer\s+o\s+p[ée]|calcanhar|\bp[ée]s?\b", kind="tornozelo", title="Dor no tornozelo", titles=[(r"tornozel|torci|tor[çc]", "Dor no tornozelo"), (r"calcanhar", "Dor no calcanhar"), (r"p[ée]s?\b", "Dor no pé")],
         where="No tornozelo", pts=[[-0.1, 0.1, 0.021], [0.1, 0.1, 0.021]], r=0.05, view=0.0, layer="esqueleto",
         names=["Ossos do pé direito", "Ossos do pé esquerdo", "Fíbula direita", "Fíbula esquerda"], under="os ossos do tornozelo e o fim da fíbula", side_names=True,
         sideview={"r": -0.5, "l": 0.5}, focus_names=["Ossos do pé direito", "Ossos do pé esquerdo"]),
    dict(key="panturrilha", rx=r"panturrilhas?|batata\s+da\s+perna|c[ãâa]imbra", kind="panturrilha", title="Dor na panturrilha", where="Atrás da perna, entre o joelho e o tornozelo",
         pts=[[-0.1, 0.36, -0.074], [0.1, 0.36, -0.074]], r=0.06, view=3.1416, layer="musculos",
         names=["Gastrocnêmio direito", "Gastrocnêmio esquerdo", "Sóleo direito", "Sóleo esquerdo"], under="o gastrocnêmio e o sóleo (e as veias profundas da perna)", side_names=True),
    dict(key="virilha", rx=r"virilhas?|ing[üu]inal", kind="virilha", title="Dor na virilha", where="Na dobra entre a barriga e a coxa", pts=[[-0.075, 0.89, 0.085], [0.075, 0.89, 0.085]], r=0.05, view=0.0,
         layer="musculos", names=["Ligamento inguinal direito", "Ligamento inguinal esquerdo", "Adutores direitos", "Adutores esquerdos"], under="o ligamento inguinal e os adutores", side_names=True,
         sideview={"r": -0.3, "l": 0.3}),
    dict(key="perna", rx=r"pernas?|coxas?|canelas?", kind="joelho", title="Dor na perna", titles=[(r"coxas?", "Dor na coxa"), (r"canelas?", "Dor na canela")], where="Na perna", pts=[[-0.1, 0.7, 0.06], [0.1, 0.7, 0.06]], r=0.09, view=0.0,
         layer="musculos", names=["Reto femoral direito", "Reto femoral esquerdo", "Vasto lateral direito", "Vasto lateral esquerdo", "Vasto medial direito", "Vasto medial esquerdo"],
         under="o quadríceps", side_names=True, sideview={"r": -0.3, "l": 0.3}),
]

# ---------------------------------------------------------------- reconhecer a frase
SYMPTOM_RE = re.compile(r"\b(?:dor|dores|doendo|d[óo]i|doi|doem|dolorid[oa]s?|pontadas?|fisgadas?|queima[çc][ãa]o|ardendo|ard[êe]ncia|c[óo]licas?|latejando|lateja|"
                        r"incomodando|inc[ôo]modo|azia|enxaqueca|torcicolo|torci|tor[çc]ão|c[ãâa]imbras?|machuquei|travou|travad[oa])\b", re.I)
PERSONAL_RE = re.compile(r"\b(?:t[ôo]|to|tou|estou|t[áa]|est[áa]|estava|sinto|sentindo|senti|tenho|tive|minha|meu|minhas|meus|me|comigo|"
                         r"m[ãa]e|pai|filh[oa]|esposa|marido|namorad[oa]|av[óô]|irm[ãa]o?|amig[oa]|ele|ela)\b", re.I)
NOT_SYMPTOM_RE = re.compile(r"\b(?:dor\s+de\s+cotovelo|dor\s+de\s+cabe[çc]a\s+(?:pra|para)\s+(?:mim|voc[êe]|ele|ela|n[óo]s)|uma\s+dor\s+de\s+cabe[çc]a\s+(?:esse|essa|isso)|"
                            r"m[úu]sica|letra|filme|livro|s[ée]rie|banda|[áa]lbum|poema|playlist|^\s*(?:athena[,!:]?\s+)?(?:toca|toque|tocar|coloca|coloque|bota|p[õo]e|pesquisa|busca|procura)\b|"
                            r"o\s+que\s+(?:causa|é|significa)|por\s*que\s+(?:d[óo]i|sentimos|a\s+gente)|como\s+(?:funciona|tratar|curar)\s+a?\s*dor\b)", re.I)

# sinais de emergência na própria frase → a ficha abre com o aviso de 192 na frente
URGENT = [
    ("peito", re.compile(r"falta\s+de\s+ar|n[ãa]o\s+consigo\s+respirar|sem\s+ar|bra[çc]o\s+esquerdo|mand[íi]bula|queixo|suor\s+frio|suando\s+frio|aperto|apertando|press[ãa]o\s+no\s+peito|"
                         r"peso\s+no\s+peito|desmai|enjo|n[áa]usea|v[ôo]mit", re.I),
     "Dor no peito com esses sinais pode ser infarto. Ligue 192 (SAMU) agora. Não vá dirigindo."),
    ("epigastrio", re.compile(r"falta\s+de\s+ar|suor\s+frio|bra[çc]o\s+esquerdo|mand[íi]bula|desmai", re.I),
     "Dor na boca do estômago com falta de ar, suor frio ou dor no braço pode ser o coração. Ligue 192 (SAMU) agora."),
    ("cabeca", re.compile(r"pior\s+dor|de\s+repente|s[úu]bit|muito\s+forte\s+de\s+repente|pesco[çc]o\s+(?:duro|r[íi]gido|travado)|desmai|confus|vis[ãa]o\s+(?:dupla|turva|emba[çc]ada)|"
                          r"bati\s+a\s+cabe[çc]a|pancada|ca[íi]", re.I),
     "Esse tipo de dor de cabeça precisa de atendimento agora. Ligue 192 (SAMU) ou vá a um pronto-socorro."),
    ("panturrilha", re.compile(r"falta\s+de\s+ar|n[ãa]o\s+consigo\s+respirar|dor\s+no\s+peito", re.I),
     "Panturrilha doendo com falta de ar pode ser um coágulo no pulmão. Ligue 192 (SAMU) agora."),
    ("*", re.compile(r"fala\s+enrolad|boca\s+torta|rosto\s+torto|n[ãa]o\s+consigo\s+(?:mexer|falar)|fraqueza\s+(?:de|num|em\s+um)\s+lado|dorm[êe]ncia\s+(?:de|num|em\s+um)\s+lado|"
                     r"metade\s+do\s+corpo", re.I),
     "Esses são sinais de AVC. Ligue 192 (SAMU) agora e anote a hora em que começou."),
    ("*", re.compile(r"desmaiei|desmaiou|desmaiando|n[ãa]o\s+consigo\s+respirar|convuls|vomitando\s+sangue|v[ôo]mito\s+com\s+sangue|sangrando\s+muito|fezes\s+pretas", re.I),
     "Isso é sinal de emergência. Ligue 192 (SAMU) agora ou vá a um pronto-socorro."),
]
STRONG_RE = re.compile(r"muito\s+forte|insuport[áa]vel|horr[íi]vel|n[ãa]o\s+aguento|10\s+de\s+10|demais|absurd", re.I)


def _norm(t: str) -> str:
    return unicodedata.normalize("NFC", t or "")


def _side(t: str) -> str | None:
    r = re.search(r"\bdireit[oa]s?\b", t, re.I)
    l = re.search(r"\besquerd[oa]s?\b", t, re.I)
    if r and not l:
        return "r"
    if l and not r:
        return "l"
    return None


def parse(text: str) -> dict | None:
    """Frase de sintoma com lugar → dados da ficha + da animação. Sem lugar → pergunta onde dói."""
    t = _norm(text).strip()
    if not t or len(t) > 160 or not SYMPTOM_RE.search(t) or NOT_SYMPTOM_RE.search(t):
        return None
    starts = re.match(r"^\s*(?:athena[,!:]?\s+)?(?:ai+|ui+|nossa|socorro|aff)?[,!.\s]*(?:dor|d[óo]i|azia|enxaqueca|torcicolo|c[óo]lica|c[ãâa]imbra|torci|pontada|queima[çc][ãa]o)\b", t, re.I)
    if not starts and not PERSONAL_RE.search(t):
        return None
    for a in AREAS:
        if re.search(r"(?:" + a["rx"] + r")", t, re.I):
            return build(a, t)
    # sintoma sem lugar: "tô com dor", "tá doendo muito"
    if re.search(r"\b(?:dor|doendo|d[óo]i)\b", t, re.I) and len(t) < 60:
        return {"action": "symptom_where"}
    return None


def build(a: dict, t: str) -> dict:
    side = _side(t)
    pts, names, view = a["pts"], list(a["names"]), a.get("view", 0.0)
    title, where = a["title"], a["where"]
    for rx, tt in a.get("titles") or []:
        if re.search(r"\b(?:" + rx + r")", t, re.I):
            title = tt
            break
    focus_names = list(a.get("focus_names") or names)
    if a.get("sidepts") and side:
        pts = a["sidepts"][side]
        title += " (lado " + ("direito" if side == "r" else "esquerdo") + ")"
    if a.get("side_names"):
        if side:
            keep = (lambda n: not re.search(r"\besquerd", n)) if side == "r" else (lambda n: not re.search(r"\bdireit", n))
            names = [n for n in names if keep(n)]
            focus_names = [n for n in focus_names if keep(n)]
            pts = [p for p in pts if (p[0] < 0) == (side == "r")] or pts
            lado = "direito" if side == "r" else "esquerdo"
            if a["key"] in ("punho", "joelho", "tornozelo", "ombro", "braco", "virilha", "rim", "perna", "panturrilha"):
                fem = re.search(r"\b(?:na|da)\s+\S+$", title)      # "Dor na coxa" → direita
                title += " " + (lado[:-1] + "a" if fem else lado)
            view = (a.get("sideview") or {}).get(side, view) if a["key"] != "rim" else 3.1416 + (0.45 if side == "r" else -0.45)
            if a["key"] == "rim":
                title, where = "Dor nas costas, do lado " + lado, "Nas costas, do lado " + lado + ", na altura das últimas costelas"
    k = KINDS[a["kind"]]
    urgent = ""
    for kind, rx, msg in URGENT:
        if (kind == "*" or kind == a["kind"]) and rx.search(t):
            urgent = msg
            break
    # (os ângulos acima foram escritos com o sinal trocado em relação à câmera: + gira o lado DIREITO do paciente para a frente)
    out = {"action": "symptom", "key": a["key"], "title": title, "where": where, "under": a["under"],
           "pts": pts, "r": a["r"], "view": -view, "layer": a["layer"], "names": names, "focus": focus_names,
           "causes": k["causes"], "tips": k["tips"], "red": k["red"], "alert": k.get("alert", ""),
           "urgent": urgent, "strong": bool(STRONG_RE.search(t)), "emerg": EMERG}
    return out


def line(s: dict, mode: str = "bom") -> str:
    """A resposta no chat (curta: a ficha no holograma tem o resto)."""
    if s.get("action") == "symptom_where":
        return {"evil": "Onde dói, humano? Aponta aí que eu te mostro no holograma.",
                "medio": "Onde tá doendo, Senhor? Me fala o lugar que eu mostro no holograma. 🩺"}.get(
            mode, "Onde está doendo, Senhor? Me diga o lugar que eu mostro no holograma. 🩺")
    parts = []
    if s.get("urgent"):
        parts.append("⚠️ " + s["urgent"])
    head = {"medio": "Mostrei no holograma, Senhor. ", "evil": "Achei o lugar no seu corpinho, Senhor. "}.get(mode, "Mostrei no holograma, Senhor. ")
    parts.append(head + f"{s['where']}: aí ficam {s['under']}.")
    causes = [re.split(r"[:(—]", c)[0].strip().rstrip(".") for c in s["causes"][:3]]
    causes = [c[0].lower() + c[1:] for c in causes]
    parts.append("Pode ser: " + "; ".join(causes) + ".")
    if not s.get("urgent"):
        if s.get("alert"):
            parts.append("⚠️ " + s["alert"])
        else:
            parts.append(f"⚠️ Procure atendimento se: {s['red'][0][0].lower() + s['red'][0][1:]}; ou {s['red'][1][0].lower() + s['red'][1][1:]}.")
        if s.get("strong"):
            parts.append("Como a dor está muito forte, o melhor é ser avaliado hoje.")
    parts.append("Na ficha ao lado tem o que costuma ajudar. Não é diagnóstico: na dúvida, procure um médico.")
    return " ".join(parts)
