import QtQuick

// Quadradinho colorido com um símbolo branco (lateral e listas). "letra" no lugar do símbolo: inicial do nome.
Rectangle {
    id: q
    property string simbolo: ""
    property string letra: ""
    property int lado: 20
    property real proporcao: 1          // tamanho do símbolo em relação ao lado
    width: lado; height: lado
    radius: lado <= 20 ? 6 : (lado <= 30 ? 8 : Math.round(lado / 4))
    Simbolo { visible: q.simbolo !== ""; anchors.centerIn: parent; nome: q.simbolo; tamanho: Math.round(q.lado * q.proporcao); cor: "#FFFFFF" }
    Text {
        visible: q.letra !== ""
        anchors.centerIn: parent
        text: q.letra
        font { family: Tema.fonte; pixelSize: Math.round(q.lado / 2); weight: 700 }
        color: "#FFFFFF"
    }
}
