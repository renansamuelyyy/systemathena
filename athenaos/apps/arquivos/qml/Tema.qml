pragma Singleton
import QtQuick

// Cores e medidas do desenho do Arquivos (claro e escuro), as mesmas das Configurações.
// No desenho, linhas e contornos de ".5px" viram 1 px com metade da opacidade (é o que a tela mostra).
QtObject {
    property bool escuro: false
    property color destaque: "#3478F6"

    readonly property color tx: escuro ? "#F2F4F8" : "#1C1F26"
    readonly property color tx2: escuro ? Qt.rgba(242/255, 244/255, 248/255, .68) : Qt.rgba(28/255, 31/255, 38/255, .68)
    readonly property color tx3: escuro ? Qt.rgba(242/255, 244/255, 248/255, .56) : Qt.rgba(28/255, 31/255, 38/255, .63)
    // lateral: rgba(246,246,250,.66) / rgba(40,42,52,.62) por cima do fundo da janela
    readonly property color lateral: escuro ? "#24262F" : "#F9F9FC"
    readonly property color conteudo: escuro ? "#1D1F26" : "#FFFFFF"
    readonly property color linha: escuro ? Qt.rgba(1, 1, 1, .04) : Qt.rgba(28/255, 31/255, 38/255, .04)
    readonly property color sel: escuro ? Qt.rgba(1, 1, 1, .1) : Qt.rgba(0, 0, 0, .06)          // item da lateral
    readonly property color celulaSel: escuro ? Qt.rgba(1, 1, 1, .08) : Qt.rgba(0, 0, 0, .05)    // ícone escolhido
    readonly property color passar: escuro ? Qt.rgba(1, 1, 1, .05) : Qt.rgba(0, 0, 0, .03)
    readonly property color seg: escuro ? Qt.rgba(1, 1, 1, .08) : Qt.rgba(0, 0, 0, .05)
    readonly property color segAtivo: escuro ? Qt.rgba(1, 1, 1, .16) : "#FFFFFF"
    readonly property color menuFundo: escuro ? Qt.rgba(44/255, 46/255, 56/255, .98) : Qt.rgba(252/255, 252/255, 254/255, .98)
    readonly property color menuLinha: escuro ? Qt.rgba(1, 1, 1, .04) : Qt.rgba(28/255, 31/255, 38/255, .04)
    readonly property color contorno: escuro ? Qt.rgba(1, 1, 1, .07) : Qt.rgba(0, 0, 0, .06)

    readonly property string fonte: "Inter"
    readonly property int raioJanela: 22
    readonly property int larguraLateral: 236
    readonly property int duracao: 160

    // menu flutuante: quem pede passa onde abrir (na janela) e os itens
    // item: { texto, icone, acao (função), apagado, sub: [itens], check, cor (bolinha), separador: true }
    signal pedirMenu(var janela, real x, real y, var itens)
}
