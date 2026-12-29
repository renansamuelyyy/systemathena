import QtQuick
import QtQuick.Shapes
import org.kde.plasma.plasmoid

// Tempo (desenho): fundo azul #2E6FD8 → #4B8FEA, cidade, temperatura 44 px, ícone, condição e máx./mín.
// Dados reais do Open-Meteo (gratuito, sem conta), atualizados a cada 30 minutos. Clicar no cartão troca a cidade,
// com busca: só o que a pessoa digita ali é enviado. O computador não sabe onde está, então não finge que sabe.
Item {
    id: raiz
    // tamanhos fracionados do desenho (11,5 e 12,5 px): o Qt só aceita pixel inteiro, então convertemos para pontos
    // medindo a fonte de verdade (o DPI de fonte do sistema pode não ser 96)
    FontMetrics { id: _fmPx; font.family: "Inter"; font.pixelSize: 100 }
    FontMetrics { id: _fmPt; font.family: "Inter"; font.pointSize: 75 }
    readonly property real kPt: _fmPt.height > 0 ? 0.75 * _fmPx.height / _fmPt.height : 0.75


    readonly property string cidade: Plasmoid.configuration.cidade || "Recife"
    property string nome: cidade
    property real lat: NaN
    property real lon: NaN
    property var temp: NaN
    property var max: NaN
    property var min: NaN
    property int codigo: -1
    property bool dia: true
    property string erro: ""

    function pedir(url, fn) {
        const x = new XMLHttpRequest()
        x.onreadystatechange = () => {
            if (x.readyState !== XMLHttpRequest.DONE) return
            if (x.status === 200) { try { fn(JSON.parse(x.responseText)) } catch (e) { raiz.erro = "Sem dados" } }
            else raiz.erro = "Sem internet"
        }
        x.open("GET", url); x.send()
    }
    // "latitude;longitude" da cidade escolhida na busca; sem isso (cidade escrita à mão), procura pelo nome
    readonly property var lugar: { const p = String(Plasmoid.configuration.lugar || "").split(";").map(Number); return p.length === 2 && !p.some(isNaN) ? p : null }
    function atualizar() {
        if (isNaN(lat) && lugar) { lat = lugar[0]; lon = lugar[1]; nome = cidade }
        if (isNaN(lat)) {
            pedir("https://geocoding-api.open-meteo.com/v1/search?count=1&language=pt&name=" + encodeURIComponent(cidade), (j) => {
                if (!j.results || !j.results.length) { raiz.erro = "Cidade não encontrada"; return }
                raiz.lat = j.results[0].latitude; raiz.lon = j.results[0].longitude; raiz.nome = j.results[0].name
                atualizar()
            })
            return
        }
        pedir("https://api.open-meteo.com/v1/forecast?latitude=" + lat + "&longitude=" + lon
              + "&current=temperature_2m,weather_code,is_day&daily=temperature_2m_max,temperature_2m_min&timezone=auto&forecast_days=1", (j) => {
            raiz.temp = Math.round(j.current.temperature_2m)
            raiz.codigo = j.current.weather_code
            raiz.dia = j.current.is_day === 1
            raiz.max = Math.round(j.daily.temperature_2m_max[0])
            raiz.min = Math.round(j.daily.temperature_2m_min[0])
            raiz.erro = ""
        })
    }
    function recomecar() { lat = NaN; lon = NaN; nome = cidade; temp = NaN; max = NaN; min = NaN; codigo = -1; erro = ""; atualizar() }
    onCidadeChanged: Qt.callLater(recomecar)
    onLugarChanged: Qt.callLater(recomecar)

    // ── trocar a cidade, no próprio cartão
    property bool trocando: false
    property var achadas: []
    property string aviso: ""
    function buscar() {
        const t = campo.text.trim(); achadas = []; aviso = ""
        if (t.length < 2) return
        aviso = "Procurando…"
        const x = new XMLHttpRequest()
        x.onreadystatechange = () => {
            if (x.readyState !== XMLHttpRequest.DONE || campo.text.trim() !== t) return
            if (x.status !== 200) { raiz.aviso = "Sem internet"; return }
            try { raiz.achadas = (JSON.parse(x.responseText).results || []).slice(0, 3); raiz.aviso = raiz.achadas.length ? "" : "Não achei essa cidade" } catch (e) { raiz.aviso = "Sem resposta" }
        }
        x.open("GET", "https://geocoding-api.open-meteo.com/v1/search?count=3&language=pt&name=" + encodeURIComponent(t)); x.send()
    }
    function escolher(c) { if (!c) return; Plasmoid.configuration.lugar = c.latitude + ";" + c.longitude; Plasmoid.configuration.cidade = c.name; fecharTroca() }
    function abrirTroca() { achadas = []; aviso = ""; campo.text = ""; trocando = true; campo.forceActiveFocus() }
    function fecharTroca() { trocando = false; espera.stop() }
    Timer { id: espera; interval: 450; onTriggered: raiz.buscar() }
    Timer { interval: 30 * 60 * 1000; running: true; repeat: true; triggeredOnStart: true; onTriggered: raiz.atualizar() }

    readonly property string condicao: {
        const c = codigo
        if (c < 0) return erro || "Carregando…"
        if (c === 0) return dia ? "Céu limpo" : "Noite limpa"
        if (c === 1) return "Quase sem nuvens"
        if (c === 2) return "Poucas nuvens"
        if (c === 3) return "Nublado"
        if (c === 45 || c === 48) return "Neblina"
        if (c >= 51 && c <= 57) return "Garoa"
        if (c >= 61 && c <= 67) return c >= 65 ? "Chuva forte" : "Chuva"
        if (c >= 71 && c <= 77) return "Neve"
        if (c >= 80 && c <= 82) return "Pancadas de chuva"
        if (c >= 85 && c <= 86) return "Neve"
        if (c >= 95) return "Trovoada"
        return ""
    }
    readonly property string tipoIcone: codigo === 0 ? (dia ? "sol" : "lua") : (codigo <= 2 ? "sol-nuvem" : (codigo === 3 || codigo === 45 || codigo === 48 ? "nuvem" : (codigo >= 95 ? "raio" : "chuva")))

    Cartao {
        anchors.fill: parent
        id: c
        cor1: "#2E6FD8"; cor2: "#4B8FEA"

        Item {
            visible: !raiz.trocando; anchors.fill: parent
        Row {
            spacing: 4
            Text { width: Math.min(implicitWidth, 128); elide: Text.ElideRight; text: raiz.nome; color: "white"; font.family: "Inter"; font.pixelSize: 13; font.weight: 600 }
        }
        Text {
            y: 16
            text: isNaN(raiz.temp) ? "—" : raiz.temp + "°"
            color: "white"
            font.family: "Inter"; font.pixelSize: 44; font.weight: 300; font.letterSpacing: -1.76
            font.features: { "tnum": 1, "cv11": 1 }
            lineHeightMode: Text.FixedHeight; lineHeight: 46
        }
        Shape {
            id: icone
            y: 78; width: 18; height: 18
            preferredRendererType: Shape.CurveRenderer
            transform: Scale { xScale: 18 / 24; yScale: 18 / 24 }
            ShapePath { fillColor: "#FFE9A6"; strokeColor: "transparent"
                PathSvg { path: raiz.tipoIcone === "sol" ? "M12 7a5 5 0 1 0 0 10a5 5 0 1 0 0-10z" : (raiz.tipoIcone === "sol-nuvem" ? "M9 5a4 4 0 1 0 0 8a4 4 0 1 0 0-8z" : (raiz.tipoIcone === "lua" ? "M19.5 14.6A8 8 0 0 1 9.4 4.5a8 8 0 1 0 10.1 10.1z" : "M0 0")) } }
            ShapePath { fillColor: raiz.tipoIcone === "sol" || raiz.tipoIcone === "lua" ? "transparent" : "white"; strokeColor: "transparent"
                PathSvg { path: raiz.tipoIcone === "sol-nuvem" ? "M8 19h9.5a3.5 3.5 0 0 0 .3-7A5 5 0 0 0 8.3 12.4 3.3 3.3 0 0 0 8 19z" : "M6 17h11.5a4 4 0 0 0 .4-8A6 6 0 0 0 6.4 9.6 3.8 3.8 0 0 0 6 17z" } }
            ShapePath { fillColor: "transparent"; strokeColor: raiz.tipoIcone === "chuva" ? "#CFE3FF" : (raiz.tipoIcone === "raio" ? "#FFE9A6" : "transparent"); strokeWidth: 1.8; capStyle: ShapePath.RoundCap
                PathSvg { path: raiz.tipoIcone === "raio" ? "M12.5 18l-2 3.5h3l-2 3" : "M8 19.5l-1 2.5M12 19.5l-1 2.5M16 19.5l-1 2.5" } }
        }
        Text { y: 96; text: raiz.condicao; color: "white"; font.family: "Inter"; font.pointSize: 12.5 * raiz.kPt; font.hintingPreference: Font.PreferNoHinting; font.weight: 600 }
        Text {
            y: 111
            text: isNaN(raiz.max) ? "" : "Máx. " + raiz.max + "° Mín. " + raiz.min + "°"
            color: "white"; opacity: 0.8
            font.family: "Inter"; font.pixelSize: 12
            font.features: { "tnum": 1, "cv11": 1 }
        }
        MouseArea { anchors { fill: parent; margins: -14 } cursorShape: Qt.PointingHandCursor; Accessible.role: Accessible.Button; Accessible.name: "Trocar a cidade da previsão"; onClicked: raiz.abrirTroca() }
        }
        Item {
            visible: raiz.trocando; anchors.fill: parent
            Rectangle {
                x: -5; width: parent.width + 10; height: 28; radius: 8; color: Qt.rgba(1, 1, 1, .2); clip: true
                TextInput {
                    id: campo
                    anchors { fill: parent; leftMargin: 9; rightMargin: 9 } verticalAlignment: TextInput.AlignVCenter; clip: true
                    color: "white"; selectionColor: "white"; selectedTextColor: "#2E6FD8"; font.family: "Inter"; font.pixelSize: 13
                    Text { visible: !campo.text; anchors.verticalCenter: parent.verticalCenter; text: "Outra cidade"; color: Qt.rgba(1, 1, 1, .85); font: campo.font }
                    onTextEdited: espera.restart()
                    Keys.onReturnPressed: raiz.achadas.length ? raiz.escolher(raiz.achadas[0]) : raiz.buscar()
                    Keys.onEscapePressed: raiz.fecharTroca()
                    onActiveFocusChanged: if (!activeFocus) raiz.fecharTroca()
                }
            }
            Text { visible: raiz.aviso !== ""; y: 38; x: 4; width: parent.width - 8; wrapMode: Text.Wrap; text: raiz.aviso; color: "white"; font.family: "Inter"; font.pixelSize: 12 }
            Column {
                y: 33; x: -5; width: parent.width + 10
                Repeater {
                    model: raiz.achadas
                    delegate: Rectangle {
                        id: ci
                        required property var modelData
                        width: parent.width; height: 34; radius: 8; color: mc.containsMouse ? Qt.rgba(1, 1, 1, .18) : "transparent"
                        Text { x: 9; y: 3; width: parent.width - 14; elide: Text.ElideRight; text: ci.modelData.name; color: "white"; font.family: "Inter"; font.pixelSize: 12; font.weight: 600 }
                        Text { x: 9; y: 18; width: parent.width - 14; elide: Text.ElideRight; text: [ci.modelData.admin1, ci.modelData.country].filter((t) => t).join(", "); color: Qt.rgba(1, 1, 1, .88); font.family: "Inter"; font.pixelSize: 11 }
                        // onPressed: o campo perde o foco antes do "clicked" e fecharia a lista
                        MouseArea { id: mc; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onPressed: raiz.escolher(ci.modelData) }
                    }
                }
            }
        }
    }
}
