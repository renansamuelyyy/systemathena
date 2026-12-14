import QtQuick

// fundo do item da barra com o painel aberto (desenho: 24 px de altura, 6 px de cada lado, cantos de 6)
Rectangle {
    property bool ligado: false
    property bool escuro: false
    x: -6; width: parent ? parent.width + 12 : 0
    y: parent ? Math.round((parent.height - 24) / 2) : 0; height: 24
    radius: 6
    color: escuro ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(1, 1, 1, 0.28)
    visible: ligado
}
