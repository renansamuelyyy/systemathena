import QtQuick
import QtQuick.Effects
import org.kde.kirigami as Kirigami
import org.athena.bloqueio

// Um aviso da tela de bloqueio (desenho "Avisos com ícone do app"): cartão de vidro de 380 × 58 px, ícone do app
// (34 px, cantos de 8 px), nome do app em 13 px, texto em 12,5 px numa linha só, "agora"/"há N min" no canto.
Fosco {
    id: aviso
    required property var dados
    property real agora: Sessao.agora()
    width: 380
    height: Math.max(58, textos.implicitHeight + 24)
    raio: 18
    desfoque: 30; saturacao: 1.8
    tinta: Qt.rgba(1, 1, 1, .62)
    contorno: Qt.rgba(1, 1, 1, .3)
    sombra: .10; sombraY: 8; sombraRaio: 24

    Item {
        id: ic
        x: 14; width: 34; height: 34
        anchors.verticalCenter: parent.verticalCenter
        // sem ícone de app: o sino azul
        Rectangle {
            anchors.fill: parent; radius: 8
            visible: !iconeApp.visible
            gradient: Gradient {
                GradientStop { position: 0; color: "#5AC8FA" }
                GradientStop { position: 1; color: "#007AFF" }
            }
            Image { anchors.centerIn: parent; width: 20; height: 20; source: "icones/sino.png" }
        }
        Kirigami.Icon {
            id: iconeApp
            anchors.fill: parent
            source: aviso.dados.icone || ""
            visible: valid && source !== ""
            layer.enabled: true
            layer.effect: MultiEffect { maskEnabled: true; maskSource: cantos; maskThresholdMin: .5; maskSpreadAtMin: 1 }
        }
        Rectangle { id: cantos; anchors.fill: parent; radius: 8; visible: false; layer.enabled: true }
    }
    Column {
        id: textos
        anchors { left: ic.right; leftMargin: 11; right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
        Text {
            renderType: Text.CurveRendering
            width: parent.width - quando.width - 8
            text: aviso.dados.app || aviso.dados.titulo || ""
            elide: Text.ElideRight
            color: "#1C1F26"
            font { family: "Inter"; pixelSize: 13; weight: 650 }
        }
        TextoFrac {
            width: parent.width
            text: aviso.dados.app ? (aviso.dados.titulo && aviso.dados.texto && aviso.dados.titulo !== aviso.dados.app
                                       ? aviso.dados.titulo + " — " + aviso.dados.texto : (aviso.dados.texto || aviso.dados.titulo))
                                  : (aviso.dados.texto || "")
            elide: Text.ElideRight
            maximumLineCount: 2; wrapMode: Text.Wrap
            cor: Qt.rgba(28 / 255, 31 / 255, 38 / 255, .84)
            tamanho: 12.5
        }
    }
    TextoFrac {
        id: quando
        width: implicitWidth
        anchors { right: parent.right; rightMargin: 14; top: parent.top; topMargin: 12 }
        text: {
            const min = Math.floor((aviso.agora - aviso.dados.quando) / 60000)
            return min < 1 ? "agora" : (min < 60 ? "há " + min + " min" : "há " + Math.floor(min / 60) + " h")
        }
        cor: Qt.rgba(28 / 255, 31 / 255, 38 / 255, .74)
        tamanho: 11.5
    }
}
