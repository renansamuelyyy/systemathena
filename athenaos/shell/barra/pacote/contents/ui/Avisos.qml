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

    visible: lista.count > 0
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

    Component.onCompleted: Plasmoid.prepararAvisos(avisos)

    // Não perturbe (o mesmo ajuste da Central): só avisos críticos aparecem
    NotificationManager.Settings { id: ajustes; live: true }
    readonly property bool naoPerturbe: {
        const ate = ajustes.notificationsInhibitedUntil
        return (ate && !isNaN(ate.getTime()) && Date.now() < ate.getTime()) || ajustes.notificationsInhibitedByApplication
    }
    Binding { target: NotificationManager.Server; property: "inhibited"; value: avisos.naoPerturbe; restoreMode: Binding.RestoreBinding }
    Timer { interval: 60000; running: true; repeat: true; onTriggered: ajustes.load() }   // o "até" do Não perturbe vence sozinho

    NotificationManager.Notifications {
        id: modelo
        limit: 4
        showExpired: false
        showDismissed: false
        showJobs: false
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
                height: conteudo.height + 24
                // app desligado ou pausado no Mensagens: o aviso vai só para o histórico, sem aparecer na tela
                readonly property bool calado: Registro.calado(Registro.classificar({
                    "app": model.applicationName || "", "entrada": model.desktopEntry || "", "rc": model.notifyRcName || "",
                    "origem": model.originName || "", "titulo": model.summary || "", "texto": model.body || "" }).chave)
                visible: !calado
                Component.onCompleted: if (calado) Qt.callLater(() => modelo.expire(modelo.index(cartao.index, 0)))

                readonly property int tempo: model.urgency === NotificationManager.Notifications.CriticalUrgency ? 0
                                             : (model.timeout > 0 ? Math.max(model.timeout, 4000) : 6000)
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
                    layer.effect: MultiEffect { shadowEnabled: true; shadowColor: Qt.rgba(20 / 255, 25 / 255, 50 / 255, avisos.esc ? 0.45 : 0.22); shadowVerticalOffset: 12; blurMax: 32; shadowBlur: 1 }
                }

                MouseArea {
                    id: area
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: {
                        const ix = modelo.index(cartao.index, 0)
                        if (cartao.model.hasDefaultAction) modelo.invokeDefaultAction(ix, NotificationManager.Notifications.Close)
                        else modelo.expire(ix)
                    }
                }

                Item {
                    id: conteudo
                    x: 12; y: 12
                    width: parent.width - 24
                    height: Math.max(36, texto.height) + (acoes.visible ? acoes.height + 10 : 0)

                    Kirigami.Icon {
                        id: icone
                        width: 36; height: 36
                        source: cartao.model.image || cartao.model.iconName || cartao.model.applicationIconName || "preferences-desktop-notification"
                    }
                    Column {
                        id: texto
                        x: 48; width: parent.width - 48
                        spacing: 2
                        Item {
                            width: parent.width; height: 15
                            Text {
                                width: parent.width - 50; elide: Text.ElideRight
                                text: cartao.model.applicationName || ""
                                color: avisos.tx2; font.family: "Inter"; font.pointSize: 11.5 * avisos.kPt; font.hintingPreference: Font.PreferNoHinting; font.weight: 500
                            }
                            Text {
                                anchors.right: parent.right
                                text: "agora"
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
                    visible: area.containsMouse || fechar.containsMouse
                    color: avisos.esc ? "#3A3D48" : "#FFFFFF"
                    border.width: 1; border.color: Qt.rgba(0, 0, 0, 0.12)
                    Text { anchors.centerIn: parent; text: "×"; color: avisos.tx; font.pixelSize: 14; font.weight: 600 }
                    MouseArea { id: fechar; anchors.fill: parent; hoverEnabled: true; onClicked: modelo.close(modelo.index(cartao.index, 0)) }
                }
            }
        }
    }
}
