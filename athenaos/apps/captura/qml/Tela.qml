import QtQuick
import Athena.Captura

// Um monitor congelado: a foto, o véu com o buraco da escolha, as alças, as marcas e a barra
FocusScope {
    id: t
    property var est
    property var onde                    // o QScreen
    property bool comBarra: true
    readonly property bool minha: est.tela === onde.name && est.tem
    readonly property rect s: minha ? est.sel : Qt.rect(0, 0, 0, 0)
    readonly property bool deJanela: est.janela !== ""
    property var sobre: null             // a janela debaixo do mouse, no modo Janela
    property bool puxando: false
    focus: true
    Component.onCompleted: Uso.desenhando = true

    Image { anchors.fill: parent; cache: false; source: est.aberta ? "image://foto/" + encodeURIComponent(t.onde.name) + "?" + Captura.versao : ""; asynchronous: false; smooth: false }

    // véu: quatro faixas em volta da escolha
    readonly property color veu: Qt.rgba(8 / 255, 9 / 255, 14 / 255, .58)
    readonly property rect claro: minha ? s : sobre ? Qt.rect(sobre.x - onde.virtualX, sobre.y - onde.virtualY, sobre.w, sobre.h) : Qt.rect(0, 0, 0, 0)
    Rectangle { x: 0; y: 0; width: t.width; height: t.claro.width > 0 ? Math.max(0, t.claro.y) : t.height; color: t.veu }
    Rectangle { x: 0; y: Math.max(0, t.claro.y); width: Math.max(0, t.claro.x); height: t.claro.width > 0 ? t.claro.height + Math.min(0, t.claro.y) : 0; color: t.veu }
    Rectangle { x: t.claro.x + t.claro.width; y: Math.max(0, t.claro.y); width: Math.max(0, t.width - x); height: t.claro.width > 0 ? t.claro.height + Math.min(0, t.claro.y) : 0; color: t.veu }
    Rectangle { x: 0; y: t.claro.y + t.claro.height; width: t.width; height: t.claro.width > 0 ? Math.max(0, t.height - y) : 0; color: t.veu }

    // a janela escolhida aparece sozinha, sem o que estava por cima
    Image { visible: t.minha && t.deJanela && status === Image.Ready; x: t.s.x; y: t.s.y; width: t.s.width; height: t.s.height; cache: false; source: t.minha && t.deJanela ? "image://foto/" + encodeURIComponent(est.janela) + "?" + Captura.versao : "" }
    Item {
        x: t.s.x; y: t.s.y; width: t.s.width; height: t.s.height; clip: true; visible: t.minha
        FolhaDeMarcas { x: -t.s.x; y: -t.s.y; width: t.width; height: t.height; captura: Captura; quem: est.janela || t.onde.name; origem: t.deJanela ? Qt.point(t.s.x, t.s.y) : Qt.point(0, 0) }
    }
    Rectangle { visible: t.claro.width > 0; x: t.claro.x - 1; y: t.claro.y - 1; width: t.claro.width + 2; height: t.claro.height + 2; color: "transparent"; border { width: 2; color: Tema.destaque } }

    // ── o mouse: escolher, mover, desenhar
    MouseArea {
        id: area
        anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.LeftButton | Qt.RightButton
        property point de; property rect antes; property string antesTela; property string antesJanela; property string fazendo: ""      // novo | mover | marca
        readonly property bool dentro: t.minha && mouseX >= t.s.x && mouseX <= t.s.x + t.s.width && mouseY >= t.s.y && mouseY <= t.s.y + t.s.height
        cursorShape: est.ferramenta === "texto" && dentro ? Qt.IBeamCursor : est.ferramenta !== "" && dentro ? Qt.CrossCursor : dentro && est.modo === "area" ? Qt.SizeAllCursor : est.modo === "area" ? Qt.CrossCursor : est.modo === "janela" ? Qt.PointingHandCursor : Qt.ArrowCursor
        function achar(x, y) { const gx = x + t.onde.virtualX, gy = y + t.onde.virtualY; return est.janelas.find((j) => gx >= j.x && gx < j.x + j.w && gy >= j.y && gy < j.y + j.h) || null }
        onPressed: (m) => {
            escrita.fechar(true); volta.forceActiveFocus(); cores.visible = false; tempos.visible = false
            if (m.button === Qt.RightButton) { if (est.tem && est.modo !== "tela") { est.sel = Qt.rect(0, 0, 0, 0); est.janela = ""; Captura.limpar() } else est.sair(); return }      // como no Windows: desfaz a escolha, e de novo sai
            de = Qt.point(m.x, m.y); antes = est.sel; antesTela = est.tela; antesJanela = est.janela
            if (dentro && est.ferramenta === "texto") { fazendo = ""; escrita.abrir(m.x, m.y); return }
            if (dentro && est.ferramenta !== "") { fazendo = "marca"; Captura.comecar(est.ferramenta, est.cor, m.x, m.y); return }
            if (est.modo === "janela") { fazendo = ""; const j = achar(m.x, m.y); if (j && !dentro) est.escolherJanela(j, t.onde); else if (j && j.uuid !== est.janela) est.escolherJanela(j, t.onde); else if (!j) est.recado = "Clique numa janela"; t.sobre = null; return }
            if (est.modo === "tela") { fazendo = ""; est.escolherTela(t.onde.name); return }
            fazendo = dentro ? "mover" : "novo"
            if (fazendo === "novo") { est.tela = t.onde.name; est.janela = ""; est.sel = Qt.rect(m.x, m.y, 0, 0) }
        }
        onPositionChanged: (m) => {
            if (!pressed) { t.sobre = est.modo === "janela" && !t.minha ? achar(m.x, m.y) : null; return }
            const x = Math.max(0, Math.min(t.width, m.x)), y = Math.max(0, Math.min(t.height, m.y))
            if (fazendo === "marca") Captura.andar(x, y)
            else if (fazendo === "novo") { t.puxando = true; est.sel = Qt.rect(Math.round(Math.min(de.x, x)), Math.round(Math.min(de.y, y)), Math.round(Math.abs(x - de.x)), Math.round(Math.abs(y - de.y))) }
            else if (fazendo === "mover") est.sel = Qt.rect(Math.round(Math.max(0, Math.min(t.width - antes.width, antes.x + m.x - de.x))), Math.round(Math.max(0, Math.min(t.height - antes.height, antes.y + m.y - de.y))), antes.width, antes.height)
        }
        onReleased: { if (fazendo === "marca") Captura.terminar(); if (fazendo === "novo" && (est.sel.width < 4 || est.sel.height < 4)) { est.sel = antes; est.tela = antesTela; est.janela = antesJanela }      // um clique solto, sem arrastar: a área escolhida (e o que foi marcado nela) fica
             fazendo = ""; t.puxando = false }
        onExited: t.sobre = null
        onDoubleClicked: if (dentro && est.ferramenta === "") est.copiar()
    }
    // ── alças (só na área livre)
    Repeater {
        model: t.minha && est.modo === "area" && !t.puxando ? [[0, 0], [.5, 0], [1, 0], [0, .5], [1, .5], [0, 1], [.5, 1], [1, 1]] : []
        delegate: Rectangle {
            id: al
            required property var modelData
            x: t.s.x + modelData[0] * t.s.width - 7; y: t.s.y + modelData[1] * t.s.height - 7
            width: 14; height: 14; radius: 7; color: "white"; border { width: 2; color: Tema.destaque }
            MouseArea {
                anchors { fill: parent; margins: -6 } preventStealing: true
                cursorShape: al.modelData[0] === .5 ? Qt.SizeVerCursor : al.modelData[1] === .5 ? Qt.SizeHorCursor : al.modelData[0] === al.modelData[1] ? Qt.SizeFDiagCursor : Qt.SizeBDiagCursor
                property rect antes; property point de
                onPressed: (m) => { antes = est.sel; de = mapToItem(t, m.x, m.y) }
                onPositionChanged: (m) => {
                    const p = mapToItem(t, m.x, m.y), dx = Math.round(p.x - de.x), dy = Math.round(p.y - de.y), h = al.modelData[0], v = al.modelData[1]
                    let a = antes.x, b = antes.y, c = antes.x + antes.width, d = antes.y + antes.height
                    if (h === 0) a = Math.min(c - 10, Math.max(0, a + dx)); if (h === 1) c = Math.max(a + 10, Math.min(t.width, c + dx)); if (v === 0) b = Math.min(d - 10, Math.max(0, b + dy)); if (v === 1) d = Math.max(b + 10, Math.min(t.height, d + dy))
                    est.sel = Qt.rect(a, b, c - a, d - b)
                }
            }
        }
    }
    // tamanho da escolha
    Rectangle {
        visible: t.minha && est.modo !== "tela"
        x: Math.max(6, Math.min(t.width - width - 6, t.s.x)); y: t.s.y > 40 ? t.s.y - 34 : t.s.y + 10
        width: tam.implicitWidth + 20; height: 24; radius: 7; color: Qt.rgba(12 / 255, 13 / 255, 18 / 255, .82)
        Text { id: tam; anchors.centerIn: parent; text: Math.round(t.s.width) + " × " + Math.round(t.s.height); color: "white"; font { family: "Inter"; pixelSize: 13; weight: 600; features: { "tnum": 1 } } }
    }
    Text {      // antes de escolher
        visible: !est.tem && t.comBarra && !t.sobre
        anchors.centerIn: parent; text: est.modo === "janela" ? "Clique na janela" : "Arraste para escolher a área"; color: "white"; style: Text.Outline; styleColor: Qt.rgba(0, 0, 0, .35); font { family: "Inter"; pixelSize: 22; weight: 600 }
    }
    // escrever na imagem
    TextInput {
        id: escrita
        property real px; property real py
        visible: false; x: px; y: py; color: est.cor; font { family: "Inter"; pixelSize: 24; weight: 600 } selectByMouse: true
        width: Math.max(40, contentWidth + 6)
        Rectangle { anchors { fill: parent; margins: -4 } z: -1; radius: 5; color: Qt.rgba(1, 1, 1, .16); border { width: 1.5; color: Tema.destaque } }
        function abrir(x, y) { text = ""; px = x; py = y - 14; visible = true; forceActiveFocus() }
        function fechar(vale) { if (!visible) return; visible = false; focus = false; if (vale) Captura.escrever(text, est.cor, px, py); volta.forceActiveFocus() }
        Keys.onReturnPressed: fechar(true)
        Keys.onEnterPressed: fechar(true)
        Keys.onEscapePressed: fechar(false)
    }

    // ── a barra
    Item {
        id: baixo
        visible: t.comBarra && !t.puxando && area.fazendo !== "marca"
        readonly property real k: Math.min(1, (t.width - 24) / 898)
        width: 898; height: 96; scale: k; transformOrigin: Item.Bottom
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 24 }
        Rectangle { x: 3; y: 6; width: 892; height: 62; radius: 21; color: "black"; opacity: .22 }
        Rectangle {
            id: barra
            width: 898; height: 62; radius: 21; color: Tema.escuro ? "#F22C2E38" : "#F5F1F1F5"; border { width: 1; color: Tema.escuro ? Qt.rgba(1, 1, 1, .14) : Qt.rgba(1, 1, 1, .9) }
            MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }
            Rectangle {     // Área | Janela | Tela inteira
                id: seg
                x: 15; y: 14; height: 34; width: segR.width + 6; radius: 11; color: Tema.escuro ? Qt.rgba(1, 1, 1, .1) : Qt.rgba(0, 0, 0, .07)
                Row {
                    id: segR; x: 3; y: 3
                    Repeater {
                        model: [["area", "Área"], ["janela", "Janela"], ["tela", "Tela inteira"]]
                        delegate: Rectangle {
                            id: sg
                            required property var modelData
                            readonly property bool sim: est.modo === modelData[0]
                            width: tS.implicitWidth + 28; height: 28; radius: 8; color: sim ? (Tema.escuro ? "#5B5E69" : "#FFFFFF") : maS.containsMouse ? Tema.passar : "transparent"
                            Text { id: tS; anchors.centerIn: parent; text: sg.modelData[1]; color: Tema.tx; font { family: "Inter"; pixelSize: 13; weight: sg.sim ? 650 : 500 } }
                            MouseArea { id: maS; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { escrita.fechar(true); est.mudarModo(sg.modelData[0]) } }
                            Accessible.role: Accessible.RadioButton; Accessible.name: modelData[1]
                        }
                    }
                }
            }
            Rectangle { x: seg.x + seg.width + 12; y: 18; width: 1; height: 26; color: Tema.escuro ? Qt.rgba(1, 1, 1, .16) : Qt.rgba(0, 0, 0, .12) }
            Row {
                x: seg.x + seg.width + 24; y: 14; spacing: 2
                Repeater {
                    model: [["seta", "Seta"], ["caneta", "Caneta"], ["quadro", "Contorno"], ["texto", "Texto"], ["borrao", "Borrar"]]
                    delegate: Rectangle {
                        id: fr
                        required property var modelData
                        readonly property bool sim: est.ferramenta === modelData[0]
                        width: 34; height: 34; radius: 10; color: sim ? Tema.destaque : maF.containsMouse ? Tema.passar : "transparent"
                        Simbolo { anchors.centerIn: parent; nome: "cap-" + fr.modelData[0]; tamanho: 19; cor: fr.sim ? "#FFFFFF" : Tema.tx }
                        MouseArea { id: maF; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { escrita.fechar(true); est.ferramenta = fr.sim ? "" : fr.modelData[0]; if (est.ferramenta && !est.tem) est.recado = "Escolha a área e depois desenhe nela" } }
                        Accessible.role: Accessible.Button; Accessible.name: modelData[1]
                        Dica { visible: maF.containsMouse; texto: fr.modelData[1] }
                    }
                }
                Item {
                    width: 40; height: 34
                    Rectangle { anchors.centerIn: parent; width: 28; height: 28; radius: 14; color: "transparent"; border { width: 1.5; color: Tema.escuro ? Qt.rgba(1, 1, 1, .35) : Qt.rgba(0, 0, 0, .2) } }
                    Rectangle { anchors.centerIn: parent; width: 22; height: 22; radius: 11; color: est.cor; border { width: 1; color: Qt.rgba(0, 0, 0, .12) } }
                    MouseArea { id: maC; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { tempos.visible = false; cores.visible = !cores.visible } }
                    Accessible.role: Accessible.Button; Accessible.name: "Cor"
                    Dica { visible: maC.containsMouse && !cores.visible; texto: "Cor" }
                    Rectangle {
                        id: cores
                        visible: false; anchors.horizontalCenter: parent.horizontalCenter; y: -58; width: 7 * 32 + 12; height: 44; radius: 14; color: Tema.menuFundo; border { width: 1; color: Tema.contorno }
                        MouseArea { anchors.fill: parent }
                        Row { x: 6; y: 6; Repeater { model: ["#FF3B30", "#FF9500", "#FFCC00", "#34C759", "#3478F6", "#1C1F26", "#FFFFFF"]
                            delegate: Item { id: cc; required property string modelData; width: 32; height: 32
                                Rectangle { anchors.centerIn: parent; width: 24; height: 24; radius: 12; color: cc.modelData; border { width: Qt.colorEqual(est.cor, cc.modelData) ? 3 : 1; color: Qt.colorEqual(est.cor, cc.modelData) ? Tema.destaque : Qt.rgba(0, 0, 0, .15) } }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { est.cor = cc.modelData; cores.visible = false } } } } }
                    }
                }
                Rectangle {
                    width: 34; height: 34; radius: 10; opacity: Captura.marcas > 0 ? 1 : .4; color: maU.containsMouse && Captura.marcas > 0 ? Tema.passar : "transparent"
                    Simbolo { anchors.centerIn: parent; nome: "cap-desfazer"; tamanho: 18; cor: Tema.tx }
                    MouseArea { id: maU; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Captura.desfazer() }
                    Accessible.role: Accessible.Button; Accessible.name: "Desfazer"
                    Dica { visible: maU.containsMouse; texto: "Desfazer" }
                }
            }
            Rectangle {
                id: desiste; anchors { right: parent.right; rightMargin: 14 } y: 14; width: 34; height: 34; radius: 11; color: maX.containsMouse ? Tema.passar : "transparent"
                Simbolo { anchors.centerIn: parent; nome: "cap-fechar"; tamanho: 15; cor: Tema.tx }
                MouseArea { id: maX; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: est.sair() }
                Accessible.role: Accessible.Button; Accessible.name: "Desistir"
                Dica { visible: maX.containsMouse; texto: "Desistir" }
            }
            Rectangle {
                id: guarda; anchors { right: desiste.left; rightMargin: 12 } y: 14; width: 90; height: 34; radius: 11; color: maG.pressed ? Qt.darker(Tema.destaque, 1.15) : Tema.destaque; opacity: est.tem ? 1 : .5
                Text { anchors.centerIn: parent; text: "Guardar"; color: "white"; font { family: "Inter"; pixelSize: 13; weight: 600 } }
                MouseArea { id: maG; anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { escrita.fechar(true); est.guardar() } }
                Accessible.role: Accessible.Button; Accessible.name: "Guardar"
            }
            Rectangle {
                id: copia; anchors { right: guarda.left; rightMargin: 12 } y: 14; width: 70; height: 34; radius: 11; color: Tema.escuro ? Qt.rgba(1, 1, 1, maK.containsMouse ? .2 : .14) : Qt.rgba(0, 0, 0, maK.containsMouse ? .12 : .08); opacity: est.tem ? 1 : .5
                Text { anchors.centerIn: parent; text: "Copiar"; color: Tema.tx; font { family: "Inter"; pixelSize: 13; weight: 600 } }
                MouseArea { id: maK; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { escrita.fechar(true); est.copiar() } }
                Accessible.role: Accessible.Button; Accessible.name: "Copiar"
            }
            Item {
                id: quando; anchors { right: copia.left; rightMargin: 14 } y: 14; width: linhaQ.width; height: 34
                Row { id: linhaQ; anchors.verticalCenter: parent.verticalCenter; spacing: 6
                    Text { text: "Já"; color: Tema.tx2; font { family: "Inter"; pixelSize: 13; weight: 500 } }
                    Simbolo { anchors.verticalCenter: parent.verticalCenter; nome: "cap-baixo"; tamanho: 13; cor: Tema.tx2 } }
                MouseArea { anchors { fill: parent; margins: -6 } cursorShape: Qt.PointingHandCursor; onClicked: { cores.visible = false; tempos.visible = !tempos.visible } }
                Accessible.role: Accessible.Button; Accessible.name: "Quando fotografar"
                Rectangle {
                    id: tempos
                    visible: false; anchors.right: parent.right; anchors.rightMargin: -20; y: -118; width: 168; height: 108; radius: 14; color: Tema.menuFundo; border { width: 1; color: Tema.contorno }
                    Column { x: 6; y: 6; Repeater { model: [[0, "Já"], [5, "Em 5 segundos"], [10, "Em 10 segundos"]]
                        delegate: Rectangle { id: tp; required property var modelData; width: 156; height: 32; radius: 8; color: maT.containsMouse ? Tema.destaque : "transparent"
                            Text { x: 12; anchors.verticalCenter: parent.verticalCenter; text: tp.modelData[1]; color: maT.containsMouse ? "white" : Tema.tx; font { family: "Inter"; pixelSize: 13; weight: 500 } }
                            MouseArea { id: maT; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { tempos.visible = false; if (tp.modelData[0]) est.depois(tp.modelData[0]) } } } } }
                }
            }
        }
        Text { anchors.horizontalCenter: parent.horizontalCenter; y: 74; text: est.recado || "Enter copia. Ctrl+S guarda em Imagens. Esc desiste. Para gravar vídeo, Windows + Shift + R"; color: "white"; style: Text.Outline; styleColor: Qt.rgba(0, 0, 0, .4); font { family: "Inter"; pixelSize: 13; weight: 500 } }
    }

    Item { id: volta; focus: true }        // quem fica com o teclado quando não há texto sendo escrito
    // ── teclado
    Keys.onPressed: (e) => {
        const ctrl = e.modifiers & Qt.ControlModifier, passo = e.modifiers & Qt.ShiftModifier ? 10 : 1
        e.accepted = true
        const anda = (dx, dy) => { if (est.tem && est.modo === "area") { const q = est.sel; est.sel = Qt.rect(Math.max(0, Math.min(t.width - q.width, q.x + dx)), Math.max(0, Math.min(t.height - q.height, q.y + dy)), q.width, q.height) } }
        if (e.key === Qt.Key_Escape) { if (cores.visible || tempos.visible) { cores.visible = false; tempos.visible = false } else est.sair() }
        else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || (ctrl && e.key === Qt.Key_C)) est.copiar()
        else if (ctrl && e.key === Qt.Key_S) est.guardar()
        else if (ctrl && e.key === Qt.Key_Z) Captura.desfazer()
        else if (ctrl && e.key === Qt.Key_A) est.mudarModo("tela")
        else if (e.key === Qt.Key_Left) anda(-passo, 0)
        else if (e.key === Qt.Key_Right) anda(passo, 0)
        else if (e.key === Qt.Key_Up) anda(0, -passo)
        else if (e.key === Qt.Key_Down) anda(0, passo)
        else if (e.key === Qt.Key_Tab) { const m = ["area", "janela", "tela"]; est.mudarModo(m[(m.indexOf(est.modo) + 1) % 3]) }
        else if (!ctrl && e.key >= Qt.Key_1 && e.key <= Qt.Key_5) est.ferramenta = ["seta", "caneta", "quadro", "texto", "borrao"][e.key - Qt.Key_1]
        else e.accepted = false
    }

    component Dica: Rectangle {
        property string texto
        anchors.horizontalCenter: parent ? parent.horizontalCenter : undefined; y: -36; width: td.implicitWidth + 16; height: 26; radius: 8; color: Qt.rgba(12 / 255, 13 / 255, 18 / 255, .92)
        Text { id: td; anchors.centerIn: parent; text: parent.texto; color: "white"; font { family: "Inter"; pixelSize: 12; weight: 500 } }
    }
}
