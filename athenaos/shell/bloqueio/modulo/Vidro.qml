import QtQuick
import QtQuick.Effects

// Texto "aceso" sobre o papel de parede (relógio e data da tela de bloqueio, desenho 09).
// Os filhos deste item são a máscara (desenhe-os em branco); o que aparece é o papel de parede que está atrás,
// desfocado e clareado, recortado pela forma deles — e uma sombra bem leve em volta, para ler em foto clara.
Item {
    id: vidro
    required property Item fundo
    default property alias conteudo: formaLetras.data
    property real claro: .62
    property real cor: 1.9
    property real brilho: 1.04
    property real forca: .97
    property real halo: .16
    readonly property int margem: 96

    // a forma das letras (fica invisível; vira textura)
    Item {
        id: formaLetras
        anchors.fill: parent
        visible: false
        layer.enabled: true
    }
    // sombra suave em volta (desfoque ~22 px, preto a 16%)
    MultiEffect {
        anchors.fill: parent
        source: formaLetras
        autoPaddingEnabled: false      // o item já tem folga em volta das letras (quem usa deixa espaço)
        blurEnabled: true
        blur: 1
        blurMax: 64
        colorization: 1
        colorizationColor: "black"
        opacity: vidro.halo
    }
    // o papel de parede atrás deste item, com margem para o desfoque não "puxar" a borda
    // onde este item está sobre o papel de parede (refeito quando ele ou quem o contém se move)
    readonly property point origem: {
        vidro.x; vidro.y; vidro.width; vidro.height
        let p = vidro.parent
        for (let i = 0; i < 6 && p; ++i) { p.x; p.y; p.width; p.height; p = p.parent }
        return fundo ? vidro.mapToItem(fundo, 0, 0) : Qt.point(0, 0)
    }
    ShaderEffectSource {
        id: amostra
        width: vidro.width + 2 * vidro.margem
        height: vidro.height + 2 * vidro.margem
        sourceItem: vidro.fundo
        sourceRect: Qt.rect(vidro.origem.x - vidro.margem, vidro.origem.y - vidro.margem, width, height)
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
        blurMax: 64
        blurMultiplier: .35
        visible: false
        layer.enabled: true
    }
    ShaderEffect {
        anchors.fill: parent
        property var fundo: borrado
        property var mascara: formaLetras
        property real claro: vidro.claro
        property real cor: vidro.cor
        property real brilho: vidro.brilho
        property real forca: vidro.forca
        property real topo: vidro.origem.y / Math.max(1, vidro.fundo ? vidro.fundo.height : vidro.height)
        property real alt: vidro.height / Math.max(1, vidro.fundo ? vidro.fundo.height : vidro.height)
        property vector4d recorte: Qt.vector4d(vidro.margem / amostra.width, vidro.margem / amostra.height,
                                               vidro.width / amostra.width, vidro.height / amostra.height)
        fragmentShader: "qrc:/org/athena/bloqueio/vidro.frag.qsb"
    }
}
