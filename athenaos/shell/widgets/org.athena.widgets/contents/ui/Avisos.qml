import QtQuick
import org.athena.vidro
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasma5support as P5Support

// Avisos (desenho 22): os três últimos. Clicar num leva ao arquivo ou ao app dele; no título, ao Mensagens.
Item {
    id: raiz
    property var conf
    P5Support.DataSource { id: abrir; engine: "executable"; onNewData: (fonte) => disconnectSource(fonte) }
    UltimosAvisos { id: ultimos; quantos: 3 }
    Cartao {
        id: c
        anchors.fill: parent
        Item {
            width: parent.width; height: 18
            Text { text: "Avisos"; color: c.tx; font { family: "Inter"; pixelSize: 13; weight: 650 } }
            Text { visible: ultimos.lista.length > 0; anchors.right: parent.right; text: "Ver todos"; color: c.esc ? "#7FAAFF" : "#2560D2"; font { family: "Inter"; pixelSize: 12; weight: 600; underline: maT.containsMouse } }
            MouseArea { id: maT; anchors { fill: parent; margins: -6 } hoverEnabled: true; cursorShape: Qt.PointingHandCursor; Accessible.role: Accessible.Button; Accessible.name: "Ver todos os avisos"; onClicked: abrir.connectSource("athena-mensagens") }
        }
        Text { visible: !ultimos.lista.length; anchors.centerIn: parent; text: "Nenhum aviso"; color: c.tx2; font { family: "Inter"; pixelSize: 13 } }
        Repeater {
            model: ultimos.lista
            delegate: Rectangle {
                id: av
                required property var modelData
                required property int index
                x: -7; y: 21 + index * 37; width: parent.width + 14; height: 36; radius: 9; color: maA.containsMouse ? c.linha : "transparent"
                Kirigami.Icon { visible: av.modelData.icone !== ""; x: 6; anchors.verticalCenter: parent.verticalCenter; width: 28; height: 28; source: av.modelData.icone }
                Rectangle { visible: av.modelData.icone === ""; x: 7; anchors.verticalCenter: parent.verticalCenter; width: 26; height: 26; radius: 7; color: av.modelData.cor; Text { anchors.centerIn: parent; text: av.modelData.letra; color: "white"; font { family: "Inter"; pixelSize: 13; weight: 650 } } }
                Text { x: 42; y: 3; width: tq.x - x - 8; elide: Text.ElideRight; textFormat: Text.PlainText; text: av.modelData.titulo; color: c.tx; font { family: "Inter"; pixelSize: 12; weight: 600 } }
                Text { x: 42; y: 18; width: parent.width - x - 8; elide: Text.ElideRight; textFormat: Text.PlainText; text: av.modelData.texto; color: c.tx2; font { family: "Inter"; pixelSize: 12 } }
                Text { id: tq; x: parent.width - width - 7; y: 4; text: av.modelData.hoje ? Formatos.hora(av.modelData.t) : av.modelData.dia; color: c.tx2; font { family: "Inter"; pixelSize: 11; features: { "tnum": 1 } } }
                MouseArea { id: maA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: ultimos.abrir(av.modelData.id) }
                Accessible.role: Accessible.Button; Accessible.name: modelData.titulo
            }
        }
    }
}
