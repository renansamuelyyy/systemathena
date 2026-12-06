import QtQuick

Column {
    width: parent ? parent.width : 0

    Titulo { text: "Doca"; primeiro: true }
    Cartao {
        Linha {
            titulo: "Ícones animados"
            sub: Ajustes.iconesAnimados ? "Os ícones ganham vida quando você abre um app."
                                        : "Os ícones ficam parados e afundam de leve no clique."
            ultima: true
            Chave { ligada: Ajustes.iconesAnimados; onAlternada: (l) => Ajustes.definirIconesAnimados(l) }
        }
    }

    Titulo { text: "Ícone de cada app" }
    IconesDosApps { width: parent.width }
    Text {
        width: parent.width; leftPadding: 2; topPadding: 8
        wrapMode: Text.Wrap
        text: "O ícone escolhido aparece na doca, no menu de apps e na área de trabalho. Com um ícone diferente do padrão, o app abre com o toque de zoom em vez da animação."
        font { family: Tema.fonte; pointSize: 8.625 }
        color: Tema.tx2
    }
}
