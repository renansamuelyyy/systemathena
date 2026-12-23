import QtQuick

// Miniatura já pronta (filtros do editor), com os cantos na cor do painel
Item {
    id: f
    property string endereco
    property color fundo: "#252730"
    Image { anchors.fill: parent; source: f.endereco; smooth: true; fillMode: Image.PreserveAspectCrop; cache: false }
    BorderImage { anchors.fill: parent; source: "image://cantos/" + String(f.fundo).slice(-6) + "/9"; border { left: 9; right: 9; top: 9; bottom: 9 } }
}
