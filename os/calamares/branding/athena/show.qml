import QtQuick 2.0;
import calamares.slideshow 1.0;

Presentation {
    id: presentation
    property var textos: [
        ["ATHENA OS", "Instalando o seu sistema. Pode levar alguns minutos."],
        ["A MEMÓRIA VEM JUNTO", "O que a Athena já sabe sobre o Senhor vai para o sistema novo."],
        ["QUASE LÁ", "Quando terminar, tire o pendrive e reinicie."]
    ]
    Timer { interval: 6000; running: presentation.activatedInCalamares; repeat: true; onTriggered: presentation.goToNextSlide() }
    Repeater {
        model: presentation.textos
        Slide {
            Rectangle { anchors.fill: parent; color: "#050b10" }
            Rectangle {
                id: anel; width: 180; height: 180; radius: 90; color: "transparent"
                border.color: "#00e5ff"; border.width: 2; opacity: 0.85
                anchors.horizontalCenter: parent.horizontalCenter; anchors.top: parent.top; anchors.topMargin: 40
                RotationAnimation on rotation { from: 0; to: 360; duration: 9000; loops: Animation.Infinite }
                Rectangle { width: 14; height: 14; radius: 7; color: "#00e5ff"; x: 83; y: -7 }
            }
            Text { text: modelData[0]; color: "#00e5ff"; font.pixelSize: 26; font.letterSpacing: 6; font.bold: true
                   anchors.horizontalCenter: parent.horizontalCenter; anchors.top: anel.bottom; anchors.topMargin: 30 }
            Text { text: modelData[1]; color: "#cfefff"; font.pixelSize: 16; wrapMode: Text.WordWrap; width: parent.width * 0.7
                   horizontalAlignment: Text.AlignHCenter
                   anchors.horizontalCenter: parent.horizontalCenter; anchors.top: anel.bottom; anchors.topMargin: 80 }
        }
    }
    function onActivate() { presentation.currentSlide = 0; }
    function onLeave() {}
}
