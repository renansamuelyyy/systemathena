import QtQuick
import org.kde.plasma.workspace.keyboardlayout 1.0

// "BR" + teclado: o layout de teclado em uso (clique troca para o próximo, se houver mais de um)
Row {
    spacing: 7
    KeyboardLayout { id: teclado }
    readonly property string sigla: {
        const l = teclado.layoutsList
        const n = l && l.length ? l[teclado.layout].shortName : ""
        return (n || "br").toUpperCase()
    }
    Text {
        renderType: Text.CurveRendering
        anchors.verticalCenter: parent.verticalCenter
        text: parent.sigla
        color: Qt.rgba(1, 1, 1, .92)
        font { family: "Inter"; pixelSize: 13; weight: 600; letterSpacing: .2 }
    }
    Image { anchors.verticalCenter: parent.verticalCenter; source: "icones/teclado.svg"; width: 17; height: 13; sourceSize: Qt.size(68, 52); smooth: true; mipmap: true }
    TapHandler { onTapped: if (teclado.layoutsList.length > 1) teclado.switchToNextLayout() }
}
