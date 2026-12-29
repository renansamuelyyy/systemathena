import QtQuick
import "file:///usr/share/plasma/plasmoids/org.athena.widgets/contents/ui/Grade.js" as Grade

// Widgets (desenho 22): a prévia é feita com os cartões de verdade, os mesmos da área de trabalho.
// Arrastar troca de lugar, o "−" tira, "Pôr" acrescenta. Tudo vale na hora.
Item {
    id: pag
    readonly property string pasta: "file:///usr/share/plasma/plasmoids/org.athena.widgets/contents/ui/"
    readonly property bool lado: width >= 640              // a lista ao lado da prévia; na janela comum a prévia encolhe um pouco para caber
    readonly property real k: lado && width < 800 ? .8 : 1
    readonly property var nomes: Grade.lista(Cartoes.estado.cartoes)
    readonly property var fora: Object.keys(Grade.todos).filter((n) => nomes.indexOf(n) < 0).sort((a, b) => ordemDeFora(a) - ordemDeFora(b))
    function ordemDeFora(n) { const i = ["relogio", "computador", "avisos"].indexOf(n); return i < 0 ? 9 : i }
    width: parent ? parent.width : 0
    height: lado ? Math.max(esq.height, dir.height) + 24 : esq.height + dir.height + 40
    Component.onCompleted: Cartoes.ler()
    function gravar(l) { Cartoes.mudar({ cartoes: l.length ? l : ["nenhum"] }) }

    // as escolhas do widget, do jeito que os cartões esperam (aqui é uma cópia: a prévia não muda nada sozinha)
    QtObject { id: copia; property string cidade: Cartoes.estado.cidade || "Recife"; property string lugar: Cartoes.estado.lugar || ""; property string relogio: Cartoes.estado.relogio || ""; property var itens: Cartoes.estado.itens || [] }

    Column {
        id: esq
        width: 374 * pag.k
        Titulo { acima: 0; text: "Na sua área de trabalho" }
        Item { width: 374 * pag.k; height: mesa.height * pag.k
        Rectangle {
            id: mesa
            width: 374; radius: 14; clip: true; scale: pag.k; transformOrigin: Item.TopLeft
            layer { enabled: pag.k < 1; smooth: true; mipmap: true; textureSize: Qt.size(748, height * 2) }       // letra lisa, mesmo menor
            readonly property var lugares: Grade.posicoes(quadro.ordem)
            height: Math.max(210, (lugares.length ? lugares[lugares.length - 1].y + 158 : 0) + 38)
            Behavior on height { NumberAnimation { duration: Tema.duracao; easing.type: Easing.OutCubic } }
            gradient: Gradient { GradientStop { position: 0; color: "#3B3E4C" } GradientStop { position: 1; color: "#6A5A52" } }
            Texto { visible: quadro.ordem.length === 0; anchors.centerIn: parent; text: Cartoes.pronto ? "Nenhum widget. Ponha um pela lista ao lado" : "Lendo…"; cor: "#FFFFFF" }
            Item {
                id: quadro
                x: 21; y: 19; width: 332; height: parent.height - 38
                property var ordem: pag.nomes              // enquanto arrasta, a ordem muda aqui; ao soltar, vai para a área de trabalho
                property string na: ""                      // o que está na mão
                Binding on ordem { when: quadro.na === ""; value: pag.nomes; restoreMode: Binding.RestoreNone }
                function trocar(n, x, y) {
                    const l = mesa.lugares; let melhor = -1, dist = 1e9
                    for (let i = 0; i < l.length; ++i) { const d = Math.hypot(l[i].x + l[i].w / 2 - x, l[i].y + 79 - y); if (d < dist) { dist = d; melhor = i } }
                    const de = ordem.indexOf(n); if (melhor < 0 || melhor === de) return
                    const o = ordem.slice(); o.splice(de, 1); o.splice(melhor, 0, n); ordem = o
                }
                function andar(n, passo) { const o = ordem.slice(), de = o.indexOf(n), para = de + passo; if (para < 0 || para >= o.length) return; o.splice(de, 1); o.splice(para, 0, n); pag.gravar(o) }
                Repeater {
                    model: Object.keys(Grade.todos)
                    delegate: Item {
                        id: ct
                        required property string modelData
                        readonly property int pos: quadro.ordem.indexOf(modelData)
                        readonly property var l: pos >= 0 ? mesa.lugares[pos] : null
                        readonly property bool naMao: quadro.na === modelData
                        visible: pos >= 0; z: naMao ? 5 : 1
                        width: l ? l.w : 158; height: 158
                        x: naMao ? mao.x0 : l ? l.x : 0; y: naMao ? mao.y0 : l ? l.y : 0
                        Behavior on x { enabled: !ct.naMao && ct.visible; NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                        Behavior on y { enabled: !ct.naMao && ct.visible; NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                        scale: naMao ? 1.03 : 1
                        Behavior on scale { NumberAnimation { duration: 120 } }
                        activeFocusOnTab: visible
                        Accessible.role: Accessible.ListItem; Accessible.name: Grade.todos[modelData].nome + ". Setas trocam de lugar, Delete tira"
                        Keys.onLeftPressed: quadro.andar(modelData, -1)
                        Keys.onUpPressed: quadro.andar(modelData, -1)
                        Keys.onRightPressed: quadro.andar(modelData, 1)
                        Keys.onDownPressed: quadro.andar(modelData, 1)
                        Keys.onDeletePressed: pag.gravar(quadro.ordem.filter((n) => n !== modelData))
                        Loader { anchors.fill: parent; active: ct.visible; enabled: false; Component.onCompleted: setSource(pag.pasta + Grade.todos[ct.modelData].arquivo, { conf: copia }) }
                        Rectangle { visible: ct.activeFocus; anchors { fill: parent; margins: -3 } radius: 25; color: "transparent"; border { width: 2; color: "#FFFFFF" } }
                        MouseArea {
                            id: mao
                            property real x0; property real y0; property point pego
                            anchors.fill: parent; cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor; preventStealing: true
                            onPressed: (m) => { pego = Qt.point(m.x, m.y); x0 = ct.x; y0 = ct.y }
                            onPositionChanged: (m) => {
                                if (quadro.na === "" && Math.abs(m.x - pego.x) + Math.abs(m.y - pego.y) < 6) return
                                quadro.na = ct.modelData; const p = mapToItem(quadro, m.x, m.y); x0 = p.x - pego.x; y0 = p.y - pego.y; quadro.trocar(ct.modelData, x0 + ct.width / 2, y0 + 79)
                            }
                            onReleased: { if (quadro.na === "") return; const o = quadro.ordem.slice(), mudou = o.join() !== pag.nomes.join(); if (mudou) pag.gravar(o); quadro.na = "" }
                            onCanceled: quadro.na = ""
                        }
                        Rectangle {
                            x: -9; y: -9; width: 24; height: 24; radius: 12; color: maTira.containsMouse ? "#FFE3E0" : "#FFFFFF"; visible: !ct.naMao
                            border { width: 1; color: Qt.rgba(0, 0, 0, .12) }
                            Rectangle { anchors.centerIn: parent; width: 10; height: 2; radius: 1; color: "#1C1F26" }
                            MouseArea { id: maTira; anchors { fill: parent; margins: -4 } hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: pag.gravar(quadro.ordem.filter((n) => n !== ct.modelData)) }
                            Accessible.role: Accessible.Button; Accessible.name: "Tirar " + Grade.todos[ct.modelData].nome
                        }
                    }
                }
            }
        }
        }
        Texto { topPadding: 8; leftPadding: 2; width: parent.width; text: "Arraste para trocar de lugar"; tamanho: 12; cor: Tema.tx2 }
    }

    Column {
        id: dir
        x: pag.lado ? esq.width + 24 : 0; y: pag.lado ? 0 : esq.height + 16
        width: pag.width - x
        Titulo { acima: 0; text: "Para acrescentar"; visible: pag.fora.length > 0 }
        Cartao {
            visible: pag.fora.length > 0
            Repeater {
                model: pag.fora
                delegate: Item {
                    id: fo
                    required property string modelData
                    required property int index
                    width: parent.width; height: 81
                    Rectangle {
                        id: qd
                        readonly property var jeito: ({ relogio: ["#1C1F26", "seg-relogio", "#FFFFFF"], computador: ["#E6EFFE", "seg-anel", "#3478F6"], avisos: ["#FFE9E7", "lat-sino", "#FF3B30"], calendario: ["#E9F0FF", "seg-calendario", "#3478F6"], tempo: ["#3D7FE0", "sol", "#FFFFFF"], lembrancas: ["#DDF3F6", "lat-imagem", "#30B0C7"], baterias: ["#23262E", "lat-bateria", "#34C77B"], lembretes: ["#EEF1F6", "seg-lista", "#3478F6"] })[fo.modelData]
                        x: 14; anchors.verticalCenter: parent.verticalCenter; width: 58; height: 58; radius: 12; color: jeito[0]
                        Simbolo { anchors.centerIn: parent; nome: qd.jeito[1]; tamanho: 34; cor: qd.jeito[2] }
                    }
                    Text { x: 86; y: 22; width: por.x - x - 12; elide: Text.ElideRight; text: Grade.todos[fo.modelData].nome; color: Tema.tx; font { family: Tema.fonte; pixelSize: 14; weight: 500 } }
                    Texto { x: 86; y: 42; width: por.x - x - 12; elide: Text.ElideRight; text: Grade.todos[fo.modelData].sub; tamanho: 12.5; cor: Tema.tx2 }
                    Acao { id: por; anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter } secundario: true; texto: "Pôr"; ativo: Cartoes.pronto; Accessible.name: "Pôr " + Grade.todos[fo.modelData].nome; onClicado: pag.gravar(pag.nomes.concat([fo.modelData])) }
                    Rectangle { visible: fo.index < pag.fora.length - 1; anchors { left: parent.left; right: parent.right; bottom: parent.bottom } height: 1; color: Tema.linha }
                }
            }
        }

        Titulo { acima: pag.fora.length > 0 ? 22 : 0; text: "Ajustes" }
        Cartao {
            Linha {
                titulo: "Cidade da previsão"; sub: Cartoes.pronto ? "Hoje mostra " + copia.cidade : ""
                CampoBusca { id: campo; width: 190; height: 32; dica: "Outra cidade"; onTextChanged: { achadas.lista = []; achadas.aviso = ""; if (text.trim().length > 1) espera.restart(); else espera.stop() } }
            }
            QtObject { id: achadas; property var lista: []; property string aviso: "" }
            Timer { id: espera; interval: 400; onTriggered: pag.buscar(campo.text.trim()) }
            Repeater {
                model: achadas.lista
                delegate: Linha {
                    required property var modelData
                    recuo: 0; titulo: [modelData.name, modelData.admin1, modelData.country_code === "BR" ? "" : modelData.country].filter((t) => t).join(", ")
                    Botao { texto: "Usar"; onClicado: { Cartoes.mudar({ cidade: modelData.name, lugar: modelData.latitude + ";" + modelData.longitude }); campo.text = "" } }
                }
            }
            Linha { visible: achadas.aviso !== ""; titulo: achadas.aviso }
            Linha {
                titulo: "Lado da tela"; sub: "Os ícones ficam do outro lado"; ultima: true
                Segmentos { opcoes: ["Esquerda", "Direita"]; atual: Cartoes.estado.direita ? 1 : 0; onEscolhido: (i) => { if ((i === 1) !== !!Cartoes.estado.direita) Cartoes.lado(i === 1) } }
            }
        }
    }
    function buscar(t) {
        achadas.aviso = "Procurando…"; const x = new XMLHttpRequest()
        x.onreadystatechange = () => {
            if (x.readyState !== XMLHttpRequest.DONE || campo.text.trim() !== t) return
            if (x.status !== 200) { achadas.aviso = "Sem internet para procurar a cidade"; return }
            try { achadas.lista = (JSON.parse(x.responseText).results || []).slice(0, 4); achadas.aviso = achadas.lista.length ? "" : "Não achei essa cidade" } catch (e) { achadas.aviso = "Sem resposta. Tente de novo" }
        }
        x.open("GET", "https://geocoding-api.open-meteo.com/v1/search?count=4&language=pt&name=" + encodeURIComponent(t)); x.send()
    }
}
