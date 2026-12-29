import QtQuick

// Um atalho em teclas desenhadas: "Meta+Ctrl+I" vira três teclas
Row {
    id: r
    property string atalho
    readonly property var nomes: ({ "Meta": "Windows", "Space": "Espaço", "Return": "Enter", "Escape": "Esc", "Del": "Delete", "PgUp": "Page Up", "PgDown": "Page Down", "Left": "←", "Right": "→", "Up": "↑", "Down": "↓", "Print": "Print", "Backspace": "Apagar", "Ins": "Insert", "Volume Up": "Volume +", "Volume Down": "Volume −", "Volume Mute": "Mudo", "Menu": "Menu" })
    function partes(s) { const l = String(s || "").split(", ")[0]; if (!l) return []; const p = l.endsWith("++") ? l.slice(0, -2).split("+").concat(["+"]) : l === "+" ? ["+"] : l.split("+"); return p.map((x) => nomes[x] || x) }
    spacing: 5
    Accessible.role: Accessible.StaticText; Accessible.name: partes(atalho).join(" mais ")
    Repeater { model: r.partes(r.atalho); delegate: Tecla { required property string modelData; texto: modelData } }
}
