import QtQuick

// Um aviso no cartão: ponto azul (não lido), ícone de 40, app + origem + hora, título e texto de uma linha
Item {
    id: l
    property var dados: ({})
    property bool ultima: false
    width: parent ? parent.width : 0
    height: Math.max(64, col.implicitHeight + 24)
    activeFocusOnTab: true
    Accessible.role: Accessible.Button; Accessible.name: (dados.titulo || "") + ". " + (dados.texto || "")
    Keys.onReturnPressed: Historico.abrir(dados.id)
    Keys.onSpacePressed: Historico.abrir(dados.id)
    Keys.onDeletePressed: Historico.apagar(dados.id)
    Rectangle { visible: l.activeFocus; z: 5; anchors { fill: parent; margins: 3 } radius: 11; color: "transparent"; border { width: 2; color: Tema.destaque } }

    Realce { visible: ma.containsMouse }
    Rectangle {
        visible: !l.dados.lido
        x: 8; y: 30; width: 8; height: 8; radius: 4
        color: "#0A84FF"
    }
    IconeFonte { id: ic; x: 24; y: 12; lado: 40; dados: l.dados }
    Column {
        id: col
        anchors { left: ic.right; leftMargin: 12; right: parent.right; rightMargin: 16 }
        y: 12
        spacing: 2
        Item {
            width: parent.width
            height: 17
            Row {
                spacing: 8
                anchors.verticalCenter: parent.verticalCenter
                Text {
                    text: l.dados.nome || ""
                    font { family: Tema.fonte; pixelSize: 13; weight: 600 }
                    color: Tema.tx
                    anchors.verticalCenter: parent.verticalCenter
                }
                Rectangle {
                    visible: !!l.dados.origem
                    width: ori.implicitWidth + 12; height: 16; radius: 5
                    color: Tema.seg
                    anchors.verticalCenter: parent.verticalCenter
                    Text { id: ori; anchors.centerIn: parent; text: l.dados.origem || ""; font { family: Tema.fonte; pixelSize: 11; weight: 500 } color: Tema.tx50 }
                }
            }
            Texto {
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                text: l.dados.quando || ""
                tamanho: 11.5
                cor: Tema.tx50
            }
        }
        Text {
            width: parent.width
            elide: Text.ElideRight
            text: l.dados.titulo || ""
            font { family: Tema.fonte; pixelSize: 13; weight: l.dados.forte ? 600 : 500 }
            color: Tema.tx
        }
        Texto {
            visible: !!l.dados.texto
            width: parent.width
            text: (l.dados.texto || "").replace(/\n+/g, " ")
            elide: Text.ElideRight
            tamanho: 12.5
            cor: Tema.tx62
        }
    }
    Rectangle { visible: !l.ultima; anchors { left: parent.left; leftMargin: 76; right: parent.right; bottom: parent.bottom } height: 1; color: Tema.linha6 }

    MouseArea {
        id: ma
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor
        onClicked: (m) => {
            if (m.button === Qt.RightButton) {
                ponto.x = m.x; ponto.y = m.y
                Tema.pedirMenu(ponto, [l.dados.lido ? "Marcar como não lida" : "Marcar como lida", "-", "Apagar"], -1, (i) => {
                    if (i === 0) Historico.marcar(l.dados.id, !l.dados.lido)
                    else if (i === 2) Historico.apagar(l.dados.id)
                })
            } else Historico.abrir(l.dados.id)
        }
    }
    Item { id: ponto; width: 1; height: 1 }
}
