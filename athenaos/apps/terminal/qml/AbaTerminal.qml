import QtQuick

Item {
    id: a
    property string nome
    property bool atual: false
    property bool ocupada: false        // terminou ou pediu atenção enquanto estava atrás
    property int limite: 220
    property int lugar: 0
    signal escolheu()
    signal fechar()
    signal menu()
    signal mudar(int para)
    height: 34; width: Math.min(limite, Math.ceil(t.implicitWidth) + 15 + 10 + 11 + 12)
    Rectangle { anchors.fill: parent; radius: 11; color: a.atual ? Qt.rgba(1, 1, 1, .12) : m.containsMouse ? Qt.rgba(1, 1, 1, .06) : "transparent" }
    Rectangle { visible: a.ocupada && !a.atual; x: 6; anchors.verticalCenter: parent.verticalCenter; width: 5; height: 5; radius: 2.5; color: "#5EE08A" }
    Texto { id: t; x: 15; anchors.verticalCenter: parent.verticalCenter; width: Math.min(Math.ceil(implicitWidth), a.width - 48); elide: Text.ElideRight; text: a.nome; tamanho: 13; peso: a.atual ? 600 : 400; cor: a.atual ? "#FFFFFF" : Qt.rgba(1, 1, 1, .72) }
    MouseArea { id: m; anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton; preventStealing: true; onPressed: (e) => { if (e.button === Qt.LeftButton) a.escolheu() } onClicked: (e) => { if (e.button === Qt.MiddleButton) a.fechar(); else if (e.button === Qt.RightButton) a.menu() }
        onPositionChanged: (e) => { if (!(pressedButtons & Qt.LeftButton)) return; const p = mapToItem(a.parent, e.x, 0).x, i = a.ListView.view ? a.ListView.view.indexAt(p, 10) : -1; if (i >= 0 && i !== a.lugar) a.mudar(i) } }
    Item { width: 19; height: 19; anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
        Rectangle { anchors.fill: parent; radius: 6; color: mx.containsMouse ? Qt.rgba(1, 1, 1, .16) : "transparent" }
        Traco { anchors.centerIn: parent; nome: "x"; tamanho: 11; grossura: 2.2; cor: Qt.rgba(1, 1, 1, a.atual ? .7 : .6) }
        MouseArea { id: mx; anchors { fill: parent; margins: -3 } hoverEnabled: true; onClicked: a.fechar(); onDoubleClicked: {} } }
}
