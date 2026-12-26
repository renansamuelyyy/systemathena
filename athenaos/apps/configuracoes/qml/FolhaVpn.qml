import QtQuick

// Adicionar VPN (desenho "Bloco 4", janelinhas): solta ou escolhe o arquivo do serviço, ou digita os dados
Folha {
    id: f
    largura: 520
    titulo: "Adicionar VPN"
    property bool digitando: false
    property url arquivo: ""
    property var lido: null                // o que o arquivo tem
    property string falha: ""
    readonly property var tipos: ["wireguard", "openvpn", "l2tp"]
    property int tipo: 0
    property var erros: ({})
    property string certificado: ""
    function olhar(u) { falha = ""; const o = Rede.olharVpn(u); if (o.erro) { lido = null; falha = o.erro; return } arquivo = u; lido = o; nome.text = o.nome; Qt.callLater(() => (o.login ? usuario : nome).campo.focar()) }
    function adicionar() {
        if (ocupada) return
        falha = ""
        if (!digitando) {
            if (!lido) return
            const e = {}; if (!nome.text.trim()) e.nome = "Dê um nome"; erros = e; if (e.nome) return
            ocupada = true; Rede.importarVpn(arquivo, nome.text.trim(), lido.login ? usuario.text.trim() : "", lido.login ? senha.text : ""); return
        }
        const d = { tipo: tipos[tipo], nome: dNome.text, servidor: dServ.text, privada: dPriv.text, publica: dPub.text, extra: dExtra.text, endereco: dEnd.text, dns: dDns.text, usuario: dUsu.text, senha: dSenha.text, certificado: certificado }
        erros = Rede.conferirVpn(d); if (Object.keys(erros).length) return
        ocupada = true; Rede.criarVpn(d)
    }
    onConfirmou: adicionar()
    Connections { target: Rede; function onVpnPronta(erro) { f.ocupada = false; if (erro) f.falha = erro; else f.fechar() } }

    // ── pelo arquivo
    Rectangle {
        id: alvo
        visible: !f.digitando && !f.lido
        width: parent.width; height: 172; radius: 14
        color: solta.containsDrag ? Qt.rgba(Tema.destaque.r, Tema.destaque.g, Tema.destaque.b, .12) : Tema.escuro ? Qt.rgba(1, 1, 1, .04) : Qt.rgba(0, 0, 0, .03)
        Canvas { anchors.fill: parent; property color cor: solta.containsDrag ? Tema.destaque : Tema.escuro ? Qt.rgba(1, 1, 1, .32) : Qt.rgba(28/255, 31/255, 38/255, .3); onCorChanged: requestPaint(); onWidthChanged: requestPaint()
            onPaint: { const x = getContext("2d"); x.reset(); x.strokeStyle = cor; x.lineWidth = 1.5; x.setLineDash([4, 3]); x.beginPath(); x.roundedRect(1, 1, width - 2, height - 2, 14, 14); x.stroke() } }
        Column { anchors.centerIn: parent; spacing: 8
            Image { anchors.horizontalCenter: parent.horizontalCenter; width: 46; height: 46; sourceSize: Qt.size(92, 92); source: "image://icone/folder-downloads" }
            Text { anchors.horizontalCenter: parent.horizontalCenter; text: "Solte aqui o arquivo da VPN"; font { family: Tema.fonte; pixelSize: 14; weight: 600 } color: Tema.tx }
            Text { anchors.horizontalCenter: parent.horizontalCenter; text: ".conf do WireGuard ou .ovpn do OpenVPN"; font { family: Tema.fonte; pixelSize: 12 } color: Tema.tx2 }
            Botao { anchors.horizontalCenter: parent.horizontalCenter; texto: "Escolher o arquivo…"; onClicado: AbrirSalvar.abrir({ titulo: "Escolha o arquivo da VPN", em: "downloads", filtros: [["Arquivos de VPN", ["*.conf", "*.ovpn"]], ["Todos os arquivos", ["*"]]] }, (l) => f.olhar(l[0])) } }
        DropArea { id: solta; anchors.fill: parent; keys: ["text/uri-list"]; onDropped: (d) => { if (d.hasUrls && d.urls.length) { d.accept(Qt.CopyAction); f.olhar(d.urls[0]) } } }
    }
    Column { visible: !f.digitando && !!f.lido; width: parent.width; spacing: 12
        Rectangle { width: parent.width; height: 56; radius: 12; color: Qt.rgba(48/255, 177/255, 88/255, Tema.escuro ? .18 : .12)
            Rectangle { id: qv; x: 12; anchors.verticalCenter: parent.verticalCenter; width: 32; height: 32; radius: 8; color: "#1B7A33"; Simbolo { anchors.centerIn: parent; nome: "vpn"; tamanho: 20; cor: "#fff" } }
            Column { anchors { left: qv.right; leftMargin: 12; right: okv.left; rightMargin: 10; verticalCenter: parent.verticalCenter } spacing: 3
                Text { width: parent.width; elide: Text.ElideRight; text: f.lido ? f.lido.tipo : ""; font { family: Tema.fonte; pixelSize: 13; weight: 600 } color: Tema.tx }
                Text { width: parent.width; elide: Text.ElideRight; text: f.lido ? (f.lido.servidor ? "Servidor " + f.lido.servidor : "Pronta para adicionar") : ""; font { family: Tema.fonte; pixelSize: 12 } color: Tema.tx2 } }
            Simbolo { id: okv; anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter } nome: "check"; tamanho: 18; cor: Tema.escuro ? "#4CD16B" : "#1B7A33" } }
        CampoRotulo { id: nome; rotulo: "Nome"; erro: f.erros.nome || ""; campo.entrada.Keys.onReturnPressed: f.adicionar() }
        CampoRotulo { id: usuario; visible: !!f.lido && f.lido.login; rotulo: "Usuário"; campo.entrada.Keys.onReturnPressed: f.adicionar() }
        CampoRotulo { id: senha; visible: usuario.visible; rotulo: "Senha"; segredo: true; campo.entrada.Keys.onReturnPressed: f.adicionar() }
        Botao { texto: "Trocar o arquivo"; onClicado: { f.lido = null; f.falha = "" } }
    }

    // ── digitando
    Column { visible: f.digitando; width: parent.width; spacing: 12
        Segmentos { opcoes: ["WireGuard", "OpenVPN", "L2TP"]; atual: f.tipo; onEscolhido: (i) => { f.tipo = i; f.erros = ({}); f.falha = "" } }
        component R: CampoRotulo { required property string chave; erro: f.erros[chave] || ""; onEditado: if (f.erros[chave]) { const n = Object.assign({}, f.erros); delete n[chave]; f.erros = n } campo.entrada.Keys.onReturnPressed: f.adicionar() }
        R { id: dNome; chave: "nome"; rotulo: "Nome"; dica: "Casa" }
        R { id: dServ; chave: "servidor"; rotulo: "Servidor"; dica: f.tipo === 0 ? "vpn.exemplo.com:51820" : "vpn.exemplo.com" }
        R { id: dPub; visible: f.tipo === 0; chave: "publica"; rotulo: "Chave pública do servidor" }
        R { id: dPriv; visible: f.tipo === 0; chave: "privada"; rotulo: "A sua chave privada"; segredo: true }
        R { id: dEnd; visible: f.tipo === 0; chave: "endereco"; rotulo: "O seu endereço na VPN"; dica: "10.8.0.2/32" }
        R { id: dUsu; visible: f.tipo > 0; chave: "usuario"; rotulo: "Usuário" }
        R { id: dSenha; visible: f.tipo > 0; chave: "senha"; rotulo: "Senha"; segredo: true }
        Column { visible: f.tipo === 1; width: parent.width; spacing: 6
            Text { text: "Certificado do servidor"; font { family: Tema.fonte; pointSize: 9.375; weight: 500 } color: Tema.tx }
            Row { spacing: 10
                Text { visible: f.certificado !== ""; anchors.verticalCenter: parent.verticalCenter; text: f.certificado.split("/").pop(); font { family: Tema.fonte; pixelSize: 13 } color: Tema.tx2 }
                Botao { texto: f.certificado ? "Trocar" : "Escolher o arquivo…"; onClicado: AbrirSalvar.abrir({ titulo: "Escolha o certificado", em: "downloads", filtros: [["Certificados", ["*.crt", "*.pem", "*.cer"]], ["Todos os arquivos", ["*"]]] }, (l) => { f.certificado = decodeURIComponent(String(l[0]).replace("file://", "")); f.erros = ({}) }) } }
            Text { visible: !!f.erros.certificado; text: f.erros.certificado || ""; font { family: Tema.fonte; pixelSize: 12 } color: Tema.escuro ? "#FF6B5E" : "#C4271B" } }
        R { id: dExtra; visible: f.tipo !== 1; chave: "extra"; rotulo: "Chave compartilhada (se o serviço der uma)"; segredo: true }
        R { id: dDns; visible: f.tipo === 0; chave: "dns"; rotulo: "DNS (se o serviço der um)"; dica: "10.8.0.1" }
    }
    Text { visible: f.falha !== ""; width: parent.width; topPadding: 12; wrapMode: Text.Wrap; text: f.falha; font { family: Tema.fonte; pixelSize: 13 } color: Tema.escuro ? "#FF6B5E" : "#C4271B"; Accessible.role: Accessible.AlertMessage; Accessible.name: text }

    esquerda: [ Botao { texto: f.digitando ? "Usar um arquivo" : "Digitar os dados"; ativo: !f.ocupada; onClicado: { f.digitando = !f.digitando; f.falha = ""; f.erros = ({}); if (f.digitando) Qt.callLater(() => dNome.campo.focar()) } } ]
    botoes: [
        Acao { altura: 34; texto: "Cancelar"; secundario: true; onClicado: f.fechar() },
        Acao { altura: 34; texto: f.ocupada ? "Adicionando" : "Adicionar"; ativo: !f.ocupada && (f.digitando || !!f.lido); onClicado: f.adicionar() }
    ]
}
