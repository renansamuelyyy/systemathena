import QtQuick

// Trocar a cidade no próprio cartão (previsão do tempo e relógio): digitar, escolher. Só o que a pessoa digita é enviado (Open-Meteo).
Item {
    id: tc
    signal escolhida(var c)              // { name, admin1, country, latitude, longitude, timezone }
    property color papel: "#2E6FD8"      // cor do texto selecionado
    property bool aberta: false
    property var achadas: []
    property string aviso: ""
    visible: aberta
    function abrir() { achadas = []; aviso = ""; campo.text = ""; aberta = true; campo.forceActiveFocus() }
    function fechar() { aberta = false; espera.stop() }
    function escolher(c) { if (!c) return; fechar(); escolhida(c) }
    function buscar() {
        const t = campo.text.trim(); achadas = []; aviso = ""
        if (t.length < 2) return
        aviso = "Procurando…"
        const x = new XMLHttpRequest()
        x.onreadystatechange = () => {
            if (x.readyState !== XMLHttpRequest.DONE || campo.text.trim() !== t) return
            if (x.status !== 200) { tc.aviso = "Sem internet"; return }
            try { tc.achadas = (JSON.parse(x.responseText).results || []).slice(0, 3); tc.aviso = tc.achadas.length ? "" : "Não achei essa cidade" } catch (e) { tc.aviso = "Sem resposta" }
        }
        x.open("GET", "https://geocoding-api.open-meteo.com/v1/search?count=3&language=pt&name=" + encodeURIComponent(t)); x.send()
    }
    Timer { id: espera; interval: 450; onTriggered: tc.buscar() }
    Timer { id: sai; interval: 400; onTriggered: if (!campo.activeFocus) tc.fechar() }        // clicou fora (o clique numa cidade da lista chega antes)
    Rectangle {
        x: -5; width: parent.width + 10; height: 28; radius: 8; color: Qt.rgba(1, 1, 1, .2); clip: true
        TextInput { activeFocusOnTab: true
            id: campo
            anchors { fill: parent; leftMargin: 9; rightMargin: 9 } verticalAlignment: TextInput.AlignVCenter; clip: true
            color: "white"; selectionColor: "white"; selectedTextColor: tc.papel; font.family: "Inter"; font.pixelSize: 13
            Text { visible: !campo.text; anchors.verticalCenter: parent.verticalCenter; text: "Outra cidade"; color: Qt.rgba(1, 1, 1, .85); font: campo.font }
            onTextEdited: espera.restart()
            Keys.onReturnPressed: tc.achadas.length ? tc.escolher(tc.achadas[0]) : tc.buscar()
            Keys.onEscapePressed: tc.fechar()
            onActiveFocusChanged: if (activeFocus) sai.stop(); else sai.restart()
        }
    }
    Text { visible: tc.aviso !== ""; y: 38; x: 4; width: parent.width - 8; wrapMode: Text.Wrap; text: tc.aviso; color: "white"; font.family: "Inter"; font.pixelSize: 12 }
    Column {
        y: 33; x: -5; width: parent.width + 10
        Repeater {
            model: tc.achadas
            delegate: Rectangle {
                id: ci
                required property var modelData
                width: parent.width; height: 34; radius: 8; color: mc.containsMouse ? Qt.rgba(1, 1, 1, .18) : "transparent"
                Text { x: 9; y: 3; width: parent.width - 14; elide: Text.ElideRight; text: ci.modelData.name; color: "white"; font.family: "Inter"; font.pixelSize: 12; font.weight: 600 }
                Text { x: 9; y: 18; width: parent.width - 14; elide: Text.ElideRight; text: [ci.modelData.admin1, ci.modelData.country].filter((t) => t).join(", "); color: Qt.rgba(1, 1, 1, .88); font.family: "Inter"; font.pixelSize: 11 }
                MouseArea { id: mc; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: tc.escolher(ci.modelData) }
            }
        }
    }
}
