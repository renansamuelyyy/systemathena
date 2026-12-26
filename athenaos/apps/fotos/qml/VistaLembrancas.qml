import QtQuick

// Lembranças: uma grande, que muda sozinha, e as outras embaixo
Flickable {
    id: v
    property var lista: []
    property int atual: 0
    readonly property var hero: lista[atual] || null
    readonly property int versao: Fotos.versao
    readonly property bool vazia: !lista.length
    signal assistir(string chave)
    signal abrir(string chave, string titulo)
    function encher() { const c = hero ? hero.chave : ""; lista = Fotos.lembrancas(); const i = lista.findIndex(m => m.chave === c); atual = i >= 0 ? i : 0 }
    onVisibleChanged: if (visible) encher()
    onVersaoChanged: if (visible) encher()
    Component.onCompleted: encher()
    contentHeight: col.height + 28
    boundsBehavior: Flickable.StopAtBounds
    clip: true

    Column {
        id: col
        x: 14; y: 14
        width: v.width - 28
        Item {
            id: grande
            width: parent.width
            height: Math.max(300, Math.min(560, v.height * .6))
            visible: !!v.hero
            // duas camadas, para uma lembrança virar a outra devagar
            property bool vez: false
            property string end: v.hero ? v.hero.capa : ""
            onEndChanged: { vez = !vez; if (vez) i1.source = end; else i2.source = end }
            component Capa: Image {
                property bool minha: false
                anchors.fill: parent
                fillMode: Image.PreserveAspectCrop
                sourceSize: Qt.size(1600, 1600)
                asynchronous: true
                opacity: minha && status === Image.Ready ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 500 } }
            }
            Rectangle { anchors.fill: parent; color: "#2A2D38" }
            Capa { id: i1; minha: grande.vez }
            Capa { id: i2; minha: !grande.vez }
            Rectangle { anchors { left: parent.left; right: parent.right; top: parent.top } height: 110; gradient: Gradient { GradientStop { position: 0; color: Qt.rgba(10 / 255, 16 / 255, 26 / 255, .36) } GradientStop { position: 1; color: "transparent" } } }
            Rectangle { anchors { left: parent.left; right: parent.right; bottom: parent.bottom } height: parent.height * .58; gradient: Gradient { GradientStop { position: 0; color: "transparent" } GradientStop { position: 1; color: Qt.rgba(10 / 255, 16 / 255, 26 / 255, .78) } } }
            BorderImage { anchors.fill: parent; source: "image://cantos/" + String(Tema.conteudo).slice(-6) + "/18"; border { left: 18; right: 18; top: 18; bottom: 18 } }
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: if (v.hero) v.abrir(v.hero.chave, v.hero.titulo) }
            Column {
                anchors { left: parent.left; leftMargin: 34; right: bot.left; rightMargin: 24; bottom: parent.bottom; bottomMargin: 34 }
                Text { text: v.hero ? v.hero.quando : ""; font { family: Tema.fonte; pixelSize: 14; weight: 600 } color: "#FFFFFF" }
                Text { width: parent.width; topPadding: 2; text: v.hero ? v.hero.titulo : ""; elide: Text.ElideRight; font { family: Tema.fonte; pixelSize: v.width > 900 ? 62 : 44; weight: 700; letterSpacing: -2 } color: "#FFFFFF" }
                Text { topPadding: 6; text: v.hero ? v.hero.sub : ""; font { family: Tema.fonte; pixelSize: 14; weight: 500 } color: "#FFFFFF" }
            }
            Rectangle {
                id: bot
                anchors { right: parent.right; rightMargin: 34; bottom: parent.bottom; bottomMargin: 34 }
                width: lb.width + 46; height: 52; radius: 26
                color: mb.pressed ? "#DDDFE6" : mb.containsMouse ? "#F1F2F6" : "#FFFFFF"
                Row { id: lb; x: 20; anchors.verticalCenter: parent.verticalCenter; spacing: 8
                    Simbolo { nome: "play"; tamanho: 20; cor: "#1C1F26"; anchors.verticalCenter: parent.verticalCenter }
                    Text { text: "Assistir"; font { family: Tema.fonte; pixelSize: 15; weight: 600 } color: "#1C1F26"; anchors.verticalCenter: parent.verticalCenter } }
                MouseArea { id: mb; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: v.assistir(v.hero.chave) }
            }
            // qual das primeiras seis está aparecendo (clicar troca)
            Row {
                id: pontos
                visible: v.lista.length > 1
                anchors { left: parent.left; leftMargin: 34; right: parent.right; rightMargin: 34; bottom: parent.bottom; bottomMargin: 15 }
                spacing: 5
                readonly property int n: Math.min(6, v.lista.length)
                Repeater {
                    model: pontos.n
                    delegate: Rectangle {
                        required property int index
                        width: (pontos.width - 5 * (pontos.n - 1)) / pontos.n; height: 3; radius: 1.5
                        color: index === v.atual ? "#FFFFFF" : Qt.rgba(1, 1, 1, .4)
                        MouseArea { anchors.fill: parent; anchors.margins: -7; cursorShape: Qt.PointingHandCursor; onClicked: { v.atual = index; troca.restart() } }
                    }
                }
            }
            Timer { id: troca; interval: 9000; repeat: true; running: v.visible && v.Window.active && v.lista.length > 1 && v.contentY < grande.height; onTriggered: v.atual = (v.atual + 1) % Math.min(6, v.lista.length) }
        }
        Row {
            visible: v.lista.length > 1
            topPadding: 18; bottomPadding: 10; leftPadding: 10; spacing: 10
            Text { id: ml; text: "Mais lembranças"; font { family: Tema.fonte; pixelSize: 22; weight: 700; letterSpacing: -.4 } color: Tema.tx }
            Text { anchors { baseline: ml.baseline } text: "as mesmas que aparecem no widget da área de trabalho"; font { family: Tema.fonte; pixelSize: 13 } color: Tema.tx62; visible: v.width > 700 }
        }
        Grid {
            id: gr
            columns: v.width > 1000 ? 4 : v.width > 720 ? 3 : 2
            spacing: 12
            Repeater {
                model: v.lista.filter((m, i) => i !== v.atual)
                delegate: Item {
                    id: c
                    required property var modelData
                    width: Math.floor((col.width - 12 * (gr.columns - 1)) / gr.columns); height: Math.max(170, Math.min(212, v.height * .254))
                    Accessible.role: Accessible.Button; Accessible.name: modelData.titulo
                    FotoRedonda { anchors.fill: parent; raio: 0; endereco: c.modelData.capa.replace("image://foto/", "image://mini/") }
                    Rectangle { anchors { left: parent.left; right: parent.right; bottom: parent.bottom } height: 120; gradient: Gradient { GradientStop { position: 0; color: "transparent" } GradientStop { position: 1; color: Qt.rgba(0, 0, 0, .72) } } }
                    Rectangle { anchors.fill: parent; color: "#FFFFFF"; opacity: mc.containsMouse ? .08 : 0; Behavior on opacity { NumberAnimation { duration: 140 } } }
                    Column {
                        x: 16; width: parent.width - 32; anchors { bottom: parent.bottom; bottomMargin: 13 } spacing: 3
                        Text { width: parent.width; elide: Text.ElideRight; wrapMode: Text.Wrap; maximumLineCount: 2; lineHeight: .95; text: c.modelData.titulo; font { family: Tema.fonte; pixelSize: 18; weight: 700; letterSpacing: -.3 } color: "#FFFFFF" }
                        Text { width: parent.width; elide: Text.ElideRight; text: c.modelData.sub; font { family: Tema.fonte; pixelSize: 13; weight: 500 } color: "#FFFFFF" }
                    }
                    BorderImage { anchors.fill: parent; source: "image://cantos/" + String(Tema.conteudo).slice(-6) + "/16"; border { left: 16; right: 16; top: 16; bottom: 16 } }
                    MouseArea { id: mc; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: v.abrir(c.modelData.chave, c.modelData.titulo) }
                }
            }
        }
    }
    // (dentro da parte que rola, o "meio" era o do conteúdo vazio: o aviso ia parar no topo, cortado)
    Vazio { parent: v; visible: !v.lista.length; x: Math.round((v.width - width) / 2); y: Math.round((v.height - height) / 2); simbolo: "estrela"; titulo: "Suas lembranças vão aparecer aqui"; texto: "O app junta sozinho as fotos do mesmo passeio, do mesmo álbum e deste dia em outros anos. Precisa de pelo menos quatro fotos tiradas na mesma época." }
}
