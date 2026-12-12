import QtQuick

// Cartão do desenho: nome + detalhe à direita, número grande (700 26px) e o gráfico do período
Cartao {
    id: c
    property string nome
    property string detalhe
    property string valor
    property color cor: "#0A84FF"
    property var valores: []
    property real maximo: 100
    property real inicio: 0          // onde o histórico começa (0..1 da largura)
    property int alturaCurva: 58
    property var segunda: null       // segunda linha (rede: upload; disco: escrita)
    property color corSegunda: "#0A84FF"
    property string semDados: "sem dados"
    signal clicado()

    Item {
        width: c.width
        height: 14 + 16 + 6 + 32 + 6 + c.alturaCurva + 12
        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: c.clicado() }
        Text {
            x: 16; y: 14
            text: c.nome
            font { family: Tema.fonte; pixelSize: 13; weight: 600 }
            color: Tema.tx
        }
        Texto {
            anchors { right: parent.right; rightMargin: 16 }
            y: 15
            text: c.detalhe
            tamanho: 11.5
            cor: Tema.tx2
        }
        Text {
            x: 16; y: 14 + 16 + 6
            text: c.valor
            font { family: Tema.fonte; pixelSize: 26; weight: 700; letterSpacing: -.5 }
            color: Tema.tx
        }
        Item {
            id: area
            x: 16; width: parent.width - 32
            y: 14 + 16 + 6 + 32 + 6
            height: c.alturaCurva
            Curva {
                x: area.width * c.inicio
                width: area.width - x
                height: parent.height
                valores: c.valores
                maximo: c.maximo
                cor: c.cor
            }
            Curva {
                visible: !!c.segunda
                x: area.width * c.inicio
                width: area.width - x
                height: parent.height
                valores: c.segunda || []
                maximo: c.maximo
                cor: c.corSegunda
                preencher: false
            }
            Texto {
                visible: c.inicio >= .999 || c.valores.length === 0
                anchors.centerIn: parent
                text: c.inicio >= .999 ? "juntando dados…" : c.semDados
                tamanho: 11.5
                cor: Tema.tx3
            }
        }
    }
}
