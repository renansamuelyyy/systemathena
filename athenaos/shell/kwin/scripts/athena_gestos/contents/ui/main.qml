// Gestos da Athena no touchpad (os de quatro dedos do KWin continuam valendo):
//   três dedos para cima   → todas as janelas (Visão geral)
//   três dedos para baixo  → mostrar a área de trabalho (de novo: volta as janelas)
//   pinça com três dedos   → menu de apps
//   três dedos para os lados já troca de área de trabalho (do próprio KWin)
import QtQuick
import org.kde.kwin

Item {
    id: raiz

    DBusCall {
        id: atalhoKWin
        service: "org.kde.kglobalaccel"; path: "/component/kwin"
        dbusInterface: "org.kde.kglobalaccel.Component"; method: "invokeShortcut"
    }
    DBusCall {
        id: atalhoPlasma
        service: "org.kde.kglobalaccel"; path: "/component/plasmashell"
        dbusInterface: "org.kde.kglobalaccel.Component"; method: "invokeShortcut"
    }
    function kwin(nome) { atalhoKWin.arguments = [nome]; atalhoKWin.call() }

    SwipeGestureHandler {
        direction: SwipeGestureHandler.Direction.Up
        fingerCount: 3
        onActivated: raiz.kwin("Overview")
    }
    SwipeGestureHandler {
        direction: SwipeGestureHandler.Direction.Down
        fingerCount: 3
        onActivated: raiz.kwin("Show Desktop")
    }
    PinchGestureHandler {
        direction: PinchGestureHandler.Direction.Contracting
        fingerCount: 3
        onActivated: { atalhoPlasma.arguments = ["activate application launcher"]; atalhoPlasma.call() }
    }
    Component.onCompleted: console.warn("athena-gestos: carregado")
}
