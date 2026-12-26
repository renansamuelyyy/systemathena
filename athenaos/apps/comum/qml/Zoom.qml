import QtQuick

// Controle de tamanho (menor e maior), no rodapé do Arquivos e no Fotos: clicar nos lados anda um passo, arrastar escolhe
Item {
    id: ctl
    property int niveis: 7
    property int nivel: 2               // -1: menor que o menor (lista)
    property int trilho: 84
    property bool vidro: false
    property string nome: "Tamanho dos ícones"
    signal escolhido(int n)
    width: trilho ? trilho + 52 : 48; height: 24          // trilho 0: só os dois botões
    readonly property color cor: vidro ? "#FFFFFF" : Tema.tx2
    activeFocusOnTab: true
    Accessible.role: Accessible.Slider; Accessible.name: nome
    Keys.onLeftPressed: escolhido(nivel - 1)
    Keys.onRightPressed: escolhido(nivel + 1)
    component Sinal: Item {
        id: s
        property bool mais: false
        width: 22; height: 24
        Rectangle { anchors.centerIn: parent; width: 20; height: 20; radius: 6; color: ms.containsMouse ? (ctl.vidro ? Qt.rgba(1, 1, 1, .18) : Tema.seg) : "transparent" }
        Rectangle { anchors.centerIn: parent; width: 9; height: 1.5; radius: 1; color: ctl.cor }
        Rectangle { visible: s.mais; anchors.centerIn: parent; width: 1.5; height: 9; radius: 1; color: ctl.cor }
        Accessible.role: Accessible.Button; Accessible.name: mais ? "Maiores" : "Menores"
        MouseArea { id: ms; anchors.fill: parent; hoverEnabled: true; onClicked: ctl.escolhido(ctl.nivel + (s.mais ? 1 : -1)) }
    }
    Sinal { id: menos; anchors.verticalCenter: parent.verticalCenter }
    Item {
        id: t
        visible: ctl.trilho > 0
        x: 26; width: ctl.trilho; height: parent.height
        readonly property real f: ctl.niveis > 1 ? Math.max(0, ctl.nivel) / (ctl.niveis - 1) : 0
        Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 3; radius: 1.5; color: ctl.vidro ? Qt.rgba(1, 1, 1, .35) : Tema.seg }
        Rectangle { anchors.verticalCenter: parent.verticalCenter; width: bola.x + 6; height: 3; radius: 1.5; color: ctl.vidro ? "#FFFFFF" : Tema.destaque; opacity: ctl.nivel < 0 ? 0 : 1 }
        Rectangle { id: bola; x: Math.round(t.f * (t.width - 12)); anchors.verticalCenter: parent.verticalCenter; width: 12; height: 12; radius: 6; color: "#FFFFFF"; opacity: ctl.nivel < 0 ? .6 : 1; border { width: ctl.activeFocus ? 2 : 1; color: ctl.activeFocus ? Tema.destaque : Qt.rgba(0, 0, 0, .2) } Behavior on x { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } } }
        MouseArea {
            anchors { fill: parent; margins: -3 }
            function ir(x) { const n = Math.round(Math.max(0, Math.min(1, (x - 9) / (t.width - 12))) * (ctl.niveis - 1)); if (n !== ctl.nivel) ctl.escolhido(n) }
            onPressed: (m) => ir(m.x)
            onPositionChanged: (m) => { if (pressed) ir(m.x) }
        }
    }
    Sinal { mais: true; x: ctl.trilho ? 30 + ctl.trilho : 26; anchors.verticalCenter: parent.verticalCenter }
}
