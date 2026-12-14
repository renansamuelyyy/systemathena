import QtQuick

// Etiqueta pequena (Windows neste disco, RECOMENDADO…): 20 px, cantos 6, texto 11/600
Rectangle {
    id: s
    property string texto
    property color corTexto: Tema.tx2
    property real tamanho: 11
    implicitWidth: t.implicitWidth + 16
    implicitHeight: 20
    radius: 6
    color: Tema.seg
    Texto { id: t; anchors.centerIn: parent; text: s.texto; tamanho: s.tamanho; peso: 600; cor: s.corTexto }
}
