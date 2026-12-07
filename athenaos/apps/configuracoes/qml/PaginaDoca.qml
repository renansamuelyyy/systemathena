import QtQuick

Column {
    width: parent ? parent.width : 0

    Titulo { text: "Doca" }
    Cartao {
        Linha {
            titulo: "Ícones animados"
            sub: Ajustes.iconesAnimados ? "Os ícones ganham vida quando você abre um app."
                                        : "Os ícones ficam parados e afundam de leve no clique."
            Chave { ligada: Ajustes.iconesAnimados; onAlternada: (l) => Ajustes.definirIconesAnimados(l) }
        }
        Linha {
            titulo: "Ícones escuros no modo escuro"
            sub: "Fotos, Navegador, Calendário, Notas, Configurações e Lixeira ficam com fundo grafite"
            ultima: true
            Chave { ligada: Ajustes.iconesGrafite; onAlternada: (l) => Ajustes.definirIconesGrafite(l) }
        }
    }

    Titulo { text: "Ícone de cada app" }
    IconesDosApps { width: parent.width }
    Texto {
        width: parent.width; leftPadding: 2; topPadding: 8
        wrapMode: Text.Wrap
        text: "O ícone escolhido aparece na doca, no menu de apps e na área de trabalho. Com um ícone diferente do padrão, o app abre com o toque de zoom em vez da animação."
        tamanho: 11.5
        cor: Tema.tx2
    }

    Titulo { text: "Área de trabalho" }
    Cartao {
        Linha {
            titulo: "Widgets"
            sub: "Mover, mudar o tamanho ou tirar os widgets. Também abre com Shift + botão direito na área de trabalho."
            Botao { texto: "Editar"; onClicado: Ajustes.editarAreaDeTrabalho(false) }
        }
        Linha {
            titulo: "Adicionar widgets"
            sub: "Relógio, calendário, notas, monitor do sistema e outros"
            ultima: true
            Botao { texto: "Adicionar…"; onClicado: Ajustes.editarAreaDeTrabalho(true) }
        }
    }
    Item { width: 1; height: 22 }
}
