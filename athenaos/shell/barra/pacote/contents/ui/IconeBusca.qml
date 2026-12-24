import QtQuick
import org.kde.kirigami as Kirigami

// Figura de um resultado da Busca: foto, app, ícone de arquivo ou símbolo (contas, datas, ações, internet)
Item {
    id: q
    property var item: null
    property int tamanho: 28
    property color destaque: "#3478F6"
    property bool noAzul: false          // na linha escolhida o quadradinho clareia, para não sumir no azul
    readonly property string simbolo: item && String(item.icone || "").startsWith("simbolo:") ? item.icone.slice(8) : ""
    readonly property bool resposta: !!item && item.tipo === "resposta"
    width: tamanho; height: tamanho
    Kirigami.ShadowedImage {
        id: foto
        anchors.fill: parent
        visible: !!q.item && !!q.item.foto && status !== Image.Error
        radius: Math.round(q.tamanho * .24)
        source: q.item && q.item.foto ? q.item.foto : ""
        sourceSize: Qt.size(q.tamanho * 2, 0)
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
    }
    Image {
        anchors.fill: parent
        visible: !!q.item && !!q.item.app
        source: q.item && q.item.app ? "image://athena-app/" + q.item.app : ""
        sourceSize: Qt.size(q.tamanho * Screen.devicePixelRatio, q.tamanho * Screen.devicePixelRatio)
    }
    Kirigami.Icon { anchors.fill: parent; visible: !!q.item && !q.item.app && !q.simbolo && !!q.item.icone && !foto.visible; source: visible ? q.item.icone : ""; fallback: "unknown"; roundToIconSize: false }
    Rectangle {
        anchors.fill: parent; radius: Math.round(q.tamanho * .286)
        visible: !!q.simbolo
        color: q.noAzul ? Qt.rgba(1, 1, 1, .24) : q.resposta || (q.item && (q.item.tipo === "acao" || q.item.tipo === "aviso")) ? q.destaque : "#8E8E93"
        Traco { anchors.centerIn: parent; nome: q.simbolo; tamanho: Math.round(q.tamanho * .607); cor: "#fff"; grossura: q.tamanho > 60 ? 1.3 : 1.6 }
    }
}
