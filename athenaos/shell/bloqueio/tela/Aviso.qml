import QtQuick
import org.kde.kirigami as Kirigami
import org.athena.bloqueio

// Aviso que chegou com a tela bloqueada (desenho 03): cartão de vidro de 380 px abaixo do relógio.
// Quem passa o aviso para cá é a área de trabalho (AvisosBloqueio.qml), pelo athena-bloqueiorc.
Fosco {
    id: aviso
    width: 380
    height: Math.max(34, coluna.implicitHeight) + 24
    raio: 18
    desfoque: 30; saturacao: 1.8
    tinta: Qt.rgba(1, 1, 1, .26)
    contorno: Qt.rgba(1, 1, 1, .3)
    sombra: .10; sombraY: 8; sombraRaio: 24

    readonly property real comeco: Sessao.agora() - 2000
    property var dados: null
    function ler() {
        const q = Number(Sessao.ler("Aviso", "Quando", 0))
        if (q < comeco) { dados = null; return }
        dados = { app: Sessao.ler("Aviso", "App", ""), icone: Sessao.ler("Aviso", "Icone", ""),
                  titulo: Sessao.ler("Aviso", "Titulo", ""), texto: Sessao.ler("Aviso", "Texto", ""), quando: q }
    }
    Connections { target: Sessao; function onMudou(g) { if (g === "Aviso") aviso.ler() } }
    Component.onCompleted: ler()

    opacity: dados ? 1 : 0
    visible: opacity > 0
    scale: dados ? 1 : .97
    Behavior on opacity { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
    Behavior on scale { NumberAnimation { duration: 320; easing.type: Easing.OutCubic } }

    // ícone: o do app; sem ícone, o sino do desenho
    Item {
        id: ic
        x: 14; width: 34; height: 34
        anchors.verticalCenter: parent.verticalCenter
        Rectangle {
            anchors.fill: parent; radius: 8
            visible: !iconeApp.valid
            gradient: Gradient {
                GradientStop { position: 0; color: "#5AC8FA" }
                GradientStop { position: 1; color: "#007AFF" }
            }
            Image { anchors.centerIn: parent; source: "icones/sino.svg"; width: 20; height: 20; sourceSize: Qt.size(80, 80); smooth: true; mipmap: true }
        }
        Kirigami.Icon {
            id: iconeApp
            anchors.fill: parent
            source: aviso.dados ? aviso.dados.icone : ""
            visible: valid && source !== ""
        }
    }
    Column {
        id: coluna
        anchors { left: ic.right; leftMargin: 11; right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
        Text {
            renderType: Text.CurveRendering
            width: parent.width - quando.width - 8
            text: aviso.dados ? (aviso.dados.app || aviso.dados.titulo) : ""
            elide: Text.ElideRight
            color: "#1C1F26"
            font { family: "Inter"; pixelSize: 13; weight: 650 }
        }
        // a linha do texto tem a altura da letra de 16 px do desenho (19,4 px): o texto desce 2,5 px
        Item { width: 1; height: 2.5 }
        TextoFrac {
            width: parent.width
            text: aviso.dados ? (aviso.dados.app ? (aviso.dados.titulo && aviso.dados.texto ? aviso.dados.titulo + " — " + aviso.dados.texto
                                                                                            : (aviso.dados.texto || aviso.dados.titulo))
                                                 : aviso.dados.texto) : ""
            elide: Text.ElideRight
            maximumLineCount: 2
            wrapMode: Text.Wrap
            cor: Qt.rgba(28 / 255, 31 / 255, 38 / 255, .72)
            tamanho: 12.5
        }
        Item { width: 1; height: 1.8 }
    }
    TextoFrac {
        id: quando
        width: implicitWidth
        anchors { right: parent.right; rightMargin: 14; top: parent.top; topMargin: 12 }
        property real agora: Sessao.agora()
        Timer { interval: 30000; running: aviso.visible; repeat: true; onTriggered: quando.agora = Sessao.agora() }
        text: {
            if (!aviso.dados) return ""
            const min = Math.floor((agora - aviso.dados.quando) / 60000)
            return min < 1 ? "agora" : (min < 60 ? "há " + min + " min" : "há " + Math.floor(min / 60) + " h")
        }
        cor: Qt.rgba(28 / 255, 31 / 255, 38 / 255, .5)
        tamanho: 11.5
    }
}
