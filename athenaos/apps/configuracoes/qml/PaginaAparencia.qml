import QtQuick
import QtQuick.Dialogs

Column {
    id: pag
    width: parent ? parent.width : 0

    // miniatura do papel de parede atual (fundo das prévias de tema)
    readonly property url fundoAtual: {
        for (const p of Ajustes.papeis) if (p.caminho === Ajustes.papel) return p.miniatura
        return Ajustes.papeis.length ? Ajustes.papeis[0].miniatura : ""
    }

    // ── Estilo
    Titulo { text: "Estilo"; primeiro: true }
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
                        // anel do escolhido (3 px por fora)
                        Rectangle {
                            anchors.fill: parent; anchors.margins: -3; radius: 13
                            color: "transparent"
                            border { width: 3; color: op.sel ? Tema.destaque : "transparent" }
                        }
                        Rectangle {
                            id: mini
                            anchors.fill: parent
                            radius: 10
                            clip: true
                            color: "#888"
                            border { width: 1; color: Tema.cardBorda }
                            Image { anchors.fill: parent; source: pag.fundoAtual; fillMode: Image.PreserveAspectCrop; sourceSize.width: 300; asynchronous: true }
                            // véu e janelinha de cada estilo (no automático: metade clara, metade escura)
                            Row {
                                anchors.fill: parent
                                Rectangle { width: op.modelData.id === "auto" ? parent.width / 2 : parent.width; height: parent.height
                                            color: op.modelData.id === "escuro" ? Qt.rgba(0, 0, 0, .4) : Qt.rgba(1, 1, 1, .15) }
                                Rectangle { visible: op.modelData.id === "auto"; width: parent.width / 2; height: parent.height; color: Qt.rgba(0, 0, 0, .4) }
                            }
                            Rectangle {
                                x: 30; y: 22; width: 90; height: 56; radius: 7
                                clip: true
                                color: op.modelData.id === "escuro" ? "#1E1F25" : "#F5F5F7"
                                Rectangle { visible: op.modelData.id === "auto"; x: parent.width / 2; width: parent.width / 2; height: parent.height; color: "#1E1F25" }
                                Rectangle { x: 0; y: 0; width: 24; height: parent.height; color: op.modelData.id === "escuro" ? "#2A2C34" : "#E9E9EE"; opacity: .9 }
                            }
                        }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Ajustes.definirModo(op.modelData.id) }
                    }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: op.modelData.rot
                        font { family: Tema.fonte; pointSize: 9.375; weight: op.sel ? Font.DemiBold : Font.Normal }
                        color: Tema.tx
                    }
                }
            }
        }
    }
    Text {
        visible: Ajustes.modo === "auto"
        width: parent.width; leftPadding: 2; topPadding: 8
        text: "Claro das 7h às 18h e escuro à noite."
        font { family: Tema.fonte; pointSize: 8.625 }
        color: Tema.tx2
    }

    // ── Cor de destaque
    Titulo { text: "Cor de destaque" }
    Cartao {
        preenchimento: 16
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 16
            Repeater {
                model: ["#3478F6", "#AF52DE", "#FF2D55", "#FF3B30", "#FF9500", "#FFCC00", "#34C759", "#8E8E93"]
                delegate: Item {
                    required property string modelData
                    readonly property bool sel: Qt.colorEqual(Ajustes.destaque, modelData)
                    width: 26; height: 26
                    Rectangle {   // anel: 3 px do fundo do cartão + 2,5 px da cor
                        anchors.centerIn: parent
                        width: 37; height: 37; radius: 18.5
                        color: "transparent"
                        border { width: 2.5; color: parent.sel ? parent.modelData : "transparent" }
                    }
                    Rectangle {
                        anchors.fill: parent; radius: 13
                        color: parent.modelData
                        border { width: 1; color: Qt.rgba(0, 0, 0, .15) }
                    }
                    MouseArea { anchors.fill: parent; anchors.margins: -5; cursorShape: Qt.PointingHandCursor; onClicked: Ajustes.definirDestaque(parent.modelData) }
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
                model: [{ id: "vidro", rot: "Vidro", sub: "Com profundidade e luz", ic: "/usr/share/icons/Athena/128x128/apps/systemsettings.png" },
                        { id: "plano", rot: "Plano", sub: "Cores chapadas, sem transparência", ic: "/usr/share/icons/AthenaPlano/128x128/apps/systemsettings.png" }]
                delegate: Rectangle {
                    id: est
                    required property var modelData
                    readonly property bool sel: Ajustes.estiloIcones === modelData.id
                    width: (parent.width - 10) / 2
                    height: 68
                    radius: 12
                    color: "transparent"
                    border { width: sel ? 2 : 1; color: sel ? Tema.destaque : Tema.cardBorda }
                    Image {
                        id: ic
                        anchors { left: parent.left; leftMargin: 12; verticalCenter: parent.verticalCenter }
                        width: 44; height: 44
                        sourceSize: Qt.size(88, 88)
                        source: "file://" + est.modelData.ic
                        smooth: true
                    }
                    Column {
                        anchors { left: ic.right; leftMargin: 12; verticalCenter: parent.verticalCenter }
                        spacing: 1
                        Text { text: est.modelData.rot; font { family: Tema.fonte; pixelSize: 13; weight: Font.DemiBold } color: Tema.tx }
                        Text { text: est.modelData.sub; font { family: Tema.fonte; pointSize: 8.625 } color: Tema.tx2 }
                    }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Ajustes.definirEstiloIcones(est.modelData.id) }
                }
            }
        }
    }

    // ── Papel de parede
    Item {
        width: parent.width; height: 52
        Text {
            anchors { left: parent.left; leftMargin: 2; bottom: parent.bottom; bottomMargin: 8 }
            text: "Papel de parede"
            font { family: Tema.fonte; pixelSize: 13; weight: 650 }
            color: Tema.tx
        }
        Botao {
            anchors { right: parent.right; rightMargin: 2; bottom: parent.bottom; bottomMargin: 5 }
            texto: "Adicionar foto"; icone: "mais"
            onClicado: seletor.open()
        }
    }
    Cartao {
        preenchimento: 14
        Grid {
            id: grade
            width: parent.width
            columns: 4
            columnSpacing: 12
            rowSpacing: 12
            readonly property real lado: (width - 3 * columnSpacing) / 4
            Repeater {
                model: Ajustes.papeis
                delegate: Item {
                    id: pp
                    required property var modelData
                    readonly property bool sel: modelData.caminho === Ajustes.papel
                    width: grade.lado; height: 92
                    Rectangle {
                        anchors.fill: parent; anchors.margins: -3; radius: 13
                        color: "transparent"
                        border { width: 3; color: pp.sel ? Tema.destaque : "transparent" }
                    }
                    Rectangle {
                        anchors.fill: parent; radius: 10; clip: true; color: Tema.demoFundo
                        Image { anchors.fill: parent; source: pp.modelData.miniatura; fillMode: Image.PreserveAspectCrop; sourceSize.width: 360; asynchronous: true }
                    }
                    MouseArea { id: mp; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Ajustes.definirPapel(pp.modelData.caminho) }
                    Rectangle {   // nome ao passar o mouse
                        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                        height: 24; radius: 10
                        bottomLeftRadius: 10; bottomRightRadius: 10; topLeftRadius: 0; topRightRadius: 0
                        color: Qt.rgba(0, 0, 0, .45)
                        opacity: mp.containsMouse ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: 120 } }
                        Text { anchors.centerIn: parent; text: pp.modelData.nome; color: "#fff"; font { family: Tema.fonte; pointSize: 8.625; weight: Font.Medium } }
                    }
                }
            }
        }
    }

    FileDialog {
        id: seletor
        title: "Escolha uma foto para o papel de parede"
        nameFilters: ["Imagens (*.jpg *.jpeg *.png *.webp)"]
        onAccepted: Ajustes.adicionarPapel(selectedFile)
    }
}
