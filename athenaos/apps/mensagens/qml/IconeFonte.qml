import QtQuick

// Ícone de quem mandou o aviso: o do app (tema) ou o quadradinho com a inicial (sites e apps do celular)
Item {
    id: f
    property var dados: ({})
    property int lado: 40
    width: lado; height: lado
    readonly property int raio: lado >= 40 ? 10 : (lado >= 24 ? 6 : 5)
    // avisos do próprio sistema chegam com um símbolo preto (some no escuro): viram o quadradinho das Configurações
    readonly property var doSistema: { const i = String(f.dados.icone || ""); return /wireless|wifi/.test(i) ? ["wifi", "#0A84FF"] : /^network|^nm-/.test(i) ? ["rede", "#0A84FF"] : /^battery|^ac-adapter/.test(i) ? ["bat", "#30D158"] : /^audio-|^microphone/.test(i) ? ["mic", "#FF2D55"] : null }
    Quadradinho { visible: !!f.doSistema; anchors.fill: parent; lado: f.lado; radius: f.raio; proporcao: .62; simbolo: f.doSistema ? f.doSistema[0] : ""; color: f.doSistema ? f.doSistema[1] : "transparent" }
    Image {
        visible: !!f.dados.icone && !f.doSistema
        anchors.fill: parent
        sourceSize: Qt.size(f.lado * 2, f.lado * 2)
        source: f.dados.icone ? "image://icone/" + f.dados.icone : ""
        asynchronous: true
        smooth: true
    }
    Rectangle {
        visible: !f.dados.icone
        anchors.fill: parent
        radius: f.raio
        color: f.dados.cor || "#8E8E93"
        Text {
            anchors.centerIn: parent
            text: f.dados.letra || "?"
            font { family: Tema.fonte; pixelSize: Math.round(f.lado / 2); weight: 700 }
            color: "#FFFFFF"
        }
    }
}
