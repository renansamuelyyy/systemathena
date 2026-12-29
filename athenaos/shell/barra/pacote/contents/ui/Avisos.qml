import QtQuick
import QtQuick.Effects
import org.kde.plasma.plasmoid
import org.kde.notificationmanager as NotificationManager
import org.kde.kirigami as Kirigami
import org.athena.bloqueio

// Avisos (notificações) da Athena: cartões de vidro no canto de cima à direita, logo abaixo da barra,
// no mesmo estilo da Central (348 px, raio 20). Este componente também é o servidor de notificações do sistema.
Window {
    id: avisos
    // tamanhos fracionados do desenho (11,5 e 12,5 px): o Qt só aceita pixel inteiro, então convertemos para pontos
    // medindo a fonte de verdade (o DPI de fonte do sistema pode não ser 96)
    FontMetrics { id: _fmPx; font.family: "Inter"; font.pixelSize: 100 }
    FontMetrics { id: _fmPt; font.family: "Inter"; font.pointSize: 75 }
    readonly property real kPt: _fmPt.height > 0 ? 0.75 * _fmPx.height / _fmPt.height : 0.75

    // só aparece depois de virar painel: um aviso que chega junto com o login (um compromisso atrasado) abria como janela solta no meio da tela
    property bool pronta: false
    visible: pronta && lista.count > 0
    color: "transparent"
    flags: Qt.FramelessWindowHint | Qt.WindowDoesNotAcceptFocus
    transientParent: null

    property bool esc: false
    readonly property color tx: esc ? "#F2F4F8" : "#1C1F26"
    readonly property color tx2: esc ? Qt.rgba(242 / 255, 244 / 255, 248 / 255, 0.6) : Qt.rgba(28 / 255, 31 / 255, 38 / 255, 0.55)
    readonly property color vidro: esc ? Qt.rgba(30 / 255, 32 / 255, 42 / 255, 0.62) : Qt.rgba(250 / 255, 250 / 255, 252 / 255, 0.66)
    readonly property color botao: esc ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(0, 0, 0, 0.06)

    readonly property int mE: 60
    width: mE + 348 + 12
    height: Math.max(1, coluna.height + 38 + 80)

    Component.onCompleted: { Plasmoid.prepararAvisos(avisos); pronta = true }

    // Não perturbe (o mesmo ajuste da Central): só avisos críticos aparecem
    NotificationManager.Settings { id: ajustes; live: true }
    readonly property bool naoPerturbe: {
        const ate = ajustes.notificationsInhibitedUntil
        return (ate && !isNaN(ate.getTime()) && Date.now() < ate.getTime()) || ajustes.notificationsInhibitedByApplication
    }
    Binding { target: NotificationManager.Server; property: "inhibited"; value: avisos.naoPerturbe; restoreMode: Binding.RestoreBinding }
    // há quanto tempo o aviso chegou (os lembretes ficam na tela até a pessoa ver)
    property double agora: Date.now()
    Timer { interval: 20000; running: avisos.visible; repeat: true; triggeredOnStart: true; onTriggered: avisos.agora = Date.now() }
    function haQuanto(m) {
        const d = m.updated && !isNaN(m.updated.getTime()) ? m.updated : m.created
        const min = d ? Math.floor((agora - d.getTime()) / 60000) : 0
        return min < 1 ? "agora" : min < 60 ? "há " + min + " min" : "há " + Math.floor(min / 60) + " h"
    }
    Timer { interval: 60000; running: true; repeat: true; onTriggered: ajustes.load() }   // o "até" do Não perturbe vence sozinho

    NotificationManager.Notifications {
        id: modelo
        limit: 4
        showExpired: false
        showDismissed: false
        showJobs: true          // copiar, mover, apagar e baixar de qualquer app: o andamento aparece aqui, não numa janela do KDE
        showAddedDuringInhibition: false
        groupMode: NotificationManager.Notifications.GroupDisabled
        sortMode: NotificationManager.Notifications.SortByDate
        sortOrder: Qt.DescendingOrder
        blacklistedDesktopEntries: ajustes.popupBlacklistedApplications
        blacklistedNotifyRcNames: ajustes.popupBlacklistedServices
        urgencies: avisos.naoPerturbe ? NotificationManager.Notifications.CriticalUrgency
                                      : (NotificationManager.Notifications.NormalUrgency | NotificationManager.Notifications.CriticalUrgency
                                         | (ajustes.lowPriorityPopups ? NotificationManager.Notifications.LowUrgency : 0))
    }

    // forma: só os cartões recebem clique e desfoque
    function reforma() {
        let partes = []
        for (let i = 0; i < lista.count; i++) {
            const c = lista.itemAt(i)
            if (c && c.visible) partes.push(Qt.rect(coluna.x + c.x, coluna.y + c.y, c.width, c.height))
        }
        Plasmoid.formaVarias(avisos, partes, 20)
    }
    Timer { id: refazer; interval: 0; onTriggered: avisos.reforma() }

    Column {
        id: coluna
        x: avisos.mE; y: 38
        width: 348
        spacing: 10
        onHeightChanged: refazer.restart()
        move: Transition { NumberAnimation { properties: "y"; duration: 200; easing.type: Easing.OutCubic } }
        add: Transition { NumberAnimation { properties: "opacity"; from: 0; to: 1; duration: 180 } }

        Repeater {
            id: lista
            model: modelo
            onCountChanged: refazer.restart()
            delegate: Item {
                id: cartao
                required property int index
                required property var model
                width: 348
                height: (bluetooth ? bt.height : trabalho ? andamento.height : conteudo.height) + (bluetooth ? 28 : 24)
                // arquivo chegando por Bluetooth (shell/barra/receber.h): cartão próprio, do desenho 18. Quando chega inteiro, o aviso "Foto recebida" toma o lugar dele
                readonly property bool bluetooth: model.desktopEntry === "athena-bluetooth"
                readonly property bool chegou: bluetooth && andamento.pronto && !andamento.falhou
                onChegouChanged: if (chegou) Qt.callLater(() => modelo.close(modelo.index(cartao.index, 0)))
                readonly property bool trabalho: model.type === NotificationManager.Notifications.JobType
                // app desligado ou pausado no Mensagens: o aviso vai só para o histórico, sem aparecer na tela
                readonly property bool calado: Registro.calado(Registro.classificar({
                    "app": model.applicationName || "", "entrada": model.desktopEntry || "", "rc": model.notifyRcName || "",
                    "origem": model.originName || "", "titulo": model.summary || "", "texto": model.body || "" }).chave)
                visible: (!calado || trabalho) && !chegou
                Component.onCompleted: if (calado && !trabalho) Qt.callLater(() => modelo.expire(modelo.index(cartao.index, 0)))

                readonly property int tempo: trabalho ? (model.jobState === NotificationManager.Notifications.JobStateStopped ? (model.jobError ? 9000 : 5000) : 0) : model.urgency === NotificationManager.Notifications.CriticalUrgency ? 0
                                             : (model.timeout === 0 ? 0 : model.timeout > 0 ? Math.max(model.timeout, 4000) : 6000)
                Timer {
                    running: cartao.tempo > 0 && !area.containsMouse
                    interval: cartao.tempo
                    onTriggered: modelo.expire(modelo.index(cartao.index, 0))
                }

                Rectangle {
                    id: fundo
                    anchors.fill: parent
                    radius: 20
                    color: avisos.vidro
                    border.width: 1
                    border.color: avisos.esc ? Qt.rgba(1, 1, 1, 0.07) : Qt.rgba(1, 1, 1, 0.35)
                    layer.enabled: true
                    layer.effect: MultiEffect { shadowEnabled: true; shadowColor: Qt.rgba(6 / 255, 8 / 255, 18 / 255, avisos.esc ? 0.45 : 0.26); shadowVerticalOffset: 12; blurMax: 32; shadowBlur: 1 }
                }

                MouseArea {
                    id: area
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: {
                        const ix = modelo.index(cartao.index, 0)
                        if (cartao.trabalho) { if (andamento.pronto) { if (!andamento.falhou && andamento.destino) Qt.openUrlExternally(andamento.destino); modelo.expire(ix) } return }
                        if (cartao.model.hasDefaultAction) modelo.invokeDefaultAction(ix, NotificationManager.Notifications.Close)
                        else modelo.expire(ix)
                    }
                }

                // cópia, mudança de lugar, download… (cartão de andamento dos desenhos): o que é, quanto falta, pausar e cancelar
                Item {
                    id: andamento
                    visible: cartao.trabalho && !cartao.bluetooth
                    x: 14; y: 12
                    width: parent.width - 28
                    height: pronto ? Math.max(28, linhas.height) : linhas.height + 15
                    readonly property var d: cartao.trabalho ? cartao.model.jobDetails : null
                    readonly property bool pronto: cartao.trabalho && cartao.model.jobState === NotificationManager.Notifications.JobStateStopped
                    readonly property bool parado: cartao.trabalho && cartao.model.jobState === NotificationManager.Notifications.JobStateSuspended
                    readonly property bool falhou: pronto && !!cartao.model.jobError
                    readonly property string verbo: { const t = String(cartao.model.summary || "").toLowerCase(); return /copi|cópia/.test(t) ? "Copi" : /mov/.test(t) ? "Mov" : /apag|exclu|elimin|remov/.test(t) ? "Apag" : /baix|transfer|download/.test(t) ? "Baix" : "" }
                    readonly property url destino: d ? d.effectiveDestUrl : ""
                    readonly property string arquivo: { const u = d ? String(d.descriptionUrl || "") : ""; const n = decodeURIComponent(u.split("/").pop() || ""); return n || (d && d.descriptionValue1 ? String(d.descriptionValue1).split("/").pop() : "") }
                    readonly property int total: d ? Number(d.totalFiles) : 0
                    readonly property string oQue: total > 1 ? total + " arquivos" : arquivo
                    function tamanho(b) { const u = ["B", "KB", "MB", "GB", "TB"]; let i = 0; while (b >= 1000 && i < 4) { b /= 1000; i++ } return (i > 1 && b < 100 ? b.toFixed(1).replace(".", ",").replace(",0", "") : Math.round(b)) + " " + u[i] }
                    function falta(s) { return s < 5 ? "quase pronto" : s < 60 ? "faltam " + Math.ceil(s / 5) * 5 + " s" : s < 3600 ? "faltam " + Math.ceil(s / 60) + " min" : "faltam " + Math.ceil(s / 3600) + " h" }
                    Rectangle {
                        width: 28; height: 28; radius: andamento.pronto ? 14 : 7
                        color: andamento.falhou ? "#FF3B30" : andamento.pronto ? "#34C759" : Plasmoid.acento
                        Traco { anchors.centerIn: parent; tamanho: 17; grossura: andamento.pronto ? 2.2 : 1.7; cor: "#FFFFFF"; nome: andamento.falhou ? "x" : andamento.pronto ? "ok" : andamento.verbo === "Apag" ? "lixo" : andamento.verbo === "Baix" ? "baixar" : "copiar" }
                    }
                    Column {
                        id: linhas
                        x: 38; width: parent.width - 38 - botoes.width - (botoes.width ? 10 : 0)
                        spacing: 1
                        Text {
                            width: parent.width; elide: Text.ElideMiddle
                            text: andamento.falhou ? (andamento.verbo ? "Não deu para " + andamento.verbo.toLowerCase() + (andamento.verbo === "Mov" ? "er" : "ar") : "Não deu certo") : andamento.pronto ? (andamento.verbo ? andamento.verbo + (andamento.verbo === "Mov" ? "ido" : "ado") : "Pronto") + (andamento.oQue ? (andamento.total > 1 ? "s " + andamento.oQue : ": " + andamento.oQue).replace(/^s (\d+)/, ": $1") : "")
                                  : andamento.verbo ? andamento.verbo + (andamento.verbo === "Mov" ? "endo " : "ando ") + andamento.oQue : (cartao.model.summary || "Trabalhando")
                            color: avisos.tx; font.family: "Inter"; font.pixelSize: 13; font.weight: 600
                        }
                        Text {
                            width: parent.width; elide: Text.ElideRight; maximumLineCount: andamento.falhou ? 3 : 1; wrapMode: andamento.falhou ? Text.Wrap : Text.NoWrap
                            visible: text !== ""
                            text: {
                                const d = andamento.d; if (!d) return ""
                                if (andamento.falhou) return cartao.model.body || d.text || ""
                                if (andamento.pronto) { const p = decodeURIComponent(String(andamento.destino).replace(/\/+$/, "").split("/").pop() || ""); return p ? "Em " + p : "" }
                                const l = [], f = Number(d.processedBytes), t = Number(d.totalBytes), v = Number(d.speed)
                                if (andamento.parado) return "Parado" + (t > 0 ? " em " + andamento.tamanho(f) + " de " + andamento.tamanho(t) : "")
                                if (t > 0) l.push(andamento.tamanho(f) + " de " + andamento.tamanho(t)); else if (andamento.total > 1) l.push(Number(d.processedFiles) + " de " + andamento.total)
                                if (v > 0 && t > f) l.push(andamento.falta((t - f) / v))
                                return l.join(", ")
                            }
                            color: avisos.tx2; font.family: "Inter"; font.pointSize: 11.5 * avisos.kPt; font.hintingPreference: Font.PreferNoHinting
                        }
                    }
                    Row {
                        id: botoes
                        anchors.right: parent.right; y: 2
                        spacing: 6
                        Repeater {
                            model: !cartao.trabalho || andamento.pronto ? [] : (cartao.model.suspendable ? ["pausa"] : []).concat(cartao.model.killable ? ["x"] : [])
                            delegate: Rectangle {
                                required property string modelData
                                width: 24; height: 24; radius: 12; color: avisos.botao
                                Traco { anchors.centerIn: parent; tamanho: 13; grossura: 2; cor: avisos.tx; nome: parent.modelData === "pausa" && andamento.parado ? "play" : parent.modelData }
                                MouseArea { anchors { fill: parent; margins: -3 } onClicked: { const ix = modelo.index(cartao.index, 0); if (parent.modelData === "x") modelo.killJob(ix); else if (andamento.parado) modelo.resumeJob(ix); else modelo.suspendJob(ix) } }
                            }
                        }
                    }
                    Rectangle {
                        visible: !andamento.pronto
                        anchors.bottom: parent.bottom
                        width: parent.width; height: 5; radius: 3; color: avisos.botao
                        Rectangle { width: parent.width * Math.max(.03, Math.min(1, (cartao.model.percentage || 0) / 100)); height: 5; radius: 3; color: andamento.parado ? avisos.tx2 : Plasmoid.acento; Behavior on width { NumberAnimation { duration: 160 } } }
                    }
                }

                Item {
                    id: bt
                    readonly property bool falhou: cartao.trabalho && andamento.falhou
                    visible: cartao.bluetooth
                    x: 14; y: 14; width: parent.width - 28; height: Math.max(38, btTexto.height)
                    Rectangle { width: 38; height: 38; radius: 10; color: bt.falhou ? "#FF3B30" : "#0A84FF"; Traco { anchors.centerIn: parent; tamanho: 24; grossura: 1.7; cor: "#FFFFFF"; nome: bt.falhou ? "x" : "bluetooth" } }
                    Column {
                        id: btTexto
                        x: 51; width: parent.width - 51 - (btBotao.visible ? btBotao.width + 12 : 0); anchors.verticalCenter: parent.verticalCenter
                        spacing: 3
                        Text { width: parent.width; elide: Text.ElideMiddle; text: bt.falhou ? "Não deu para receber" : cartao.model.summary || ""; textFormat: Text.PlainText; color: avisos.tx; font.family: "Inter"; font.pointSize: 13.5 * avisos.kPt; font.weight: 600 }
                        Text { width: parent.width; elide: Text.ElideRight; wrapMode: cartao.trabalho && !bt.falhou ? Text.NoWrap : Text.Wrap; maximumLineCount: cartao.trabalho && !bt.falhou ? 1 : 2; visible: text !== ""; textFormat: cartao.trabalho ? Text.PlainText : Text.StyledText
                            text: {
                                if (!cartao.trabalho || bt.falhou) return cartao.model.body || (andamento.d ? andamento.d.text : "") || ""
                                const d = andamento.d; if (!d) return ""
                                const f = Number(d.processedBytes), t = Number(d.totalBytes), v = Number(d.speed)
                                return String(d.descriptionValue1 || "") + (v > 0 && t > f ? ", " + andamento.falta((t - f) / v) : "")
                            }
                            color: avisos.tx2; font.family: "Inter"; font.pointSize: 12.5 * avisos.kPt; font.hintingPreference: Font.PreferNoHinting }
                        Item { visible: cartao.trabalho && !andamento.pronto; width: 1; height: 3 }
                        Rectangle { visible: cartao.trabalho && !andamento.pronto; width: parent.width; height: 5; radius: 3; color: avisos.botao
                            Rectangle { width: parent.width * Math.max(.03, Math.min(1, (cartao.model.percentage || 0) / 100)); height: 5; radius: 3; color: Plasmoid.acento; Behavior on width { NumberAnimation { duration: 160 } } } }
                    }
                    Rectangle {
                        id: btBotao
                        readonly property bool azul: !cartao.trabalho
                        visible: cartao.trabalho ? !andamento.pronto : (cartao.model.actionNames || []).includes("mostrar")
                        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                        width: btRotulo.implicitWidth + 28; height: 30; radius: 10
                        color: azul ? (btArea.pressed ? "#1F57C8" : btArea.containsMouse ? "#3B79F2" : "#2A6AE8") : btArea.containsMouse ? Qt.tint(avisos.botao, avisos.botao) : avisos.botao
                        Accessible.role: Accessible.Button; Accessible.name: btRotulo.text
                        Text { id: btRotulo; anchors.centerIn: parent; text: btBotao.azul ? "Mostrar" : "Parar"; color: btBotao.azul ? "#FFFFFF" : avisos.tx; font.family: "Inter"; font.pixelSize: 13; font.weight: 600 }
                        MouseArea { id: btArea; anchors.fill: parent; hoverEnabled: true; onClicked: { const ix = modelo.index(cartao.index, 0); if (btBotao.azul) modelo.invokeAction(ix, "mostrar", NotificationManager.Notifications.Close); else modelo.killJob(ix) } }
                    }
                }

                Item {
                    visible: !cartao.trabalho && !cartao.bluetooth
                    id: conteudo
                    x: 12; y: 12
                    width: parent.width - 24
                    height: Math.max(36, texto.height) + (acoes.visible ? acoes.height + 10 : 0)

                    Kirigami.Icon {
                        id: icone
                        readonly property bool calendario: !cartao.model.image && /^(office-calendar|org\.kde\.(merkuro\.calendar|kalendar))$/.test(cartao.model.iconName || cartao.model.applicationIconName || "")
                        width: 36; height: 36
                        source: calendario ? "" : cartao.model.image || cartao.model.iconName || cartao.model.applicationIconName || "preferences-desktop-notification"
                        // o Calendário com o dia de hoje, como na doca
                        Image { anchors.fill: parent; visible: icone.calendario; sourceSize: Qt.size(72, 72); cache: false; source: icone.calendario ? "image://athena-app/office-calendar" : "" }
                    }
                    Column {
                        id: texto
                        x: 48; width: parent.width - 48
                        spacing: 2
                        Item {
                            width: parent.width; height: 15
                            Text {
                                width: parent.width - quando.implicitWidth - 10; elide: Text.ElideRight
                                text: { const n = cartao.model.applicationName || ""; return cartao.model.notifyRcName === "powerdevil" || n === "Gerenciamento de energia" ? "Bateria" : n }
                                color: avisos.tx2; font.family: "Inter"; font.pointSize: 11.5 * avisos.kPt; font.hintingPreference: Font.PreferNoHinting; font.weight: 500
                            }
                            Text {
                                id: quando
                                anchors.right: parent.right
                                text: avisos.haQuanto(cartao.model)
                                color: avisos.tx2; font.family: "Inter"; font.pointSize: 11.5 * avisos.kPt; font.hintingPreference: Font.PreferNoHinting
                            }
                        }
                        Text {
                            width: parent.width; elide: Text.ElideRight; maximumLineCount: 1
                            text: cartao.model.summary || ""
                            color: avisos.tx; font.family: "Inter"; font.pixelSize: 13; font.weight: 600
                        }
                        Text {
                            width: parent.width
                            visible: text !== ""
                            text: cartao.model.body || ""
                            textFormat: Text.StyledText
                            wrapMode: Text.Wrap; maximumLineCount: 3; elide: Text.ElideRight
                            color: avisos.tx; font.family: "Inter"; font.pixelSize: 13
                            onLinkActivated: (l) => Qt.openUrlExternally(l)
                        }
                    }
                    Row {
                        id: acoes
                        x: 48; y: Math.max(36, texto.height) + 10
                        spacing: 8
                        visible: (cartao.model.actionNames || []).length > 0
                        Repeater {
                            model: cartao.model.actionNames || []
                            delegate: Rectangle {
                                required property int index
                                required property string modelData
                                height: 28; radius: 14
                                width: rotulo.implicitWidth + 24
                                color: avisos.botao
                                Text {
                                    id: rotulo
                                    anchors.centerIn: parent
                                    text: (cartao.model.actionLabels || [])[index] || modelData
                                    color: avisos.tx; font.family: "Inter"; font.pixelSize: 12; font.weight: 600
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    onClicked: modelo.invokeAction(modelo.index(cartao.index, 0), modelData, NotificationManager.Notifications.Close)
                                }
                            }
                        }
                    }
                }

                // fechar (aparece ao passar o mouse)
                Rectangle {
                    x: -6; y: -6; width: 20; height: 20; radius: 10
                    visible: (area.containsMouse || fechar.containsMouse) && (!cartao.trabalho || andamento.pronto)
                    color: avisos.esc ? "#3A3D48" : "#FFFFFF"
                    border.width: 1; border.color: Qt.rgba(0, 0, 0, 0.12)
                    Text { anchors.centerIn: parent; text: "×"; color: avisos.tx; font.pixelSize: 14; font.weight: 600 }
                    MouseArea { id: fechar; anchors.fill: parent; hoverEnabled: true; onClicked: modelo.close(modelo.index(cartao.index, 0)) }
                }
            }
        }
    }
}
