import QtQuick

// Leitor aberto sem PDF: os últimos lidos
Item {
    id: c
    signal escolher()
    readonly property var lista: Leitor.recentes
    Column {
        anchors.centerIn: parent; anchors.verticalCenterOffset: 10; spacing: 0; width: Math.min(parent.width - 80, 5 * 172)
        Texto { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: c.lista.length ? "Lidos há pouco" : "Abra um PDF"; tamanho: 26; peso: 700 }
        Texto { topPadding: 8; width: parent.width; horizontalAlignment: Text.AlignHCenter; text: c.lista.length ? "Continue de onde parou, ou abra outro" : "Escolha um arquivo, ou arraste ele para cá"; tamanho: 14; cor: Tema.tx62 }
        Item { width: 1; height: 20 }
        Acao { anchors.horizontalCenter: parent.horizontalCenter; implicitHeight: 34; radius: 10; width: implicitWidth + 12; texto: "Abrir um PDF"; onClicado: c.escolher() }
        Item { width: 1; height: 30 }
        Grid {
            anchors.horizontalCenter: parent.horizontalCenter; columns: Math.max(1, Math.min(c.lista.length, Math.floor(parent.width / 172))); columnSpacing: 12; rowSpacing: 12
            Repeater { model: c.lista.slice(0, c.height > 720 ? 10 : 5)
                delegate: Item { id: it; required property var modelData; width: 160; height: 214; activeFocusOnTab: true; Accessible.role: Accessible.Button; Accessible.name: modelData.nome; Keys.onReturnPressed: Leitor.abrir([modelData.caminho]); Keys.onSpacePressed: Leitor.abrir([modelData.caminho])
                    Rectangle { visible: it.activeFocus; z: 5; anchors.fill: parent; radius: 14; color: "transparent"; border { width: 2; color: Tema.destaque } }
                    Rectangle { anchors.fill: parent; radius: 14; color: m.containsMouse ? Tema.seg : "transparent" }
                    Sombra { de: fo; raio: 3; desce: 3; borrao: 10; forca: .16 }
                    Rectangle { id: fo; anchors.horizontalCenter: parent.horizontalCenter; y: 158 - height; width: capa.status === Image.Ready ? Math.min(112, 144 * capa.implicitWidth / capa.implicitHeight) : 102; height: capa.status === Image.Ready ? width * capa.implicitHeight / capa.implicitWidth : 144; color: "#FFFFFF"; radius: 2
                        Image { id: capa; anchors.fill: parent; asynchronous: true; mipmap: true; source: "image://pdf/capa/" + encodeURIComponent(it.modelData.caminho) }
                        Rectangle { anchors.fill: parent; color: "transparent"; radius: 2; border { width: 1; color: Qt.rgba(0, 0, 0, .1) } } }
                    Texto { x: 8; y: 168; width: parent.width - 16; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideMiddle; text: it.modelData.nome; tamanho: 13; peso: 500 }
                    Texto { x: 8; y: 187; width: parent.width - 16; horizontalAlignment: Text.AlignHCenter; text: it.modelData.paginas ? "Página " + ((it.modelData.pagina || 0) + 1) + " de " + it.modelData.paginas : ""; tamanho: 12; cor: Tema.tx62 }
                    MouseArea { id: m; anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.LeftButton | Qt.RightButton; cursorShape: Qt.PointingHandCursor; onClicked: (e) => { const k = it.modelData.caminho; if (e.button === Qt.RightButton) Tema.pedirMenu(it, ["Abrir", "Mostrar na pasta", "Tirar desta lista"], -1, (i) => { if (i === 0) Leitor.abrir([k]); else if (i === 1) Leitor.mostrarNaPasta(k); else Leitor.esquecer(k) }); else Leitor.abrir([k]) } } } }
        }
    }
}
