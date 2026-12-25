import QtQuick

// Bateria: o corpo se enche conforme a carga; vermelha em 20% ou menos; na tomada, um raio com furo em volta
Item {
    id: b
    property color cor
    property bool claro: true            // símbolos claros (barra sobre fundo escuro)
    property int pct: 0
    property bool naTomada: false
    readonly property string corpo: naTomada ? "bateriaFurada" : "bateria"
    readonly property bool acabando: pct <= 20 && !naTomada
    readonly property int cheio: Math.max(pct > 0 ? 3 : 0, Math.min(23, Math.round(23 * pct / 100)))
    width: 26; height: 12
    // a parte vazia e a cheia são a mesma figura, cortada em pixel inteiro
    Item { x: b.cheio; width: 26 - x; height: 12; clip: true; Simbolo { x: -parent.x; width: 26; height: 12; cor: b.cor; partes: [[b.corpo, 0.35], ["ponta", 0.45]] } }
    Item { width: b.cheio; height: 12; clip: true; Simbolo { width: 26; height: 12; cor: b.acabando ? (b.claro ? "#FF5A4F" : "#E0281E") : b.cor; partes: [[b.corpo, 1]] } }
    Simbolo { visible: b.naTomada; width: 26; height: 12; cor: b.cor; partes: [["raio", 1]] }
}
