import QtQuick
import Athena.Dialogos.Modelo

// O miolo da janela de Abrir (desenho 4): lugares de 200 px, cabeçalho de 58, fotos de 128 × 88, pé de 68 px.
Item {
    id: s
    property bool varios: false
    property bool soPasta: false
    property var aceita: []
    property var filtros: []
    property int filtroAtual: 0
    property string aceitar: "Abrir"
    property string frase: ""
    property string icone: ""
    property var escolhas: []               // opções extras do app
    property var respostas: ({})
    property bool mostrarSelecao: true
    signal pronto(var caminhos)
    signal cancelado()

    property var historia: []
    property int passo: -1
    property string tipo: "arquivo"         // cada tipo lembra se é visto em grade ou em lista
    property bool lista: false
    onTipoChanged: lista = Dialogo.lembrado("Abrir", "ver " + tipo, "grade") === "lista"
    readonly property bool recentes: pasta.url.toString().startsWith("recentlyused:")
    readonly property string aqui: Escolher.caminho(pasta.url)
    readonly property string titulo: recentes ? "Recentes" : Escolher.nomeDaPasta(aqui)

    function ir(url) {
        if (!url || url.toString() === "") return
        if (pasta.url.toString() === url.toString()) return
        historia = historia.slice(0, passo + 1).concat([url]); passo = historia.length - 1
        mudar(url)
    }
    function mudar(url) { campoBusca.text = ""; pasta.filtro = ""; pasta.limparSelecao(); pasta.url = url; marcar = ""; visor().positionViewAtBeginning(); visor().forceActiveFocus() }
    function voltar() { if (passo > 0) { passo--; mudar(historia[passo]) } }
    function avancar() { if (passo < historia.length - 1) { passo++; mudar(historia[passo]) } }
    function subir() { if (!recentes && aqui !== "/") { const era = aqui; ir(Escolher.subir(pasta.url)); marcar = era } }
    function visor() { return lista ? linhas : grade }
    property string marcar: ""              // ao subir, a pasta de onde se veio fica escolhida
    function comecar(caminho, escolher) { lista = Dialogo.lembrado("Abrir", "ver " + tipo, "grade") === "lista"; ir(Escolher.pasta(caminho)); marcar = escolher || "" }
    function abrirItem(i) {
        const it = pasta.item(i)
        if (!it || it.nome === undefined) return
        if (it.ehPasta) ir(Escolher.pasta(it.caminho))
        else confirmar()
    }
    function confirmar() {
        const u = pasta.urlsSelecionadas().map((x) => Escolher.caminho(x)).filter((x) => x !== "")
        if (soPasta) { pronto(u.length ? (varios ? u : [u[0]]) : [aqui]); return }
        if (!u.length) return
        if (u.length === 1 && Escolher.ehPasta(u[0])) { ir(Escolher.pasta(u[0])); return }
        const arqs = u.filter((x) => !Escolher.ehPasta(x))
        if (arqs.length) pronto(varios ? arqs : [arqs[0]])
    }
    readonly property bool podeConfirmar: soPasta ? (!recentes || pasta.selecionados > 0) : pasta.selecionados > 0

    Pasta {
        id: pasta
        aceita: s.soPasta ? [] : (s.filtros.length ? s.filtros[Math.max(0, s.filtroAtual)].padroes : [])
        soPastas: s.soPasta
        onListado: if (s.marcar !== "") { const i = indiceDe(Escolher.pasta(s.marcar)); if (i >= 0) { selecionar(i, 0); s.visor().mostrar(i) } s.marcar = "" }
    }
    Connections { target: Escolher; function onMontado(url) { s.ir(url) } }

    // teclado: setas andam, Enter abre, Backspace sobe, letras acham pelo nome, "/" e "~" digitam o caminho
    property string digitado: ""
    Timer { id: esquecer; interval: 900; onTriggered: s.digitado = "" }
    function tecla(e) {
        const v = visor(), col = lista ? 1 : grade.colunas, n = pasta.contagem
        const modo = varios && (e.modifiers & Qt.ShiftModifier) ? 2 : 0
        const andar = (d) => { if (!n) return; let i = pasta.atual < 0 || !pasta.selecionados ? (d > 0 ? 0 : n - 1) : Math.max(0, Math.min(n - 1, pasta.atual + d)); pasta.selecionar(i, modo); v.mostrar(i) }
        e.accepted = true
        if (e.modifiers & Qt.AltModifier) { if (e.key === Qt.Key_Left) voltar(); else if (e.key === Qt.Key_Right) avancar(); else if (e.key === Qt.Key_Up) subir(); else e.accepted = false; return }
        if (e.modifiers & Qt.ControlModifier) {
            if (e.key === Qt.Key_A && varios) pasta.selecionarTudo()
            else if (e.key === Qt.Key_H) pasta.ocultos = !pasta.ocultos
            else if (e.key === Qt.Key_F) campoBusca.forceActiveFocus()
            else if (e.key === Qt.Key_L) caminho.abrir(aqui + "/")
            else if (e.key === Qt.Key_1) ver(false)
            else if (e.key === Qt.Key_2) ver(true)
            else if (e.key === Qt.Key_N && e.modifiers & Qt.ShiftModifier && !recentes) novaPasta()
            else e.accepted = false
            return
        }
        switch (e.key) {
        case Qt.Key_Right: if (!lista) andar(1); break
        case Qt.Key_Left: if (!lista) andar(-1); break
        case Qt.Key_Down: andar(col); break
        case Qt.Key_Up: andar(-col); break
        case Qt.Key_Home: if (n) { pasta.selecionar(0, modo); v.mostrar(0) } break
        case Qt.Key_End: if (n) { pasta.selecionar(n - 1, modo); v.mostrar(n - 1) } break
        case Qt.Key_PageDown: andar(col * 4); break
        case Qt.Key_PageUp: andar(-col * 4); break
        case Qt.Key_Return: case Qt.Key_Enter: if (pasta.selecionados === 1 && pasta.atual >= 0 && pasta.item(pasta.atual).ehPasta) abrirItem(pasta.atual); else confirmar(); break
        case Qt.Key_Backspace: subir(); break
        case Qt.Key_F5: pasta.recarregar(); break
        default:
            if (e.text === "/" || e.text === "~") { caminho.abrir(e.text); return }
            if (e.text.length && e.text.charCodeAt(0) >= 32) { digitado += e.text; esquecer.restart(); const i = pasta.indicePorInicio(digitado, digitado.length > 1 ? Math.max(-1, pasta.atual - 1) : pasta.atual); if (i >= 0) { pasta.selecionar(i, 0); v.mostrar(i) } }
            else e.accepted = false
        }
    }
    function ver(l) { lista = l; Dialogo.lembrar("Abrir", "ver " + tipo, l ? "lista" : "grade"); visor().forceActiveFocus() }
    function novaPasta() { nova.abrir() }

    // ─── lugares
    Rectangle {
        id: lat
        width: 200; height: parent.height
        color: Tema.lateral
        topLeftRadius: 22; bottomLeftRadius: 22
        Rectangle { anchors { right: parent.right; top: parent.top; bottom: parent.bottom } width: 1; color: Tema.linha6 }
        Flickable {
            id: rol
            anchors.fill: parent
            contentHeight: col.implicitHeight + 16
            boundsBehavior: Flickable.StopAtBounds
            clip: true
            Column {
                id: col
                width: 200
                Texto { leftPadding: 20; topPadding: 18; height: 38; text: "Favoritos"; tamanho: 11.5; peso: 600; cor: Tema.tx62 }
                Repeater { model: Escolher.lugares; delegate: Lugar { required property var modelData; nome: modelData.nome; traco: modelData.icone; visible: !(s.soPasta && modelData.nome === "Recentes"); at: s.recentes ? modelData.nome === "Recentes" : pasta.url.toString() === modelData.url.toString(); onClicado: s.ir(modelData.url) } }
                Texto { leftPadding: 20; topPadding: 18; height: 38; text: "Locais"; tamanho: 11.5; peso: 600; cor: Tema.tx62 }
                Lugar { nome: "Pasta pessoal"; traco: "casa"; at: s.aqui === Escolher.casa(); onClicado: s.ir(Escolher.pasta(Escolher.casa())) }
                Lugar { nome: "Arquivos do sistema"; traco: "pc"; at: s.aqui === "/"; onClicado: s.ir(Escolher.pasta("/")) }
                Repeater { model: Escolher.aparelhos; delegate: Lugar { required property var modelData; nome: modelData.nome; traco: modelData.icone; at: modelData.url.toString() !== "" && s.pasta.url.toString() === modelData.url.toString(); onClicado: modelData.url.toString() !== "" ? s.ir(modelData.url) : Escolher.montar(modelData.udi) } }
            }
        }
        Rolagem { alvo: rol }
    }
    readonly property alias pasta: pasta

    // ─── cabeçalho
    Item {
        id: cab
        anchors { left: lat.right; right: parent.right; top: parent.top }
        height: 58
        Row {
            x: 18; anchors.verticalCenter: parent.verticalCenter; spacing: 8
            Icone { nome: "volta"; rotulo: "Voltar"; ligado: s.passo > 0; onClicado: s.voltar() }
            Icone { nome: "vai"; rotulo: "Avançar"; ligado: s.passo < s.historia.length - 1; onClicado: s.avancar() }
        }
        Text {
            anchors { left: parent.left; leftMargin: 98; right: acoes.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
            text: s.titulo; elide: Text.ElideRight
            font { family: Tema.fonte; pixelSize: 16; weight: 700 } color: Tema.tx
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: if (!s.recentes) s.menuDoCaminho(parent) }
        }
        Row {
            id: acoes
            anchors { right: parent.right; rightMargin: 18; verticalCenter: parent.verticalCenter }
            spacing: 8
            Icone { visible: s.soPasta && !s.recentes; nome: "pastanova"; rotulo: "Nova pasta"; ligado: Escolher.podeGravar(s.aqui); cor: Tema.tx; onClicado: s.novaPasta() }
            Rectangle {   // grade ou lista
                width: 94; height: 34; radius: 10; color: Tema.escuro ? Qt.rgba(1, 1, 1, .08) : Qt.rgba(0, 0, 0, .055)
                Rectangle { x: s.lista ? 48 : 3; y: 3; width: 43; height: 28; radius: 8; color: Tema.segAtivo; border { width: 1; color: Tema.contorno } Behavior on x { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } } }
                Repeater { model: ["grade", "lista"]; delegate: Item { required property string modelData; required property int index; x: index ? 48 : 3; y: 3; width: 43; height: 28; Traco { anchors.centerIn: parent; nome: modelData; tamanho: 15 } MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: s.ver(index === 1) } Accessible.role: Accessible.Button; Accessible.name: index ? "Ver em lista" : "Ver em grade" } }
            }
            Rectangle {
                width: 190; height: 30; radius: 9; anchors.verticalCenter: parent.verticalCenter
                color: Tema.escuro ? Qt.rgba(1, 1, 1, .08) : Qt.rgba(0, 0, 0, .055)
                border { width: campoBusca.activeFocus ? 2 : 0; color: Tema.destaque }
                Traco { x: 10; anchors.verticalCenter: parent.verticalCenter; nome: "busca"; tamanho: 14; grossura: 1.8; cor: Tema.tx62 }
                TextInput { activeFocusOnTab: true
                    id: campoBusca
                    anchors { left: parent.left; leftMargin: 31; right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                    clip: true; font { family: Tema.fonte; pixelSize: 13 } color: Tema.tx; selectionColor: Tema.destaque; selectedTextColor: "#FFFFFF"
                    onTextChanged: pasta.filtro = text
                    Keys.onEscapePressed: (e) => { if (text) { text = ""; e.accepted = true } else { s.visor().forceActiveFocus(); e.accepted = true } }
                    Keys.onDownPressed: { s.visor().forceActiveFocus(); if (pasta.contagem) pasta.selecionar(0, 0) }
                    onAccepted: { if (pasta.contagem) { if (!pasta.selecionados) pasta.selecionar(0, 0); s.visor().forceActiveFocus() } }
                    Text { anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter } visible: !campoBusca.text; text: "Buscar em " + s.titulo; elide: Text.ElideRight; font: campoBusca.font; color: Tema.tx50 }
                }
            }
        }
    }
    function menuDoCaminho(origem) {
        const ops = [], alvos = []
        let c = aqui
        for (let i = 0; i < 9; ++i) { ops.push({ nome: Escolher.nomeDaPasta(c), icone: c === "/" ? "computer" : Escolher.iconeDaPasta(c) }); alvos.push(c); if (c === "/") break; c = c.substring(0, c.lastIndexOf("/")) || "/" }
        menu.abrir(origem, ops, 0, (i) => { if (i > 0) s.ir(Escolher.pasta(alvos[i])) })
    }

    // ─── fotos e arquivos em grade
    GridView {
        id: grade
        visible: !s.lista
        anchors { left: lat.right; right: parent.right; top: cab.bottom; bottom: pe.top }
        // Ctrl + rodinha: figuras maiores ou menores, como no Arquivos
        property int nivel: 1
        readonly property real k: [.72, 1, 1.4, 1.9][nivel]
        readonly property int fw: Math.round(128 * k)
        readonly property int fh: Math.round(88 * k)
        WheelHandler { acceptedModifiers: Qt.ControlModifier; acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad; property real soma: 0; onWheel: (e) => { soma += e.angleDelta.y; if (Math.abs(soma) >= 120) { const i = grade.indexAt(grade.contentX + grade.width / 2, grade.contentY + grade.height / 2); grade.nivel = Math.max(0, Math.min(3, grade.nivel + (soma > 0 ? 1 : -1))); soma = 0; if (i >= 0) Qt.callLater(() => grade.positionViewAtIndex(i, GridView.Center)) } } }
        readonly property int colunas: Math.max(1, Math.floor((width - 44) / Math.max(116, fw + 17)))
        leftMargin: 22; rightMargin: 22; topMargin: 12; bottomMargin: 14
        cellWidth: (width - 44) / colunas; cellHeight: fh + 50
        model: s.lista ? null : pasta
        clip: true; reuseItems: true; cacheBuffer: 400; boundsBehavior: Flickable.StopAtBounds; keyNavigationEnabled: false; highlightFollowsCurrentItem: false
        maximumFlickVelocity: 4500; flickDeceleration: 4000
        function mostrar(i) { positionViewAtIndex(i, GridView.Contain) }
        Keys.onPressed: (e) => s.tecla(e)
        delegate: Item {
            id: d
            required property int index
            required property var model
            width: grade.cellWidth; height: grade.cellHeight
            readonly property bool esc: model.selecionado
            Item {
                id: fig
                width: grade.fw; height: grade.fh; anchors.horizontalCenter: parent.horizontalCenter
                opacity: d.model.oculto ? .55 : 1
                readonly property bool temFoto: foto.status === Image.Ready
                Rectangle { visible: d.esc; anchors.centerIn: parent; width: fig.temFoto ? grade.fw + 6 : Math.round(84 * grade.k) + 6; height: fig.temFoto ? grade.fh + 6 : Math.round(84 * grade.k) + 4; radius: 13; color: fig.temFoto ? Tema.destaque : (Tema.escuro ? Qt.rgba(1, 1, 1, .1) : Qt.rgba(0, 0, 0, .06)) }
                Image { visible: !fig.temFoto; anchors.centerIn: parent; width: Math.round(78 * grade.k); height: width; sourceSize: Qt.size(width * 2, width * 2); source: "image://icone/" + (d.model.icone.startsWith("exe:") ? "application-x-ms-dos-executable" : d.model.icone) }
                FotoRedonda { id: foto; anchors.fill: parent; raio: 10; caminho: d.model.ehImagem ? d.model.caminho : d.model.ehVideo ? "video:" + d.model.caminho : ""
                    Rectangle { visible: d.model.ehVideo && fig.temFoto; anchors { left: parent.left; bottom: parent.bottom; margins: 6 } width: 22; height: 22; radius: 11; color: Qt.rgba(0, 0, 0, .58); Simbolo { anchors.centerIn: parent; nome: "play"; tamanho: 12; cor: "#FFFFFF" } }
                }
            }
            Rectangle {
                anchors { horizontalCenter: parent.horizontalCenter; top: fig.bottom; topMargin: 9 }
                width: Math.min(grade.cellWidth - 8, Math.ceil(rot.implicitWidth) + 16); height: 19; radius: 6
                color: d.esc ? "#2A6AE8" : "transparent"
                Texto { id: rot; anchors.centerIn: parent; width: Math.min(implicitWidth, grade.cellWidth - 24); text: d.model.nome; elide: Text.ElideMiddle; tamanho: 12.5; peso: d.esc ? 500 : 400; cor: d.esc ? "#FFFFFF" : Tema.tx }
            }
            MouseArea {
                anchors.fill: parent
                onPressed: (m) => { if (!Uso.dedo) s.clicar(d.index, m) }
                onClicked: (m) => { if (Uso.dedo) s.clicar(d.index, m) }        // (com o dedo, pode ser para rolar: escolhe ao soltar)
                onDoubleClicked: s.abrirItem(d.index)
            }
        }
        MouseArea { parent: grade.contentItem; x: grade.contentX; y: grade.contentY; width: grade.width; height: grade.height; z: -1; onPressed: { grade.forceActiveFocus(); pasta.limparSelecao() } }
    }
    Rolagem { alvo: grade; visible: grade.visible && grade.visibleArea.heightRatio < .999 }
    function clicar(i, m) {
        visor().forceActiveFocus()
        pasta.selecionar(i, varios && (m.modifiers & Qt.ShiftModifier) ? 2 : varios && (m.modifiers & Qt.ControlModifier) ? 1 : 0)
    }

    // ─── em lista
    ListView {
        id: linhas
        visible: s.lista
        anchors { left: lat.right; right: parent.right; top: cab.bottom; bottom: pe.top }
        topMargin: 2; bottomMargin: 10
        model: s.lista ? pasta : null
        clip: true; reuseItems: true; boundsBehavior: Flickable.StopAtBounds; keyNavigationEnabled: false; highlightFollowsCurrentItem: false
        function mostrar(i) { positionViewAtIndex(i, ListView.Contain) }
        Keys.onPressed: (e) => s.tecla(e)
        headerPositioning: ListView.OverlayHeader
        header: Rectangle {
            width: linhas.width; height: 28; z: 3; color: Tema.conteudo
            Repeater {
                model: [{ t: "Nome", o: 0, x: 30 }, { t: "Modificado", o: 1, x: linhas.width - 290 }, { t: "Tamanho", o: 2, x: linhas.width - 120 }]
                delegate: Texto { required property var modelData; x: modelData.x; y: 6; text: modelData.t; tamanho: 11.5; peso: pasta.ordem === modelData.o ? 700 : 500; cor: pasta.ordem === modelData.o ? Tema.tx : Tema.tx62; MouseArea { anchors { fill: parent; margins: -5 } onClicked: pasta.ordem = parent.modelData.o } }
            }
        }
        delegate: Item {
            id: l
            required property int index
            required property var model
            width: linhas.width; height: 34
            readonly property bool esc: model.selecionado
            Rectangle { x: 18; width: parent.width - 36; height: parent.height; radius: 8; color: l.esc ? "#2A6AE8" : l.index % 2 ? Tema.passar : "transparent" }
            Image { x: 30; width: 22; height: 22; anchors.verticalCenter: parent.verticalCenter; sourceSize: Qt.size(44, 44); source: "image://icone/" + (l.model.icone.startsWith("exe:") ? "application-x-ms-dos-executable" : l.model.icone); opacity: l.model.oculto ? .55 : 1 }
            Text { x: 62; width: linhas.width - 300 - x; anchors.verticalCenter: parent.verticalCenter; text: l.model.nome; elide: Text.ElideMiddle; font { family: Tema.fonte; pixelSize: 13; weight: l.esc ? 500 : 400 } color: l.esc ? "#FFFFFF" : Tema.tx }
            Texto { x: linhas.width - 290; width: 160; anchors.verticalCenter: parent.verticalCenter; text: l.model.modificado || ""; elide: Text.ElideRight; tamanho: 12.5; cor: l.esc ? "#FFFFFF" : Tema.tx62 }
            Texto { x: linhas.width - 120; width: 92; anchors.verticalCenter: parent.verticalCenter; text: l.model.tamanho || ""; elide: Text.ElideRight; tamanho: 12.5; cor: l.esc ? "#FFFFFF" : Tema.tx62 }
            MouseArea { anchors.fill: parent; onPressed: (m) => { if (!Uso.dedo) s.clicar(l.index, m) } onClicked: (m) => { if (Uso.dedo) s.clicar(l.index, m) } onDoubleClicked: s.abrirItem(l.index) }
        }
        MouseArea { parent: linhas.contentItem; x: linhas.contentX; y: linhas.contentY; width: linhas.width; height: linhas.height; z: -1; onPressed: { linhas.forceActiveFocus(); pasta.limparSelecao() } }
    }
    Rolagem { alvo: linhas; visible: linhas.visible && linhas.visibleArea.heightRatio < .999 }

    // pasta vazia, sem o que procura ou sem permissão
    Column {
        anchors { horizontalCenter: grade.horizontalCenter; verticalCenter: grade.verticalCenter }
        width: 340; spacing: 6
        visible: pasta.contagem === 0 && !pasta.carregando
        Text { width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; font { family: Tema.fonte; pixelSize: 15; weight: 600 } color: Tema.tx; text: pasta.erro !== "" ? "Não dá para abrir esta pasta" : campoBusca.text ? "Nada com “" + campoBusca.text + "” aqui" : s.soPasta ? "Nenhuma pasta aqui dentro" : s.filtros.length && s.aceitaTudo() === false ? "Nada desse tipo aqui" : "Pasta vazia" }
        Texto { width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; tamanho: 13; alturaLinha: 19; cor: Tema.tx62; text: pasta.erro !== "" ? pasta.erro : campoBusca.text ? "Tente outra palavra ou outra pasta" : s.soPasta ? "Você pode usar esta mesma" : "Escolha outro lugar ao lado" }
    }
    function aceitaTudo() { const p = s.filtros.length ? s.filtros[s.filtroAtual].padroes : ["*"]; return p.indexOf("*") >= 0 || p.indexOf("*.*") >= 0 }

    // ─── pé
    Item {
        id: pe
        anchors { left: lat.right; right: parent.right; bottom: parent.bottom }
        height: 68
        Rectangle { width: parent.width; height: 1; color: Tema.linha6 }
        Image { id: figApp; visible: s.icone !== ""; x: 18; width: 30; height: 30; anchors.verticalCenter: parent.verticalCenter; sourceSize: Qt.size(60, 60); source: s.icone ? "image://icone/" + s.icone : "" }
        Text {
            anchors { left: parent.left; leftMargin: s.icone ? 56 : 20; right: extras.left; rightMargin: 14; verticalCenter: parent.verticalCenter }
            text: s.mostrarSelecao && pasta.selecionados > 1 ? pasta.selecionados + " itens escolhidos" : s.frase
            wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight
            font { family: Tema.fonte; pixelSize: 13 } color: Tema.tx62
        }
        Row {
            id: extras
            anchors { right: parent.right; rightMargin: 20; verticalCenter: parent.verticalCenter }
            spacing: 10
            Repeater {   // opções extras do próprio app (uma caixinha ou uma lista)
                model: s.escolhas
                delegate: Item {
                    required property var modelData
                    readonly property bool caixinha: !modelData.opcoes.length
                    readonly property string agora: s.respostas[modelData.id] !== undefined ? s.respostas[modelData.id] : modelData.inicial
                    width: caixinha ? marca.implicitWidth : lista1.width; height: 34
                    Marca { id: marca; visible: caixinha; anchors.verticalCenter: parent.verticalCenter; texto: modelData.rotulo; marcada: agora === "true"; onClicado: { const r = Object.assign({}, s.respostas); r[modelData.id] = agora === "true" ? "false" : "true"; s.respostas = r } }
                    Escolha { id: lista1; visible: !caixinha; width: 170; texto: { const o = modelData.opcoes.find((x) => x.id === agora); return o ? o.rotulo : modelData.rotulo } onClicado: menu.abrir(lista1, modelData.opcoes.map((o) => ({ nome: o.rotulo })), modelData.opcoes.findIndex((o) => o.id === agora), (i) => { const r = Object.assign({}, s.respostas); r[modelData.id] = modelData.opcoes[i].id; s.respostas = r }) }
                }
            }
            Escolha { id: tipos; visible: !s.soPasta && s.filtros.length > 1; width: 190; texto: s.filtros.length ? s.filtros[Math.max(0, s.filtroAtual)].nome : ""; onClicado: menu.abrir(tipos, s.filtros.map((f) => ({ nome: f.nome })), s.filtroAtual, (i) => { s.filtroAtual = i }) }
            Botao { texto: "Cancelar"; onClicado: s.cancelado() }
            Botao { texto: s.aceitar; tipo: "azul"; ligado: s.podeConfirmar; onClicado: s.confirmar() }
        }
    }

    readonly property Item menuAberto: menu
    readonly property bool janelinha: caminho.visible || nova.visible       // o Esc é dela, e não da janela inteira
    // caminho digitado ("/" ou Ctrl+L) e pasta nova: a mesma caixinha
    Caixinha { id: caminho; titulo: "Ir para a pasta"; dica: "/caminho/da/pasta"; botao: "Ir"; onFeito: (t) => { const c = t.replace(/^~/, Escolher.casa()).replace(/(.)\/+$/, "$1"); if (Escolher.ehPasta(c)) { fechar(); s.ir(Escolher.pasta(c)) } else if (Escolher.existe(c)) { fechar(); if (s.soPasta) return; s.pronto([c]) } else erro = "Não existe nada nesse caminho" } onFechado: s.visor().forceActiveFocus() }
    Caixinha { id: nova; titulo: "Nova pasta em " + s.titulo; dica: "Nome da pasta"; botao: "Criar"; onFeito: (t) => { const c = Escolher.novaPasta(s.aqui, t); if (c) { fechar(); s.ir(Escolher.pasta(c)) } else erro = t.indexOf("/") >= 0 ? "O nome não pode ter barra" : "Não deu para criar a pasta aqui" } onFechado: s.visor().forceActiveFocus() }
    Menu { id: menu }
}
