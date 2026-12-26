import QtQuick

// O aparelho Bluetooth que está pedindo (desenhos 17 e 18): o tipo dele num quadrado claro, com o selo do Bluetooth no canto
Item {
    id: a
    property string tipo: "bt"          // celular, computador, teclado, mouse, controle, fone, som ou bt
    width: 66; height: 58
    Rectangle { width: 54; height: 54; radius: 14; color: Tema.escuro ? Qt.rgba(1, 1, 1, .1) : "#EDEFF4"
        Simbolo { x: 9; y: 8; nome: a.tipo; tamanho: 30; cor: Tema.tx } }
    Rectangle { x: 33; y: 27; width: 34; height: 34; radius: 11; color: Tema.escuro ? "#262831" : "#FDFDFE"
        Quadradinho { anchors.centerIn: parent; lado: 28; simbolo: "lat-bt"; color: "#0A84FF"; proporcao: .66 } }
}
