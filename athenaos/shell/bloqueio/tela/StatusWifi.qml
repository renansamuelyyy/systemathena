import QtQuick
import org.kde.plasma.networkmanagement as PlasmaNM

// Wi-Fi conectado e a força do sinal (com cabo ou sem rede não aparece)
Item {
    width: 17; height: 13
    PlasmaNM.ConnectionIcon { id: conexao }
    readonly property string icone: conexao.connectionIcon || ""
    readonly property int forca: {
        const m = icone.match(/network-wireless(?:-connected)?-(\d+)/)
        return m ? Number(m[1]) : (icone.indexOf("network-wireless") === 0 ? 100 : -1)
    }
    visible: forca >= 0
    Image {
        width: 17; height: 13; sourceSize: Qt.size(68, 52); smooth: true; mipmap: true
        source: "icones/wifi-" + (parent.forca <= 25 ? 1 : (parent.forca <= 60 ? 2 : 3)) + ".svg"
    }
}
