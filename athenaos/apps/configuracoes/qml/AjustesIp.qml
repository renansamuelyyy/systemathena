import QtQuick

// Endereço IP, DNS e internet limitada de uma conexão (cabo ou Wi-Fi), pelo uuid dela. Nada muda até apertar "Aplicar"
Column {
    id: a
    property string conexao: ""
    property int recuo: 45
    property bool ultima: true
    property bool mostrarIp: true      // no Wi-Fi o IP já aparece nos detalhes
    property var antes: ({})
    property var e: ({})
    property var erros: ({})
    property bool aplicando: false
    property string falha: ""
    readonly property bool mexeu: ["fixo", "limitada", "dns", "dnsOutro"].concat(e.fixo ? ["ip", "mascara", "roteador"] : []).some((k) => String(antes[k]) !== String(e[k]))
    readonly property var dnsIds: ["", "cloudflare", "google", "quad9", "adguard", "outro"]
    readonly property var dnsNomes: ["O do roteador", "Cloudflare, 1.1.1.1", "Google, 8.8.8.8", "Quad9, 9.9.9.9 (barra sites perigosos)", "AdGuard, 94.140.14.14 (barra anúncios)", "Outro"]
    width: parent ? parent.width : 0
    function ler() { antes = Rede.endereco(conexao); e = Object.assign({}, antes); erros = ({}) }
    function por(k, v) { const n = Object.assign({}, e); n[k] = v; e = n; falha = ""; if (erros[k]) { const r = Object.assign({}, erros); delete r[k]; erros = r } }
    function aplicar() { erros = Rede.conferir(e); if (Object.keys(erros).length) return; falha = ""; aplicando = true; Rede.aplicar(conexao, e) }
    onConexaoChanged: ler()
    Component.onCompleted: ler()
    Connections { target: Rede
        function onAplicou(c, erro) { if (c !== a.conexao) return; a.aplicando = false; a.falha = erro; if (!erro || erro.indexOf("guardadas") > 0) a.ler() }
        function onMudou() { if (!a.mexeu && !a.aplicando) a.ler() } }

    Linha { recuo: a.recuo; titulo: "Endereço IP"; sub: "Fixo serve para servidor, impressora ou jogo que pede porta aberta"
        Segmentos { opcoes: ["Automático", "Fixo"]; atual: a.e.fixo ? 1 : 0; onEscolhido: (i) => a.por("fixo", i === 1) } }
    Linha { visible: a.mostrarIp && !a.e.fixo && !!a.e.ip; recuo: a.recuo; titulo: "IP deste PC"; Text { text: a.e.ip || ""; font { family: Tema.fonte; pixelSize: 13 } color: Tema.tx2 } }
    component Campo: LinhaCampo { required property string chave; recuo: a.recuo; visible: !!a.e.fixo; text: a.e[chave] || ""; erro: a.erros[chave] || ""; onEditado: a.por(chave, text); campo.entrada.Keys.onReturnPressed: a.aplicar() }
    Campo { chave: "ip"; titulo: "IP deste PC"; dica: "192.168.0.25" }
    Campo { chave: "mascara"; titulo: "Máscara"; dica: "255.255.255.0" }
    Campo { chave: "roteador"; titulo: "Roteador"; dica: "192.168.0.1" }
    Linha { recuo: a.recuo; titulo: "DNS"; sub: a.erros.dns || "Quem descobre o endereço dos sites"; corSub: a.erros.dns ? "#C4271B" : Tema.tx2
        Escolha { opcoes: a.dnsNomes; atual: Math.max(0, a.dnsIds.indexOf(a.e.dns || "")); onEscolhido: (i) => a.por("dns", a.dnsIds[i]) } }
    LinhaCampo { visible: a.e.dns === "outro"; recuo: a.recuo; titulo: "Endereço do DNS"; dica: "1.1.1.1, 1.0.0.1"; text: a.e.dnsOutro || ""; erro: a.erros.dnsOutro || ""; onEditado: a.por("dnsOutro", text); campo.entrada.Keys.onReturnPressed: a.aplicar() }
    Linha { recuo: a.recuo; titulo: "Internet limitada"; sub: "A Loja e as atualizações esperam uma rede sem limite"; ultima: a.ultima && !pe.visible
        Chave { ligada: !!a.e.limitada; onAlternada: (l) => a.por("limitada", l) } }
    Item {
        id: pe
        visible: a.mexeu || a.aplicando || a.falha !== ""
        width: parent.width; height: 52
        Text { x: 16 + a.recuo; width: bs.x - x - 14; anchors.verticalCenter: parent.verticalCenter; wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight
            text: a.aplicando ? "Aplicando" : a.falha || "Falta aplicar"; font { family: Tema.fonte; pixelSize: 13 } color: a.falha && !a.aplicando ? (Tema.escuro ? "#FF6B5E" : "#C4271B") : Tema.tx2 }
        Row { id: bs; visible: a.mexeu; anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter } spacing: 8
            Acao { texto: "Desfazer"; secundario: true; ativo: !a.aplicando; onClicado: { a.falha = ""; a.ler() } }
            Acao { texto: "Aplicar"; ativo: !a.aplicando; onClicado: a.aplicar() } }
        Rectangle { visible: !a.ultima; anchors { left: parent.left; right: parent.right; bottom: parent.bottom } height: 1; color: Tema.linha }
    }
}
