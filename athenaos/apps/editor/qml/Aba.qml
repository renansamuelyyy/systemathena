import QtQuick

// Uma aba do alto: a da frente é um cartão branco; bolinha azul = tem mudança para guardar
Item {
    id: a
    property var texto
    property bool atual: false
    property int limite: 230
    signal escolheu()
    signal fechar()
    signal menu()
    readonly property bool emCima: m.containsMouse || mx.containsMouse
    height: 34; width: Math.min(limite, Math.ceil(nome.implicitWidth) + 15 + 9 + 11 + 10 - (texto.mudado && !emCima ? 3 : 0))
    Sombra { visible: a.atual; de: cartao; raio: 11; desce: 1; borrao: 4; forca: .13 }
    Rectangle { id: cartao; anchors.fill: parent; radius: 11; color: a.atual ? (Tema.escuro ? "#3A3D49" : "#FFFFFF") : m.containsMouse ? Tema.seg : "transparent" }
    Texto { id: nome; x: 15; anchors.verticalCenter: parent.verticalCenter; width: Math.min(Math.ceil(implicitWidth), a.width - 15 - 9 - 10 - (a.texto.mudado && !a.emCima ? 8 : 11)); elide: Text.ElideRight; text: a.texto.nome; tamanho: 13; peso: a.atual ? 600 : 400; cor: a.atual ? Tema.tx : Tema.tx62 }
    MouseArea { id: m; anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton; onPressed: (e) => { if (e.button === Qt.LeftButton) a.escolheu() } onClicked: (e) => { if (e.button === Qt.MiddleButton) a.fechar(); else if (e.button === Qt.RightButton) a.menu() }
        // arrastar muda a aba de lugar
        property real x0; property bool indo: false
        drag { target: null } preventStealing: true
        onPositionChanged: (e) => { if (!(pressedButtons & Qt.LeftButton)) return; const p = mapToItem(a.parent, e.x, 0).x; const i = a.ListView.view ? a.ListView.view.indexAt(p, 10) : -1; if (i >= 0 && i !== a.lugar) a.mudar(i) }
    }
    property int lugar: 0
    signal mudar(int para)
    Rectangle { visible: a.texto.mudado && !a.emCima; anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter } width: 8; height: 8; radius: 4; color: Tema.destaque }
    Item {
        visible: !a.texto.mudado || a.emCima; width: 19; height: 19; anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter }
        Rectangle { anchors.fill: parent; radius: 6; color: mx.containsMouse ? Tema.selecao : "transparent" }
        Traco { anchors.centerIn: parent; nome: "x"; tamanho: 11; grossura: 2.2; cor: Tema.tx62 }
        MouseArea { id: mx; anchors { fill: parent; margins: -3 } hoverEnabled: true; onClicked: a.fechar(); onDoubleClicked: {} }
    }
}
