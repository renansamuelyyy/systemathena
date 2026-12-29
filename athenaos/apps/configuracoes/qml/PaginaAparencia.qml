import QtQuick
import QtQuick.Effects

// Aparência — medidas do desenho (Config, página Aparência)
Column {
    id: pag
    width: parent ? parent.width : 0

    // miniatura do papel de parede atual (fundo das prévias de estilo)
    readonly property url fundoAtual: {
        for (const p of Ajustes.papeis) if (p.caminho === Ajustes.papel) return p.miniatura
        return Ajustes.papeis.length ? Ajustes.papeis[0].miniatura : ""
    }
    // as 8 cores do desenho; a primeira é o azul do sistema
    readonly property var cores: ["#007AFF", "#AF52DE", "#FF2D55", "#FF3B30", "#FF9500", "#FFCC00", "#34C759", "#8E8E93"]
    readonly property var aplicar: ["#3478F6", "#AF52DE", "#FF2D55", "#FF3B30", "#FF9500", "#FFCC00", "#34C759", "#8E8E93"]
    readonly property int corAtual: {
        for (let i = 0; i < aplicar.length; ++i)
            if (Qt.colorEqual(Ajustes.destaque, aplicar[i]) || Qt.colorEqual(Ajustes.destaque, cores[i])) return i
        return -1
    }

    // ── Estilo
    Titulo { text: "Estilo" }
    Cartao {
        preenchimento: 18
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 28
            Repeater {
                model: [{ id: "claro", rot: "Claro" }, { id: "escuro", rot: "Escuro" }, { id: "auto", rot: "Automático" }]
                delegate: Column {
                    id: op
                    required property var modelData
                    readonly property bool sel: Ajustes.modo === modelData.id
                    spacing: 8
                    Item {
                        width: 150; height: 94
                        // anel: 3 px na cor de destaque no escolhido; meio pixel nos outros
                        Rectangle {
                            anchors.fill: parent; anchors.margins: op.sel ? -3 : -1
                            radius: op.sel ? 13 : 11
                            color: op.sel ? Tema.destaque : Tema.contorno
                        }
                        Item {
                            id: mini
                            anchors.fill: parent
                            visible: false
                            layer.enabled: true
                            Image { anchors.fill: parent; source: pag.fundoAtual; fillMode: Image.PreserveAspectCrop; sourceSize.width: 300; asynchronous: true }
                            Row {
                                anchors.fill: parent
                                Rectangle { width: op.modelData.id === "auto" ? parent.width / 2 : parent.width; height: parent.height
                                            color: op.modelData.id === "escuro" ? Qt.rgba(0, 0, 0, .4) : Qt.rgba(1, 1, 1, .15) }
                                Rectangle { visible: op.modelData.id === "auto"; width: parent.width / 2; height: parent.height; color: Qt.rgba(0, 0, 0, .4) }
                            }
                            // janelinha: 90 × 56 em (30, 22), cantos 7, sombra 0 4px 10px
                            Rectangle {
                                id: janelinha
                                x: 30; y: 22; width: 90; height: 56; radius: 7
                                visible: false
                                color: op.modelData.id === "escuro" ? "#1E1F25" : "#F5F5F7"
                                Rectangle {   // automático: metade direita escura
                                    visible: op.modelData.id === "auto"
                                    x: parent.width / 2; width: parent.width / 2; height: parent.height
                                    topRightRadius: 7; bottomRightRadius: 7
                                    color: "#1E1F25"
                                }
                            }
                            MultiEffect {
                                source: janelinha; anchors.fill: janelinha
                                shadowEnabled: true; shadowColor: Qt.rgba(0, 0, 0, .25); shadowVerticalOffset: 4
                                shadowBlur: .5; blurMax: 20; autoPaddingEnabled: true
                            }
                        }
                        Rectangle { id: mascara; anchors.fill: parent; radius: 10; visible: false; layer.enabled: true }
                        MultiEffect { anchors.fill: parent; source: mini; maskEnabled: true; maskSource: mascara; maskThresholdMin: .5; maskSpreadAtMin: 1 }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Ajustes.definirModo(op.modelData.id) }
                    }
                    Texto {
                        anchors.horizontalCenter: parent.horizontalCenter
                        height: 15
                        text: op.modelData.rot
                        tamanho: 12.5
                        cor: Tema.tx
                    }
                }
            }
        }
    }
    Texto {
        visible: Ajustes.modo === "auto"
        width: parent.width; leftPadding: 2; topPadding: 8
        text: "Claro das 7h às 18h e escuro à noite."
        tamanho: 11.5
        cor: Tema.tx2
    }

    // ── Cor de destaque
    Item {
        width: parent.width; height: tcor.height
        Titulo { id: tcor; text: "Cor de destaque" }
        Botao { anchors { right: parent.right; rightMargin: 2 } y: 22 + (17 - height) / 2; texto: "Outra cor…"; onClicado: Tema.escolhendoCor = true }
    }
    Cartao {
        preenchimento: 16
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 16
            Repeater {
                model: pag.cores.length
                delegate: Item {
                    required property int index
                    readonly property bool sel: pag.corAtual === index
                    width: 26; height: 26
                    // anel: 3 px da cor do cartão + 2,5 px da cor (box-shadow do desenho)
                    Rectangle {
                        visible: parent.sel
                        anchors.centerIn: parent
                        width: 37; height: 37; radius: 18.5
                        color: pag.cores[parent.index]
                    }
                    Rectangle {
                        visible: parent.sel
                        anchors.centerIn: parent
                        width: 32; height: 32; radius: 16
                        color: Tema.card
                    }
                    Rectangle {
                        anchors.fill: parent; radius: 13
                        color: pag.cores[parent.index]
                        border { width: parent.sel ? 0 : 1; color: Qt.rgba(0, 0, 0, .075) }
                    }
                    MouseArea { anchors.fill: parent; anchors.margins: -5; cursorShape: Qt.PointingHandCursor; onClicked: Ajustes.definirDestaque(pag.aplicar[parent.index]) }
                }
            }
        }
    }

    // ── Ícones
    Titulo { text: "Ícones" }
    Cartao {
        preenchimento: 10
        Row {
            width: parent.width
            spacing: 10
            Repeater {
                model: [{ id: "vidro", rot: "Vidro", sub: "Com profundidade e luz", ic: "/usr/share/athena/configuracoes/estilo-vidro.png" },
                        { id: "plano", rot: "Plano", sub: "Cores chapadas, sem transparência", ic: "/usr/share/athena/configuracoes/estilo-plano.png" },
                        { id: "classico", rot: "Clássico", sub: "Brilho dos anos 2000", ic: "/usr/share/athena/configuracoes/estilo-classico.png" }]
                delegate: Rectangle {
                    id: est
                    required property var modelData
                    readonly property bool sel: Ajustes.estiloIcones === modelData.id
                    width: (parent.width - 20) / 3
                    height: 68
                    radius: 12
                    color: "transparent"
                    border { width: sel ? 2 : 1; color: sel ? Tema.destaque : Tema.contorno }
                    Image {
                        id: ic
                        anchors { left: parent.left; leftMargin: 12; verticalCenter: parent.verticalCenter }
                        width: 44; height: 44
                        sourceSize: Qt.size(88, 88)
                        source: "file://" + est.modelData.ic
                        smooth: true
                    }
                    Column {   // linhas do navegador: 13 px e 11,5 px um pouco mais baixas que as do Qt (medido no desenho)
                        anchors { left: ic.right; leftMargin: 12; verticalCenter: parent.verticalCenter; verticalCenterOffset: 2 }
                        Text { text: est.modelData.rot; font { family: Tema.fonte; pixelSize: 13; weight: 600 } color: Tema.tx }
                        Texto { text: est.modelData.sub; tamanho: 11.5; cor: Tema.tx2; topPadding: -1; width: est.width - 12 - 44 - 12 - 10; wrapMode: Text.WordWrap }
                    }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Ajustes.definirEstiloIcones(est.modelData.id) }
                }
            }
        }
    }

    // ── Papel de parede (uma fileira; a página "Papel de parede" tem todos e os ajustes)
    Item {
        width: parent.width; height: 22 + 16 + 8
        Text {
            x: 2; y: 22
            text: "Papel de parede"
            font { family: Tema.fonte; pixelSize: 13; weight: 650 }
            color: Tema.tx
        }
        Botao {
            anchors { right: parent.right; rightMargin: 2 }
            y: 22 + (17 - height) / 2
            texto: "Adicionar foto"; icone: "mais"
            onClicado: seletor.open()
        }
    }
    Cartao {
        preenchimento: 14
        Row {
            id: fila
            width: parent.width
            spacing: 10
            readonly property var lista: Ajustes.papeis.slice(0, 7)
            readonly property real lado: (width - 6 * spacing) / 7
            Repeater {
                model: fila.lista
                delegate: Miniatura {
                    required property var modelData
                    width: fila.lado; height: 68
                    raio: 9
                    fonte: modelData.miniatura
                    escolhida: modelData.caminho === Ajustes.papel
                    onClicada: Ajustes.definirPapel(modelData.caminho)
                }
            }
        }
    }

    QtObject { id: seletor; function open() { AbrirSalvar.abrir({ titulo: "Escolha uma foto para o papel de parede", em: "fotos", filtros: [["Fotos", ["*.jpg", "*.jpeg", "*.png", "*.webp"]]] }, (l) => Ajustes.adicionarPapel(l[0])) } }
}
