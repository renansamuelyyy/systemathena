import QtQuick

// Imprimir: impressora, cópias, páginas, frente e verso, colorido. "Impressora" é o objeto Imprimir do app; pronto(opções) manda.
Folha {
    id: f
    property var motor
    property int paginas: 0
    property string qual: ""
    property int copias: 1
    property bool fv: false
    property bool pb: false
    property int porFolha: 1
    signal pronto(var o)
    // já abre com o que está escolhido em Configurações, Impressoras
    onEstaChanged: if (esta) { fv = !!esta.duplex; pb = !!esta.pb }
    largura: 400
    readonly property var lista: motor ? motor.impressoras : []
    readonly property var esta: lista.find((i) => i.id === qual) || lista.find((i) => i.padrao) || lista[0]
    function abrir() { motor.ler(); copias = 1; pg.texto = ""; ruim.visible = false; aberta = true; forceActiveFocus() }
    function ir() { const t = pg.texto.replace(/\s/g, ""); if (t && !/^\d+(-\d+)?(,\d+(-\d+)?)*$/.test(t)) { ruim.visible = true; pg.focar(); return } aberta = false; pronto({ impressora: esta.id, copias: copias, paginas: t, frenteEVerso: fv, pb: pb, porFolha: porFolha }) }
    onFora: aberta = false
    Keys.onEscapePressed: aberta = false
    component Rotulo: Texto { width: 100; anchors.verticalCenter: parent.verticalCenter; horizontalAlignment: Text.AlignRight; tamanho: 13; cor: Tema.tx62 }
    component Lista: Rectangle { id: li; property string texto; signal clicado(); width: 220; height: 30; radius: 8; color: ml.containsMouse ? Tema.selecao : Tema.seg; Texto { anchors { left: parent.left; leftMargin: 10; right: sl.left; rightMargin: 6; verticalCenter: parent.verticalCenter } elide: Text.ElideRight; text: li.texto; tamanho: 13 } Traco { id: sl; anchors { right: parent.right; rightMargin: 9; verticalCenter: parent.verticalCenter } nome: "baixo"; tamanho: 13; grossura: 1.8; cor: Tema.tx62 } MouseArea { id: ml; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: li.clicado() } }
    Texto { text: "Imprimir"; tamanho: 16; peso: 700 }
    Texto { visible: f.lista.length === 0; width: parent.width; wrapMode: Text.WordWrap; tamanho: 13; alturaLinha: 19; cor: Tema.tx62; text: f.motor && f.motor.lendo ? "Procurando impressoras" : "Nenhuma impressora ligada. Ligue a impressora no computador ou na mesma rede, e confira em Configurações, Impressoras" }
    Column {
        visible: f.lista.length > 0; spacing: 12; width: parent.width
        Row { spacing: 12; height: 30; Rotulo { text: "Impressora" } Lista { id: l1; texto: f.esta ? f.esta.nome : ""; onClicado: Tema.pedirMenu(l1, f.lista.map((i) => i.nome), f.lista.indexOf(f.esta), (i) => f.qual = f.lista[i].id) } }
        Row { spacing: 12; height: 30; Rotulo { text: "Cópias" } Rectangle { width: 100; height: 30; radius: 8; color: Tema.seg; Texto { anchors.centerIn: parent; text: f.copias; tamanho: 13; peso: 500 } Rectangle { x: 10; anchors.verticalCenter: parent.verticalCenter; width: 10; height: 1.6; radius: 1; color: Tema.tx; MouseArea { anchors { fill: parent; margins: -10 } cursorShape: Qt.PointingHandCursor; onClicked: f.copias = Math.max(1, f.copias - 1) } } Traco { anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter } nome: "mais"; tamanho: 14; MouseArea { anchors { fill: parent; margins: -8 } cursorShape: Qt.PointingHandCursor; onClicked: f.copias = Math.min(99, f.copias + 1) } } } }
        Row { visible: f.paginas !== 1; spacing: 12; height: 30; Rotulo { text: "Páginas" } Campo { id: pg; width: 220; dica: f.paginas ? "Todas (1 a " + f.paginas + "), ou 1-3, 5" : "Todas, ou 1-3, 5"; onConfirmado: f.ir() } }
        Texto { id: ruim; visible: false; x: 112; text: "Escreva assim: 1-3, 5"; tamanho: 12.5; cor: "#D92D20" }
        Row { spacing: 12; height: 30; Rotulo { text: "Por folha" } Lista { id: l2; width: 100; texto: f.porFolha; onClicado: Tema.pedirMenu(l2, ["1", "2", "4"], [1, 2, 4].indexOf(f.porFolha), (i) => f.porFolha = [1, 2, 4][i]) } }
        Row { spacing: 12; height: 24; Rotulo { text: "Frente e verso" } Chave { anchors.verticalCenter: parent.verticalCenter; ligada: f.fv; onAlternada: (x) => f.fv = x } }
        Row { spacing: 12; height: 24; Rotulo { text: "Sem cor" } Chave { anchors.verticalCenter: parent.verticalCenter; ligada: f.pb; onAlternada: (x) => f.pb = x } }
    }
    Row { anchors.right: parent.right; spacing: 8; Acao { implicitHeight: 30; texto: "Cancelar"; secundario: true; onClicado: f.aberta = false } Acao { implicitHeight: 30; ativo: f.lista.length > 0; texto: "Imprimir"; onClicado: f.ir() } }
}
