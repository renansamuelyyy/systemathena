import QtQuick

// Teclado: layouts (troca com Windows + Espaço), repetição de tecla e Num Lock. Layouts ficam no kxkbrc e
// a repetição no kcminputrc, os mesmos arquivos do KDE; o KWin aplica na hora.
Column {
    id: pag
    width: parent ? parent.width : 0
    property var info: null
    readonly property int v: Geral.versao

    // layouts mais usados por aqui: [nome, layout, variante]
    readonly property var conhecidos: [
        ["Português (Brasil, ABNT2)", "br", ""], ["Português (Brasil, notebook ThinkPad)", "br", "thinkpad"],
        ["Inglês (EUA)", "us", ""], ["Inglês (EUA, internacional com acentos)", "us", "intl"],
        ["Português (Portugal)", "pt", ""], ["Espanhol (América Latina)", "latam", ""], ["Espanhol (Espanha)", "es", ""],
        ["Francês", "fr", ""], ["Alemão", "de", ""], ["Italiano", "it", ""], ["Inglês (Reino Unido)", "gb", ""]
    ]
    function nomeDe(l, va) {
        for (const c of conhecidos) if (c[1] === l && c[2] === (va || "")) return c[0]
        return l + (va ? " (" + va + ")" : "")
    }
    readonly property var layouts: {
        if (v < 0) return []
        const ls = String(Geral.ler("kxkbrc", ["Layout"], "LayoutList", "br")).split(",").filter(x => x)
        const vs = String(Geral.ler("kxkbrc", ["Layout"], "VariantList", "")).split(",")
        return ls.map((l, i) => ({ layout: l, variante: vs[i] || "" }))
    }
    function gravarLayouts(lista) {
        Geral.gravar("kxkbrc", ["Layout"], "Use", true)
        Geral.gravar("kxkbrc", ["Layout"], "LayoutList", lista.map(x => x.layout).join(","))
        Geral.gravar("kxkbrc", ["Layout"], "VariantList", lista.map(x => x.variante).join(","))
        Geral.sinalDbus("/Layouts", "org.kde.keyboard", "reloadConfig")
    }

    Titulo { text: "Layouts" }
    Cartao {
        Repeater {
            model: pag.layouts
            delegate: Linha {
                required property var modelData
                required property int index
                titulo: pag.nomeDe(modelData.layout, modelData.variante)
                sub: index === 0 ? "Principal" : ""
                Botao {
                    visible: pag.layouts.length > 1 && index > 0
                    texto: "Usar como principal"
                    onClicado: { const l = pag.layouts.slice(); const x = l.splice(index, 1)[0]; l.unshift(x); pag.gravarLayouts(l) }
                }
                Botao {
                    visible: pag.layouts.length > 1
                    texto: "Remover"
                    onClicado: { const l = pag.layouts.slice(); l.splice(index, 1); pag.gravarLayouts(l) }
                }
            }
        }
        Linha {
            titulo: "Adicionar layout"
            sub: pag.layouts.length > 1 ? "Troque entre eles com Windows + Espaço" : ""
            ultima: true
            Escolha {
                readonly property var livres: pag.conhecidos.filter(c => !pag.layouts.some(x => x.layout === c[1] && x.variante === c[2]))
                opcoes: livres.map(c => c[0])
                texto: "Escolher…"
                onEscolhido: (i) => pag.gravarLayouts(pag.layouts.concat([{ layout: livres[i][1], variante: livres[i][2] }]))
            }
        }
    }

    Titulo { text: "Ao segurar uma tecla" }
    Cartao {
        Linha {
            titulo: "Espera antes de repetir"
            Texto { text: "Curta"; tamanho: 11.5; cor: Tema.tx3; anchors.verticalCenter: parent.verticalCenter }
            Deslizante {
                width: 200
                // 150 ms a 1000 ms
                valor: pag.v >= 0 ? (Number(Geral.ler("kcminputrc", ["Keyboard"], "RepeatDelay", 600)) - 150) / 850 : .5
                onSolto: (x) => { Geral.gravar("kcminputrc", ["Keyboard"], "KeyRepeat", "repeat"); Geral.gravar("kcminputrc", ["Keyboard"], "RepeatDelay", Math.round(150 + x * 850)) }
            }
            Texto { text: "Longa"; tamanho: 11.5; cor: Tema.tx3; anchors.verticalCenter: parent.verticalCenter }
        }
        Linha {
            titulo: "Velocidade da repetição"
            Texto { text: "Devagar"; tamanho: 11.5; cor: Tema.tx3; anchors.verticalCenter: parent.verticalCenter }
            Deslizante {
                width: 200
                // 5 a 60 por segundo
                valor: pag.v >= 0 ? (Number(Geral.ler("kcminputrc", ["Keyboard"], "RepeatRate", 25)) - 5) / 55 : .4
                onSolto: (x) => Geral.gravar("kcminputrc", ["Keyboard"], "RepeatRate", Math.round(5 + x * 55))
            }
            Texto { text: "Rápido"; tamanho: 11.5; cor: Tema.tx3; anchors.verticalCenter: parent.verticalCenter }
        }
        Item {
            width: parent.width; height: 52
            Rectangle {
                x: 16; anchors.verticalCenter: parent.verticalCenter
                width: parent.width - 32; height: 30; radius: 8
                color: Tema.seg
                TextInput { activeFocusOnTab: true
                    anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
                    verticalAlignment: TextInput.AlignVCenter
                    font { family: Tema.fonte; pixelSize: 13 }
                    color: Tema.tx
                    clip: true
                    Text { anchors.fill: parent; verticalAlignment: Text.AlignVCenter; visible: !parent.text && !parent.activeFocus; text: "Teste aqui: segure uma tecla"; font: parent.font; color: Tema.tx3 }
                }
            }
            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Tema.linha }
        }
        Linha {
            titulo: "Num Lock ao ligar o computador"
            ultima: true
            Escolha {
                opcoes: ["Ligado", "Desligado", "Como estava"]
                atual: pag.v >= 0 ? Number(Geral.ler("kcminputrc", ["Keyboard"], "NumLock", 2)) : 2
                onEscolhido: (i) => Geral.gravar("kcminputrc", ["Keyboard"], "NumLock", i)
            }
        }
    }

    Item { width: 1; height: 14 }
    Cartao {
        Linha {
            titulo: "Atalhos do teclado"; sub: "Abrir apps, trocar de janela, print e o resto"
            icone: "lat-teclado"; corIcone: "#8E8E93"; ultima: true
            clicavel: true; onClicado: Tema.irPara("atalhos")
            Simbolo { nome: "chevron"; tamanho: 13; cor: Tema.tx3; anchors.verticalCenter: parent.verticalCenter }
        }
    }
    Item { width: 1; height: 22 }
}
