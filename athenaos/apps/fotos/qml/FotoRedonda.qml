import QtQuick

// Uma foto preenchendo o quadro, com cantos arredondados. Os cantos são pintados por cima na cor do fundo: não
// precisa de máscara (que custaria uma textura por foto).
Item {
    id: f
    property string endereco
    property int raio: 8
    property color fundo: Tema.conteudo
    property int alinhar: Image.AlignVCenter
    readonly property alias pronta: img.pronta
    Rectangle { anchors.fill: parent; radius: f.raio; color: Tema.fundoSuave; visible: !img.pronta }
    Image {
        id: img
        readonly property bool pronta: status === Image.Ready
        anchors.fill: parent
        source: f.endereco
        // altura pedida em degraus: mudar a janela de tamanho não refaz todas as miniaturas
        sourceSize.height: { const h = Math.max(height, width * .66) * Screen.devicePixelRatio; return h <= 64 ? 64 : h <= 180 ? 180 : h <= 260 ? 260 : 512 }
        fillMode: Image.PreserveAspectCrop
        verticalAlignment: f.alinhar
        asynchronous: true
        smooth: true
        mipmap: false
        opacity: pronta ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 140 } }
    }
    Simbolo { visible: img.status === Image.Error && f.width > 40; anchors.centerIn: parent; nome: "quebrada"; tamanho: 28; cor: Tema.tx3 }
    BorderImage {
        anchors.fill: parent
        visible: f.raio > 0
        source: "image://cantos/" + String(f.fundo).slice(-6) + "/" + f.raio
        border { left: f.raio; right: f.raio; top: f.raio; bottom: f.raio }
    }
}
