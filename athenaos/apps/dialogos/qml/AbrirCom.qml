import QtQuick
import QtQuick.Window

// 6. Abrir com: os apps do tipo, todos os outros com busca, e a escolha de usar sempre o mesmo
Caixa {
    id: j
    width: 460; altura: col.implicitHeight + 48
    minimumWidth: width; maximumWidth: width
    title: "Abrir com"
    foraFecha: true
    readonly property var p: Dialogo.pedido
    readonly property string mime: (p.mime || "") === "application/octet-stream" ? "" : p.mime || ""      // "não sei o que é" não vira padrão
    readonly property string nome: p.arquivo ? p.arquivo.split("/").pop() : (p.uri || "")
    property var apps: Aplicativos.para(mime, p.apps || [])
    property bool todos: apps.length === 0
    property var lista: todos ? (filtro.text ? tudo.filter((a) => a.nome.toLowerCase().normalize("NFD").replace(/[\u0300-\u036f]/g, "").indexOf(filtro.text.toLowerCase().normalize("NFD").replace(/[\u0300-\u036f]/g, "")) >= 0) : tudo) : apps.slice(0, apps.length > 8 ? 7 : 8)
    property var tudo: []
    onTodosChanged: { if (todos && !tudo.length) tudo = Aplicativos.todos(); if (todos) sempre = false }     // procurando outro app: só vira o de sempre se a pessoa marcar
    property int at: 0
    property bool sempre: false
    readonly property var app: lista[at] || null
    onListaChanged: at = 0
    onCancelar: todos && apps.length && !porFora ? (todos = false) : Dialogo.responder({ ok: false })
    Component.onCompleted: { if (todos) tudo = Aplicativos.todos(); const u = apps.findIndex((a) => a.id === (p.ultimo || "").replace(/\.desktop$/, "")); if (u >= 0) at = u; sempre = apps.length > 1 && !Aplicativos.jaEscolhido(mime); teclas.forceActiveFocus() }
    function abrir() { if (!app) return; if (sempre && mime && marca.visible) Aplicativos.usarSempre(mime, app.id); Dialogo.responder({ ok: true, app: app.id }) }

    Item {
        id: teclas
        focus: true
        Keys.onPressed: (e) => {
            const c = 4, n = j.lista.length
            e.accepted = true
            if (e.key === Qt.Key_Right) j.at = Math.min(n - 1, j.at + 1)
            else if (e.key === Qt.Key_Left) j.at = Math.max(0, j.at - 1)
            else if (e.key === Qt.Key_Down) j.at = Math.min(n - 1, j.at + c)
            else if (e.key === Qt.Key_Up) j.at = Math.max(0, j.at - c)
            else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) j.abrir()
            else if (e.key === Qt.Key_Space && marca.visible) j.sempre = !j.sempre
            else if (e.text.length && e.text.charCodeAt(0) > 32) { j.todos = true; filtro.text += e.text; filtro.forceActiveFocus() }
            else e.accepted = false
            grade.positionViewAtIndex(j.at, GridView.Contain)
        }
    }
    Column {
        id: col
        width: parent.width
        Text { width: parent.width; text: j.p.titulo || (j.nome ? "Abrir “" + j.nome + "” com" : "Abrir com"); elide: Text.ElideMiddle; font { family: Tema.fonte; pixelSize: 17; weight: 700; letterSpacing: -.17 } color: Tema.tx }
        Item { width: 1; height: j.todos ? 12 : 0 }
        Rectangle {
            visible: j.todos
            width: parent.width; height: 34; radius: 10; color: Tema.escuro ? Qt.rgba(1, 1, 1, .08) : Qt.rgba(0, 0, 0, .055); border { width: filtro.activeFocus ? 2 : 0; color: Tema.destaque }
            Traco { x: 11; anchors.verticalCenter: parent.verticalCenter; nome: "busca"; tamanho: 14; grossura: 1.8; cor: Tema.tx62 }
            TextInput { activeFocusOnTab: true; id: filtro; anchors { left: parent.left; leftMargin: 33; right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter } clip: true; font { family: Tema.fonte; pixelSize: 13 } color: Tema.tx; selectionColor: Tema.destaque; selectedTextColor: "#FFFFFF"; onAccepted: j.abrir()
                Keys.onDownPressed: teclas.forceActiveFocus()
                Text { visible: !filtro.text; anchors.verticalCenter: parent.verticalCenter; text: "Buscar um app"; font: filtro.font; color: Tema.tx50 } }
        }
        Item { width: 1; height: 16 }
        GridView {
            id: grade
            x: -6
            width: 408 + 4; height: j.todos ? 284 : Math.ceil((j.lista.length + (outros ? 1 : 0)) / 4) * 103 - 8
            readonly property bool outros: !j.todos
            cellWidth: 102; cellHeight: 103
            clip: j.todos
            interactive: j.todos
            boundsBehavior: Flickable.StopAtBounds
            model: outros ? j.lista.concat([null]) : j.lista
            delegate: Item {
                id: a
                required property var modelData
                required property int index
                width: 102; height: 103
                readonly property bool sim: modelData && index === j.at
                Rectangle {
                    width: 88; height: 95; radius: 14
                    color: a.sim ? Qt.rgba(Tema.destaque.r, Tema.destaque.g, Tema.destaque.b, Tema.escuro ? .28 : .13) : ma.containsMouse ? Tema.passar : "transparent"
                    Image { visible: !!a.modelData; x: 14; y: 6; width: 60; height: 60; sourceSize: Qt.size(120, 120); source: a.modelData ? "image://icone/" + a.modelData.icone : "" }
                    Rectangle { visible: !a.modelData; x: 18; y: 10; width: 52; height: 52; radius: 14; color: Tema.escuro ? Qt.rgba(1, 1, 1, .08) : Qt.rgba(0, 0, 0, .05); Traco { anchors.centerIn: parent; nome: "pontos"; tamanho: 26; cor: Tema.tx62 } }
                    Texto { y: 68; anchors.horizontalCenter: parent.horizontalCenter; width: Math.min(implicitWidth, 98); elide: Text.ElideRight; text: a.modelData ? a.modelData.nome : "Outros"; tamanho: 12.5; peso: 500 }
                    MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; onClicked: { if (a.modelData) { j.at = a.index; teclas.forceActiveFocus() } else { j.todos = true; filtro.forceActiveFocus() } } onDoubleClicked: if (a.modelData) j.abrir() }
                }
            }
            Rolagem { parent: grade; alvo: grade; anchors.margins: 0; visible: j.todos && grade.visibleArea.heightRatio < .999 }
            Texto { visible: j.todos && !j.lista.length; anchors.centerIn: parent; text: "Nenhum app com esse nome"; tamanho: 13; cor: Tema.tx62 }
        }
        Item { width: 1; height: 16 }
        Marca { id: marca; visible: j.mime !== "" && j.app !== null && !j.p.semSempre; width: parent.width; texto: j.app ? "Usar sempre " + (j.app.o.charAt(0).toLowerCase() + j.app.o.slice(1)) + " para " + Aplicativos.nomeDoTipo(j.mime) : ""; marcada: j.sempre; onClicado: j.sempre = !j.sempre }
        Item { width: 1; height: 20 }
        Dois { width: parent.width; um: "Achar outro na Loja"; dois: j.p.botao || "Abrir"; doisLigado: j.app !== null; onPrimeiro: { Aplicativos.acharNaLoja(j.mime); Dialogo.responder({ ok: false }) } onSegundo: j.abrir() }
    }
}
