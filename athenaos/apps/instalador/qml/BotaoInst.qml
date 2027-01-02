import QtQuick

// Botão do desenho do instalador: 28 px, cantos 7, texto 13/500; "pri" azul, "perigo" vermelho, senão cinza
Rectangle {
    id: b
    property string texto
    property string tipo: "sec"
    property int larguraMinima: 0
    property bool ativo: true
    signal clicado()
    implicitWidth: Math.max(larguraMinima, t.implicitWidth + 28)
    implicitHeight: 28
    radius: 7
    color: tipo === "pri" ? Tema.destaque : tipo === "perigo" ? "#FF3B30" : Tema.seg
    opacity: !ativo ? .45 : (ma.pressed ? .75 : (ma.containsMouse ? .9 : 1))
    Text { id: t; anchors.centerIn: parent; text: b.texto; font { family: Tema.fonte; pixelSize: 13; weight: 500 }
           color: b.tipo === "pri" || b.tipo === "perigo" ? "#FFFFFF" : Tema.tx }
    Toque { id: ma; anchors.fill: parent; hoverEnabled: true; enabled: b.ativo; cursorShape: Qt.PointingHandCursor; onClicked: b.clicado(); onDoubleClicked: {} }        // (um clique duplo vale um)
    Accessible.role: Accessible.Button; Accessible.name: texto
}
