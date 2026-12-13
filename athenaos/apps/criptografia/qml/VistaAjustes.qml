import QtQuick

// Ajustes do cofre forte (aberto): quando trancar, chaves, chip, proteções extras, cópia de segurança, treino, código
Item {
    id: v
    property var cofre: null
    property var d: ({})
    signal pedir(var p)          // abre a FolhaPedido
    signal mostrarCodigo(string codigo)
    signal voltar()
    implicitHeight: colunas.implicitHeight + 60
    function atualizar() { if (cofre) d = Fortes.detalhes(cofre.id) }
    onCofreChanged: atualizar()
    onVisibleChanged: if (visible) atualizar()
    Connections { target: Fortes; function onResultado(acao, ok, dado) { v.atualizar() } }
    readonly property var opcoesParado: [5, 15, 30, 60, 0]
    readonly property var opcoesTreino: ["semana", "mes", "trimestre", "nunca"]
    readonly property var nomesTreino: ["Toda semana", "Todo mês", "A cada 3 meses", "Nunca"]
    function textoParado(m) { return m === 0 ? "Nunca" : m === 60 ? "1 hora" : m + " minutos" }

    component Combo: Rectangle {
        id: cb
        property string texto
        signal clicado()
        width: tc.implicitWidth + 34; height: 26; radius: 7
        color: Tema.seg
        Text { id: tc; x: 12; anchors.verticalCenter: parent.verticalCenter; text: cb.texto; font { family: Tema.fonte; pixelSize: 13; weight: 500 } color: Tema.tx }
        Simbolo { anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter } nome: "chevron"; tamanho: 14; cor: Tema.tx2; rotation: 90 }
        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: cb.clicado() }
    }
    component Rotulo: Texto { tamanho: 11; peso: 600; cor: Tema.tx3; leftPadding: 14 }
    component LinhaIcone: Item {
        id: li
        property string simbolo
        property color cor
        property string titulo
        property string sub
        property bool ultima: false
        default property alias direita: dl.data
        width: parent ? parent.width : 0; height: 50
        Rectangle { id: q; x: 14; anchors.verticalCenter: parent.verticalCenter; width: 26; height: 26; radius: 7; color: li.cor
            Simbolo { anchors.centerIn: parent; nome: li.simbolo; tamanho: 16; cor: "#FFFFFF" } }
        Column {
            anchors { left: q.right; leftMargin: 10; right: dl.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
            spacing: 1
            Text { width: parent.width; elide: Text.ElideRight; text: li.titulo; font { family: Tema.fonte; pixelSize: 13; weight: 500 } color: Tema.tx }
            Texto { width: parent.width; elide: Text.ElideRight; text: li.sub; tamanho: 11.5; cor: Tema.tx3; visible: li.sub !== "" }
        }
        Row { id: dl; anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter } spacing: 8 }
        Rectangle { visible: !li.ultima; anchors { left: parent.left; right: parent.right; bottom: parent.bottom } height: 1; color: Tema.linha }
    }
    component Link: Text {
        id: lk
        property color c: "#3478F6"
        signal clicado()
        font { family: Tema.fonte; pixelSize: 13; weight: 500 }
        color: c
        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: lk.clicado() }
    }

    Row {
        id: colunas
        x: 0; y: 18
        width: parent.width
        spacing: 20
        // ── coluna 1
        Column {
            width: (parent.width - 20) / 2
            spacing: 6
            Rotulo { text: "TRANCAR SOZINHO" }
            Cartao {
                Linha { titulo: "Ao bloquear a tela"; Chave { ligada: v.cofre && v.cofre.trancarTela !== false; onAlternada: (l) => Fortes.ajustar(v.cofre.id, "trancarTela", l) } }
                Linha { titulo: "Ao suspender ou desligar"; Chave { ligada: v.cofre && v.cofre.trancarSuspender !== false; onAlternada: (l) => Fortes.ajustar(v.cofre.id, "trancarSuspender", l) } }
                Linha { titulo: "Ao tirar a chave física"; Chave { ligada: v.cofre && v.cofre.trancarChave !== false; onAlternada: (l) => Fortes.ajustar(v.cofre.id, "trancarChave", l) } }
                Linha {
                    titulo: "Depois de parado"; ultima: true
                    Combo {
                        id: cParado
                        texto: v.cofre ? v.textoParado(v.cofre.trancarApos) : ""
                        onClicado: Tema.pedirMenu(cParado, v.opcoesParado.map(m => v.textoParado(m)), v.opcoesParado.indexOf(v.cofre.trancarApos),
                                                  (i) => Fortes.ajustar(v.cofre.id, "trancarApos", v.opcoesParado[i]))
                    }
                }
            }
            Item { width: 1; height: 12 }
            Rotulo { text: "CHAVES" }
            Cartao {
                Repeater {
                    model: v.d.chaves || []
                    delegate: LinhaChave {
                        required property var modelData
                        tipo: modelData.tipo
                        nome: modelData.nome
                        sub: modelData.papel + (modelData.usada ? " · usada " + modelData.usada : "")
                        Link {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Remover"; c: "#FF3B30"
                            visible: (v.d.chaves || []).length > 1
                            onClicado: v.pedir({ titulo: "Remover “" + modelData.nome + "”?", texto: "Ela deixa de abrir o cofre. Se for um pendrive conectado, o arquivo da chave é apagado dele.",
                                                 semSenha: true, botao: "Remover", perigo: true, acao: "chave",
                                                 faz: () => { Fortes.removerChave(v.cofre.id, modelData.id); return "" } })
                        }
                    }
                }
                LinhaChave {
                    visible: Fortes.temChip
                    tipo: "chip"; nome: "Este computador"; sub: "chip de segurança"
                    Chave {
                        anchors.verticalCenter: parent.verticalCenter
                        ligada: !!v.d.chip
                        onAlternada: (l) => v.pedir({ titulo: l ? "Ligar o chip de segurança" : "Desligar o chip de segurança",
                                                      texto: (l ? "O cofre passa a abrir só neste computador (ou com o código de recuperação). " : "O cofre volta a abrir em qualquer computador com a senha e a chave. ")
                                                             + "Conecte todas as chaves cadastradas.",
                                                      botao: l ? "Ligar" : "Desligar", acao: "chip", faz: (s) => { Fortes.mudarChip(v.cofre.id, s, l); return "" } })
                    }
                }
                Item {
                    id: adChave
                    width: parent.width; height: 36
                    Link {
                        x: 14; anchors.verticalCenter: parent.verticalCenter
                        text: "Adicionar chave…"
                        onClicado: v.pedir({ titulo: "Adicionar chave física", texto: "Digite a senha (com uma chave já cadastrada conectada) e escolha a chave nova.", chaves: true,
                                             botao: "Adicionar", acao: "chave",
                                             faz: (s, ex, ch) => { if (!ch.length) return "Escolha a chave nova."; Fortes.adicionarChave(v.cofre.id, s, ch[0]); return "" } })
                    }
                }
            }
        }
        // ── coluna 2
        Column {
            width: (parent.width - 20) / 2
            spacing: 6
            Rotulo { text: "PROTEÇÕES EXTRAS" }
            Cartao {
                LinhaIcone {
                    simbolo: "camadas"; cor: "#32ADE6"; titulo: "Cofre escondido"; sub: "outra senha, outro conteúdo"
                    Acao {
                        secundario: true; texto: "Configurar…"
                        onClicado: v.pedir({ titulo: "Cofre escondido",
                                             texto: "Uma segunda senha abre outro cofre, escondido na reserva deste. Ninguém consegue provar que ele existe. Use uma senha bem diferente (10 caracteres ou mais) e não esqueça: ela não fica anotada em lugar nenhum.",
                                             extras: [{ dica: "Senha do cofre escondido", segredo: true }, { dica: "Repita a senha do cofre escondido", segredo: true }],
                                             botao: "Criar", acao: "escondido",
                                             faz: (s, ex) => { if (ex[0] !== ex[1]) return "As senhas do cofre escondido não são iguais."; Fortes.configurarEscondido(v.cofre.id, s, ex[0]); return "" } })
                    }
                }
                LinhaIcone {
                    simbolo: "alerta"; cor: "#FF3B30"; titulo: "Senha de pânico"; sub: "apaga o cofre para sempre"; ultima: true
                    Chave {
                        ligada: !!v.d.panico
                        onAlternada: (l) => l ? v.pedir({ titulo: "Senha de pânico",
                                                          texto: "Digitada no lugar da senha, ela apaga as fechaduras do cofre e responde como senha errada. Só o código de recuperação abre depois. Precisa ser bem diferente da senha do cofre.",
                                                          extras: [{ dica: "Senha de pânico", segredo: true }, { dica: "Repita a senha de pânico", segredo: true }],
                                                          botao: "Ligar", perigo: true, acao: "panico",
                                                          faz: (s, ex) => { if (ex[0] !== ex[1]) return "As senhas de pânico não são iguais."; Fortes.definirPanico(v.cofre.id, s, ex[0]); return "" } })
                                              : Fortes.desligarPanico(v.cofre.id)
                    }
                }
            }
            Item { width: 1; height: 12 }
            Rotulo { text: "CÓPIA DE SEGURANÇA" }
            Cartao {
                LinhaIcone {
                    id: lCopia
                    simbolo: "hd"; cor: "#34C759"
                    titulo: v.cofre && v.cofre.copiaNome ? "HD externo “" + v.cofre.copiaNome + "”" : "Nenhum HD escolhido"
                    sub: v.cofre && v.cofre.copiaTexto ? "última cópia: " + v.cofre.copiaTexto : "a cópia continua embaralhada"
                    Acao {
                        secundario: true
                        texto: v.cofre && v.cofre.copiaNome ? "Trocar…" : "Escolher…"
                        ativo: Fortes.discos.length > 0
                        onClicado: Tema.pedirMenu(lCopia, Fortes.discos.map(d => d.nome), -1, (i) => Fortes.definirCopia(v.cofre.id, Fortes.discos[i].raiz, Fortes.discos[i].nome))
                    }
                }
                LinhaIcone {
                    simbolo: "treino"; cor: "#AF52DE"; titulo: "Treino da senha"; sub: "confere se você lembra"; ultima: true
                    Combo {
                        id: cTreino
                        texto: v.cofre ? v.nomesTreino[Math.max(0, v.opcoesTreino.indexOf(v.cofre.treino || "mes"))] : ""
                        onClicado: Tema.pedirMenu(cTreino, v.nomesTreino, v.opcoesTreino.indexOf(v.cofre.treino || "mes"), (i) => Fortes.ajustar(v.cofre.id, "treino", v.opcoesTreino[i]))
                    }
                }
            }
            Texto { leftPadding: 14; text: "A cópia é feita sozinha ao trancar, se o HD estiver conectado."; tamanho: 11.5; cor: Tema.tx3 }
            Item { width: 1; height: 6 }
            Rotulo { text: "CÓDIGO DE RECUPERAÇÃO" }
            Cartao {
                Item {
                    width: parent.width; height: 50
                    Column {
                        x: 14; anchors.verticalCenter: parent.verticalCenter
                        spacing: 1
                        Text { text: "Criado em " + (v.d.codigoCriado || ""); font { family: Tema.fonte; pixelSize: 13; weight: 500 } color: Tema.tx }
                        Texto { text: "perdeu o papel? gere outro"; tamanho: 11.5; cor: Tema.tx3 }
                    }
                    Acao {
                        anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                        secundario: true; texto: "Gerar novo…"
                        onClicado: v.pedir({ titulo: "Gerar código de recuperação novo", texto: "O código antigo deixa de valer. O novo aparece uma vez só, para anotar.",
                                             botao: "Gerar", acao: "novoCodigo", depois: (c) => v.mostrarCodigo(c),
                                             faz: (s) => { Fortes.novoCodigoRecuperacao(v.cofre.id, s); return "" } })
                    }
                }
            }
        }
    }
}
