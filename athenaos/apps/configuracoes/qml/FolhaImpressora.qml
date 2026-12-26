import QtQuick

// Adicionar impressora pelo endereço (desenho "Bloco 4", janelinhas): procura enquanto a pessoa digita
Folha {
    id: f
    largura: 520
    titulo: "Adicionar impressora pelo endereço"
    texto: "O endereço aparece no visor ou nas configurações da impressora"
    property var achada: null
    property string falha: ""
    property bool olhando: false
    property string pedido: ""
    readonly property string t: campo.text.trim()
    onDadosChanged: Qt.callLater(() => campo.campo.focar())
    onConfirmou: ir()
    function ir() { if (achada && !ocupada) { ocupada = true; falha = ""; Impressoras.adicionar(achada) } else if (!olhando) olhar() }
    function olhar() { espera.stop(); if (t.length < 4 || /\s/.test(t)) return; olhando = true; falha = ""; pedido = t; Impressoras.olharEndereco(t) }
    Timer { id: espera; interval: 900; onTriggered: f.olhar() }
    Connections { target: Impressoras
        function onAchou(e, r) { if (e !== f.t) return; f.olhando = false; if (r.erro) f.falha = r.erro; else if (r.uri) f.achada = r }
        function onAdicionou(id, erro) { if (!f.achada || id !== f.achada.id) return; f.ocupada = false; if (erro) f.falha = erro; else f.fechar() } }
    CampoRotulo { id: campo; rotulo: "Endereço"; dica: "192.168.0.40"
        onEditado: { f.achada = null; f.falha = ""; f.olhando = false; espera.restart() }
        campo.entrada.Keys.onReturnPressed: f.ir() }
    Item { width: 1; height: 14 }
    Rectangle { visible: !!f.achada; width: parent.width; height: 56; radius: 12; color: Qt.rgba(48/255, 177/255, 88/255, Tema.escuro ? .18 : .12)
        Rectangle { id: q; x: 12; anchors.verticalCenter: parent.verticalCenter; width: 32; height: 32; radius: 8; color: "#1B7A33"; Simbolo { anchors.centerIn: parent; nome: "lat-impressora"; tamanho: 20; cor: "#fff" } }
        Column { anchors { left: q.right; leftMargin: 12; right: ok.left; rightMargin: 10; verticalCenter: parent.verticalCenter } spacing: 3
            Text { width: parent.width; elide: Text.ElideRight; text: f.achada ? f.achada.nome : ""; font { family: Tema.fonte; pixelSize: 13; weight: 600 } color: Tema.tx }
            Text { width: parent.width; elide: Text.ElideRight; text: f.achada ? f.achada.texto : ""; font { family: Tema.fonte; pixelSize: 12 } color: Tema.tx2 } }
        Simbolo { id: ok; anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter } nome: "check"; tamanho: 18; cor: Tema.escuro ? "#4CD16B" : "#1B7A33" } }
    Text { visible: f.olhando || f.falha !== ""; width: parent.width; wrapMode: Text.Wrap; text: f.falha || "Procurando"; font { family: Tema.fonte; pixelSize: 13 } color: f.falha ? (Tema.escuro ? "#FF6B5E" : "#C4271B") : Tema.tx2; Accessible.role: Accessible.AlertMessage; Accessible.name: text }
    botoes: [
        Acao { altura: 34; texto: "Cancelar"; secundario: true; onClicado: f.fechar() },
        Acao { altura: 34; texto: f.ocupada ? "Adicionando" : "Adicionar"; ativo: !!f.achada && !f.ocupada; onClicado: f.ir() }
    ]
}
