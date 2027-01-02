import QtQuick

// Botão de texto na cor de destaque (ex.: "+ Adicionar foto")
Item {
    id: b
    property string texto
    property string icone: ""
    property bool perigo: false       // vermelho: tirar, esquecer, sair
    property bool ativo: true
    readonly property color cor: perigo ? (Tema.escuro ? "#FF6B5E" : "#C4271B") : Tema.escuro ? Qt.lighter(Tema.destaque, 1.2) : Tema.destaque
    signal clicado()
    implicitWidth: r.implicitWidth
    implicitHeight: 24
    opacity: !ativo ? .45 : ma.pressed ? .6 : (ma.containsMouse ? .85 : 1)
    Row {
        id: r
        anchors.verticalCenter: parent.verticalCenter
        spacing: 4
        Simbolo { visible: b.icone !== ""; nome: b.icone; tamanho: 14; cor: b.cor; anchors.verticalCenter: parent.verticalCenter }
        Text { text: b.texto; font { family: Tema.fonte; pixelSize: 13; weight: Font.DemiBold } color: b.cor; anchors.verticalCenter: parent.verticalCenter }
    }
    activeFocusOnTab: ativo
    Accessible.role: Accessible.Button; Accessible.name: texto
    Keys.onReturnPressed: clicado()
    Keys.onSpacePressed: clicado()
    Rectangle { visible: b.activeFocus; anchors { fill: parent; leftMargin: -5; rightMargin: -5 } radius: 6; color: "transparent"; border { width: 2; color: Tema.destaque } }
    MouseArea { id: ma; anchors.fill: parent; enabled: b.ativo; anchors.margins: -4; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: b.clicado(); onDoubleClicked: {} }        // (um clique duplo vale um)
}
