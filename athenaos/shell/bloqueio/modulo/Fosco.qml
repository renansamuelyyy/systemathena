import QtQuick
import QtQuick.Effects

// Vidro fosco de cantos redondos (o "backdrop-filter: blur() saturate()" do desenho): mostra o que está atrás
// (o item "fundo"), desfocado, mais saturado e com um véu claro. Os filhos ficam por cima do vidro.
Item {
    id: fosco
    required property Item fundo
    property real raio: 15
    property real desfoque: 24
    property real saturacao: 1.6
    property color tinta: Qt.rgba(1, 1, 1, .22)
    property color contorno: Qt.rgba(1, 1, 1, .35)
    property real sombra: .10
    property real sombraY: 4
    property real sombraRaio: 14
    readonly property int margem: Math.ceil(desfoque * 3)

    // sombra externa
    Rectangle {
        id: formaSombra
        anchors.fill: parent; radius: fosco.raio; color: "black"; visible: false
    }
    // sombra: a mesma forma, preta, desfocada e deslocada (box-shadow 0 Y R rgba(0,0,0,a))
    MultiEffect {
        source: formaSombra
        width: fosco.width; height: fosco.height
        y: fosco.sombraY
        visible: fosco.sombra > 0
        opacity: fosco.sombra
        autoPaddingEnabled: true
        blurEnabled: true
        blur: 1
        blurMax: Math.max(1, Math.round(fosco.sombraRaio))
    }
    // onde este item está sobre o papel de parede (refeito quando ele ou quem o contém se move)
    readonly property point origem: {
        fosco.x; fosco.y; fosco.width; fosco.height
        let p = fosco.parent
        for (let i = 0; i < 6 && p; ++i) { p.x; p.y; p.width; p.height; p = p.parent }
        return fundo ? fosco.mapToItem(fundo, 0, 0) : Qt.point(0, 0)
    }
    ShaderEffectSource {
        id: amostra
        width: fosco.width + 2 * fosco.margem
        height: fosco.height + 2 * fosco.margem
        sourceItem: fosco.fundo
        sourceRect: Qt.rect(fosco.origem.x - fosco.margem, fosco.origem.y - fosco.margem, width, height)
        live: true
        visible: false
    }
    MultiEffect {
        id: borrado
        width: amostra.width; height: amostra.height
        source: amostra
        autoPaddingEnabled: false
        blurEnabled: true
        blur: 1
        blurMax: Math.min(64, Math.round(fosco.desfoque * 2.2))
        blurMultiplier: fosco.desfoque * 2.2 > 64 ? (fosco.desfoque * 2.2 / 64 - 1) : 0
        visible: false
        layer.enabled: true
    }
    ShaderEffect {
        anchors.fill: parent
        property var fundo: borrado
        property real saturacao: fosco.saturacao
        property real raio: fosco.raio
        property size tamanho: Qt.size(fosco.width, fosco.height)
        property vector4d tinta: Qt.vector4d(fosco.tinta.r, fosco.tinta.g, fosco.tinta.b, fosco.tinta.a)
        property vector4d recorte: Qt.vector4d(fosco.margem / amostra.width, fosco.margem / amostra.height,
                                               fosco.width / amostra.width, fosco.height / amostra.height)
        fragmentShader: "qrc:/org/athena/bloqueio/fosco.frag.qsb"
    }
    // borda fina de luz por dentro (inset 0 0 0 .5px)
    Rectangle {
        anchors.fill: parent; radius: fosco.raio; color: "transparent"
        border { width: .5; color: fosco.contorno }
    }
}
