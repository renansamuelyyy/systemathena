import QtQuick
import org.kde.plasma.private.battery

// bateria (só aparece em computador com bateria): contorno, nível e o raio quando está na tomada
Item {
    width: 27; height: 13
    visible: bateria.hasInternalBatteries
    BatteryControlModel { id: bateria }
    Image { source: "icones/bateria-contorno.svg"; width: 27; height: 13; sourceSize: Qt.size(108, 52); smooth: true; mipmap: true }
    Rectangle {
        x: 2.6; y: 2.6; height: 7.8; radius: 1.8
        width: Math.max(2, 18.8 * Math.min(100, Math.max(0, bateria.percent)) / 100)
        color: bateria.percent <= 10 && !bateria.pluggedIn ? "#FF6B5E" : "white"
    }
    Image { source: "icones/raio.svg"; width: 27; height: 13; sourceSize: Qt.size(108, 52); smooth: true; mipmap: true; visible: bateria.pluggedIn }
}
