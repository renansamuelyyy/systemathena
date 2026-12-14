import QtQuick

// Passo da instalação: feito (verde com visto), agora (anel azul com miolo) ou depois (anel cinza)
Row {
    id: p
    property string nome
    property string estado: ""
    spacing: 12
    Item {
        width: 20; height: 20
        Rectangle { visible: p.estado === "feito"; anchors.fill: parent; radius: 10; color: "#34C759"
            Simbolo { anchors.centerIn: parent; nome: "inst-ok"; tamanho: 12; cor: "#fff" } }
        Rectangle { visible: p.estado === "agora"; anchors.fill: parent; radius: 10; color: "transparent"; border { width: 2; color: Tema.destaque }
            Rectangle { anchors.centerIn: parent; width: 8; height: 8; radius: 4; color: Tema.destaque } }
        Rectangle { visible: p.estado === ""; anchors.fill: parent; radius: 10; color: "transparent"; border { width: 1.5; color: Tema.tx3 } }
    }
    Text { anchors.verticalCenter: parent.verticalCenter; text: p.nome
           font { family: Tema.fonte; pixelSize: 13; weight: p.estado === "agora" ? 600 : 500 }
           color: p.estado === "feito" ? Tema.tx2 : p.estado === "agora" ? Tema.tx : Tema.tx3 }
}
