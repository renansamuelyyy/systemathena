import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import org.athena.vidro
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasmoid
import org.kde.plasma.plasma5support as P5Support

// O painel da data e da hora (desenho 24): o mês com os dias que têm compromisso, os compromissos de hoje e os últimos avisos.
// Clicar num dia abre o Calendário nele; num compromisso, abre ele; num aviso, leva ao arquivo ou ao app. Mesmo vidro da Central.
Window {
    id: painel
    visible: false
    color: "transparent"
    flags: Qt.Popup | Qt.FramelessWindowHint
    FontMetrics { id: _fmPx; font.family: "Inter"; font.pixelSize: 100 }
    FontMetrics { id: _fmPt; font.family: "Inter"; font.pointSize: 75 }
    readonly property real kPt: _fmPt.height > 0 ? 0.75 * _fmPx.height / _fmPt.height : 0.75

    property bool esc: false
    property color acento: "#3478F6"
    readonly property int mE: 70
    readonly property int mT: 8
    readonly property int mB: 100
    readonly property int mD: 12
    width: mE + 348 + mD
    height: mT + caixa.height + mB

    readonly property color tx: esc ? "#F2F4F8" : "#1C1F26"
    readonly property color tx2: esc ? Qt.rgba(242 / 255, 244 / 255, 248 / 255, .78) : Qt.rgba(28 / 255, 31 / 255, 38 / 255, .8)
    readonly property color cc: esc ? Qt.rgba(30 / 255, 32 / 255, 42 / 255, 0.5) : Qt.rgba(250 / 255, 250 / 255, 252 / 255, 0.5)
    readonly property color mod: esc ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(1, 1, 1, 0.62)
    readonly property color modBorda: esc ? Qt.rgba(1, 1, 1, 0.05) : Qt.rgba(1, 1, 1, 0.425)
    readonly property color passar: esc ? Qt.rgba(1, 1, 1, .1) : Qt.rgba(0, 0, 0, .06)
    readonly property color linha: esc ? Qt.rgba(1, 1, 1, .1) : Qt.rgba(28 / 255, 31 / 255, 38 / 255, .1)
    readonly property color link: esc ? Qt.lighter(acento, 1.35) : Qt.darker(acento, 1.45)

    property double fechadaEm: 0
    readonly property rect miolo: Qt.rect(caixa.x, caixa.y, caixa.width, caixa.height)       // clique fora daqui fecha (barra: fora.h)
    property date hoje: new Date()
    property int ano: hoje.getFullYear()
    property int mes: hoje.getMonth()          // 0 a 11
    readonly property var nomes: ["Janeiro", "Fevereiro", "Março", "Abril", "Maio", "Junho", "Julho", "Agosto", "Setembro", "Outubro", "Novembro", "Dezembro"]
    function abrir(posX) {
        hoje = new Date(); ano = hoje.getFullYear(); mes = hoje.getMonth()
        x = posX - width; y = transientParent ? transientParent.height : 30
        forma(); visible = true; requestActivate(); caixa.forceActiveFocus()
        console.warn("athena-barra: relogio caixa=" + (x + mE) + "," + (y + mT) + " " + caixa.height)
    }
    function forma() { Plasmoid.forma(painel, Qt.rect(caixa.x, caixa.y, caixa.width, caixa.height), 26, 1.9) }
    function andar(n) { const d = new Date(ano, mes + n, 1); ano = d.getFullYear(); mes = d.getMonth() }
    onHeightChanged: forma()
    property double abertaEm: 0    // (barra: fora.h e os ícones: um clique duplo conta como um)
    onVisibleChanged: if (visible) abertaEm = Date.now(); else fechadaEm = Date.now()
    onActiveChanged: if (!active) close()

    P5Support.DataSource { id: rodar; engine: "executable"; onNewData: (fonte) => disconnectSource(fonte) }
    function executar(cmd) { rodar.connectSource(cmd); close() }
    function dois(n) { return String(n).padStart(2, "0") }
    // (uid vem do arquivo .ics, que pode ser de outra pessoa: vai entre aspas simples, sem aspas dentro)
    function aspas(t) { return "'" + String(t).replace(/'/g, "'\\''") + "'" }

    Compromissos { id: agenda }
    UltimosAvisos { id: ultimos; quantos: 3 }
    readonly property var comAlgo: (agenda.versao, agenda.doMes(ano, mes + 1))
    readonly property var deHoje: (agenda.versao, agenda.doDia(hoje))

    // sombra só por fora da caixa
    Item { id: fonteSombra; anchors.fill: parent; visible: false; Rectangle { x: caixa.x; y: caixa.y; width: caixa.width; height: caixa.height; radius: 26; color: "black" } }
    Item { id: furo; anchors.fill: parent; visible: false; layer.enabled: true; Rectangle { x: caixa.x; y: caixa.y; width: caixa.width; height: caixa.height; radius: 26; color: "black" } }
    MultiEffect {
        anchors.fill: parent; source: fonteSombra; shadowEnabled: true
        shadowColor: painel.esc ? Qt.rgba(0, 0, 0, 0.45) : Qt.rgba(6 / 255, 8 / 255, 18 / 255, 0.3)
        shadowVerticalOffset: 24; blurMax: 60; shadowBlur: 1.0; maskEnabled: true; maskSource: furo; maskInverted: true; autoPaddingEnabled: false
    }

    Rectangle {
        id: caixa
        x: painel.mE; y: painel.mT; width: 348; height: coluna.height + 24; radius: 26
        color: painel.cc
        Rectangle { anchors.fill: parent; anchors.margins: -1; radius: 27; color: "transparent"; border { width: 1; color: painel.esc ? Qt.rgba(1, 1, 1, 0.07) : Qt.rgba(1, 1, 1, 0.35) } }
        focus: true
        Keys.onPressed: (e) => {
            e.accepted = true
            if (e.key === Qt.Key_Escape) painel.close()
            else if (e.key === Qt.Key_Left || e.key === Qt.Key_PageUp) painel.andar(-1)
            else if (e.key === Qt.Key_Right || e.key === Qt.Key_PageDown) painel.andar(1)
            else if (e.key === Qt.Key_Home) { painel.ano = painel.hoje.getFullYear(); painel.mes = painel.hoje.getMonth() }
            else e.accepted = false
        }

        Column {
            id: coluna
            x: 12; y: 12; width: 324; spacing: 12

            // ── o mês
            Modulo {
                height: 52 + 22 + Math.ceil((mesG.inicio + mesG.dias) / 7) * 35 - 1
                Text { x: 16; y: 15; text: painel.nomes[painel.mes] + " de " + painel.ano; color: painel.tx; font { family: "Inter"; pixelSize: 15; weight: 650 } }
                Seta { x: parent.width - 16 - 58; traco: "M14.5 6l-6 6 6 6"; nome: "Mês anterior"; onClicado: painel.andar(-1) }
                Seta { x: parent.width - 16 - 26; traco: "M9.5 6l6 6-6 6"; nome: "Próximo mês"; onClicado: painel.andar(1) }
                MouseArea { anchors.fill: parent; acceptedButtons: Qt.NoButton; property real roda: 0; onWheel: (w) => { roda += w.angleDelta.y; if (Math.abs(roda) >= 120) { painel.andar(roda > 0 ? -1 : 1); roda = 0 } } }
                Grid {
                    id: mesG
                    x: 16; y: 42; width: parent.width - 32; columns: 7
                    readonly property int inicio: (new Date(painel.ano, painel.mes, 1).getDay() + (Formatos.semanaSegunda ? 6 : 0)) % 7
                    readonly property int dias: new Date(painel.ano, painel.mes + 1, 0).getDate()
                    Repeater {
                        model: Formatos.semanaSegunda ? ["S", "T", "Q", "Q", "S", "S", "D"] : ["D", "S", "T", "Q", "Q", "S", "S"]
                        delegate: Item { required property string modelData; width: mesG.width / 7; height: 20; Text { anchors.centerIn: parent; text: parent.modelData; color: painel.tx2; font { family: "Inter"; pixelSize: 11; weight: 600 } } }
                    }
                    Repeater {
                        model: mesG.inicio + mesG.dias
                        delegate: Item {
                            id: cel
                            required property int index
                            readonly property int dia: index - mesG.inicio + 1
                            readonly property bool eHoje: dia === painel.hoje.getDate() && painel.mes === painel.hoje.getMonth() && painel.ano === painel.hoje.getFullYear()
                            readonly property var cores: painel.comAlgo[String(dia)] || []
                            width: mesG.width / 7; height: 35
                            Accessible.role: Accessible.Button; Accessible.name: dia > 0 ? dia + " de " + painel.nomes[painel.mes] + (cores.length ? ", com compromisso" : "") : ""; Accessible.ignored: dia < 1
                            Rectangle { visible: cel.dia > 0; anchors.centerIn: parent; width: 28; height: 28; radius: 14; color: cel.eHoje ? painel.acento : maD.containsMouse ? painel.passar : "transparent" }
                            Text { visible: cel.dia > 0; anchors.centerIn: parent; text: cel.dia; color: cel.eHoje ? "white" : painel.tx; font { family: "Inter"; pixelSize: 13; weight: cel.eHoje ? 650 : 500; features: { "tnum": 1 } } }
                            Row { visible: cel.dia > 0; anchors.horizontalCenter: parent.horizontalCenter; y: 31; spacing: 2; Repeater { model: cel.cores; delegate: Rectangle { required property string modelData; width: 4; height: 4; radius: 2; color: modelData } } }
                            MouseArea { id: maD; anchors.fill: parent; enabled: cel.dia > 0; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: painel.executar("athena-calendario --dia " + painel.ano + "-" + painel.dois(painel.mes + 1) + "-" + painel.dois(cel.dia)) }
                        }
                    }
                }
            }

            // ── hoje
            Modulo {
                height: 42 + (painel.deHoje.length ? eventos.height : 24) + 8
                Titulo { titulo: "Hoje"; acao: "Novo compromisso"; onClicado: painel.executar("athena-calendario --novo") }
                Text { visible: !painel.deHoje.length; x: 16; y: 38; text: "Nada marcado"; color: painel.tx2; font { family: "Inter"; pixelSize: 13 } }
                Column {
                    id: eventos
                    y: 38; x: 8; width: parent.width - 16; spacing: 2
                    Repeater {
                        model: painel.deHoje.slice(0, 4)
                        delegate: Rectangle {
                            id: ev
                            required property var modelData
                            readonly property bool passou: !modelData.diaTodo && modelData.fim < painel.hoje
                            width: parent.width; height: 40; radius: 10; color: maE.containsMouse ? painel.passar : "transparent"
                            Rectangle { x: 8; anchors.verticalCenter: parent.verticalCenter; width: 4; height: 32; radius: 2; color: ev.modelData.cor }
                            Text { x: 22; y: 3; width: parent.width - 30; elide: Text.ElideRight; textFormat: Text.PlainText; text: ev.modelData.titulo || "Sem nome"; color: painel.tx; opacity: ev.passou ? .7 : 1; font { family: "Inter"; pixelSize: 13; weight: 500 } }
                            Text { x: 22; y: 21; width: parent.width - 30; elide: Text.ElideRight; textFormat: Text.PlainText; color: painel.tx2; font { family: "Inter"; pixelSize: 12; features: { "tnum": 1 } }
                                text: (ev.modelData.diaTodo ? "O dia todo" : Formatos.hora(ev.modelData.ini) + " às " + Formatos.hora(ev.modelData.fim)) + (ev.modelData.onde ? ", " + ev.modelData.onde : "") }
                            MouseArea { id: maE; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: painel.executar("athena-calendario --mostrar " + painel.aspas(ev.modelData.uid) + " --quando " + painel.aspas(ev.modelData.rid)) }
                        }
                    }
                    Text { visible: painel.deHoje.length > 4; leftPadding: 22; bottomPadding: 4; text: "e mais " + (painel.deHoje.length - 4); color: painel.tx2; font { family: "Inter"; pixelSize: 12 } }
                }
            }

            // ── últimos avisos
            Modulo {
                height: 42 + (ultimos.lista.length ? avisosC.height : 24) + 8
                Titulo { titulo: "Últimos avisos"; acao: "Ver todos"; onClicado: painel.executar("athena-mensagens") }
                Text { visible: !ultimos.lista.length; x: 16; y: 38; text: "Nenhum aviso"; color: painel.tx2; font { family: "Inter"; pixelSize: 13 } }
                Column {
                    id: avisosC
                    y: 36; x: 8; width: parent.width - 16
                    Repeater {
                        model: ultimos.lista
                        delegate: Item {
                            id: av
                            required property var modelData
                            required property int index
                            width: parent.width; height: 55
                            Rectangle { visible: av.index > 0 && !maA.containsMouse; x: 8; width: parent.width - 16; height: 1; color: painel.linha }
                            Rectangle { anchors { fill: parent; topMargin: 2; bottomMargin: 2 } radius: 10; color: maA.containsMouse ? painel.passar : "transparent" }
                            Kirigami.Icon { visible: av.modelData.icone !== ""; x: 8; anchors.verticalCenter: parent.verticalCenter; width: 36; height: 36; source: av.modelData.icone }
                            Rectangle { visible: av.modelData.icone === ""; x: 10; anchors.verticalCenter: parent.verticalCenter; width: 32; height: 32; radius: 8; color: av.modelData.cor; Text { anchors.centerIn: parent; text: av.modelData.letra; color: "white"; font { family: "Inter"; pixelSize: 15; weight: 650 } } }
                            Text { x: 55; y: 10; width: quando.x - x - 8; elide: Text.ElideRight; textFormat: Text.PlainText; text: av.modelData.titulo; color: painel.tx; font { family: "Inter"; pixelSize: 13; weight: 600 } }
                            Text { x: 55; y: 28; width: parent.width - x - 10; elide: Text.ElideRight; textFormat: Text.PlainText; text: av.modelData.texto; color: painel.tx2; font { family: "Inter"; pixelSize: 12 } }
                            Text { id: quando; x: parent.width - width - 10; y: 11; text: av.modelData.hoje ? Formatos.hora(av.modelData.t) : av.modelData.dia; color: painel.tx2; font { family: "Inter"; pixelSize: 12; features: { "tnum": 1 } } }
                            MouseArea { id: maA; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { ultimos.abrir(av.modelData.id); painel.close() } }
                            Accessible.role: Accessible.Button; Accessible.name: modelData.titulo
                        }
                    }
                }
            }
        }
    }

    component Modulo: Rectangle { width: 324; radius: 20; color: painel.mod; border { width: 1; color: painel.modBorda } }
    component Titulo: Item {
        id: tt
        property string titulo
        property string acao
        signal clicado()
        width: parent.width; height: 36
        Text { x: 16; y: 12; text: tt.titulo; color: painel.tx; font { family: "Inter"; pixelSize: 13; weight: 650 } }
        Text {
            id: ac; x: parent.width - width - 16; y: 12; text: tt.acao; color: painel.link; font { family: "Inter"; pixelSize: 13; weight: 600; underline: maL.containsMouse }
            Accessible.role: Accessible.Button; Accessible.name: text
            MouseArea { id: maL; anchors { fill: parent; margins: -6 } hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: tt.clicado() }
        }
    }
    component Seta: Rectangle {
        id: st
        property string traco
        property string nome
        signal clicado()
        y: 11; width: 26; height: 26; radius: 13; color: maS.containsMouse ? painel.passar : "transparent"
        Accessible.role: Accessible.Button; Accessible.name: nome
        Shape {
            anchors.centerIn: parent; width: 24; height: 24; scale: .75; preferredRendererType: Shape.CurveRenderer
            ShapePath { fillColor: "transparent"; strokeColor: painel.tx; strokeWidth: 2.2; capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin; PathSvg { path: st.traco } }
        }
        MouseArea { id: maS; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: st.clicado() }
    }
}
