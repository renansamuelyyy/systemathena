import QtQuick

// Criar e mudar um compromisso
Folha {
    id: f
    property var jan
    property var e: ({})            // o que está sendo editado: uid, rid, cal, cor…
    property date ini: new Date()
    property date fim: new Date()
    property bool todo: false
    property int avisoMin: 1 << 30
    property string repete: "nao"
    property real ate: 0
    property var dias: []             // 0 = domingo
    property string calId: ""
    property color cor: Tema.destaque
    property bool corPropria: false
    readonly property bool novo: !e.uid
    signal guardar(var d)
    signal apagar(var d)
    largura: 480
    readonly property var locais: { Agenda.versao; return Agenda.calendarios.filter((c) => c.tipo === "local") }
    readonly property var este: locais.find((c) => c.id === calId) || locais[0] || { nome: "", cor: Tema.destaque }
    function abrir(d) {
        e = d; ini = new Date(d.ini); fim = new Date(d.fim); todo = !!d.diaTodo; avisoMin = d.avisoMin === undefined ? (todo ? 1 << 30 : 30) : d.avisoMin; repete = d.repetir ? d.repetir.tipo : "nao"; ate = d.repetir ? d.repetir.ate : 0; dias = d.repetir && d.repetir.dias ? d.repetir.dias : [new Date(d.ini).getDay()]
        calId = d.cal || jan.ultimoCal || (locais[0] ? locais[0].id : ""); corPropria = !!d.corPropria; cor = corPropria ? d.cor : este.cor
        ti.text = d.titulo && d.uid ? d.titulo : d.titulo || ""; on.texto = d.onde || ""; pe.texto = (d.pessoas || []).join(", "); no.text = d.notas || ""; retrato = foto(); aberta = true; ti.forceActiveFocus(); if (!novo) ti.cursorPosition = ti.length
    }
    function porIni(d) { const dura = fim - ini; ini = d; fim = new Date(d.getTime() + dura) }
    function porFim(d) { fim = d < ini ? new Date(todo ? ini.getTime() : ini.getTime() + 3600000) : d }
    function comHora(d, m) { return new Date(d.getFullYear(), d.getMonth(), d.getDate(), Math.floor(m / 60), m % 60) }
    function pronto() {
        hi.valer(); hf.valer()
        let i = ini, z = fim; if (todo) { i = Datas.dia(ini); z = Datas.dia(fim) }
        jan.ultimoCal = calId; aberta = false
        guardar({ uid: e.uid || "", rid: e.rid || 0, cal: calId, titulo: ti.text.trim() || "Sem título", diaTodo: todo, ini: i.getTime(), fim: z.getTime(), avisoMin: avisoMin, repetir: repete === "dias" ? { tipo: repete, ate: ate, dias: dias } : { tipo: repete, ate: ate }, onde: on.texto, pessoas: pe.texto.split(",").map((x) => x.trim()).filter((x) => x), notas: no.text, corPropria: corPropria, cor: cor })
    }
    // o que está na folha, para saber se algo mudou desde que ela abriu
    property string retrato: ""
    // tudo o que estava escrito, para o "Voltar" devolver mesmo que outro compromisso tenha sido aberto depois
    function copia() { return { e: e, ini: ini, fim: fim, todo: todo, avisoMin: avisoMin, repete: repete, ate: ate, dias: dias, calId: calId, cor: cor, corPropria: corPropria, retrato: retrato, t: ti.text, o: on.texto, p: pe.texto, n: no.text } }
    function repor(c) {
        e = c.e; todo = c.todo; ini = c.ini; fim = c.fim; avisoMin = c.avisoMin; repete = c.repete; ate = c.ate; dias = c.dias; calId = c.calId; corPropria = c.corPropria; cor = c.cor
        ti.text = c.t; on.texto = c.o; pe.texto = c.p; no.text = c.n; retrato = c.retrato; aberta = true; ti.forceActiveFocus(); ti.cursorPosition = ti.length
    }
    function foto() { return JSON.stringify([ti.text.trim(), on.texto, pe.texto, no.text, ini.getTime(), fim.getTime(), todo, avisoMin, repete, ate, dias, calId, String(cor)]) }
    avisaAoSair: true; mudou: () => foto() !== retrato
    onFora: sair()
    Keys.onEscapePressed: sair()
    Keys.onPressed: (k) => { if (k.modifiers & Qt.ControlModifier && (k.key === Qt.Key_Return || k.key === Qt.Key_S)) { k.accepted = true; pronto() } }
    component Rotulo: Texto { width: 78; anchors.verticalCenter: parent.verticalCenter; horizontalAlignment: Text.AlignRight; tamanho: 13; cor: Tema.tx62 }
    TextInput {
        id: ti
        width: parent.width; font { family: Tema.fonte; pixelSize: 21; weight: 700 } color: Tema.tx; selectByMouse: true; selectionColor: Tema.destaque; selectedTextColor: "#FFFFFF"; clip: true
        Accessible.name: "Nome do compromisso"
        activeFocusOnTab: true
        onAccepted: f.pronto()
        Keys.onEscapePressed: f.sair()
        Text { anchors.fill: parent; visible: !ti.text && !ti.preeditText; text: "Nome do compromisso"; font: ti.font; color: Tema.tx3 }
    }
    Row {
        spacing: 12; height: 30
        Rotulo { text: "Calendário" }
        Dropa { id: dc; texto: f.este.nome; bola: f.este.cor; width: 168; onClicado: Tema.pedirMenu(dc, f.locais.map((c) => c.nome), f.locais.findIndex((c) => c.id === f.calId), (i) => { f.calId = f.locais[i].id; if (!f.corPropria) f.cor = f.locais[i].cor }) }
        Row {
            anchors.verticalCenter: parent.verticalCenter; spacing: 4
            Repeater {
                model: Datas.cores
                delegate: Rectangle {
                    required property string modelData
                    readonly property bool esta: String(f.cor).toUpperCase() === modelData
                    width: 18; height: 18; radius: 9; color: modelData
                    Traco { visible: parent.esta; anchors.centerIn: parent; nome: "ok"; tamanho: 11; grossura: 3; cor: "#FFFFFF" }
                    Toque { anchors { fill: parent; margins: -2; topMargin: -7; bottomMargin: -7 } cursorShape: Qt.PointingHandCursor; onClicked: { f.cor = parent.modelData; f.corPropria = String(f.este.cor).toUpperCase() !== parent.modelData } }
                }
            }
        }
    }
    Row { spacing: 12; height: 30; Rotulo { text: "Dia inteiro" } Chave { anchors.verticalCenter: parent.verticalCenter; ligada: f.todo; onAlternada: (l) => { f.todo = l; f.avisoMin = f.avisoMin === 1 << 30 ? f.avisoMin : l ? -540 : 30; if (!l && f.ini.getHours() === 0 && f.ini.getMinutes() === 0) { f.ini = f.comHora(f.ini, 540); f.fim = f.comHora(f.fim < f.ini ? f.ini : f.fim, 600) } } } }
    Row { spacing: 12; height: 30; Rotulo { text: "Começa" } CampoData { dia: f.ini; camada: f; onMudou: (d) => f.porIni(new Date(Datas.noDia(f.ini.getTime(), d))) } CampoHora { id: hi; visible: !f.todo; minutos: f.ini.getHours() * 60 + f.ini.getMinutes(); onMudou: (m) => f.porIni(f.comHora(f.ini, m)) } }
    Row { spacing: 12; height: 30; Rotulo { text: "Termina" } CampoData { dia: f.fim; camada: f; onMudou: (d) => f.porFim(new Date(Datas.noDia(f.fim.getTime(), d))) } CampoHora { id: hf; visible: !f.todo; minutos: f.fim.getHours() * 60 + f.fim.getMinutes(); onMudou: (m) => { let d = f.comHora(f.fim, m); if (d < f.ini && Datas.igual(f.fim, f.ini)) d = f.comHora(Datas.mais(f.fim, 1), m); f.porFim(d) } }
        Texto { visible: !f.todo && !Datas.igual(f.ini, f.fim) && f.fim - f.ini < 86400000; anchors.verticalCenter: parent.verticalCenter; text: "do dia seguinte"; tamanho: 12; cor: Tema.tx62 } }
    Row {
        spacing: 12; height: 30
        Rotulo { text: "Repete" }
        Dropa { id: dr; width: 250; texto: Datas.textoRepete(f.repete, f.ini); onClicado: { const l = Datas.repeticoes.concat(f.e.repetir && f.e.repetir.tipo === "outra" ? ["outra"] : []); Tema.pedirMenu(dr, l.map((t) => Datas.textoRepete(t, f.ini)), l.indexOf(f.repete), (i) => { f.repete = l[i]; if (f.repete === "nao") f.ate = 0; if (f.repete === "dias" && !f.dias.length) f.dias = [f.ini.getDay()] }) } }
    }
    Row {
        visible: f.repete === "dias"; spacing: 12; height: 30
        Rotulo { text: "Em" }
        Row {
            anchors.verticalCenter: parent.verticalCenter; spacing: 6
            Repeater {
                model: ["D", "S", "T", "Q", "Q", "S", "S"]
                delegate: Rectangle {
                    required property string modelData
                    required property int index
                    readonly property bool sim: f.dias.indexOf(index) >= 0
                    width: 30; height: 30; radius: 15; color: sim ? Tema.destaque : md.containsMouse ? Tema.selecao : Tema.seg
                    Accessible.role: Accessible.CheckBox; Accessible.name: Datas.semana[index]; Accessible.checked: sim
                    Texto { anchors.centerIn: parent; text: parent.modelData; tamanho: 13; peso: 600; cor: parent.sim ? "#FFFFFF" : Tema.tx }
                    Toque { id: md; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { const l = f.dias.filter((x) => x !== parent.index); if (!parent.sim) l.push(parent.index); if (l.length) f.dias = l.sort() } }
                }
            }
        }
    }
    Row {
        visible: f.repete !== "nao" && f.repete !== "outra"; spacing: 12; height: 30
        Rotulo { text: "Até" }
        Dropa { id: da; width: 112; texto: f.ate ? "O dia" : "Sempre"; onClicado: Tema.pedirMenu(da, ["Sempre", "O dia"], f.ate ? 1 : 0, (i) => { f.ate = i === 0 ? 0 : (f.ate || Datas.maisMes(f.ini, f.repete === "ano" ? 60 : 3).getTime()) }) }
        CampoData { visible: f.ate > 0; dia: new Date(f.ate || 0); camada: f; onMudou: (d) => f.ate = Math.max(Datas.dia(d).getTime(), Datas.dia(f.ini).getTime()) }
    }
    Row { spacing: 12; height: 30; Rotulo { text: "Avisar" } Dropa { id: dv; width: 250; texto: Datas.textoAviso(f.avisoMin, f.todo); onClicado: { const l = f.todo ? Datas.avisosDia : Datas.avisos; Tema.pedirMenu(dv, l.map((a) => a[0]), l.findIndex((a) => a[1] === f.avisoMin), (i) => { f.avisoMin = l[i][1] }) } } }
    Row { spacing: 12; height: 30; Rotulo { text: "Onde" } Campo { id: on; width: f.largura - 40 - 90; dica: "Endereço ou lugar" } }
    Row { spacing: 12; height: 30; Rotulo { text: "Com quem" } Campo { id: pe; width: f.largura - 40 - 90; dica: "Nomes separados por vírgula" } }
    Row {
        spacing: 12
        Rotulo { text: "Notas"; anchors.verticalCenter: undefined; y: 7 }
        Rectangle {
            width: f.largura - 40 - 90; height: 58; radius: 8; color: Tema.seg; border { width: no.activeFocus ? 2 : 0; color: Qt.rgba(Tema.destaque.r, Tema.destaque.g, Tema.destaque.b, .6) }
            Flickable {
                id: rn
                anchors { fill: parent; margins: 7; leftMargin: 10; rightMargin: 10 } clip: true; contentHeight: no.height; boundsBehavior: Flickable.StopAtBounds
                TextEdit { id: no; width: rn.width; height: Math.max(implicitHeight, rn.height); textFormat: TextEdit.PlainText; wrapMode: TextEdit.Wrap; font { family: Tema.fonte; pixelSize: 13 } color: Tema.tx; selectByMouse: !Uso.dedo; selectionColor: Tema.destaque; selectedTextColor: "#FFFFFF"; activeFocusOnTab: true; Accessible.name: "Notas"; Keys.onTabPressed: nextItemInFocusChain().forceActiveFocus(); onCursorRectangleChanged: { const r = cursorRectangle; if (r.y < rn.contentY) rn.contentY = r.y; else if (r.y + r.height > rn.contentY + rn.height) rn.contentY = r.y + r.height - rn.height } }
            }
        }
    }
    Item {
        width: parent.width; height: 32
        Acao { visible: !f.novo; anchors.verticalCenter: parent.verticalCenter; implicitHeight: 30; texto: "Apagar"; secundario: true; onClicado: { f.aberta = false; f.apagar(f.e) } }
        Row { anchors { right: parent.right; verticalCenter: parent.verticalCenter } spacing: 8; Acao { implicitHeight: 30; texto: "Cancelar"; secundario: true; onClicado: f.aberta = false } Acao { implicitHeight: 30; texto: f.novo ? "Pôr no calendário" : "Salvar"; onClicado: f.pronto() } }
    }
}
