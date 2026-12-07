import QtQuick

// Apps: com qual app cada tipo de arquivo abre, e quais apps abrem sozinhos ao entrar.
Column {
    id: pag
    width: parent ? parent.width : 0
    property var info: null

    // tipo → todos os formatos que mudam junto (o navegador abre links e páginas, por exemplo)
    readonly property var tipos: [
        { nome: "Navegador", mime: "x-scheme-handler/https", todos: ["x-scheme-handler/https", "x-scheme-handler/http", "text/html", "application/xhtml+xml"] },
        { nome: "E-mail", mime: "x-scheme-handler/mailto", todos: ["x-scheme-handler/mailto"] },
        { nome: "Arquivos", mime: "inode/directory", todos: ["inode/directory"] },
        { nome: "Música", mime: "audio/mpeg", todos: ["audio/mpeg", "audio/flac", "audio/ogg", "audio/x-wav", "audio/mp4", "audio/x-vorbis+ogg", "audio/aac"] },
        { nome: "Vídeos", mime: "video/mp4", todos: ["video/mp4", "video/x-matroska", "video/webm", "video/quicktime", "video/x-msvideo"] },
        { nome: "Fotos", mime: "image/jpeg", todos: ["image/jpeg", "image/png", "image/webp", "image/gif", "image/heic", "image/avif"] },
        { nome: "PDF", mime: "application/pdf", todos: ["application/pdf"] },
        { nome: "Texto", mime: "text/plain", todos: ["text/plain", "text/markdown"] }
    ]

    Titulo { text: "Abrir com" }
    Cartao {
        Repeater {
            model: pag.tipos
            delegate: Linha {
                id: t
                required property var modelData
                required property int index
                readonly property var apps: Geral.versao >= 0 ? Geral.appsPara(modelData.mime) : []
                readonly property string atualId: Geral.versao >= 0 ? Geral.padraoPara(modelData.mime) : ""
                visible: apps.length > 0
                titulo: modelData.nome
                ultima: index === pag.tipos.length - 1
                Escolha {
                    opcoes: t.apps.map(a => a.nome)
                    atual: t.apps.findIndex(a => a.id === t.atualId)
                    texto: atual >= 0 ? opcoes[atual] : "Nenhum"
                    onEscolhido: (i) => Geral.definirPadrao(t.modelData.todos, t.apps[i].id)
                }
            }
        }
    }

    Titulo { text: "Abrir ao entrar" }
    Cartao {
        id: inicio
        readonly property var lista: Geral.versao >= 0 ? Geral.inicioAutomatico() : []
        Linha {
            visible: inicio.lista.length === 0
            titulo: "Nenhum app abre sozinho"
            sub: "Os apps que quiserem abrir junto com o sistema aparecem aqui"
            ultima: true
        }
        Repeater {
            model: inicio.lista
            delegate: Linha {
                required property var modelData
                required property int index
                titulo: modelData.nome
                iconeApp: modelData.icone || "application-x-executable"
                ultima: index === inicio.lista.length - 1
                Chave { ligada: modelData.ligado; onAlternada: (l) => Geral.definirInicioAutomatico(modelData.id, l) }
            }
        }
    }

    Item { width: 1; height: 14 }
    Botao {
        visible: Geral.existePrograma("plasma-discover")
        texto: "Instalar e remover apps…"
        onClicado: Geral.abrirPrograma("plasma-discover", [])
    }
    Item { width: 1; height: 22 }
}
