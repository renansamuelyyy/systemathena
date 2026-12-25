import QtQuick

// No pendrive sem "Guardar no pendrive": o que for instalado some ao desligar
Item {
    height: Motor.aoVivo ? 68 : 0; visible: Motor.aoVivo
    Rectangle {
        width: parent.width; height: 54; radius: 16; color: Tema.escuro ? Qt.rgba(1, .72, .2, .13) : "#FFF4DD"
        Traco { x: 18; anchors.verticalCenter: parent.verticalCenter; nome: "alerta"; tamanho: 19; cor: Tema.escuro ? "#FFCB6B" : "#8A5A00" }
        Texto { anchors { left: parent.left; leftMargin: 50; right: gp.left; rightMargin: 16; verticalCenter: parent.verticalCenter } elide: Text.ElideRight; tamanho: 13.5; text: "Cabem " + Formato.memoria(Motor.livre) + " de apps nesta sessão, e eles somem ao desligar"; cor: Tema.escuro ? "#FFE2AE" : "#5E3F00" }
        Rectangle { id: gp; anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter } width: tg.implicitWidth + 28; height: 30; radius: 15; color: Tema.escuro ? Qt.rgba(1, 1, 1, .14) : "#FFFFFF"; opacity: mg.pressed ? .7 : 1; Texto { id: tg; anchors.centerIn: parent; text: "Guardar no pendrive"; tamanho: 13; peso: 600; cor: Tema.escuro ? "#FFE2AE" : "#5E3F00" } MouseArea { id: mg; anchors.fill: parent; cursorShape: Qt.PointingHandCursor; Accessible.role: Accessible.Button; Accessible.name: "Guardar no pendrive"; onClicked: Motor.guardarNoPendrive() } }
    }
}
