import QtQuick

// "Letra e tamanho": cartão que sai do botão do alto
Item {
    id: l
    property bool aberto: false
    property bool codigo: false
    anchors.fill: parent; visible: cartao.opacity > 0; z: 60
    MouseArea { anchors.fill: parent; enabled: l.aberto; acceptedButtons: Qt.AllButtons; onPressed: l.aberto = false; onWheel: (w) => {} }
    Keys.onEscapePressed: aberto = false
    onAbertoChanged: if (aberto) forceActiveFocus()
    Sombra { visible: cartao.opacity > .5; de: cartao; raio: 16; desce: 8; borrao: 28; forca: .2 }
    Rectangle {
        id: cartao
        anchors { right: parent.right; rightMargin: 62 } y: 54; width: 316; height: col.implicitHeight + 32; radius: 16
        color: Tema.escuro ? "#2C2E38" : "#FFFFFF"; border { width: 1; color: Tema.escuro ? Qt.rgba(1, 1, 1, .08) : Qt.rgba(0, 0, 0, .07) }
        opacity: l.aberto ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Tema.duracao } }
        MouseArea { anchors.fill: parent }
        Column {
            id: col; x: 16; y: 16; width: parent.width - 32; spacing: 14
            Row { visible: !l.codigo; spacing: 8
                Repeater { model: [["normal", "Inter", "Normal"], ["serifa", "Noto Serif", "Livro"], ["codigo", "JetBrains Mono", "Máquina"]]
                    delegate: Rectangle { required property var modelData; readonly property bool esta: Editor.letra === modelData[0]; width: 89; height: 68; radius: 11; color: mo.containsMouse && !esta ? Tema.seg : Tema.fundoSuave; border { width: esta ? 2 : 0; color: Tema.destaque }
                        Text { anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 8 } text: "Ag"; font { family: modelData[1]; pixelSize: 23 } color: Tema.tx }
                        Texto { anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 8 } text: modelData[2]; tamanho: 12; cor: parent.esta ? Tema.tx : Tema.tx62; peso: parent.esta ? 600 : 400 }
                        MouseArea { id: mo; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Editor.letra = modelData[0] } } } }
            Item { width: parent.width; height: 30
                Texto { anchors.verticalCenter: parent.verticalCenter; text: "Tamanho"; tamanho: 13 }
                Rectangle { anchors.right: parent.right; width: 118; height: 30; radius: 9; color: Tema.seg
                    component Passo: Rectangle { property string sinal; property int n; width: 34; height: 24; radius: 7; anchors.verticalCenter: parent.verticalCenter; color: mp.containsMouse ? Tema.segAtivo : "transparent"; Rectangle { anchors.centerIn: parent; width: 10; height: 1.6; radius: 1; color: Tema.tx } Rectangle { visible: parent.n > 0; anchors.centerIn: parent; width: 1.6; height: 10; radius: 1; color: Tema.tx } MouseArea { id: mp; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Editor.tamanho += parent.n } }
                    Passo { x: 3; n: -1 }
                    Texto { anchors.centerIn: parent; text: Editor.tamanho; tamanho: 13; peso: 600; MouseArea { anchors { fill: parent; margins: -8 } onDoubleClicked: Editor.tamanho = 18 } }
                    Passo { x: 81; n: 1 } } }
            Item { visible: !l.codigo; width: parent.width; height: 30
                Texto { anchors.verticalCenter: parent.verticalCenter; text: "Largura"; tamanho: 13 }
                Segmentos { anchors.right: parent.right; opcoes: ["Folha", "Janela toda"]; atual: Editor.larga ? 1 : 0; onEscolhido: (i) => Editor.larga = i === 1 } }
            component Liga: Item { id: li; property string rotulo; property bool ligada; signal mudou(bool x); width: col.width; height: 24; Texto { anchors.verticalCenter: parent.verticalCenter; text: li.rotulo; tamanho: 13 } Chave { anchors { right: parent.right; verticalCenter: parent.verticalCenter } ligada: li.ligada; onAlternada: (x) => li.mudou(x) } }
            Liga { visible: !l.codigo; rotulo: "Sublinhar palavras erradas"; ligada: Editor.corretor; onMudou: (x) => Editor.corretor = x }
            Liga { visible: l.codigo; rotulo: "Números das linhas"; ligada: Editor.numeros; onMudou: (x) => Editor.numeros = x }
            Liga { visible: l.codigo; rotulo: "Dobrar linhas compridas"; ligada: Editor.quebrar; onMudou: (x) => Editor.quebrar = x }
        }
    }
}
