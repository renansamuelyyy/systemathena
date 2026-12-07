import QtQuick
import QtQuick.Dialogs

// Cores: qualquer cor de destaque (além das oito de Aparência) e filtros de cor para daltonismo.
Column {
    id: pag
    width: parent ? parent.width : 0
    property var info: null
    readonly property int v: Geral.versao

    ColorDialog {
        id: escolher
        title: "Cor de destaque"
        selectedColor: Ajustes.destaque
        onAccepted: Ajustes.definirDestaque(selectedColor)
    }

    // filtro: 0 desligado, 1 vermelho, 2 verde, 3 azul (modos do KWin: protanopia, deuteranopia, tritanopia)
    readonly property int filtro: v >= 0 && Geral.ler("kwinrc", ["Plugins"], "colorblindnesscorrectionEnabled", false)
                                  ? Number(Geral.ler("kwinrc", ["Effect-colorblindnesscorrection"], "Mode", 0)) + 1 : 0
    function definirFiltro(i) {
        if (i > 0) {
            Geral.gravar("kwinrc", ["Effect-colorblindnesscorrection"], "Mode", i - 1)
            Geral.efeitoKWin("colorblindnesscorrection", false)     // recarrega com o modo novo
        }
        Geral.efeitoKWin("colorblindnesscorrection", i > 0)
    }

    Titulo { text: "Cor de destaque" }
    Cartao {
        Linha {
            titulo: "Cor atual"
            sub: "Botões, chaves, seleção e ícones da lateral usam esta cor"
            Rectangle {
                width: 26; height: 26; radius: 13
                color: Ajustes.destaque
                border { width: 1; color: Qt.rgba(0, 0, 0, .075) }
                anchors.verticalCenter: parent.verticalCenter
            }
            Item { width: 4; height: 1 }
            Acao { texto: "Escolher outra…"; onClicado: escolher.open() }
        }
        Linha {
            titulo: "Voltar ao azul do sistema"
            ultima: true
            clicavel: true
            onClicado: Ajustes.definirDestaque("#3478F6")
            Simbolo { nome: "desfazer"; tamanho: 14; cor: Tema.tx3; anchors.verticalCenter: parent.verticalCenter }
        }
    }

    Titulo { text: "Filtro de cores" }
    Cartao {
        Linha {
            titulo: "Para daltonismo"
            sub: "Ajusta as cores da tela inteira para ficarem mais fáceis de distinguir"
            ultima: pag.filtro === 0
            Escolha {
                opcoes: ["Desligado", "Vermelho fraco (protanopia)", "Verde fraco (deuteranopia)", "Azul fraco (tritanopia)"]
                atual: pag.filtro
                onEscolhido: (i) => pag.definirFiltro(i)
            }
        }
        Linha {
            visible: pag.filtro > 0
            titulo: "Intensidade"
            ultima: true
            Deslizante {
                width: 220
                valor: pag.v >= 0 ? Number(Geral.ler("kwinrc", ["Effect-colorblindnesscorrection"], "Intensity", 1.0)) : 1
                onSolto: (x) => { Geral.gravar("kwinrc", ["Effect-colorblindnesscorrection"], "Intensity", Math.max(.1, Math.round(x * 100) / 100)); Geral.efeitoKWin("colorblindnesscorrection", false); Geral.efeitoKWin("colorblindnesscorrection", true) }
            }
        }
    }
    Texto {
        width: parent.width; leftPadding: 2; topPadding: 8
        wrapMode: Text.Wrap
        text: "Para inverter as cores ou ampliar a tela, veja Acessibilidade."
        tamanho: 11.5
        cor: Tema.tx2
    }
    Item { width: 1; height: 22 }
}
