import QtQuick

// A página de um app (desenho): instalar com o andamento de verdade, as contas, as telas, o que ele faz e o que ele pode ver
Flickable {
    id: p
    property var jan
    property string app
    readonly property var f: { Catalogo.versao; return Catalogo.ficha(app) }
    readonly property var e: { Motor.pulso; Motor.mudancas; return Motor.estado(app) }
    readonly property var nova: Motor.atualizacoes.find((a) => a.id === app)
    property var o: ({})
    property bool olhando: true
    property bool tudo: false
    contentHeight: c.height + 44; clip: true; boundsBehavior: Flickable.StopAtBounds
    Connections { target: Motor; function onOlhou(id, x) { if (id === p.app) { p.o = x; p.olhando = false } } function onTerminou(id) { if (id === p.app) Motor.olhar(id) } }
    readonly property bool rede: Motor.ligado; onRedeChanged: if (rede && p.o.erro) { p.olhando = true; Motor.olhar(app) }      // a internet voltou: confere de novo
    Component.onCompleted: Motor.olhar(app)
    readonly property real ocupa: e.ocupa || o.doApp || f.ocupa || 0
    readonly property real extra: e.instalado ? 0 : Math.max(0, (o.ocupa || 0) - (o.doApp || 0))
    function tempo(s) { return s <= 0 ? "Calculando o tempo" : s < 50 ? "Falta menos de 1 minuto" : s < 90 ? "Falta 1 minuto" : s < 3600 ? "Faltam " + Math.round(s / 60) + " minutos" : "Faltam " + Formato.decimal(s / 3600, 1) + " horas" }

    component Conta: Item {
        property string grande
        property string pequeno
        property bool primeira: false
        width: Math.floor((c.width + 18) / contas.columns); height: 44
        Rectangle { visible: !parent.primeira; width: 1; height: 42; color: Tema.escuro ? Qt.rgba(1, 1, 1, .1) : Qt.rgba(28/255, 31/255, 38/255, .1) }
        Texto { x: 18; width: parent.width - 28; text: parent.grande; tamanho: 19; peso: 700; espaco: -.4; elide: Text.ElideRight }
        Texto { x: 18; y: 26; width: parent.width - 28; text: parent.pequeno; tamanho: 12.5; cor: Tema.tx62; elide: Text.ElideRight }
    }
    component Elo: Texto { id: el; signal clicado(); tamanho: 13.5; peso: 500; cor: Tema.escuro ? "#8FB6FF" : "#1F5FD6"; opacity: me.pressed ? .6 : 1; Toque { id: me; anchors { fill: parent; margins: -6 } cursorShape: Qt.PointingHandCursor; Accessible.role: Accessible.Link; Accessible.name: el.text; onClicked: el.clicado() } }

    Column {
        id: c
        x: 36; y: 4; width: parent.width - 72
        FaixaSessao { width: parent.width }
        // ── o alto: ícone, nome e o botão
        Item {
            width: parent.width; height: 112
            IconeApp { id: ic; lado: 112; origem: p.f.icone || "" }
            Column {
                anchors { left: ic.right; leftMargin: 24; right: acao.left; rightMargin: 28; verticalCenter: parent.verticalCenter } spacing: 6
                Text { width: parent.width; text: p.f.nome || ""; font { family: Tema.fonte; pixelSize: 36; weight: 700; letterSpacing: -1.1 } color: Tema.tx; elide: Text.ElideRight; fontSizeMode: Text.HorizontalFit; minimumPixelSize: 24 }
                Texto { width: parent.width; text: (p.f.resumoIngles && p.f.resumo ? "Em inglês: " : "") + (p.f.resumo || ""); tamanho: 15; cor: Tema.tx62; wrapMode: Text.WordWrap; alturaLinha: 21 }
            }
            Item {
                id: acao
                anchors { right: parent.right; verticalCenter: parent.verticalCenter } width: c.width > 700 ? 250 : 200; height: ca.height
                Column {
                    id: ca
                    width: parent.width; spacing: 0
                    // andamento (desenho)
                    Column {
                        visible: p.e.estado !== ""; width: parent.width
                        Item { width: parent.width; height: 18; Texto { text: ({ fila: "Na fila", preparando: "Preparando", baixando: "Baixando", instalando: "Instalando", tirando: "Tirando", parando: "Parando" })[p.e.estado] || ""; tamanho: 13; peso: 500 } Texto { visible: p.e.estado === "baixando"; anchors.right: parent.right; text: p.e.total > 0 ? Formato.disco(p.e.baixado).replace(Formato.disco(p.e.total).slice(-3), "") + " de " + Formato.disco(p.e.total) : Math.round((p.e.parte || 0) * 100) + "%"; tamanho: 13; peso: 500; cor: Tema.tx62; recursos: ({ "tnum": 1 }) } }
                        Rectangle { y: 28; width: parent.width; height: 8; radius: 4; color: Tema.escuro ? Qt.rgba(1, 1, 1, .12) : Qt.rgba(28/255, 31/255, 38/255, .09); clip: true
                            Rectangle { visible: !anda.running; width: parent.width * (p.e.parte || 0); height: 8; radius: 4; color: Tema.destaque; Behavior on width { NumberAnimation { duration: 240 } } }
                            Rectangle { id: vai; visible: anda.running; width: parent.width * .3; height: 8; radius: 4; color: Tema.destaque; SequentialAnimation on x { id: anda; running: p.e.estado === "preparando" || p.e.estado === "fila" || p.e.estado === "tirando" || p.e.estado === "parando"; loops: Animation.Infinite; NumberAnimation { from: -75; to: acao.width; duration: 1300; easing.type: Easing.InOutQuad } } } }
                        Item { width: 1; height: 9 }
                        Item { width: parent.width; height: 18; Texto { text: p.e.estado === "baixando" ? p.tempo(p.e.falta) : p.e.estado === "fila" ? "Começa depois do que está na frente" : p.e.estado === "preparando" ? "Vendo o que precisa baixar" : p.e.estado === "instalando" ? "Quase pronto" : "Só um instante"; tamanho: 13; cor: Tema.tx62; width: 180; elide: Text.ElideRight } Elo { visible: !!p.e.cancela; anchors.right: parent.right; text: "Cancelar"; tamanho: 13; onClicado: Motor.cancelar(p.app) } }
                    }
                    BotaoLoja { visible: p.e.estado === ""; app: p.app; cheio: true; width: parent.width }
                    Item { visible: p.e.estado === ""; width: 1; height: 10 }
                    Item {
                        visible: p.e.estado === ""; width: parent.width; height: Math.max(18, av.implicitHeight)
                        Texto { id: av; visible: !p.e.instalado || !!p.e.erro; width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap; tamanho: 13; alturaLinha: 18; cor: p.e.erro ? (Tema.escuro ? "#FF9A8F" : "#C2341F") : Tema.tx62; text: p.e.erro ? p.e.erro : p.o.baixa || p.f.baixa ? "Grátis, baixa " + Formato.disco(p.o.baixa || p.f.baixa) : p.olhando ? "Grátis" : p.o.erro ? p.o.erro : "Grátis" }
                        Row { visible: !!p.e.instalado && !p.e.erro; anchors.horizontalCenter: parent.horizontalCenter; spacing: 22; Elo { visible: !!p.nova; text: "Atualizar"; tamanho: 13; onClicado: Motor.atualizar(p.app) } Elo { text: "Tirar do computador"; tamanho: 13; onClicado: p.jan.tirar(p.app, p.f.nome) } }
                    }
                }
            }
        }
        Item { width: 1; height: 26 }
        // ── as contas
        Grid {
            id: contas
            x: -18; columns: c.width > 860 ? 5 : 3; rowSpacing: 16
            Conta { primeira: true; grande: p.f.votos > 2 ? Formato.decimal(p.f.nota, 1) + " de 5" : "Sem notas"; pequeno: p.f.votos > 2 ? Formato.milhar(p.f.votos) + " notas" : "pouca gente avaliou" }
            Conta { grande: p.ocupa > 0 ? Formato.disco(p.ocupa) : p.olhando ? "…" : "Sem tamanho"; pequeno: p.ocupa <= 0 && !p.olhando ? (p.f.debian ? "o Debian não informou" : "só dá para ver com internet") : p.extra > 5e6 ? "ocupa, mais " + Formato.disco(p.extra) + " de base" : "ocupa " + Motor.onde }
            Conta { readonly property int mb: p.f.memoria || 0;  grande: mb ? (mb < 250 ? "Leve" : mb < 600 ? "Médio" : "Pesado") : p.o.electron ? "Pesado" : p.f.pt >= 40 ? "Em português" : p.f.pt >= 0 ? "Em inglês" : p.f.versao ? "Versão " + p.f.versao.split(/[-~+]/)[0] : "Idioma?"; pequeno: mb ? "usa uns " + (mb >= 1000 ? Formato.decimal(mb / 1024, 1) + " GB" : Math.round(mb / 10) * 10 + " MB") + " de memória" : p.o.electron ? "é um site dentro de um navegador" : p.f.pt >= 40 ? (p.f.pt >= 100 ? "tudo traduzido" : p.f.pt + "% traduzido") : p.f.pt > 0 ? "só " + p.f.pt + "% em português" : p.f.pt === 0 ? "sem tradução" : p.f.versao ? "a mais nova" : "quem fez não informou" }
            Conta { primeira: contas.columns === 3; grande: p.f.livre > 0 ? "Grátis" : "Grátis para baixar"; pequeno: p.f.dinheiro & 1 ? "tem compras dentro" : p.f.dinheiro & 2 ? "tem anúncios" : p.f.livre > 0 ? "código aberto" : p.f.livre < 0 ? "licença não informada" : "código fechado, da empresa" }
            Conta { grande: p.f.quando || "Sem data"; pequeno: "última atualização" }
        }
        Item { width: 1; height: 24 }
        // ── as telas
        Item {
            id: tl
            readonly property var telas: p.f.telas || []
            visible: telas.length > 0; width: parent.width; height: visible ? 246 : 0
            ListView {
                id: lt
                anchors.fill: parent; orientation: ListView.Horizontal; spacing: 12; model: tl.telas; clip: true; boundsBehavior: Flickable.StopAtBounds
                delegate: Rectangle {
                    id: q
                    required property var modelData
                    required property int index
                    readonly property real razao: modelData[2] && modelData[3] ? modelData[2] / modelData[3] : im.implicitWidth > 0 ? im.implicitWidth / im.implicitHeight : 1.6
                    width: Math.round(Math.max(130, Math.min(560, 246 * razao))); height: 246; radius: 18; color: Tema.escuro ? "#262830" : "#EEF0F4"; clip: false
                    Connections { target: p; function onRedeChanged() { if (p.rede && im.status === Image.Error) { im.source = ""; im.source = Qt.binding(() => q.modelData[0]) } } }
                    Image { id: im; anchors.fill: parent; source: q.modelData[0]; asynchronous: true; fillMode: Image.PreserveAspectFit; smooth: true; mipmap: true; sourceSize.height: 492; opacity: status === Image.Ready ? 1 : 0; Behavior on opacity { NumberAnimation { duration: 180 } } }
                    Traco { visible: im.status !== Image.Ready; anchors.centerIn: parent; nome: "foto"; tamanho: 26; cor: Tema.tx3 }
                    Rectangle { anchors { fill: parent; margins: -8 } radius: 26; color: "transparent"; border { width: 8; color: Tema.conteudo } }      // cantos redondos sem camada na memória
                    Rectangle { anchors.fill: parent; radius: 18; color: "transparent"; border { width: 1; color: Tema.contorno } }
                    Toque { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; Accessible.role: Accessible.Button; Accessible.name: "Ampliar a tela " + (q.index + 1); onClicked: p.jan.ampliar(tl.telas, q.index) }
                }
            }
            component Seta: Rectangle { id: st; property string traco; signal clicado(); width: 38; height: 38; radius: 19; anchors.verticalCenter: parent.verticalCenter; color: Tema.escuro ? "#3A3D49" : "#FFFFFF"; border { width: 1; color: Tema.contorno } Sombra { raio: 19; desce: 3; borrao: 10; forca: .18 } Traco { anchors.centerIn: parent; nome: st.traco; tamanho: 18 } Toque { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: st.clicado() } }
            NumberAnimation { id: corre; target: lt; property: "contentX"; duration: 260; easing.type: Easing.OutCubic; function ir(d) { to = Math.max(0, Math.min(lt.contentWidth - lt.width, lt.contentX + d)); restart() } }
            Seta { visible: lt.contentX > 4; x: 10; traco: "volta"; onClicado: corre.ir(-lt.width * .7) }
            Seta { visible: lt.contentX < lt.contentWidth - lt.width - 4; anchors { right: parent.right; rightMargin: 10 } traco: "vai"; onClicado: corre.ir(lt.width * .7) }
        }
        Item { width: 1; height: tl.visible ? 24 : 0 }
        // ── sobre e o que ele pode fazer
        Grid {
            columns: c.width > 700 ? 2 : 1; columnSpacing: 44; rowSpacing: 26
            Column {
                width: c.width > 700 ? (c.width - 44) * 1.25 / 2.25 : c.width
                Row {
                    height: 32; spacing: 10
                    Texto { id: tsob; text: "Sobre"; tamanho: 19; peso: 700; espaco: -.4 }
                    Rectangle { visible: !!p.f.ingles && !!p.f.descricao; anchors.verticalCenter: tsob.verticalCenter; width: tin.implicitWidth + 16; height: 20; radius: 10; color: Tema.seg; Texto { id: tin; anchors.centerIn: parent; text: "em inglês"; tamanho: 11.5; peso: 500; cor: Tema.tx62 } }
                }
                Item { width: parent.width; height: Math.min(ds.implicitHeight, p.tudo ? 1e5 : 240); clip: true
                    Texto { id: ds; width: parent.width; text: p.f.descricao || p.f.resumo || ""; wrapMode: Text.WordWrap; tamanho: 14.5; alturaLinha: 24 }
                    Rectangle { visible: !p.tudo && ds.implicitHeight > 240; anchors.bottom: parent.bottom; width: parent.width; height: 60; gradient: Gradient { GradientStop { position: 0; color: Qt.rgba(Tema.conteudo.r, Tema.conteudo.g, Tema.conteudo.b, 0) } GradientStop { position: 1; color: Tema.conteudo } } } }
                Elo { visible: ds.implicitHeight > 240; topPadding: 8; text: p.tudo ? "Ler menos" : "Ler tudo"; onClicado: p.tudo = !p.tudo }
                Texto { visible: text !== ""; topPadding: 14; width: parent.width; wrapMode: Text.WordWrap; tamanho: 14.5; alturaLinha: 23; cor: Tema.tx62; text: { const l = []; if (p.f.autor) l.push("Feito por " + p.f.autor.replace(/\.$/, "") + (p.f.verificado ? ", com a identidade conferida" : "") + "."); if (p.f.debian) l.push("Vem do Debian."); if (p.f.pt >= 90) l.push("Em português."); else if (p.f.pt > 0) l.push("Traduzido em parte."); if (p.f.ingles && p.f.descricao) l.push("O autor só escreveu este texto em inglês."); return l.join(" ") } }
                Row { topPadding: 12; spacing: 22; Elo { visible: !!p.f.sitio; text: "Site do autor"; onClicado: Motor.abrirSite(p.f.sitio) } Elo { visible: !!p.f.doar; text: "Ajudar com dinheiro"; onClicado: Motor.abrirSite(p.f.doar) } }
                Texto { visible: !!p.f.novidades; topPadding: 24; text: "Novidades da versão " + (p.f.versao || ""); tamanho: 16; peso: 700; height: visible ? implicitHeight + 8 : 0 }
                Texto { visible: !!p.f.novidades; width: parent.width; text: p.f.novidades || ""; wrapMode: Text.WordWrap; tamanho: 14.5; alturaLinha: 23 }
            }
            Column {
                width: c.width > 700 ? (c.width - 44) / 2.25 : c.width
                Texto { text: "O que ele pode fazer"; tamanho: 19; peso: 700; espaco: -.4; height: 32 }
                Repeater {
                    model: p.o.permissoes || []
                    delegate: Item {
                        id: pe
                        required property var modelData
                        readonly property color cor: modelData.tipo === "bom" ? (Tema.escuro ? "#5FD08F" : "#1E8E4E") : modelData.tipo === "cuidado" ? (Tema.escuro ? "#FF9A8F" : "#C2341F") : modelData.tipo === "atencao" ? (Tema.escuro ? "#FFCB6B" : "#B27700") : Tema.tx62
                        width: parent.width; height: 65
                        Rectangle { width: parent.width; height: 1; color: Tema.linha6 }
                        Rectangle { y: 14; width: 34; height: 34; radius: 10; color: Qt.rgba(pe.cor.r, pe.cor.g, pe.cor.b, .11); Traco { anchors.centerIn: parent; nome: pe.modelData.simbolo === "terminal" ? "alerta" : pe.modelData.simbolo; tamanho: 18; grossura: 1.6; cor: pe.cor } }
                        Texto { x: 47; y: 13; width: parent.width - 47; text: pe.modelData.titulo; tamanho: 14; peso: 600; elide: Text.ElideRight }
                        Texto { x: 47; y: 33; width: parent.width - 47; text: pe.modelData.sub; tamanho: 13; cor: Tema.tx62; elide: Text.ElideRight }
                    }
                }
                Texto { visible: !(p.o.permissoes || []).length; width: parent.width; wrapMode: Text.WordWrap; tamanho: 13.5; alturaLinha: 20; cor: Tema.tx62; text: p.olhando ? "Conferindo…" : "Só dá para conferir com internet" }
            }
        }
        // ── parecidos
        Item { width: 1; height: par.apps.length ? 34 : 0 }
        Texto { visible: par.apps.length > 0; text: "Parecidos"; tamanho: 19; peso: 700; espaco: -.4; height: visible ? 34 : 0 }
        Grid {
            id: par
            readonly property var apps: { Catalogo.versao; return p.f.secao && !p.f.debian ? Catalogo.lista(p.f.secao, p.f.sub, "", 7).filter((a) => a.id !== p.app).slice(0, 4) : [] }
            columns: c.width > 700 ? 2 : 1; columnSpacing: 36
            Repeater { model: par.apps; delegate: LinhaApp { required property var modelData; width: par.columns === 2 ? (c.width - 36) / 2 : c.width; app: modelData; onAbrir: p.jan.ir("app:" + modelData.id) } }
        }
    }
    Texto { visible: !p.f.id; anchors.centerIn: parent; text: "Não achei este app na Loja"; tamanho: 16; cor: Tema.tx62 }
    Rolagem { alvo: p }
}
