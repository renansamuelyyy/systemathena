import QtQuick

// Chave liga/desliga (40 × 22, bolinha de 18 com sombra 0 1px 3px)
Rectangle {
    id: ch
    property bool ligada: false
    signal alternada(bool ligada)
    width: 40; height: 22; radius: 11
    color: ligada ? Tema.destaque : Tema.chaveOff
    Behavior on color { ColorAnimation { duration: Tema.duracao } }
    Rectangle {   // sombra da bolinha
        x: bola.x; y: bola.y + 1
        width: 18; height: 18; radius: 9
        color: Qt.rgba(0, 0, 0, .12)
    }
    Rectangle {
        id: bola
        y: 2
        x: ch.ligada ? 20 : 2
        width: 18; height: 18; radius: 9
        color: "#fff"
        Behavior on x { NumberAnimation { duration: Tema.duracao; easing.type: Easing.OutCubic } }
    }
    property bool ativa: true
    property string nome: ""
    opacity: ativa ? 1 : .45
    activeFocusOnTab: ativa
    Accessible.role: Accessible.CheckBox; Accessible.name: nome || (parent && parent.parent && parent.parent.titulo ? parent.parent.titulo : ""); Accessible.checkable: true; Accessible.checked: ligada
    Keys.onSpacePressed: if (ativa) alternada(!ligada)
    Keys.onReturnPressed: if (ativa) alternada(!ligada)
    Rectangle { visible: ch.activeFocus; anchors { fill: parent; margins: -3 } radius: 14; color: "transparent"; border { width: 2; color: Tema.destaque } }
    MouseArea { enabled: ch.ativa; anchors.fill: parent; anchors.margins: -6; cursorShape: Qt.PointingHandCursor; onClicked: ch.alternada(!ch.ligada) }
}
