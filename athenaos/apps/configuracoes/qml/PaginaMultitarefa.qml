import QtQuick
import QtQuick.Shapes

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
    Titulo { text: "Bordas da tela"; primeiro: true }
    Cartao {
        Linha {
            titulo: "Canto ativo"
            sub: "Encoste o mouse no canto de cima, à esquerda, para ver todas as janelas"
            ultima: true
            Chave { ligada: Ajustes.cantoAtivo; onAlternada: (l) => Ajustes.definirCantoAtivo(l) }
        }
        Demo {
            opacity: Ajustes.cantoAtivo ? 1 : .55
            desenho: Shape {
                anchors.fill: parent
                scale: 170 / 160; transformOrigin: Item.TopLeft
                preferredRendererType: Shape.CurveRenderer
                ShapePath { strokeColor: Tema.tx3; strokeWidth: 2; fillColor: "transparent"; PathSvg { path: "M10 2 H150 A8 8 0 0 1 158 10 V86 A8 8 0 0 1 150 94 H10 A8 8 0 0 1 2 86 V10 A8 8 0 0 1 10 2 Z" } }
                ShapePath { strokeColor: Tema.destaque; strokeWidth: 3; fillColor: "transparent"; PathSvg { path: "M2 30 A28 28 0 0 0 30 2" } }
                ShapePath { strokeColor: Qt.rgba(Tema.destaque.r, Tema.destaque.g, Tema.destaque.b, .5); strokeWidth: 2; fillColor: "transparent"; PathSvg { path: "M2 46 A44 44 0 0 0 46 2" } }
                ShapePath { strokeColor: "transparent"; fillColor: Tema.destaque; PathSvg { path: "M14 12 l0 22 6-6 4 9 4-2-4-9 8 0z" } }
            }
        }
        Item { width: 1; height: 16 }
    }
    Item { width: 1; height: 14 }
    Cartao {
        Linha {
            titulo: "Encaixar nas bordas"
            sub: "Arraste uma janela até a borda para ela ocupar metade da tela (ou até o alto para a tela toda)"
            ultima: true
            Chave { ligada: Ajustes.encaixar; onAlternada: (l) => Ajustes.definirEncaixar(l) }
        }
        Demo {
            opacity: Ajustes.encaixar ? 1 : .55
            desenho: Shape {
                anchors.fill: parent
                scale: 170 / 160; transformOrigin: Item.TopLeft
                preferredRendererType: Shape.CurveRenderer
                ShapePath { strokeColor: Tema.tx3; strokeWidth: 2; fillColor: "transparent"; PathSvg { path: "M10 2 H150 A8 8 0 0 1 158 10 V86 A8 8 0 0 1 150 94 H10 A8 8 0 0 1 2 86 V10 A8 8 0 0 1 10 2 Z" } }
                ShapePath { strokeColor: "transparent"; fillColor: Qt.rgba(Tema.destaque.r, Tema.destaque.g, Tema.destaque.b, .3); PathSvg { path: "M10 2 H80 V94 H10 A8 8 0 0 1 2 86 V10 A8 8 0 0 1 10 2 Z" } }
                ShapePath { strokeColor: Tema.destaque; strokeWidth: 2.5; fillColor: "transparent"; PathSvg { path: "M19 18 H69 A5 5 0 0 1 74 23 V57 A5 5 0 0 1 69 62 H19 A5 5 0 0 1 14 57 V23 A5 5 0 0 1 19 18 Z" } }
                ShapePath { strokeColor: "transparent"; fillColor: Tema.destaque; PathSvg { path: "M40 34 l0 20 5-5 4 8 4-2-4-8 7 0z" } }
            }
        }
        Item { width: 1; height: 16 }
    }

    Titulo { text: "Áreas de trabalho" }
    Cartao {
        Linha {
            titulo: "Quantidade"
            sub: "Troque de área com quatro dedos no touchpad ou Ctrl + Super + ← →"
            ultima: true
            Segmentos {
                opcoes: ["1", "2", "3", "4"]
                atual: Math.min(3, Ajustes.areas - 1)
                onEscolhido: (i) => Ajustes.definirAreas(i + 1)
            }
        }
    }
}
