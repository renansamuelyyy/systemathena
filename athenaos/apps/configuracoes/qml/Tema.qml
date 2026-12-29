pragma Singleton
import QtQuick

// Cores e medidas do desenho das Configurações (valores tirados do desenho, claro e escuro).
// No desenho, linhas e contornos de ".5px" viram 1 px com metade da opacidade (é o que a tela mostra).
QtObject {
    id: t
    property bool escuro: false
    property color destaque: "#3478F6"
    // foto escolhida esperando o ajuste (abre a folha "Ajustar a foto" por cima da janela)
    property url fotoParaAjustar: ""
    property bool escolhendoCor: false

    readonly property color tx: escuro ? "#F2F4F8" : "#1C1F26"
    readonly property color tx2: escuro ? Qt.rgba(242/255, 244/255, 248/255, .68) : Qt.rgba(28/255, 31/255, 38/255, .68)
    readonly property color tx3: escuro ? Qt.rgba(242/255, 244/255, 248/255, .56) : Qt.rgba(28/255, 31/255, 38/255, .63)
    // lateral: rgba(246,246,250,.66) / rgba(40,42,52,.62) por cima do fundo da janela (como no desenho)
    readonly property color lateral: escuro ? "#232530" : "#F9F9FC"
    readonly property color conteudo: escuro ? "#1D1F26" : "#FFFFFF"
    readonly property color conteudo2: escuro ? "#1D1F26" : "#F5F5F7"
    readonly property color card: escuro ? "#262830" : "#FFFFFF"
    readonly property color linha: escuro ? Qt.rgba(1, 1, 1, .04) : Qt.rgba(28/255, 31/255, 38/255, .04)
    readonly property color contorno: escuro ? Qt.rgba(1, 1, 1, .04) : Qt.rgba(0, 0, 0, .04)          // .5px cardBorda
    readonly property color contornoFoto: Qt.rgba(0, 0, 0, .06)                                           // .5px rgba(0,0,0,.12)
    readonly property color seg: escuro ? Qt.rgba(1, 1, 1, .08) : Qt.rgba(0, 0, 0, .05)
    readonly property color segAtivo: escuro ? "#5B5E69" : "#FFFFFF"
    readonly property color chaveOff: escuro ? Qt.rgba(1, 1, 1, .18) : Qt.rgba(0, 0, 0, .14)
    readonly property color demoFundo: escuro ? "#1A1C22" : "#F0F1F4"
    readonly property color selecao: escuro ? Qt.rgba(1, 1, 1, .12) : Qt.rgba(0, 0, 0, .07)
    readonly property color passar: escuro ? Qt.rgba(1, 1, 1, .06) : Qt.rgba(0, 0, 0, .035)
    readonly property color menuFundo: escuro ? Qt.rgba(44/255, 46/255, 56/255, .98) : Qt.rgba(252/255, 252/255, 254/255, .98)

    readonly property string fonte: "Inter"
    readonly property int raioJanela: 22
    readonly property int larguraLateral: 262
    readonly property int duracao: 160

    // folha por cima da janela (Mudar a senha, Adicionar VPN…): o arquivo dela e o que ela recebe; e abrir uma página de dentro
    signal abrirFolha(string arquivo, var dados)
    signal irPara(string pagina)

    // menu flutuante (listas de escolha): quem pede passa o item de onde ele sai e as opções
    signal pedirMenu(Item origem, var opcoes, int atual, var escolhido)
}
