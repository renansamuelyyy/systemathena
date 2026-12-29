import QtQuick

// Lateral do desenho: 236 px, 52 px livres em cima (é por onde a janela é arrastada), seções Favoritos, Locais
// e Etiquetas. Título de seção: 11 px, peso 650, 14 px em cima e 4 embaixo. Itens de 30 px (ícone 17 na cor de
// destaque, 9 px, nome 13 px); etiquetas de 28 px (bolinha 10, 10 px). As alturas fracionadas do desenho
// (o título tem 31,3 px) são somadas como no navegador e cada caixa é encaixada no pixel inteiro.
Rectangle {
    id: lat
    property url atual
    property string etiquetaAtual: ""
    signal ir(url url)
    signal irEtiqueta(string nome)
    signal menuDe(var item, real x, real y)          // botão direito num lugar, aparelho ou etiqueta
    signal soltarEm(var urls, url destino, bool copiar)

    color: Tema.lateral
    // uma conta ligada ou desligada nas Configurações aparece ao voltar para a janela
    Component.onCompleted: Sistema.lerNuvens()
    Connections { target: Qt.application; function onStateChanged() { if (Qt.application.state === Qt.ApplicationActive) Sistema.lerNuvens() } }

    readonly property var lug: Sistema.lugares
    readonly property real alturaTitulo: 32      // 14 + linha da Inter de 11 px (14, medido no desenho) + 4
    readonly property var linhas: {
        const r = []
        let y = 52
        const titulo = (t) => { r.push({ tipo: "titulo", texto: t, y0: Math.round(y), y1: Math.round(y + alturaTitulo) }); y += alturaTitulo }
        const item = (o, h) => { o.y0 = Math.round(y); o.y1 = Math.round(y + h); r.push(o); y += h }
        titulo("Favoritos")
        item({ tipo: "lugar", texto: "Recentes", icone: "recentes", url: lug.recentes }, 30)
        item({ tipo: "lugar", texto: "Pasta pessoal", icone: "inicio", url: lug.inicio }, 30)
        item({ tipo: "lugar", texto: "Área de trabalho", icone: "mesa", url: lug.mesa }, 30)
        item({ tipo: "lugar", texto: "Documentos", icone: "documentos", url: lug.documentos }, 30)
        item({ tipo: "lugar", texto: "Downloads", icone: "downloads", url: lug.downloads }, 30)
        item({ tipo: "lugar", texto: "Imagens", icone: "imagens", url: lug.imagens }, 30)
        item({ tipo: "lugar", texto: "Músicas", icone: "musicas", url: lug.musicas }, 30)
        item({ tipo: "lugar", texto: "Vídeos", icone: "videos", url: lug.videos }, 30)
        titulo("Locais")
        item({ tipo: "lugar", texto: "Este computador", icone: "computador", url: lug.computador }, 30)
        for (const n of Sistema.nuvens) item({ tipo: "lugar", texto: n.nome, icone: "nuvem", url: n.url }, 30)
        for (const d of Sistema.dispositivos)
            item({ tipo: "aparelho", texto: d.nome, icone: d.icone, url: d.url, udi: d.udi, montado: d.montado }, 30)
        titulo("Etiquetas")
        for (const e of Sistema.etiquetas) item({ tipo: "etiqueta", texto: e, cor: Sistema.corDaEtiqueta(e) }, 28)
        return r
    }

    function mesmoLugar(a, b) {
        // ("Músicas" chega escrito de dois jeitos: com o acento e em código)
        const cru = (u) => { const s = String(u).replace(/\/+$/, ""); try { return decodeURIComponent(s).normalize("NFC") } catch (e) { return s } }
        return cru(a) === cru(b)
    }

    // linha à direita (meio pixel no desenho)
    Rectangle { anchors { right: parent.right; top: parent.top; bottom: parent.bottom } width: 1; color: Tema.linha; z: 2 }

    // o alto da lateral arrasta a janela (não há barra de título)
    MouseArea {
        anchors { left: parent.left; right: parent.right; top: parent.top }
        height: 52
        onPressed: (e) => { px = e.x; py = e.y; indo = false }
        onPositionChanged: (e) => { if (!indo && Math.abs(e.x - px) + Math.abs(e.y - py) > 5) { indo = true; Sistema.moverJanela(Window.window) } }
        property real px: 0; property real py: 0; property bool indo: false
        onDoubleClicked: { const w = Window.window; w.visibility === Window.Maximized ? w.showNormal() : w.showMaximized() }
    }

    Flickable {
        anchors.fill: parent
        contentHeight: lat.linhas.length ? lat.linhas[lat.linhas.length - 1].y1 + 12 : 0
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentHeight > height
        clip: true

        Repeater {
            model: lat.linhas
            delegate: Item {
                id: d
                required property var modelData
                x: 10
                y: modelData.y0
                width: lat.width - 20
                height: modelData.y1 - modelData.y0
                readonly property bool titulo: modelData.tipo === "titulo"
                readonly property bool escolhido: modelData.tipo === "etiqueta" ? lat.etiquetaAtual === modelData.texto
                                                 : (!titulo && modelData.url && lat.etiquetaAtual === "" && lat.mesmoLugar(modelData.url, lat.atual))

                // título de seção
                Text {
                    visible: d.titulo
                    x: 10; y: 15   // 14 do desenho + 1 (a linha da Inter fica 1 px abaixo no navegador)
                    text: d.modelData.texto
                    font { family: Tema.fonte; pixelSize: 11; weight: 650 }
                    color: Tema.tx3
                }

                Rectangle {
                    visible: !d.titulo
                    anchors.fill: parent
                    radius: 8
                    color: d.escolhido ? Tema.sel : (alvo.containsDrag ? Qt.rgba(Tema.destaque.r, Tema.destaque.g, Tema.destaque.b, .18)
                                                     : (ma.containsMouse ? Tema.passar : "transparent"))
                    border { width: alvo.containsDrag ? 1.5 : 0; color: Tema.destaque }
                }
                // lugar / aparelho: ícone 17 na cor de destaque, 9 px, nome
                Simbolo {
                    visible: !d.titulo && d.modelData.tipo !== "etiqueta"
                    x: 10; y: Math.round((d.height - 17) / 2)
                    nome: d.modelData.icone || ""; tamanho: 17; cor: Tema.destaque
                }
                // etiqueta: bolinha de 10 px, 10 px até o nome
                Rectangle {
                    visible: d.modelData.tipo === "etiqueta"
                    x: 12; y: Math.round((d.height - 10) / 2)
                    width: 10; height: 10; radius: 5
                    color: d.modelData.cor || "transparent"
                }
                Text {
                    visible: !d.titulo
                    x: d.modelData.tipo === "etiqueta" ? 32 : 36
                    width: parent.width - x - (ejetar.visible ? 30 : 8)
                    height: parent.height
                    verticalAlignment: Text.AlignVCenter
                    text: d.modelData.texto
                    elide: Text.ElideRight
                    font { family: Tema.fonte; pixelSize: 13; weight: d.escolhido ? 600 : 400 }
                    color: Tema.tx
                }
                // ejetar (13 px, cinza) à direita do aparelho montado
                Simbolo {
                    id: ejetar
                    visible: d.modelData.tipo === "aparelho" && d.modelData.montado
                    x: parent.width - 10 - 13; y: Math.round((d.height - 13) / 2)
                    nome: "ejetar"; tamanho: 13; cor: maEjetar.containsMouse ? Tema.tx : Tema.tx3
                    Toque { id: maEjetar; nome: "Ejetar " + d.modelData.texto; anchors.fill: parent; anchors.margins: -6; hoverEnabled: true; onClicked: Sistema.ejetar(d.modelData.udi) }
                }
                Toque {
                    id: ma
                    nome: d.modelData.texto || ""; cursorShape: Qt.ArrowCursor
                    visible: !d.titulo
                    anchors.fill: parent
                    anchors.rightMargin: ejetar.visible ? 28 : 0
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    onClicked: (m) => {
                        const o = d.modelData
                        if (m && m.button === Qt.RightButton) { const p = mapToItem(lat, m.x, m.y); lat.menuDe(o, p.x, p.y); return }
                        if (o.tipo === "etiqueta") lat.irEtiqueta(o.texto)
                        else if (o.tipo === "aparelho" && !o.montado) Sistema.montar(o.udi)
                        else if (o.url) lat.ir(o.url)
                    }
                }
                // soltar arquivos num lugar move para lá (Ctrl copia); numa etiqueta, põe a etiqueta
                DropArea {
                    id: alvo
                    anchors.fill: parent
                    enabled: !d.titulo && (d.modelData.tipo === "etiqueta" || (d.modelData.url && /^(file|webdavs?):/.test(String(d.modelData.url))))
                    keys: ["text/uri-list"]
                    onDropped: (ev) => {
                        if (d.modelData.tipo === "etiqueta") Sistema.alternarEtiqueta(ev.urls, d.modelData.texto)
                        else lat.soltarEm(ev.urls, d.modelData.url, ev.proposedAction === Qt.CopyAction || (ev.keys && false))
                        ev.acceptProposedAction()
                    }
                }
            }
        }
    }
}
