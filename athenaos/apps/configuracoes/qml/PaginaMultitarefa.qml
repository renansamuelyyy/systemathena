import QtQuick
import QtQuick.Shapes

// Multitarefa — medidas do desenho. A demonstração encosta no fim do cartão (no desenho, a margem de baixo
// dela "vaza" para fora do cartão) e os 16 px ficam como espaço até o próximo cartão.
Column {
    width: parent ? parent.width : 0

    component Demo: Rectangle {
        property alias desenho: area.data
        width: parent.width - 32; x: 16
        height: 130
        radius: 10
        color: Tema.demoFundo
        Item { id: area; anchors.centerIn: parent; width: 170; height: 102 }
    }
    component Opcao: Item {
        id: o
        property string titulo
        property string sub
        property bool escolhida: false
        signal clicada()
        width: parent ? parent.width : 0
        height: Math.round(textos.implicitHeight + 24)
        Rectangle {   // botão redondo: 18 px; escolhido = cor de destaque com miolo branco
            id: bolinha
            x: 16; anchors.verticalCenter: parent.verticalCenter
            width: 18; height: 18; radius: 9
            color: o.escolhida ? Tema.destaque : "transparent"
            border { width: o.escolhida ? 0 : 1.5; color: Tema.tx3 }
            Rectangle { visible: o.escolhida; anchors.centerIn: parent; width: 8; height: 8; radius: 4; color: "#fff" }
        }
        Column {
            id: textos
            anchors { left: bolinha.right; leftMargin: 12; right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter }
            Text { text: o.titulo; font { family: Tema.fonte; pixelSize: 13; weight: 500 } color: Tema.tx }
            Text { text: o.sub; font { family: Tema.fonte; pointSize: 8.625 } color: Tema.tx2 }
        }
        Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Tema.linha }
        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: o.clicada() }
    }

    Titulo { text: "Bordas da tela" }
    Cartao {
        Linha {
            titulo: "Canto ativo"
            sub: "Encoste o mouse no canto de cima, à esquerda, para ver todas as janelas"
            ultima: true
            Chave { ligada: Ajustes.cantoAtivo; onAlternada: (l) => Ajustes.definirCantoAtivo(l) }
        }
        Demo {
            desenho: Shape {
                anchors.fill: parent
                scale: 170 / 160; transformOrigin: Item.TopLeft
                preferredRendererType: Shape.CurveRenderer
                ShapePath { strokeColor: Qt.rgba(Tema.tx.r, Tema.tx.g, Tema.tx.b, .5); strokeWidth: 2; fillColor: "transparent"
                            PathSvg { path: "M10 2 H150 A8 8 0 0 1 158 10 V86 A8 8 0 0 1 150 94 H10 A8 8 0 0 1 2 86 V10 A8 8 0 0 1 10 2 Z" } }
                ShapePath { strokeColor: Tema.destaque; strokeWidth: 3; fillColor: "transparent"; PathSvg { path: "M2 30 A28 28 0 0 0 30 2" } }
                ShapePath { strokeColor: Qt.rgba(Tema.destaque.r, Tema.destaque.g, Tema.destaque.b, .5); strokeWidth: 2; fillColor: "transparent"; PathSvg { path: "M2 46 A44 44 0 0 0 46 2" } }
                ShapePath { strokeColor: "transparent"; fillColor: Tema.destaque; PathSvg { path: "M14 12 l0 22 6-6 4 9 4-2-4-9 8 0z" } }
            }
        }
    }
    Item { width: 1; height: 16 }
    Cartao {
        Linha {
            titulo: "Encaixar nas bordas"
            sub: "Arraste uma janela até a borda para ela ocupar metade da tela"
            ultima: true
            Chave { ligada: Ajustes.encaixar; onAlternada: (l) => Ajustes.definirEncaixar(l) }
        }
        Demo {
            desenho: Shape {
                anchors.fill: parent
                scale: 170 / 160; transformOrigin: Item.TopLeft
                preferredRendererType: Shape.CurveRenderer
                ShapePath { strokeColor: Qt.rgba(Tema.tx.r, Tema.tx.g, Tema.tx.b, .5); strokeWidth: 2; fillColor: "transparent"
                            PathSvg { path: "M10 2 H150 A8 8 0 0 1 158 10 V86 A8 8 0 0 1 150 94 H10 A8 8 0 0 1 2 86 V10 A8 8 0 0 1 10 2 Z" } }
                ShapePath { strokeColor: "transparent"; fillColor: Qt.rgba(Tema.destaque.r, Tema.destaque.g, Tema.destaque.b, .3)
                            PathSvg { path: "M10 2 H80 V94 H10 A8 8 0 0 1 2 86 V10 A8 8 0 0 1 10 2 Z" } }
                ShapePath { strokeColor: Tema.destaque; strokeWidth: 2.5; fillColor: "transparent"
                            PathSvg { path: "M19 18 H69 A5 5 0 0 1 74 23 V57 A5 5 0 0 1 69 62 H19 A5 5 0 0 1 14 57 V23 A5 5 0 0 1 19 18 Z" } }
                ShapePath { strokeColor: "transparent"; fillColor: Tema.destaque; PathSvg { path: "M40 34 l0 20 5-5 4 8 4-2-4-8 7 0z" } }
            }
        }
    }
    Item { width: 1; height: 16 }

    Titulo { text: "Áreas de trabalho"; acima: 6 }
    Cartao {
        Opcao {
            titulo: "Dinâmicas"; sub: "Novas áreas aparecem e somem conforme o uso"
            escolhida: Ajustes.dinamicas
            onClicada: Ajustes.definirDinamicas(true)
        }
        Opcao {
            titulo: "Fixas"; sub: "Sempre o mesmo número de áreas de trabalho"
            escolhida: !Ajustes.dinamicas
            onClicada: Ajustes.definirDinamicas(false)
        }
    }
}
