pragma Singleton
import QtQuick

// Cores e medidas do desenho das Configurações (claro e escuro).
QtObject {
    id: t
    property bool escuro: false
    property color destaque: "#3478F6"
    property bool vidro: true          // o KWin desfoca por trás da janela

    readonly property color tx: escuro ? "#F2F4F8" : "#1C1F26"
    readonly property color tx2: escuro ? Qt.rgba(242/255, 244/255, 248/255, .6) : Qt.rgba(28/255, 31/255, 38/255, .58)
    readonly property color tx3: escuro ? Qt.rgba(242/255, 244/255, 248/255, .42) : Qt.rgba(28/255, 31/255, 38/255, .42)
    readonly property color lateral: escuro ? Qt.rgba(40/255, 42/255, 52/255, vidro ? .62 : .97) : Qt.rgba(246/255, 246/255, 250/255, vidro ? .66 : .97)
    readonly property color conteudo: escuro ? "#1D1F26" : "#FFFFFF"
    readonly property color conteudo2: escuro ? "#1D1F26" : "#F5F5F7"
    readonly property color card: escuro ? "#262830" : "#FFFFFF"
    readonly property color cardBorda: escuro ? Qt.rgba(1, 1, 1, .08) : Qt.rgba(0, 0, 0, .08)
    readonly property color linha: escuro ? Qt.rgba(1, 1, 1, .09) : Qt.rgba(0, 0, 0, .09)
    readonly property color seg: escuro ? Qt.rgba(1, 1, 1, .08) : Qt.rgba(0, 0, 0, .05)
    readonly property color segAtivo: escuro ? "#5B5E69" : "#FFFFFF"
    readonly property color chaveOff: escuro ? Qt.rgba(1, 1, 1, .18) : Qt.rgba(0, 0, 0, .14)
    readonly property color demoFundo: escuro ? "#1A1C22" : "#F0F1F4"
    readonly property color selecao: escuro ? Qt.rgba(1, 1, 1, .12) : Qt.rgba(0, 0, 0, .07)
    readonly property color passar: escuro ? Qt.rgba(1, 1, 1, .06) : Qt.rgba(0, 0, 0, .035)
    readonly property color bordaJanela: escuro ? Qt.rgba(1, 1, 1, .12) : Qt.rgba(0, 0, 0, .12)
    readonly property color menuFundo: escuro ? Qt.rgba(44/255, 46/255, 56/255, .98) : Qt.rgba(252/255, 252/255, 254/255, .98)

    readonly property string fonte: "Inter"
    readonly property int raioJanela: 22
    readonly property int larguraLateral: 262
    readonly property int duracao: 160

    // menu flutuante (listas de escolha): quem pede passa o item de onde ele sai e as opções
    signal pedirMenu(Item origem, var opcoes, int atual, var escolhido)
}
