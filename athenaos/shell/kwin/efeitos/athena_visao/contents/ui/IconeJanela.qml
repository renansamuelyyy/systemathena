import QtQuick
import QtCore
import org.kde.kirigami as Kirigami

// O ícone do app da janela (o do Calendário com o dia de hoje, que a doca deixa pronto em ~/.cache/athena)
Item {
    property var janela
    readonly property bool calendario: janela ? /calend/i.test(String(janela.resourceClass)) : false
    Kirigami.Icon { anchors.fill: parent; visible: hoje.status !== Image.Ready; source: parent.janela ? parent.janela.icon : "" }
    Image { id: hoje; anchors.fill: parent; sourceSize: Qt.size(96, 96); smooth: true; mipmap: true; cache: false; source: parent.calendario ? StandardPaths.writableLocation(StandardPaths.GenericCacheLocation) + "/athena/calendario.png" : "" }
}
