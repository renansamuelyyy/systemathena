import QtQuick

// Uma tecla desenhada (26 px, com a borda de baixo mais grossa)
Item {
    id: k
    property string texto
    width: Math.max(26, t.implicitWidth + 16); height: 27
    Rectangle { y: 1; width: parent.width; height: 26; radius: 7; color: Tema.escuro ? Qt.rgba(0, 0, 0, .45) : Qt.rgba(0, 0, 0, .22) }
    Rectangle { width: parent.width; height: 26; radius: 7; color: Tema.escuro ? "#3A3D48" : "#FFFFFF"; border { width: 1; color: Tema.escuro ? Qt.rgba(1, 1, 1, .1) : Qt.rgba(0, 0, 0, .13) }
        Text { id: t; anchors.centerIn: parent; text: k.texto; font { family: Tema.fonte; pointSize: 9.375; weight: 600 } color: Tema.tx } }
}
