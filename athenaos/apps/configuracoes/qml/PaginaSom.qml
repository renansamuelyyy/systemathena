import QtQuick

Column {
    id: pag
    width: parent ? parent.width : 0
    Component.onCompleted: Ajustes.lerSom()

    // enquanto arrasta, manda no máximo 12 mudanças por segundo
    property real pedidoVol: -1
    property real pedidoMic: -1
    Timer {
        id: envio
        interval: 80
        onTriggered: {
            if (pag.pedidoVol >= 0) { Ajustes.definirVolume(pag.pedidoVol); pag.pedidoVol = -1 }
            if (pag.pedidoMic >= 0) { Ajustes.definirVolumeMic(pag.pedidoMic); pag.pedidoMic = -1 }
        }
    }

    Titulo { text: "Saída"; primeiro: true }
    Cartao {
        Linha {
            titulo: "Volume"
            Simbolo {
                anchors.verticalCenter: parent.verticalCenter
                nome: Ajustes.mudo || Ajustes.volume === 0 ? "mudo" : "volume"; tamanho: 18; cor: Tema.tx2
                MouseArea { anchors.fill: parent; anchors.margins: -6; onClicked: Ajustes.definirMudo(!Ajustes.mudo) }
            }
            Deslizante {
                anchors.verticalCenter: parent.verticalCenter
                width: 260
                opacity: Ajustes.mudo ? .45 : 1
                valor: Ajustes.volume
                onMovendo: (v) => { pag.pedidoVol = v; if (!envio.running) envio.start() }
                onSolto: (v) => { pag.pedidoVol = -1; Ajustes.definirVolume(v) }
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                width: 36; horizontalAlignment: Text.AlignRight
                text: Math.round(Ajustes.volume * 100) + "%"
                font { family: Tema.fonte; pointSize: 9.375; features: { "tnum": 1 } }
                color: Tema.tx2
            }
        }
        Linha {
            titulo: "Tocar som pelo"
            ultima: true
            Escolha {
                opcoes: Ajustes.saidas.length ? Ajustes.saidas.map(s => s.nome) : ["Nenhuma saída encontrada"]
                atual: Ajustes.saidas.length ? Math.max(0, Ajustes.saidas.findIndex(s => s.padrao)) : 0
                onEscolhido: (i) => { if (Ajustes.saidas.length) Ajustes.definirSaida(Ajustes.saidas[i].id) }
            }
        }
    }

    Titulo { text: "Entrada" }
    Cartao {
        Linha {
            titulo: "Volume do microfone"
            Simbolo { anchors.verticalCenter: parent.verticalCenter; nome: "mic"; tamanho: 17; cor: Tema.tx2 }
            Deslizante {
                anchors.verticalCenter: parent.verticalCenter
                width: 260
                valor: Ajustes.volumeMic
                onMovendo: (v) => { pag.pedidoMic = v; if (!envio.running) envio.start() }
                onSolto: (v) => { pag.pedidoMic = -1; Ajustes.definirVolumeMic(v) }
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                width: 36; horizontalAlignment: Text.AlignRight
                text: Math.round(Ajustes.volumeMic * 100) + "%"
                font { family: Tema.fonte; pointSize: 9.375; features: { "tnum": 1 } }
                color: Tema.tx2
            }
        }
        Linha {
            titulo: "Ouvir pelo"
            ultima: true
            Escolha {
                opcoes: Ajustes.entradas.length ? Ajustes.entradas.map(s => s.nome) : ["Nenhum microfone encontrado"]
                atual: Ajustes.entradas.length ? Math.max(0, Ajustes.entradas.findIndex(s => s.padrao)) : 0
                onEscolhido: (i) => { if (Ajustes.entradas.length) Ajustes.definirEntrada(Ajustes.entradas[i].id) }
            }
        }
    }
}
