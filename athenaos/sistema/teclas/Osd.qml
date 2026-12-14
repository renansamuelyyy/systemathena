import QtQuick

// O aviso do Plasma fica vazio: quem desenha o aviso de som, brilho e touchpad é a barra da Athena
// (Indicador.qml, que ouve o mesmo aviso pelo D-Bus). Assim não aparecem dois avisos.
Item {
    visible: false
    property int timeout: 1500
    property var osdValue
    property int osdMaxValue: 100
    property string osdAdditionalText: ""
    property string icon: ""
    property bool showingProgress: false
}
