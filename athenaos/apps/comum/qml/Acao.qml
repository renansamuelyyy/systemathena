import QtQuick

// Botão cheio (Conectar, Parear…): cantos 7, 26 px de altura; "secundario" = cinza
Rectangle {
    id: a
    property string texto
    property bool secundario: false
    property bool ativo: true
    signal clicado()
    implicitWidth: t.implicitWidth + 24
    implicitHeight: 26
    radius: 7
    color: secundario ? Tema.seg : Tema.destaque
    opacity: !ativo ? .45 : (ma.pressed ? .75 : (ma.containsMouse ? .9 : 1))
    Text {
        id: t
        anchors.centerIn: parent
        text: a.texto
        font { family: Tema.fonte; pixelSize: 13; weight: 500 }
        color: a.secundario ? Tema.tx : "#FFFFFF"
    }
    Toque { id: ma; anchors.fill: parent; hoverEnabled: true; enabled: a.ativo; cursorShape: Qt.PointingHandCursor; onClicked: a.clicado(); onDoubleClicked: {} }        // (o segundo clique de um clique duplo não conta: dois cliques em "Apagar" apagavam dois)
}
