import QtQuick

// A barra de baixo: o que está tocando e os controles (72 px, cantos 24)
Rectangle {
    id: b
    property var jan
    readonly property var f: Tocador.faixa
    readonly property bool tem: Tocador.atual >= 0
    // estreita demais para o andamento caber entre os botões: ele desce para uma linha só dele
    readonly property bool apertada: width < 680
    readonly property real sobe: apertada ? -12 : 0
    height: apertada ? 96 : 72; radius: 24
    color: Tema.escuro ? Qt.rgba(44 / 255, 46 / 255, 56 / 255, .98) : Qt.rgba(252 / 255, 252 / 255, 254 / 255, .98)
    border { width: 1; color: Tema.escuro ? Qt.rgba(1, 1, 1, .09) : Qt.rgba(0, 0, 0, .07) }
    Sombra { raio: 24; desce: 14; borrao: 40; forca: .2 }
    MouseArea { anchors.fill: parent; onWheel: (w) => {} }
    function tempo(s) { s = Math.max(0, Math.floor(s)); return (s >= 3600 ? Math.floor(s / 3600) + ":" + String(Math.floor(s / 60) % 60).padStart(2, "0") : Math.floor(s / 60)) + ":" + String(s % 60).padStart(2, "0") }
    Capa { x: 12; anchors.verticalCenter: parent.verticalCenter; anchors.verticalCenterOffset: b.sobe; width: 48; height: 48; raio: 12; capa: b.f.capa || ""; Toque { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: if (b.f.chave) b.jan.ir("album:" + b.f.chave) } }
    readonly property bool estreita: width < 760
    Column {
        id: nm
        x: 74; anchors.verticalCenter: parent.verticalCenter; anchors.verticalCenterOffset: b.sobe; width: b.apertada ? Math.max(90, b.width - 74 - 14 - ct.width - 20 - bt.width - 34) : b.estreita ? 130 : 190; spacing: 2
        Texto { width: parent.width; elide: Text.ElideRight; text: b.tem ? b.f.titulo || "" : "Nada tocando"; tamanho: 14; peso: 600; Toque { anchors.fill: parent; enabled: !!b.f.chave; cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor; onClicked: b.jan.ir("album:" + b.f.chave) } }
        Texto { width: parent.width; elide: Text.ElideRight; text: b.tem ? b.f.artista || "" : "Escolha uma música"; tamanho: 12.5; cor: Tema.tx62; sublinhado: mar.containsMouse && b.tem; Toque { id: mar; anchors.fill: parent; hoverEnabled: true; enabled: b.tem; cursorShape: Qt.PointingHandCursor; onClicked: b.jan.ir("artista:" + (b.f.dono || b.f.artista)) } }
    }
    Row {
        id: ct
        anchors { left: nm.right; leftMargin: 14; verticalCenter: parent.verticalCenter; verticalCenterOffset: b.sobe } spacing: 6
        BotaoTraco { dicaAcima: true; anchors.verticalCenter: parent.verticalCenter; traco: "antes"; tamanho: 20; dica: "Anterior"; ativo: b.tem; onClicado: Tocador.anterior() }
        Rectangle { width: 42; height: 42; radius: 21; color: Tema.escuro ? "#F2F4F8" : "#1C1F26"; opacity: !b.tem ? .35 : mpl.pressed ? .8 : mpl.containsMouse ? .9 : 1; Accessible.role: Accessible.Button; Accessible.name: Tocador.tocando ? "Pausar" : "Tocar"; Traco { anchors { centerIn: parent; horizontalCenterOffset: Tocador.tocando ? 0 : 1 } nome: Tocador.tocando ? "pausa" : "play"; tamanho: 20; cor: Tema.escuro ? "#1C1F26" : "#FFFFFF" } Toque { id: mpl; anchors.fill: parent; hoverEnabled: true; enabled: b.tem; cursorShape: Qt.PointingHandCursor; onClicked: Tocador.tocarOuPausar() } }
        BotaoTraco { dicaAcima: true; anchors.verticalCenter: parent.verticalCenter; traco: "depois"; tamanho: 20; dica: "Próxima"; ativo: Tocador.temProxima; onClicado: Tocador.proxima() }
    }
    Texto { id: t0; anchors { left: b.apertada ? parent.left : ct.right; leftMargin: 14; verticalCenter: parent.verticalCenter; verticalCenterOffset: b.apertada ? 32 : 0 } width: 34; horizontalAlignment: Text.AlignRight; text: b.tem ? b.tempo(reg.puxando ? reg.novo * Tocador.duracao : Tocador.posicao) : "0:00"; tamanho: 12; peso: 500; cor: Tema.tx62; recursos: ({ "tnum": 1 }) }
    Regua { id: reg; anchors { left: t0.right; leftMargin: 14; right: t1.left; rightMargin: 14; verticalCenter: t0.verticalCenter } ativo: b.tem && Tocador.duracao > 0; valor: Tocador.duracao > 0 ? Tocador.posicao / Tocador.duracao : 0; onSolto: (v) => Tocador.buscar(v * Tocador.duracao); Accessible.name: "Andamento" }
    Texto { id: t1; anchors { right: b.apertada ? parent.right : bt.left; rightMargin: b.apertada ? 20 : 14; verticalCenter: t0.verticalCenter } width: Math.max(28, implicitWidth); text: b.tem ? b.tempo(Tocador.duracao) : "0:00"; tamanho: 12; peso: 500; cor: Tema.tx62; recursos: ({ "tnum": 1 }) }
    Row {
        id: bt
        anchors { right: parent.right; rightMargin: 20; verticalCenter: parent.verticalCenter; verticalCenterOffset: b.sobe } spacing: 14
        Rectangle { width: 32; height: 30; radius: 9; color: mco.containsMouse ? Tema.seg : "transparent"; opacity: b.tem ? 1 : .35; Accessible.role: Accessible.Button; Accessible.name: "Curtir"; Traco { anchors.centerIn: parent; nome: "coracao"; tamanho: 18; cor: "#E0245E"; cheio: !!b.f.curtida } Toque { id: mco; anchors.fill: parent; hoverEnabled: true; enabled: b.tem; cursorShape: Qt.PointingHandCursor; onClicked: Acervo.curtir(Tocador.atual) } }
        BotaoTraco { dicaAcima: true; traco: "letra"; dica: "Letra e fila"; ligado: b.jan.painel !== ""; onClicado: b.jan.painel = b.jan.painel ? "" : (Tocador.letra.length ? "letra" : "fila") }
        BotaoTraco { id: bv; dicaAcima: true; traco: Tocador.mudo || Tocador.volume === 0 ? "mudo" : "som"; dica: vol.visible ? "" : "Volume"; ligado: vol.visible; onClicado: vol.visible = !vol.visible; WheelHandler { onWheel: (w) => Tocador.volume = Tocador.volume + (w.angleDelta.y > 0 ? 5 : -5) } }
    }
    MouseArea { parent: b.jan.contentItem; anchors.fill: parent; visible: vol.visible; z: 85; onPressed: vol.visible = false }
    Rectangle {
        id: vol
        visible: false; parent: b.jan.contentItem; z: 86; width: 236; height: 48; radius: 16; color: Tema.menuFundo; border { width: 1; color: Tema.escuro ? Qt.rgba(1, 1, 1, .1) : Qt.rgba(0, 0, 0, .08) }
        onVisibleChanged: if (visible) { const p = bv.mapToItem(parent, bv.width, 0); x = p.x - width + 8; y = p.y - 66 }
        Sombra { raio: 16; desce: 12; borrao: 34; forca: .22 }
        MouseArea { anchors.fill: parent }
        BotaoTraco { x: 8; anchors.verticalCenter: parent.verticalCenter; traco: Tocador.mudo ? "mudo" : "som"; onClicado: Tocador.mudo = !Tocador.mudo }
        Regua { x: 48; width: 138; anchors.verticalCenter: parent.verticalCenter; valor: Tocador.mudo ? 0 : Tocador.volume / 100; onMovido: (v) => Tocador.volume = Math.round(v * 100); onSolto: (v) => Tocador.volume = Math.round(v * 100); Accessible.name: "Volume" }
        Texto { anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter } text: Tocador.mudo ? 0 : Tocador.volume; tamanho: 12; peso: 500; cor: Tema.tx62; recursos: ({ "tnum": 1 }) }
    }
}
