import QtQuick

// Busca (Alt + Espaço e o campo do menu de apps): o que entra nos resultados. Cada módulo pode ser desligado.
Column {
    id: pag
    width: parent ? parent.width : 0
    property var info: null
    readonly property int v: Geral.versao
    readonly property var modulos: v >= 0 ? Geral.modulosDeBusca() : []

    Item { width: 1; height: 22 }
    Cartao {
        Linha {
            titulo: "Buscar em qualquer lugar"
            icone: "lat-busca"; corIcone: "#8E8E93"
            sub: "Aperte Alt + Espaço e comece a digitar: apps, arquivos, contas, conversões e mais"
            ultima: true
        }
    }

    Titulo { text: "O que aparece nos resultados" }
    Cartao {
        Linha { visible: pag.modulos.length === 0; titulo: "Nenhum módulo de busca instalado"; ultima: true }
        Repeater {
            model: pag.modulos
            delegate: Linha {
                required property var modelData
                required property int index
                titulo: modelData.nome
                sub: modelData.descricao || ""
                iconeApp: modelData.icone || "edit-find"
                ultima: index === pag.modulos.length - 1
                Chave { ligada: modelData.ligado; onAlternada: (l) => Geral.gravar("krunnerrc", ["Plugins"], modelData.id + "Enabled", l) }
            }
        }
    }

    Titulo { text: "Histórico" }
    Cartao {
        Linha {
            titulo: "Lembrar as buscas"
            sub: "As últimas buscas aparecem primeiro ao abrir"
            ultima: true
            Chave {
                ligada: pag.v >= 0 && Geral.ler("krunnerrc", ["General"], "historyBehavior", "CompletionSuggestion") !== "Disabled"
                onAlternada: (l) => Geral.gravar("krunnerrc", ["General"], "historyBehavior", l ? "CompletionSuggestion" : "Disabled")
            }
        }
    }
    Item { width: 1; height: 22 }
}
