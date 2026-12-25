import QtQuick

// Mês pequeno: na lateral, no seletor de data e na vista de ano
Item {
    id: m
    property date mes: new Date()
    property date escolhido: new Date(0)
    property var cheios: ({})
    property bool letras: true
    property int alto: 25
    property real corpo: 12
    signal clicado(date d)
    readonly property int antes: new Date(mes.getFullYear(), mes.getMonth(), 1).getDay()
    readonly property int quantos: new Date(mes.getFullYear(), mes.getMonth() + 1, 0).getDate()
    readonly property real lado: width / 7
    height: (letras ? 22 : 0) + Math.ceil((antes + quantos) / 7) * alto
    Repeater {
        model: m.letras ? ["D", "S", "T", "Q", "Q", "S", "S"] : []
        delegate: Texto { required property string modelData; required property int index; x: index * m.lado; width: m.lado; horizontalAlignment: Text.AlignHCenter; text: modelData; tamanho: 11; peso: 500; cor: Tema.tx62 }
    }
    Repeater {
        model: m.quantos
        delegate: Item {
            id: c
            required property int index
            readonly property date dia: new Date(m.mes.getFullYear(), m.mes.getMonth(), index + 1)
            readonly property bool hoje: Datas.igual(dia, Agenda.hoje)
            readonly property bool este: Datas.igual(dia, m.escolhido)
            readonly property var ponto: m.cheios[Datas.iso(dia)]
            x: ((m.antes + index) % 7) * m.lado; y: (m.letras ? 22 : 0) + Math.floor((m.antes + index) / 7) * m.alto; width: m.lado; height: m.alto
            Rectangle { anchors.centerIn: parent; width: Math.min(m.lado, m.alto + 2); height: m.alto; radius: height / 2; color: c.hoje ? azul : c.este ? Tema.selecao : mc.containsMouse ? Tema.passar : "transparent"; readonly property color azul: Tema.destaque }
            Texto { anchors.centerIn: parent; text: c.index + 1; tamanho: m.corpo; peso: c.hoje || c.este ? 700 : 500; cor: c.hoje ? "#FFFFFF" : Tema.tx; recursos: ({ "tnum": 1 }) }
            Rectangle { visible: !!c.ponto; anchors.horizontalCenter: parent.horizontalCenter; y: parent.height / 2 + m.corpo * .62; width: 4; height: 4; radius: 2; color: c.hoje ? "#FFFFFF" : c.ponto || "transparent" }
            MouseArea { id: mc; anchors.fill: parent; hoverEnabled: true; onClicked: m.clicado(c.dia) }
        }
    }
}
