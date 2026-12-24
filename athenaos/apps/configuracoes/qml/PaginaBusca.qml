import QtQuick

// Busca (Alt + Espaço e o campo do menu de apps): o que entra nos resultados. Cada módulo pode ser desligado.
Column {
    id: pag
    width: parent ? parent.width : 0
    property var info: null
    readonly property int v: Geral.versao

    Item { width: 1; height: 22 }
    Cartao {
        Linha {
            titulo: "Buscar em qualquer lugar"
            icone: "lat-busca"; corIcone: "#8E8E93"
            sub: "Aperte Alt + Espaço, ou só comece a digitar com a área de trabalho livre"
            ultima: true
        }
    }

    Titulo { text: "O que aparece nos resultados" }
    Cartao {
        Repeater {
            model: [
                { id: "apps", nome: "Apps", sub: "Abrir qualquer app pelo nome", icone: "org.kde.discover" },
                { id: "arquivos", nome: "Arquivos e pastas", sub: "O que está na sua pasta pessoal. Cofres e pendrives ficam de fora", icone: "folder" },
                { id: "notas", nome: "Notas e compromissos", sub: "O que você escreveu no Notas e marcou no Calendário", icone: "org.kde.marknote" },
                { id: "contas", nome: "Contas, conversões e datas", sub: "25% de 480, 12 dólares em reais, que dia cai 13 de março", icone: "org.kde.kcalc" },
                { id: "acoes", nome: "Ações do computador", sub: "Aumentar o brilho, tirar um print, bloquear, desligar", icone: "athena-configuracoes" },
                { id: "configuracoes", nome: "Páginas das Configurações", sub: "Ir direto para Wi-Fi, Som, Telas e as outras", icone: "athena-configuracoes" },
                { id: "internet", nome: "Buscar na internet", sub: "A última linha dos resultados abre a busca no navegador", icone: "org.kde.falkon" }]
            delegate: Linha {
                required property var modelData
                required property int index
                titulo: modelData.nome
                sub: modelData.sub
                iconeApp: modelData.icone
                ultima: index === 6
                Chave { ligada: pag.v >= 0 && Geral.ler("athenarc", ["Busca"], modelData.id, true); onAlternada: (l) => Geral.gravar("athenarc", ["Busca"], modelData.id, l) }
            }
        }
    }

    Titulo { text: "Internet" }
    Cartao {
        Linha {
            titulo: "Buscador"
            sub: "Quem responde quando você busca na internet"
            ultima: true
            Escolha {
                readonly property var ids: ["google", "duckduckgo", "bing", "brave"]
                opcoes: ["Google", "DuckDuckGo", "Bing", "Brave"]
                atual: pag.v >= 0 ? Math.max(0, ids.indexOf(String(Geral.ler("athenarc", ["Busca"], "buscador", "google")))) : 0
                onEscolhido: (i) => Geral.gravar("athenarc", ["Busca"], "buscador", ids[i])
            }
        }
    }

    Titulo { text: "Histórico" }
    Cartao {
        Linha {
            titulo: "Lembrar as buscas"
            sub: "As últimas buscas aparecem primeiro ao abrir. Ficam só neste computador"
            ultima: true
            Chave {
                ligada: pag.v >= 0 && Geral.ler("athenarc", ["Busca"], "lembrar", true)
                onAlternada: (l) => { Geral.gravar("athenarc", ["Busca"], "lembrar", l); if (!l) Geral.esquecerBuscas() }
            }
        }
    }
    Item { width: 1; height: 22 }
}
