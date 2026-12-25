import QtQuick

// Sombra do desenho (0 <desce>px <borrao>px rgba(cor, forca)) atrás de um retângulo de cantos redondos. Uma imagem só, esticada: não pesa.
// Vai como primeiro filho do retângulo (ou irmã, com "de")
BorderImage {
    id: s
    property int raio: 16
    property int desce: 8
    property int borrao: 20
    property real forca: .16
    property color cor: "#000000"
    property Item de: parent
    readonly property int l: borrao
    readonly property int t: Math.max(0, borrao - desce)
    readonly property int b: borrao + desce
    function hex(v) { return Math.round(v * 255).toString(16).padStart(2, "0") }
    z: -1
    x: (de === parent ? 0 : de.x) - l; y: (de === parent ? 0 : de.y) - t; width: de.width + 2 * l; height: de.height + t + b
    border { left: l + raio + 1; right: l + raio + 1; top: t + raio + 1 + Math.min(desce, borrao); bottom: b + raio + 1 - Math.min(desce, borrao) }
    source: "image://sombra/" + raio + "-" + desce + "-" + borrao + "-" + Math.round(forca * 100) + "-" + hex(cor.r) + hex(cor.g) + hex(cor.b)
}
