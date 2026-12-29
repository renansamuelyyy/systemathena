import QtQuick

Column {
    id: pagina
    readonly property var escondidos: (Geral.versao, String(Geral.ler("athenarc", ["Barra"], "Esconder", "")).split(",").filter((x) => x))
    function mostrar(q, sim) { Geral.gravar("athenarc", ["Barra"], "Esconder", sim ? escondidos.filter((x) => x !== q) : escondidos.concat([q])) }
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
        Linha { titulo: "Widgets"; sub: "Pôr, tirar, trocar de lugar e escolher o lado da tela"; ultima: true; clicavel: true; onClicado: Tema.irPara("widgets"); Simbolo { nome: "seta"; tamanho: 14; cor: Tema.tx3 } }
    }

    Titulo { text: "O que mostrar na barra" }
    Cartao {
        Repeater {
            model: [{ id: "data", nome: "Dia e data", sub: "Sem ela, só a hora" }, { id: "temperatura", nome: "Temperatura", sub: "Do processador e da placa de vídeo" }, { id: "busca", nome: "Buscar", sub: "A lupa. Alt + Espaço continua abrindo a busca" },
                    { id: "ejetar", nome: "Ejetar", sub: "Aparece com um pendrive, HD ou cartão conectado" }, { id: "teclado", nome: "Teclado", sub: "Aparece com mais de um idioma de teclado" }]
            delegate: Linha {
                required property var modelData
                required property int index
                titulo: modelData.nome; sub: modelData.sub; ultima: index === 4
                Chave { ligada: pagina.escondidos.indexOf(modelData.id) < 0; onAlternada: (l) => pagina.mostrar(modelData.id, l) }
            }
        }
    }
    Item { width: 1; height: 22 }
}
