import QtQuick
import org.kde.plasma.private.keyboardindicator as Teclas

// Se o Caps Lock está ligado, dito pelo sistema (é o mesmo que a tela de bloqueio do Plasma usa)
Item {
    readonly property bool ligado: k.locked
    Teclas.KeyState { id: k; key: Qt.Key_CapsLock }
}
