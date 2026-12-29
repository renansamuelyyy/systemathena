import QtQuick
import Qt.labs.platform as Plataforma

// O menu "Janela" da barra de cima, igual em todos os apps
Plataforma.Menu {
    id: m
    required property var janela
    property bool amplia: true
    title: "Janela"
    Plataforma.MenuItem { text: "Minimizar"; shortcut: "Ctrl+M"; onTriggered: m.janela.showMinimized() }
    Plataforma.MenuItem { text: m.janela.maximizada ? "Restaurar" : "Ampliar"; visible: m.amplia; onTriggered: m.janela.maximizada ? m.janela.showNormal() : m.janela.showMaximized() }
    Plataforma.MenuSeparator {}
    Plataforma.MenuItem { text: "Fechar"; shortcut: StandardKey.Close; onTriggered: m.janela.close() }
}
