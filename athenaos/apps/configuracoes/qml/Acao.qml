import QtQuick

// Botão cheio (Conectar, Parear…): cantos 7, 26 px de altura; "secundario" = cinza
Rectangle {
    id: a
    property string texto
    property bool secundario: false
    property bool ativo: true
    property bool perigo: false
    property int altura: 28
    signal clicado()
    implicitWidth: t.implicitWidth + 24
    implicitHeight: altura
    radius: altura > 28 ? 9 : 7
    color: secundario ? Tema.seg : perigo ? "#E5372B" : Tema.destaque
    opacity: !ativo ? .45 : (ma.pressed ? .75 : (ma.containsMouse ? .9 : 1))
    Text {
        id: t
        anchors.centerIn: parent
        text: a.texto
        font { family: Tema.fonte; pixelSize: 13; weight: 500 }
        color: a.secundario ? Tema.tx : "#FFFFFF"
    }
    activeFocusOnTab: ativo
    Accessible.role: Accessible.Button; Accessible.name: texto
    Keys.onReturnPressed: if (ativo) clicado()
    Keys.onSpacePressed: if (ativo) clicado()
    Rectangle { visible: a.activeFocus; anchors { fill: parent; margins: -2 } radius: a.radius + 2; color: "transparent"; border { width: 2; color: Tema.destaque } }
    MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; enabled: a.ativo; cursorShape: Qt.PointingHandCursor; onClicked: a.clicado() }
}
