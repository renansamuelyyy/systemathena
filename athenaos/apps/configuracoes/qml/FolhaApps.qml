import QtQuick

// Escolher um app da lista (com busca)
Folha {
    id: f
    largura: 440
    titulo: dados.titulo || "Escolha um app"
    property string busca: campo.text.toLowerCase().normalize("NFD").replace(/[\u0300-\u036f]/g, "")
    readonly property var lista: (dados.apps || []).filter((a) => !busca || a.nome.toLowerCase().normalize("NFD").replace(/[\u0300-\u036f]/g, "").indexOf(busca) >= 0)
    onConfirmou: if (lista.length) escolher(lista[0])
    function escolher(a) { const e = dados.escolheu; fechar(); if (e) e(a) }
    onDadosChanged: Qt.callLater(() => campo.entrada.forceActiveFocus())
    CampoBusca { id: campo; width: parent.width; dica: "Buscar"; color: Tema.escuro ? Qt.rgba(1, 1, 1, .06) : "#FFFFFF"; entrada.Keys.onReturnPressed: f.confirmou() }
    Item { width: 1; height: 8 }
    ListView {
        width: parent.width; height: Math.min(contentHeight, 340); clip: true; boundsBehavior: Flickable.StopAtBounds
        model: f.lista
        delegate: Rectangle {
            required property var modelData
            width: ListView.view.width; height: 42; radius: 9; color: ma.containsMouse ? Tema.passar : "transparent"
            Image { x: 8; anchors.verticalCenter: parent.verticalCenter; width: 28; height: 28; sourceSize: Qt.size(56, 56); source: "image://icone/" + modelData.icone }
            Text { x: 46; width: parent.width - 56; anchors.verticalCenter: parent.verticalCenter; text: modelData.nome; elide: Text.ElideRight; font { family: Tema.fonte; pixelSize: 13 } color: Tema.tx }
            Accessible.role: Accessible.Button; Accessible.name: modelData.nome
            MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; onClicked: f.escolher(modelData) }
        }
    }
    Text { visible: f.lista.length === 0; width: parent.width; topPadding: 16; horizontalAlignment: Text.AlignHCenter; text: "Nenhum app com esse nome"; font { family: Tema.fonte; pixelSize: 13 } color: Tema.tx2 }
    botoes: [Acao { altura: 34; texto: "Cancelar"; secundario: true; onClicado: f.fechar() }]
}
