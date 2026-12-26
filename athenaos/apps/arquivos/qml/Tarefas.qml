import QtQuick
import QtQuick.Effects

// Cartões de andamento (extrair, compactar), no canto de baixo à direita, acima do rodapé (desenho "Uso de verdade",
// prancha 3): 340 px, cantos 14, ícone 28, título 13/600, detalhe 11,5, barra de 5 px. Pronto: bolinha verde e
// "Abrir pasta"; some sozinho depois de 6 s.
Column {
    id: t
    property var janela
    anchors { right: parent.right; rightMargin: 18; bottom: parent.bottom; bottomMargin: 44 }
    spacing: 8
    z: 800
    width: 340

    ListModel { id: lista }
    function atualizar(id, tipo, titulo, pct, estado, resultado) {
        if (tipo === "dentro" && estado !== "erro") { if (estado !== "rodando") remover(id); else if (pct < 100) colocar(id, "Abrindo " + titulo, "Um instante…", pct, estado, "", ""); return }
        let tt, d = ""
        if (estado === "rodando") { tt = (tipo === "compactar" ? "Compactando " : "Extraindo ") + titulo; d = pct + "%" }
        else if (estado === "pronto") { tt = tipo === "compactar" ? titulo + " criado" : titulo + " extraído"; d = resultado ? "Em " + resultado.split("/").slice(-2, -1)[0] : "" }
        else if (estado === "erro") { tt = "Não deu para " + (tipo === "compactar" ? "compactar " : "extrair ") + titulo; d = resultado }
        else { remover(id); return }
        colocar(id, tt, d, pct, estado, resultado, tipo)
    }
    function colocar(id, titulo, detalhe, pct, estado, resultado, tipo) {
        for (let i = 0; i < lista.count; i++) if (lista.get(i).ident === id) { lista.set(i, { titulo: titulo, detalhe: detalhe, pct: pct, estado: estado, resultado: resultado || "" }); return }
        lista.append({ ident: id, titulo: titulo, detalhe: detalhe, pct: pct, estado: estado, resultado: resultado || "", tipo: tipo || "" })
    }
    function remover(id) { for (let i = 0; i < lista.count; i++) if (lista.get(i).ident === id) { lista.remove(i); return } }

    Repeater {
        model: lista
        delegate: Item {
            id: c
            required property int ident
            required property string titulo
            required property string detalhe
            required property int pct
            required property string estado
            required property string resultado
            required property string tipo
            width: 340
            height: estado === "rodando" ? 70 : estado === "erro" ? Math.max(56, textos.height + 26) : 56        // o motivo do erro aparece inteiro
            Timer { running: c.estado !== "rodando"; interval: c.estado === "erro" ? Math.max(9000, 5000 + c.detalhe.length * 70) : 6000; onTriggered: t.remover(c.ident) }
            Rectangle {
                anchors.fill: parent; radius: 14
                color: Tema.escuro ? "#2A2C35" : "#FFFFFF"
                border { width: 1; color: Tema.contorno }
                layer.enabled: true
                layer.effect: MultiEffect { shadowEnabled: true; shadowVerticalOffset: 12; shadowBlur: 1; blurMax: 36; autoPaddingEnabled: true
                                            shadowColor: Tema.escuro ? Qt.rgba(0, 0, 0, .5) : Qt.rgba(0, 0, 0, .2) }
            }
            Rectangle {
                id: bola
                x: 14; y: 14
                width: 28; height: 28; radius: c.estado === "rodando" ? 7 : 14
                color: c.estado === "pronto" ? "#34C759" : c.estado === "erro" ? "#FF3B30" : Tema.destaque
                Simbolo { anchors.centerIn: parent; tamanho: 16; cor: "#FFFFFF"; nome: c.estado === "pronto" ? "check" : c.estado === "erro" ? "info" : "compactar" }
            }
            Column {
                id: textos
                anchors { left: bola.right; leftMargin: 10; right: acao.left; rightMargin: 10; top: parent.top; topMargin: 13 }
                spacing: 1
                Text { width: parent.width; elide: c.estado === "erro" ? Text.ElideRight : Text.ElideMiddle; wrapMode: c.estado === "erro" ? Text.Wrap : Text.NoWrap; maximumLineCount: c.estado === "erro" ? 2 : 1; text: c.titulo; font { family: Tema.fonte; pixelSize: 13; weight: 600 } color: Tema.tx }
                Texto { width: parent.width; elide: c.estado === "erro" ? Text.ElideNone : Text.ElideRight; wrapMode: c.estado === "erro" ? Text.Wrap : Text.NoWrap; text: c.detalhe; tamanho: 11.5; cor: Tema.tx2 }
            }
            Item {
                id: acao
                anchors { right: parent.right; rightMargin: 14; top: parent.top; topMargin: 14 }
                width: c.estado === "pronto" && c.tipo !== "" ? abrirPasta.width : 22; height: 28
                BotaoFolha {
                    id: abrirPasta
                    visible: c.estado === "pronto" && c.tipo !== ""
                    anchors.right: parent.right
                    texto: c.tipo === "compactar" ? "Mostrar" : "Abrir pasta"
                    onClicado: {
                        const u = "file://" + c.resultado.split("/").map(encodeURIComponent).join("/")
                        if (c.tipo === "compactar") { t.janela.selecionarDepois = u; t.janela.ir(t.janela.pastaDe(u)) } else t.janela.ir(u)
                        t.remover(c.ident)
                    }
                }
                Rectangle {   // cancelar / fechar
                    visible: !abrirPasta.visible
                    anchors.right: parent.right; y: 3
                    width: 22; height: 22; radius: 11; color: Tema.seg
                    Text { anchors.centerIn: parent; text: "✕"; font { family: Tema.fonte; pixelSize: 10; weight: 700 } color: Tema.tx2 }
                    MouseArea { anchors.fill: parent; anchors.margins: -4; onClicked: { if (c.estado === "rodando") Sistema.cancelar(c.ident); t.remover(c.ident) } }
                }
            }
            Rectangle {
                visible: c.estado === "rodando"
                x: 14; y: 54; width: parent.width - 28; height: 5; radius: 3; color: Tema.seg
                Rectangle { width: parent.width * Math.max(.03, c.pct / 100); height: parent.height; radius: 3; color: Tema.destaque; Behavior on width { NumberAnimation { duration: 160 } } }
            }
        }
    }
}
