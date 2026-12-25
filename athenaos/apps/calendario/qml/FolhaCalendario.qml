import QtQuick

// Novo calendário, mudar um que existe, ou seguir um da internet
Folha {
    id: f
    property string id2: ""
    property bool rede: false
    property color cor: Datas.cores[0]
    signal feito(string id)
    function abrir(c, r, u) { id2 = c ? c.id : ""; rede = !!r; cor = c ? c.cor : Datas.cores[Agenda.calendarios.length % Datas.cores.length]; nm.texto = c ? c.nome : ""; en.texto = u || ""; ruim.visible = false; aberta = true; (rede ? en : nm).focar() }
    function ir() {
        if (rede) { if (!Agenda.assinar(en.texto, nm.texto.trim(), cor)) { ruim.visible = true; return } }
        else { if (!nm.texto.trim()) { nm.focar(); return } if (id2) Agenda.mudarCalendario(id2, nm.texto, cor); else feito(Agenda.novoCalendario(nm.texto, cor)) }
        aberta = false
    }
    onFora: aberta = false
    Texto { text: f.id2 ? "Mudar o calendário" : f.rede ? "Seguir um calendário da internet" : "Novo calendário"; tamanho: 16; peso: 700 }
    Texto { visible: f.rede; width: parent.width; wrapMode: Text.WordWrap; tamanho: 12.5; alturaLinha: 18; cor: Tema.tx62; text: "Cole o endereço dele (termina em .ics). No Google Agenda, fica em Configurações, no seu calendário, em “Endereço secreto no formato iCal”. Aqui ele aparece só para ver e se atualiza sozinho." }
    Campo { id: en; visible: f.rede; width: parent.width; dica: "https://…"; onConfirmado: nm.focar(); Keys.onEscapePressed: f.aberta = false }
    Texto { id: ruim; visible: false; text: "Esse endereço não vale. Ele começa com https:// ou webcal://"; tamanho: 12.5; cor: "#D92D20" }
    Campo { id: nm; width: parent.width; dica: "Nome"; onConfirmado: f.ir(); Keys.onEscapePressed: f.aberta = false }
    Row {
        spacing: 9
        Repeater { model: Datas.cores; delegate: Rectangle { required property string modelData; width: 24; height: 24; radius: 12; color: modelData; Traco { visible: String(f.cor).toUpperCase() === parent.modelData; anchors.centerIn: parent; nome: "ok"; tamanho: 13; grossura: 3; cor: "#FFFFFF" } MouseArea { anchors { fill: parent; margins: -4 } cursorShape: Qt.PointingHandCursor; onClicked: f.cor = parent.modelData } } }
    }
    Row { anchors.right: parent.right; spacing: 8; Acao { texto: "Cancelar"; secundario: true; onClicado: f.aberta = false } Acao { texto: f.id2 ? "Guardar" : f.rede ? "Seguir" : "Criar"; onClicado: f.ir() } }
}
