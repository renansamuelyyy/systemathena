import QtQuick

// As telas do app em tamanho grande; setas trocam, Esc ou clique fora fecha
Rectangle {
    id: v
    property var telas: []
    property int qual: 0
    property bool aberta: false
    property int cantos: 22
    function abrir(l, i) { telas = l; qual = i; aberta = true; forceActiveFocus() }
    function ir(d) { const n = qual + d; if (n >= 0 && n < telas.length) qual = n }
    anchors.fill: parent; z: 90; radius: cantos; color: Qt.rgba(.05, .055, .08, .93); visible: opacity > 0; opacity: aberta ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: Tema.duracao } }
    Keys.onEscapePressed: aberta = false
    Keys.onLeftPressed: ir(-1)
    Keys.onRightPressed: ir(1)
    MouseArea { anchors.fill: parent; hoverEnabled: true; onClicked: v.aberta = false; onWheel: (w) => {} }
    Image { id: pq; anchors.fill: im; visible: im.status !== Image.Ready; source: v.aberta && v.telas.length ? v.telas[v.qual][0] : ""; fillMode: Image.PreserveAspectFit; asynchronous: true }
    Image { id: im; anchors { fill: parent; margins: 70 } source: v.aberta && v.telas.length ? v.telas[v.qual][1] : ""; fillMode: Image.PreserveAspectFit; asynchronous: true; mipmap: true; sourceSize: Qt.size(1920, 1920) }
    component Seta: Rectangle { id: st; property string traco; property string nome; signal clicado(); width: 44; height: 44; radius: 22; color: ms.containsMouse ? Qt.rgba(1, 1, 1, .22) : Qt.rgba(1, 1, 1, .12); Accessible.role: Accessible.Button; Accessible.name: nome; Traco { anchors.centerIn: parent; nome: st.traco; tamanho: 20; cor: "#FFFFFF" } MouseArea { id: ms; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: st.clicado() } }
    Seta { visible: v.qual > 0; x: 14; anchors.verticalCenter: parent.verticalCenter; traco: "volta"; nome: "Anterior"; onClicado: v.ir(-1) }
    Seta { visible: v.qual < v.telas.length - 1; anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter } traco: "vai"; nome: "Próxima"; onClicado: v.ir(1) }
    Seta { anchors { right: parent.right; rightMargin: 14; top: parent.top; topMargin: 14 } traco: "x"; nome: "Fechar"; onClicado: v.aberta = false }
    Texto { anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 26 } text: (v.qual + 1) + " de " + v.telas.length; tamanho: 13; cor: Qt.rgba(1, 1, 1, .75) }
}
