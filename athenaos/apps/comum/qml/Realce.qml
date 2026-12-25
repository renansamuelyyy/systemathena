import QtQuick

// O fundo de uma linha de cartão ao passar o mouse. Na primeira e na última linha segue o canto redondo do cartão, por dentro do contorno.
Rectangle {
    id: r
    readonly property Item linha: parent
    readonly property Item coluna: linha ? linha.parent : null
    readonly property Item cartao: coluna ? coluna.parent : null
    readonly property real canto: cartao && cartao.radius > 0 && Math.abs(cartao.width - linha.width) < 1 ? cartao.radius - 1 : 0
    readonly property bool alto: canto > 0 && linha.y < 1
    readonly property bool baixo: canto > 0 && linha.y + linha.height > coluna.height - 1
    anchors { fill: parent; leftMargin: canto > 0 ? 1 : 0; rightMargin: canto > 0 ? 1 : 0; topMargin: alto ? 1 : 0; bottomMargin: baixo ? 1 : 0 }
    color: Tema.passar
    topLeftRadius: alto ? canto : 0; topRightRadius: topLeftRadius; bottomLeftRadius: baixo ? canto : 0; bottomRightRadius: bottomLeftRadius
}
