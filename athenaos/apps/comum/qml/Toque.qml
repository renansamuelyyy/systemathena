import QtQuick

// (segurar a tecla não repete o clique)
// Área de clique que também funciona pelo teclado: Tab chega nela (com o anel azul em volta), Enter ou Espaço clicam
MouseArea {
    id: t
    property string nome: ""
    property int folga: 2              // onde a borda azul já quer dizer "escolhido", o anel fica mais afastado
    property int canto: parent && parent.radius > 0 ? parent.radius : 8
    cursorShape: Qt.PointingHandCursor
    activeFocusOnTab: visible && enabled
    Accessible.role: Accessible.Button
    Accessible.name: nome || rotulo(parent, 0)
    Accessible.onPressAction: t.clicked(null)
    // o nome para o leitor de tela: o do controle, ou o primeiro texto dentro dele
    function rotulo(o, n) {
        if (!o || n > 3) return ""
        for (const k of ["dica", "nome", "texto", "titulo", "text"]) if (typeof o[k] === "string" && o[k]) return o[k]
        for (const f of o.children || []) if (f !== t) { const r = rotulo(f, n + 1); if (r) return r }
        return ""
    }
    // (Alt+Enter não é um clique: segue para a janela, que pode mostrar as informações)
    Keys.onReturnPressed: (e) => { if (e.modifiers & Qt.AltModifier) e.accepted = false; else if (!e.isAutoRepeat) t.clicked(null) }
    Keys.onEnterPressed: (e) => { if (e.modifiers & Qt.AltModifier) e.accepted = false; else if (!e.isAutoRepeat) t.clicked(null) }
    Keys.onSpacePressed: (e) => { if (!e.isAutoRepeat) t.clicked(null) }
    Rectangle { visible: t.activeFocus; z: 50; anchors { fill: parent; margins: -t.anchors.margins - t.folga } radius: t.canto + t.folga; color: "transparent"; border { width: 2; color: t.folga > 2 ? Qt.alpha(Tema.tx, .55) : Tema.destaque } }       // (em volta do que já tem borda azul, o anel é cinza)
}
