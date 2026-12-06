import QtQuick
import QtQuick.Dialogs

// Grade com os apps da doca; tocar num app abre, logo abaixo, as versões do ícone dele.
Column {
    id: raiz
    spacing: 12
    property string aberto: ""
    readonly property var appAberto: {
        for (const a of Ajustes.appsDaDoca) if (a.id === aberto) return a
        return null
    }
    function fonte(ic) { return !ic ? "" : (ic.startsWith("/") ? "file://" + ic : "image://icone/" + ic) }

    Cartao {
        preenchimento: 12
        Grid {
            id: grade
            width: parent.width
            columns: Math.max(4, Math.floor((width + 4) / 90))
            readonly property real lado: (width - (columns - 1) * 4) / columns
            columnSpacing: 4
            rowSpacing: 4
            Repeater {
                model: Ajustes.appsDaDoca
                delegate: Rectangle {
                    id: tile
                    required property var modelData
                    readonly property bool sel: raiz.aberto === modelData.id
                    width: grade.lado; height: 96
                    radius: 12
                    color: sel ? Tema.selecao : (mt.containsMouse ? Tema.passar : "transparent")
                    Image {
                        id: ic
                        anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 10 }
                        width: 56; height: 56
                        sourceSize: Qt.size(112, 112)
                        source: raiz.fonte(tile.modelData.escolhido || tile.modelData.iconeTema)
                        smooth: true
                        asynchronous: false
                    }
                    Text {
                        anchors { top: ic.bottom; topMargin: 5; left: parent.left; right: parent.right; leftMargin: 4; rightMargin: 4 }
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideRight
                        text: tile.modelData.nome
                        font { family: Tema.fonte; pointSize: 8.625; weight: tile.sel ? Font.DemiBold : Font.Normal }
                        color: Tema.tx
                    }
                    MouseArea { id: mt; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: raiz.aberto = raiz.aberto === tile.modelData.id ? "" : tile.modelData.id }
                }
            }
        }
    }

    // versões do app escolhido
    Cartao {
        id: versoes
        visible: raiz.appAberto !== null
        preenchimento: 16
        Text {
            text: raiz.appAberto ? raiz.appAberto.nome : ""
            font { family: Tema.fonte; pixelSize: 13; weight: Font.DemiBold }
            color: Tema.tx
            bottomPadding: 12
        }
        Flow {
            width: parent.width
            spacing: 14
            Repeater {
                model: raiz.appAberto ? [{ nome: "Padrão", arquivo: "", icone: raiz.appAberto.iconeTema }]
                                         .concat(raiz.appAberto.variantes.map(v => ({ nome: v.nome, arquivo: v.arquivo, icone: v.arquivo }))) : []
                delegate: Column {
                    id: v
                    required property var modelData
                    readonly property bool sel: !!raiz.appAberto && raiz.appAberto.escolhido === modelData.arquivo
                    spacing: 6
                    width: 84
                    Item {
                        width: 84; height: 84
                        Rectangle {
                            anchors.fill: parent; radius: 20
                            color: v.sel ? Tema.selecao : (mv.containsMouse ? Tema.passar : "transparent")
                            border { width: v.sel ? 2 : 0; color: Tema.destaque }
                        }
                        Image {
                            anchors.centerIn: parent
                            width: 68; height: 68
                            sourceSize: Qt.size(136, 136)
                            source: raiz.fonte(v.modelData.icone)
                            smooth: true
                            asynchronous: false
                        }
                        MouseArea { id: mv; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: Ajustes.definirIconeApp(raiz.appAberto.id, v.modelData.arquivo) }
                    }
                    Text {
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideRight
                        text: v.modelData.nome
                        font { family: Tema.fonte; pointSize: 8.625; weight: v.sel ? Font.DemiBold : Font.Normal }
                        color: Tema.tx
                    }
                }
            }
            // foto própria
            Column {
                spacing: 6
                width: 84
                Rectangle {
                    width: 84; height: 84; radius: 20
                    color: mf.containsMouse ? Tema.passar : "transparent"
                    Rectangle {
                        anchors.centerIn: parent
                        width: 62; height: 62; radius: 15
                        color: "transparent"
                        border { width: 1.5; color: Tema.tx3 }
                        Simbolo { anchors.centerIn: parent; nome: "imagem"; tamanho: 24; cor: Tema.tx2 }
                    }
                    MouseArea { id: mf; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: foto.open() }
                }
                Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: "Escolher foto…"
                    font { family: Tema.fonte; pointSize: 8.625 }
                    color: Tema.destaque
                }
            }
        }
    }

    FileDialog {
        id: foto
        title: "Escolha uma imagem para o ícone"
        nameFilters: ["Imagens (*.png *.jpg *.jpeg *.webp *.svg)"]
        onAccepted: if (raiz.appAberto) Ajustes.iconeDeImagem(raiz.appAberto.id, selectedFile)
    }
}
