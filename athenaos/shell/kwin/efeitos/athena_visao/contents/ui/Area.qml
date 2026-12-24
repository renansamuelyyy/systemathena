import QtQuick
import QtQuick.Effects
import org.kde.kwin as KWin

// Uma área de trabalho em miniatura: papel de parede, janelas dela e o nome (dois cliques no nome mudam)
Item {
    id: a
    property var desktop
    property var visao
    property var todas
    property real larg: 176
    property int numero: 0
    readonly property real k: visao.k
    readonly property bool atual: visao.area === desktop
    // o nome que o KWin dá sozinho traz o número de quando ela nasceu; aqui vale a posição dela
    readonly property string titulo: /^(Área|Área de trabalho|Desktop) \d+$/.test(desktop.name) ? "Área de trabalho " + (numero + 1) : desktop.name
    readonly property real e: larg / Math.max(1, visao.width)
    width: larg; height: larg * 110 / 176 + 30 * k

    Rectangle { visible: a.atual || a.visao.alvo === a; anchors { fill: tampo; margins: -3 } radius: 14 * a.k + 3; color: a.visao.alvo === a ? a.visao.azul : "#FFFFFF" }
    Item {
        id: tampo
        width: a.larg; height: a.larg * 110 / 176
        layer.enabled: true
        layer.smooth: true
        layer.effect: MultiEffect { maskEnabled: true; maskSource: molde; maskThresholdMin: .5; maskSpreadAtMin: 1; autoPaddingEnabled: false }
        // a tela inteira cabe na largura; se a proporção dela for outra, sobra ou falta igual em cima e embaixo
        Item {
            width: a.visao.width; height: a.visao.height; scale: Math.max(a.e, tampo.height / Math.max(1, a.visao.height)); transformOrigin: Item.Center; anchors.centerIn: parent
            KWin.DesktopBackground { anchors.fill: parent; outputName: a.visao.tela.name; desktop: a.desktop; activity: KWin.Workspace.currentActivity }
            Repeater {
                model: KWin.WindowFilterModel { windowModel: a.todas; screenName: a.visao.tela.name; desktop: a.desktop; activity: KWin.Workspace.currentActivity; minimizedWindows: false; windowType: ~KWin.WindowFilterModel.Dock & ~KWin.WindowFilterModel.Desktop & ~KWin.WindowFilterModel.Notification & ~KWin.WindowFilterModel.CriticalNotification & ~KWin.WindowFilterModel.OnScreenDisplay }
                delegate: KWin.WindowThumbnail { required property var window; wId: window.internalId; visible: !window.skipSwitcher && !window.hidden; x: window.x - a.visao.tela.geometry.x; y: window.y - a.visao.tela.geometry.y; z: window.stackingOrder; width: window.width; height: window.height }
            }
        }
    }
    Item { id: molde; width: tampo.width; height: tampo.height; visible: false; layer.enabled: true; Rectangle { anchors.fill: parent; radius: 14 * a.k } }
    Rectangle { visible: !a.atual; anchors.fill: tampo; radius: 14 * a.k; color: "transparent"; border { width: 1; color: Qt.rgba(1, 1, 1, passa.hovered ? .7 : .25) } }
    HoverHandler { id: passa; cursorShape: Qt.PointingHandCursor }
    TapHandler { parent: tampo; gesturePolicy: TapHandler.ReleaseWithinBounds; enabled: !nome.editando; onTapped: { if (a.atual) a.visao.efeito.fechar(); else KWin.Workspace.currentDesktop = a.desktop } }

    Item {
        id: nome
        property bool editando: false
        Keys.onPressed: (e) => { if (editando) e.accepted = true }       // o que o campo não usar não vira atalho da visão
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom }
        width: parent.width; height: 21 * a.k
        Text { visible: !nome.editando; anchors.centerIn: parent; width: Math.min(implicitWidth, parent.width); elide: Text.ElideRight; text: a.titulo; textFormat: Text.PlainText; font { family: "Inter"; pixelSize: Math.round(13 * a.k); weight: a.atual ? 600 : 500 } color: "#FFFFFF" }
        // um clique no nome só troca de área (na atual não fecha a visão, senão nunca daria para chegar ao segundo clique)
        TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds; enabled: !nome.editando; onTapped: if (!a.atual) KWin.Workspace.currentDesktop = a.desktop; onDoubleTapped: nome.editar() }
        // (sem tirar o foco do campo, a visão devolveria o teclado para ele, já escondido)
        function sair() { editando = false; campo.focus = false; a.visao.forceActiveFocus() }
        function editar() { editando = true; campo.text = a.titulo; campo.forceActiveFocus(); campo.selectAll() }
        function pronto() { if (!editando) return; const t = campo.text.trim(); sair(); if (t && t !== a.titulo) { grava.arguments = [a.desktop.id, t]; grava.call() } }
        // pelo D-Bus porque só assim o KWin guarda o nome no kwinrc (mudar direto valia só até desligar)
        KWin.DBusCall { id: grava; service: "org.kde.KWin"; path: "/VirtualDesktopManager"; dbusInterface: "org.kde.KWin.VirtualDesktopManager"; method: "setDesktopName" }
        Rectangle {
            visible: nome.editando; anchors.fill: parent; radius: 7 * a.k; color: Qt.rgba(0, 0, 0, .45); border { width: 1.5; color: a.visao.azul }
            TextInput { id: campo; anchors { fill: parent; leftMargin: 8; rightMargin: 8 } verticalAlignment: TextInput.AlignVCenter; horizontalAlignment: TextInput.AlignHCenter; clip: true; maximumLength: 40; font { family: "Inter"; pixelSize: Math.round(13 * a.k); weight: 600 } color: "#FFFFFF"; selectionColor: a.visao.azul; Keys.onReturnPressed: nome.pronto(); Keys.onEnterPressed: nome.pronto(); onActiveFocusChanged: if (!activeFocus) nome.pronto(); Keys.onEscapePressed: nome.sair() }
        }
    }
    // tirar a área (as janelas dela passam para a vizinha)
    Rectangle {
        visible: passa.hovered && KWin.Workspace.desktops.length > 1 && !nome.editando
        x: -8 * a.k; y: -8 * a.k; width: 24 * a.k; height: width; radius: width / 2; color: fx.hovered ? "#D92D20" : "#FFFFFF"; border { width: 1; color: Qt.rgba(0, 0, 0, .12) }
        Rectangle { anchors.centerIn: parent; width: 11 * a.k; height: 1.8 * a.k; radius: height; rotation: 45; color: fx.hovered ? "#FFFFFF" : "#1C1F26" }
        Rectangle { anchors.centerIn: parent; width: 11 * a.k; height: 1.8 * a.k; radius: height; rotation: -45; color: fx.hovered ? "#FFFFFF" : "#1C1F26" }
        HoverHandler { id: fx; margin: 3 }
        TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: KWin.Workspace.removeDesktop(a.desktop) }
    }
}
