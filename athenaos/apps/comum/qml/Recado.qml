import QtQuick

// Aviso rápido embaixo da janela ("Copiado", "Pode tirar com segurança"…), some em 3,5 s
Rectangle {
    id: r
    property string texto: ""
    property string fixo: ""          // enquanto houver, fica aparecendo (ex.: "Trabalhando…")
    readonly property string mostrado: fixo || texto
    function mostrar(t) { texto = t; apagar.restart() }
    visible: opacity > 0
    opacity: mostrado ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: 200 } }
    width: rec.implicitWidth + 28; height: 32; radius: 16
    color: Tema.escuro ? "#3A3D48" : "#1C1F26"
    Texto { id: rec; anchors.centerIn: parent; text: r.mostrado; tamanho: 12.5; peso: 500; cor: "#FFFFFF" }
    Timer { id: apagar; interval: 3500; onTriggered: r.texto = "" }
}
