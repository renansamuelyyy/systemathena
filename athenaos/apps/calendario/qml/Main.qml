import QtQuick
import QtQuick.Window
import QtCore
import Qt.labs.platform as Plataforma

// Calendário (desenho): lateral de 220 com o mês pequeno, os calendários e o que vem a seguir; à direita, o dia, a semana, o mês ou o ano.
Moldura {
    id: jan
    title: "Calendário"
    width: Math.min(1360, (Screen.width || 4000) - 80); height: Math.min(832, (Screen.height || 4000) - 172)
    minimumWidth: 860; minimumHeight: Math.min(560, (Screen.height || 4000) - 172)
    larguraLateral: 220; alturaCabecalho: 0; alturaBotoes: 70
    corConteudo: Tema.conteudo

    readonly property var eu: jan             // para as peças que também têm uma "jan"
    property date data: Datas.dia(new Date())
    property date visto: data                 // o mês na tela: clicar num dia do mês vizinho escolhe o dia sem trocar de mês
    property string vista: "mes"
    property var aberto: null                 // o compromisso no cartão: {uid, rid}
    property string ultimoCal: ""
    readonly property bool variosCalendarios: Agenda.calendarios.length > 1
    readonly property bool folhaAberta: folha.aberta || folhaCal.aberta || escolhaVez.aberta || folhaArquivo.aberta || apagarCal.aberta
    Settings { id: guardado; location: StandardPaths.writableLocation(StandardPaths.ConfigLocation) + "/athena-calendariorc"; category: "Janela"; property string vista: "mes"; property string calendario: "" }
    onVistaChanged: { visto = data; guardado.vista = vista; fecharCartao() }
    onUltimoCalChanged: guardado.calendario = ultimoCal

    function vai(d) { data = d; visto = d }
    function andar(n) { fecharCartao(); vai(vista === "dia" ? Datas.mais(data, n) : vista === "semana" ? Datas.mais(data, 7 * n) : vista === "ano" ? Datas.maisMes(data, 12 * n) : data.getMonth() === visto.getMonth() ? Datas.maisMes(data, n) : Datas.maisMes(new Date(visto.getFullYear(), visto.getMonth(), 1), n)) }
    function irPara(v, d) { fecharCartao(); vai(d || data); vista = v }
    function novo(d, dia) { fecharCartao(); const a = new Date(d || data), agora = new Date(); a.setHours(Datas.igual(a, agora) ? Math.min(23, agora.getHours() + 1) : 9, 0, 0, 0); folha.abrir({ ini: a.getTime(), fim: a.getTime() + 3600000 }) }
    function novoEm(a, z) { fecharCartao(); folha.abrir({ ini: a.getTime(), fim: z.getTime() }) }
    function abrirCartao(d, item) { if (aberto && aberto.uid === d.uid && aberto.rid === d.rid && cartao.aberto) { fecharCartao(); return } const e = Agenda.evento(d.uid, d.rid); if (!e.uid) return; cartao.d = e; aberto = { uid: d.uid, rid: d.rid }; if (item) cartao.perto(item); else { cartao.x = (cartao.parent.width - cartao.width) / 2; cartao.y = 160 } cartao.aberto = true }
    function fecharCartao() { cartao.aberto = false; aberto = null }
    function editar(d) { fecharCartao(); const e = Agenda.evento(d.uid, d.rid); if (e.uid && !e.fixo) folha.abrir(e) }
    function mover(d, dias) { if (!dias) return; porEm(d, Datas.noDia(d.ini, Datas.mais(new Date(d.ini), dias)), Datas.noDia(d.fim, Datas.mais(new Date(d.fim), dias)), d.diaTodo) }
    function porEm(d, i, f, todo) { fecharCartao(); escolhaVez.perguntar(d, "Mudar", (a) => Agenda.mover(d.uid, d.rid, i, f, todo, a)) }
    function apagar(d) { fecharCartao(); escolhaVez.perguntar(d, "Apagar", (a) => Agenda.apagar(d.uid, d.rid, a)) }
    function menuDe(de, d, item) {
        if (d.fixo) { Tema.pedirMenu(de, ["Ver", "Copiar para um calendário meu"], -1, (i) => { if (i === 0) abrirCartao(d, item); else { const e = Agenda.evento(d.uid, d.rid); folha.abrir({ ini: e.ini, fim: e.fim, diaTodo: e.diaTodo, titulo: e.titulo, onde: e.onde, notas: e.ini && !String(e.uid).startsWith("feriado:") ? e.notas : "" }) } }); return }
        Tema.pedirMenu(de, ["Ver", "Editar…", "Duplicar…", "-", "Apagar"], -1, (i) => { if (i === 0) abrirCartao(d, item); else if (i === 1) editar(d); else if (i === 2) { const e = Agenda.evento(d.uid, d.rid); e.uid = ""; e.rid = 0; fecharCartao(); folha.abrir(e) } else apagar(d) })
    }
    function mostrarEvento(uid, rid) {
        const e = Number(rid) ? Agenda.evento(uid, Number(rid)) : Agenda.achar(uid); if (!e.uid) { aviso.mostrar("Esse compromisso não existe mais"); return }
        vai(Datas.dia(new Date(e.ini))); if (vista === "ano") vista = "mes"
        mostrarDepois.e = e; mostrarDepois.restart()
    }
    Timer { id: mostrarDepois; property var e; interval: 120; onTriggered: { const it = vistaAtual.item ? vistaAtual.item.etiqueta(e.uid, e.rid) : null; if (!it && jan.vista !== "dia") { jan.vista = "dia"; restart(); return } jan.fecharCartao(); jan.abrirCartao(e, it) } }
    function pedido(p) {
        if (p[0] === "mostrar") mostrarEvento(p[1], p[2]); else if (p[0] === "novo") novo()
        else if (p[0] === "dia") { const d = String(p[1]).split("-").map(Number); if (d.length === 3 && !d.some(isNaN)) irPara("dia", new Date(d[0], d[1] - 1, d[2])) }
        else if (p[0] === "assinar") folhaCal.abrir(null, true, p[1]); else if (p[0] === "arquivo") folhaArquivo.abrir(p[1])
    }
    Connections { target: Unica; function onPediu(p) { jan.pedido(p); Unica.trazer(jan) } }
    Component.onCompleted: { if (guardado.vista) vista = guardado.vista; ultimoCal = guardado.calendario; if (pedidoInicial.length) pedido(pedidoInicial) }
    Connections { target: Agenda; function onAviso(t, d) { aviso.mostrar(t, d ? "Desfazer" : "") } function onMudou() { if (jan.aberto) { const e = Agenda.evento(jan.aberto.uid, jan.aberto.rid); if (e.uid) cartao.d = e; else jan.fecharCartao() } } }

    Plataforma.MenuBar {
        Plataforma.Menu { title: "Arquivo"
            Plataforma.MenuItem { text: "Novo compromisso…"; shortcut: "Ctrl+N"; onTriggered: jan.novo() }
            Plataforma.MenuItem { text: "Novo calendário…"; onTriggered: folhaCal.abrir(null, false) }
            Plataforma.MenuItem { text: "Seguir um calendário da internet…"; onTriggered: folhaCal.abrir(null, true) }
            Plataforma.MenuSeparator {}
            Plataforma.MenuItem { text: "Trazer de um arquivo…"; onTriggered: AbrirSalvar.abrir({ titulo: "Trazer compromissos de um arquivo", em: "documentos", filtros: [["Calendários", ["*.ics", "*.ical", "*.ifb"]]] }, (l) => folhaArquivo.abrir(l[0])) }
        }
        Plataforma.Menu { title: "Editar"
            Plataforma.MenuItem { text: "Desfazer"; shortcut: "Ctrl+Z"; enabled: Agenda.temDesfazer && !jan.folhaAberta; onTriggered: Agenda.desfazer() }
            Plataforma.MenuItem { text: "Editar o compromisso…"; enabled: !!jan.aberto; onTriggered: jan.editar(jan.aberto) }
            Plataforma.MenuItem { text: "Apagar o compromisso"; enabled: !!jan.aberto; onTriggered: if (cartao.d && !cartao.d.fixo) jan.apagar(cartao.d) }
        }
        Plataforma.Menu { title: "Ver"
            Plataforma.MenuItem { text: "Dia"; shortcut: "Ctrl+1"; onTriggered: jan.vista = "dia" }
            Plataforma.MenuItem { text: "Semana"; shortcut: "Ctrl+2"; onTriggered: jan.vista = "semana" }
            Plataforma.MenuItem { text: "Mês"; shortcut: "Ctrl+3"; onTriggered: jan.vista = "mes" }
            Plataforma.MenuItem { text: "Ano"; shortcut: "Ctrl+4"; onTriggered: jan.vista = "ano" }
            Plataforma.MenuSeparator {}
            Plataforma.MenuItem { text: "Hoje"; shortcut: "Ctrl+T"; onTriggered: jan.irPara(jan.vista, Datas.dia(new Date())) }
            Plataforma.MenuItem { text: "Voltar"; onTriggered: jan.andar(-1) }
            Plataforma.MenuItem { text: "Avançar"; onTriggered: jan.andar(1) }
            Plataforma.MenuSeparator {}
            Plataforma.MenuItem { text: "Atualizar os da internet"; onTriggered: Agenda.atualizarAssinados(true) }
        }
        Plataforma.Menu { title: "Janela"
            Plataforma.MenuItem { text: "Minimizar"; shortcut: "Ctrl+M"; onTriggered: jan.showMinimized() }
            Plataforma.MenuItem { text: jan.maximizada ? "Restaurar" : "Ampliar"; onTriggered: jan.maximizada ? jan.showNormal() : jan.showMaximized() }
            Plataforma.MenuItem { text: "Fechar"; shortcut: StandardKey.Close; onTriggered: jan.close() }
        }
    }

    // ─── lateral
    lateral: Nav {
        janela: jan; icone: "office-calendar"; nome: "Calendário"
        Item { width: parent.width; height: mini.height + 12; MiniMes { id: mini; x: 16; y: 8; width: parent.width - 32; mes: jan.visto; escolhido: jan.data; onClicado: (d) => { jan.fecharCartao(); jan.vai(d); if (jan.vista === "ano") jan.vista = "dia" } } }
        NavGrupo { text: "Meus calendários" }
        Repeater {
            model: Agenda.calendarios
            delegate: NavItem {
                id: ic
                required property var modelData
                nome: modelData.nome; tem2: true
                figura: Rectangle {
                    width: 16; height: 16; radius: 5; color: ic.modelData.visivel ? ic.modelData.cor : "transparent"; border { width: ic.modelData.visivel ? 0 : 1.5; color: Tema.escuro ? Qt.rgba(1, 1, 1, .35) : Qt.rgba(28 / 255, 31 / 255, 38 / 255, .3) }
                    Traco { visible: ic.modelData.visivel; anchors.centerIn: parent; nome: "ok"; tamanho: 10; grossura: 3.2; cor: "#FFFFFF" }
                }
                onClicado: Agenda.mostrar(modelData.id, !modelData.visivel)
                onMenu: {
                    const op = ["Mudar o nome e a cor…", "Mostrar só este"], faz = [() => folhaCal.abrir(modelData), () => Agenda.soEste(modelData.id)], c = modelData
                    if (c.tipo !== "feriados") { op.push("Salvar uma cópia…"); faz.push(() => AbrirSalvar.salvar({ titulo: "Salvar uma cópia do calendário", nome: c.nome.replace(/\//g, "-") + ".ics", em: "documentos", filtros: [["Calendário", ["*.ics"]]] }, (u) => Agenda.exportar(c.id, u))) }
                    if (c.tipo === "assinado") { op.push("Atualizar agora"); faz.push(() => Agenda.atualizarAssinados(true)) }
                    op.push("-", c.tipo === "assinado" ? "Parar de seguir" : c.tipo === "feriados" ? "Tirar da lista" : "Apagar…"); faz.push(null, () => c.tipo === "local" ? apagarCal.perguntar(c) : Agenda.apagarCalendario(c.id))
                    Tema.pedirMenu(ic, op, -1, (i) => faz[i]())
                }
            }
        }
        NavGrupo { visible: !!jan.seguinte.uid; text: "A seguir" }
        Rectangle {
            visible: !!jan.seguinte.uid
            x: 14; width: parent.width - 28; height: ta.height + 24; radius: 14; color: Tema.card; border { width: 1; color: Tema.escuro ? Qt.rgba(1, 1, 1, .07) : Qt.rgba(0, 0, 0, .06) }
            Column {
                id: ta
                x: 14; y: 12; width: parent.width - 28; spacing: 3
                Texto { width: parent.width; elide: Text.ElideRight; text: jan.seguinte.titulo || ""; tamanho: 13.5; peso: 600 }
                Texto { width: parent.width; wrapMode: Text.WordWrap; text: jan.seguinte.texto || ""; tamanho: 12.5; alturaLinha: 18; cor: Tema.tx62 }
            }
            Toque { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: jan.mostrarEvento(jan.seguinte.uid, jan.seguinte.rid) }
        }
    }
    readonly property var seguinte: { Agenda.versao; return Agenda.aSeguir }

    // ─── cabeçalho (70 px)
    Arrasta { janela: jan; width: parent.width; height: 70 }
    Row {
        id: tituloMes
        // o título nunca passa por baixo dos botões: mês curto e letra menor quando a janela é estreita
        readonly property real cabe: acoes.x - x - 14
        readonly property bool curto: cabe < 250
        readonly property int letra: cabe < 250 ? 22 : 27
        clip: true; width: Math.min(implicitWidth, Math.max(60, cabe))
        x: 24; y: 35 - height / 2; spacing: 8
        readonly property var dom: Datas.domingo(jan.data)
        readonly property var sab: Datas.mais(dom, 6)
        Texto {
            text: jan.vista === "ano" ? jan.data.getFullYear() : jan.vista === "dia" ? jan.data.getDate() + " de " + Datas.meses[jan.data.getMonth()] : jan.vista === "semana" && parent.dom.getMonth() !== parent.sab.getMonth() ? Datas.maiuscula(Datas.curtos[parent.dom.getMonth()]) + (parent.dom.getFullYear() !== parent.sab.getFullYear() ? " " + parent.dom.getFullYear() : "") + " e " + Datas.curtos[parent.sab.getMonth()] : Datas.maiuscula((parent.curto && parent.cabe < 215 ? Datas.curtos : Datas.meses)[(jan.vista === "semana" ? parent.dom : jan.visto).getMonth()])
            tamanho: parent.letra; peso: 700; espaco: -.68
        }
        Texto { visible: jan.vista !== "ano"; text: jan.vista === "dia" && jan.width > 1120 ? Datas.semana[jan.data.getDay()] : (jan.vista === "semana" ? parent.sab : jan.visto).getFullYear(); tamanho: parent.letra; peso: 400; espaco: -.68; cor: Tema.tx62 }
    }
    Row {
        id: acoes
        anchors { right: parent.right; rightMargin: 18 + 55 + 18 } height: 70; spacing: jan.width < 1000 ? 6 : 10
        BotaoTraco { anchors.verticalCenter: parent.verticalCenter; traco: "volta"; dica: "Voltar"; onClicado: jan.andar(-1) }
        Rectangle { anchors.verticalCenter: parent.verticalCenter; width: th.implicitWidth + 32; height: 30; radius: 10; color: mhj.containsMouse ? Tema.selecao : Tema.escuro ? Qt.rgba(1, 1, 1, .08) : Qt.rgba(0, 0, 0, .06); Texto { id: th; anchors.centerIn: parent; text: "Hoje"; tamanho: 13; peso: 600 } Toque { id: mhj; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: jan.irPara(jan.vista, Datas.dia(new Date())) } }
        BotaoTraco { anchors.verticalCenter: parent.verticalCenter; traco: "vai"; dica: "Avançar"; onClicado: jan.andar(1) }
        // sem lugar para os quatro lado a lado: um botão com a lista
        Rectangle {
            id: qualVista
            visible: jan.width < 1000
            readonly property var nomes: ["Dia", "Semana", "Mês", "Ano"]
            readonly property int i: ["dia", "semana", "mes", "ano"].indexOf(jan.vista)
            function abrir() { Tema.pedirMenu(qualVista, nomes, i, (k) => { jan.vista = ["dia", "semana", "mes", "ano"][k] }) }
            anchors.verticalCenter: parent.verticalCenter; width: tqv.implicitWidth + 44; height: 30; radius: 10; color: mqv.containsMouse ? Tema.selecao : Tema.seg
            activeFocusOnTab: visible; Accessible.role: Accessible.Button; Accessible.name: "Ver: " + nomes[i]; Keys.onSpacePressed: abrir(); Keys.onReturnPressed: abrir()
            Texto { id: tqv; x: 14; anchors.verticalCenter: parent.verticalCenter; text: qualVista.nomes[qualVista.i] || ""; tamanho: 13; peso: 600 }
            Traco { anchors { right: parent.right; rightMargin: 9; verticalCenter: parent.verticalCenter } nome: "vai"; rotation: 90; tamanho: 13; cor: Tema.tx62 }
            MouseArea { id: mqv; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: qualVista.abrir() }
        }
        Segmentos { visible: !qualVista.visible; anchors.verticalCenter: parent.verticalCenter; opcoes: ["Dia", "Semana", "Mês", "Ano"]; tamanho: 13; atual: ["dia", "semana", "mes", "ano"].indexOf(jan.vista); onEscolhido: (i) => { jan.vista = ["dia", "semana", "mes", "ano"][i] } }
        Rectangle { anchors.verticalCenter: parent.verticalCenter; width: tn.implicitWidth + 32; height: 32; radius: 10; color: mno.pressed ? Qt.darker(Tema.destaque, 1.15) : mno.containsMouse ? Qt.darker(Tema.destaque, 1.06) : Tema.destaque; Accessible.role: Accessible.Button; Accessible.name: tn.text; Texto { id: tn; anchors.centerIn: parent; text: jan.width < 1000 ? "Novo" : "Novo compromisso"; tamanho: 13; peso: 600; cor: "#FFFFFF" } Toque { id: mno; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: jan.novo() } }
    }

    // ─── a vista
    Loader {
        id: vistaAtual
        anchors { fill: parent; topMargin: 70 }
        focus: true
        sourceComponent: jan.vista === "mes" ? vm : jan.vista === "ano" ? va : jan.vista === "semana" ? vs : vd
        // com o dedo: deslizar para o lado anda no tempo (no mês, também para cima e para baixo, como a rodinha)
        DragHandler {
            property point foi
            target: null; acceptedDevices: PointerDevice.TouchScreen; yAxis.enabled: jan.vista === "mes"
            onActiveTranslationChanged: if (active) foi = Qt.point(activeTranslation.x, activeTranslation.y)
            onActiveChanged: if (active) foi = Qt.point(0, 0); else { const d = Math.abs(foi.x) >= Math.abs(foi.y) ? foi.x : foi.y; if (Math.abs(d) > 60) jan.andar(d > 0 ? -1 : 1) }
        }
        Component { id: vm; VistaMes { jan: eu } }
        Component { id: va; VistaAno { jan: eu } }
        Component { id: vs; VistaHoras { jan: eu; quantos: 7 } }
        Component { id: vd; VistaHoras { jan: eu; quantos: 1 } }
        Keys.onPressed: (e) => {
            e.accepted = true
            if (e.key === Qt.Key_Escape) jan.fecharCartao()
            else if (e.key === Qt.Key_Left) { jan.fecharCartao(); jan.vai(Datas.mais(jan.data, -1)) }
            else if (e.key === Qt.Key_Right) { jan.fecharCartao(); jan.vai(Datas.mais(jan.data, 1)) }
            else if (e.key === Qt.Key_Up && jan.vista === "mes") { jan.fecharCartao(); jan.vai(Datas.mais(jan.data, -7)) }
            else if (e.key === Qt.Key_Down && jan.vista === "mes") { jan.fecharCartao(); jan.vai(Datas.mais(jan.data, 7)) }
            else if (e.key === Qt.Key_PageUp) jan.andar(-1)
            else if (e.key === Qt.Key_PageDown) jan.andar(1)
            else if (e.key === Qt.Key_Home) jan.irPara(jan.vista, Datas.dia(new Date()))
            else if (e.key === Qt.Key_Return) { if (jan.aberto) jan.editar(jan.aberto); else if (jan.vista === "ano" || jan.vista === "mes") jan.irPara("dia"); else jan.novo() }
            else if ((e.key === Qt.Key_Delete || e.key === Qt.Key_Backspace) && jan.aberto && cartao.d && !cartao.d.fixo) { if (!Uso.repetida) jan.apagar(cartao.d) }
            else e.accepted = false
        }
    }
    CartaoEvento { id: cartao; jan: eu; onEditar: jan.editar(d) }

    sobre: [
        AvisoBaixo { id: aviso; onApertou: Agenda.desfazer() },
        FolhaEvento {
            id: folha
            jan: eu
            onGuardar: (d) => { if (!d.uid) { if (Agenda.guardar(d, "todos")) { jan.vai(Datas.dia(new Date(d.ini))); vistaAtual.forceActiveFocus() } } else escolhaVez.perguntar(e, "Mudar", (a) => { Agenda.guardar(d, a); jan.vai(Datas.dia(new Date(d.ini))) }) }
            onApagar: (d) => jan.apagar(d)
            onSaiuSemGuardar: avisar(copia())
            // (se outro já estava sendo escrito quando a pessoa tocou em "Voltar", o aviso passa a ser dele)
            function avisar(c) { aviso.mostrarCom(c.e.uid ? "A mudança não foi guardada" : "O compromisso não foi guardado", "Voltar", () => { const a = aberta && mudou() ? copia() : null; repor(c); if (a) avisar(a) }) }
            onAbertaChanged: if (!aberta) vistaAtual.forceActiveFocus()
        },
        FolhaCalendario { id: folhaCal },
        Folha {   // um compromisso que se repete: mudar qual das vezes?
            id: escolhaVez
            property string verbo: "Mudar"
            property var faz: null
            largura: 340
            function perguntar(d, v, fn) { if (!d.repete) { fn("todos"); return } verbo = v; faz = fn; aberta = true; forceActiveFocus() }
            function ir(a) { aberta = false; faz(a) }
            onFora: aberta = false
            Texto { width: parent.width; wrapMode: Text.WordWrap; text: escolhaVez.verbo + " qual?"; tamanho: 16; peso: 700 }
            Texto { width: parent.width; wrapMode: Text.WordWrap; text: "Este compromisso se repete."; tamanho: 12.5; cor: Tema.tx62 }
            Acao { width: parent.width; implicitHeight: 34; texto: "Só este dia"; onClicado: escolhaVez.ir("este") }
            Acao { width: parent.width; implicitHeight: 34; texto: "Este e os próximos"; secundario: true; onClicado: escolhaVez.ir("seguintes") }
            Acao { width: parent.width; implicitHeight: 34; texto: "Todos"; secundario: true; onClicado: escolhaVez.ir("todos") }
            Acao { width: parent.width; implicitHeight: 34; texto: "Cancelar"; secundario: true; onClicado: escolhaVez.aberta = false }
        },
        Folha {   // .ics aberto ou escolhido
            id: folhaArquivo
            property url arquivo
            property var info: ({})
            property string para: ""
            readonly property var locais: Agenda.calendarios.filter((c) => c.tipo === "local")
            function abrir(u) { arquivo = u; info = Agenda.olharArquivo(u); if (!info.quantos) { aviso.mostrar(info.quantos === 0 ? "Não há compromissos nesse arquivo" : "Esse arquivo não é de um calendário"); return } para = jan.ultimoCal || (locais[0] ? locais[0].id : ""); aberta = true }
            function ir(id) { aberta = false; const n = Agenda.importar(arquivo, id); if (n > 0) { aviso.mostrar(n === 1 ? "1 compromisso no calendário" : n + " compromissos no calendário", "Desfazer") } else aviso.mostrar("Não consegui ler esse arquivo") }
            onFora: aberta = false
            Texto { width: parent.width; wrapMode: Text.WordWrap; text: folhaArquivo.info.quantos === 1 ? "Pôr “" + folhaArquivo.info.primeiro + "” no calendário?" : "Pôr " + folhaArquivo.info.quantos + " compromissos no calendário?"; tamanho: 16; peso: 700 }
            Dropa { id: dp; width: parent.width; texto: (folhaArquivo.locais.find((c) => c.id === folhaArquivo.para) || { nome: "Um calendário novo" }).nome; bola: (folhaArquivo.locais.find((c) => c.id === folhaArquivo.para) || { cor: "transparent" }).cor; onClicado: Tema.pedirMenu(dp, folhaArquivo.locais.map((c) => c.nome).concat(["-", "Um calendário novo, “" + folhaArquivo.info.nome + "”"]), folhaArquivo.locais.findIndex((c) => c.id === folhaArquivo.para), (i) => { folhaArquivo.para = i < folhaArquivo.locais.length ? folhaArquivo.locais[i].id : "" }) }
            Row { anchors.right: parent.right; spacing: 8; Acao { texto: "Cancelar"; secundario: true; onClicado: folhaArquivo.aberta = false } Acao { texto: "Pôr no calendário"; onClicado: folhaArquivo.ir(folhaArquivo.para || Agenda.novoCalendario(folhaArquivo.info.nome, Datas.cores[Agenda.calendarios.length % 8])) } }
        },
        Folha {
            id: apagarCal; enter: false
            property var c: ({})
            function perguntar(x) { c = x; aberta = true }
            onFora: aberta = false
            Texto { width: parent.width; wrapMode: Text.WordWrap; text: "Apagar o calendário “" + (apagarCal.c.nome || "") + "”?"; tamanho: 16; peso: 700 }
            Texto { width: parent.width; wrapMode: Text.WordWrap; text: "Os compromissos dele somem daqui. Uma cópia fica na Lixeira."; tamanho: 12.5; cor: Tema.tx62 }
            Row { anchors.right: parent.right; spacing: 8; Acao { texto: "Cancelar"; secundario: true; onClicado: apagarCal.aberta = false } Acao { texto: "Apagar"; onClicado: { apagarCal.aberta = false; Agenda.apagarCalendario(apagarCal.c.id) } } }
        }
    ]
}
