import QtQuick

// O que está sendo baixado, na ordem
Item {
    id: p
    property var jan
    readonly property alias vista: l
    Text { id: t; x: 28; y: 2; text: "Baixando"; font { family: Tema.fonte; pixelSize: 32; weight: 700; letterSpacing: -.9 } color: Tema.tx; height: 60 }
    ListView {
        id: l
        anchors { left: parent.left; right: parent.right; top: t.bottom; bottom: parent.bottom } leftMargin: 28; clip: true; boundsBehavior: Flickable.StopAtBounds; model: Motor.trabalhos
        delegate: Item {
            id: li
            required property var modelData
            readonly property var e: { Motor.pulso; Motor.mudancas; return Motor.estado(modelData.id) }
            width: l.width - 56; height: 76
            Rectangle { width: parent.width; height: 1; color: Tema.linha6 }
            IconeApp { id: ic; anchors.verticalCenter: parent.verticalCenter; origem: li.modelData.icone }
            Column { anchors { left: ic.right; leftMargin: 14; right: bt.left; rightMargin: 24; verticalCenter: parent.verticalCenter } spacing: 6
                Texto { width: parent.width; text: li.modelData.nome; tamanho: 14.5; peso: 600; elide: Text.ElideRight }
                Rectangle { width: parent.width; height: 6; radius: 3; color: Tema.seg; Rectangle { width: parent.width * (li.e.parte || 0); height: 6; radius: 3; color: Tema.destaque } }
                Texto { width: parent.width; tamanho: 12.5; cor: Tema.tx62; elide: Text.ElideRight; recursos: ({ "tnum": 1 }); text: li.e.estado === "baixando" && li.e.total > 0 ? Formato.memoria(li.e.baixado) + " de " + Formato.memoria(li.e.total) + (li.e.falta > 0 ? ", " + (li.e.falta < 90 ? "falta 1 minuto" : "faltam " + Math.round(li.e.falta / 60) + " minutos") : "") : ({ fila: "Espera a vez", preparando: "Vendo o que precisa baixar", instalando: "Instalando", tirando: "Tirando", parando: "Parando", baixando: "Baixando" })[li.e.estado] || "" } }
            BotaoLoja { id: bt; anchors { right: parent.right; verticalCenter: parent.verticalCenter } app: li.modelData.id }
        }
    }
    Texto { visible: l.count === 0; anchors.centerIn: parent; text: "Nada baixando agora"; tamanho: 16; cor: Tema.tx62 }
}
