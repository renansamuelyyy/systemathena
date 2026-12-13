import QtQuick

// Chaves físicas para cadastrar: as escolhidas (a primeira é a principal) e "Adicionar outra chave…" com o que está
// conectado agora (pendrives e HDs externos, chaves de segurança FIDO2)
Cartao {
    id: ec
    property var escolhidas: []
    readonly property var disponiveis: {
        const r = []
        for (const f of Fortes.chavesFido) if (!escolhidas.some(e => e.dispositivo === f.dispositivo)) r.push({ tipo: "fido", dispositivo: f.dispositivo, nome: f.nome })
        for (const d of Fortes.discos) if (!escolhidas.some(e => e.raiz === d.raiz)) r.push({ tipo: "pendrive", raiz: d.raiz, nome: d.nome })
        return r
    }
    function limpar() { escolhidas = [] }
    Repeater {
        model: ec.escolhidas
        delegate: LinhaChave {
            required property var modelData
            required property int index
            tipo: modelData.tipo
            nome: modelData.nome
            sub: index === 0 ? "principal" : "reserva · guarde em outro lugar"
            Text { anchors.verticalCenter: parent.verticalCenter; text: "Remover"; font { family: Tema.fonte; pixelSize: 13; weight: 500 } color: "#FF3B30"
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: ec.escolhidas = ec.escolhidas.filter((x, i) => i !== index) } }
        }
    }
    Item {
        id: adicionar
        width: parent.width; height: 36
        Text {
            id: tAd
            x: 14; anchors.verticalCenter: parent.verticalCenter
            text: ec.disponiveis.length ? "Adicionar outra chave…" : (ec.escolhidas.length ? "Conecte outro pendrive ou chave para ter uma reserva" : "Conecte um pendrive ou uma chave de segurança")
            font { family: Tema.fonte; pixelSize: 13; weight: 500 }
            color: ec.disponiveis.length ? "#3478F6" : Tema.tx3
        }
        MouseArea {
            anchors.fill: parent
            enabled: ec.disponiveis.length > 0
            cursorShape: Qt.PointingHandCursor
            onClicked: Tema.pedirMenu(tAd, ec.disponiveis.map(d => (d.tipo === "fido" ? "Chave de segurança: " : "Pendrive: ") + d.nome), -1,
                                      (i) => ec.escolhidas = ec.escolhidas.concat([ec.disponiveis[i]]))
        }
    }
}
