import QtQuick

// Acessibilidade: ampliar e inverter a tela, ponteiro maior, menos animação, leitor de tela e ajudas do teclado.
Column {
    id: pag
    width: parent ? parent.width : 0
    property var info: null
    readonly property int v: Geral.versao
    function lig(arq, g, k, p) { return v >= 0 && !!Geral.ler(arq, g, k, p) }

    Titulo { text: "Visão" }
    Cartao {
        Linha {
            titulo: "Lupa"
            sub: "Meta + = aproxima, Meta + − afasta, Meta + 0 volta"
            icone: "busca"; corIcone: "#0A84FF"
            Chave { ligada: pag.lig("kwinrc", ["Plugins"], "zoomEnabled", false); onAlternada: (l) => Geral.efeitoKWin("zoom", l) }
        }
        Linha {
            titulo: "Inverter cores"
            sub: "Meta + Ctrl + I inverte e desinverte a tela"
            icone: "contraste"; corIcone: "#1C1C1E"
            Chave { ligada: pag.lig("kwinrc", ["Plugins"], "invertEnabled", false); onAlternada: (l) => Geral.efeitoKWin("invert", l) }
        }
        Linha {
            titulo: "Tamanho do ponteiro"
            Escolha {
                readonly property var tamanhos: [24, 36, 48, 64]
                opcoes: ["Normal", "Grande", "Maior", "Enorme"]
                atual: pag.v >= 0 ? Math.max(0, tamanhos.indexOf(Number(Geral.ler("kcminputrc", ["Mouse"], "cursorSize", 24)))) : 0
                onEscolhido: (i) => Geral.gravar("kcminputrc", ["Mouse"], "cursorSize", tamanhos[i])
            }
        }
        Linha {
            titulo: "Reduzir movimento"
            sub: "Janelas e menus aparecem sem animação"
            ultima: true
            Chave {
                ligada: pag.v >= 0 && Number(Geral.ler("kdeglobals", ["KDE"], "AnimationDurationFactor", 1)) === 0
                onAlternada: (l) => Geral.gravar("kdeglobals", ["KDE"], "AnimationDurationFactor", l ? 0 : 1)
            }
        }
    }

    Titulo { text: "Leitor de tela"; visible: Geral.existePrograma("orca") }
    Cartao {
        visible: Geral.existePrograma("orca")
        Linha {
            titulo: "Ler a tela em voz alta"
            sub: "O Orca lê os botões, menus e textos em voz alta"
            icone: "som"; corIcone: "#0A84FF"
            ultima: true
            Chave {
                ligada: pag.lig("kaccessrc", ["ScreenReader"], "Enabled", false)
                onAlternada: (l) => { Geral.gravar("kaccessrc", ["ScreenReader"], "Enabled", l); if (l) Geral.abrirPrograma("orca", ["--replace"]); else Geral.agora("pkill", ["-x", "orca"]) }
            }
        }
    }

    Titulo { text: "Teclado" }
    Cartao {
        Linha {
            titulo: "Teclas de aderência"
            sub: "Ctrl, Shift e Alt ficam apertadas sozinhas: dá para fazer atalhos uma tecla de cada vez"
            Chave { ligada: pag.lig("kaccessrc", ["Keyboard"], "StickyKeys", false); onAlternada: (l) => Geral.gravar("kaccessrc", ["Keyboard"], "StickyKeys", l) }
        }
        Linha {
            titulo: "Ignorar toques repetidos"
            sub: "Apertar a mesma tecla duas vezes seguidas sem querer conta uma vez só"
            ultima: true
            Chave { ligada: pag.lig("kaccessrc", ["Keyboard"], "BounceKeys", false); onAlternada: (l) => Geral.gravar("kaccessrc", ["Keyboard"], "BounceKeys", l) }
        }
    }

    Titulo { text: "Audição" }
    Cartao {
        Linha {
            titulo: "Piscar a tela nos alertas"
            sub: "Além do som de alerta, a tela pisca"
            ultima: true
            Chave { ligada: pag.lig("kaccessrc", ["Bell"], "VisibleBell", false); onAlternada: (l) => Geral.gravar("kaccessrc", ["Bell"], "VisibleBell", l) }
        }
    }
    Item { width: 1; height: 14 }
    Botao { texto: "Mais opções de acessibilidade…"; onClicado: Ajustes.abrirKcm("kcm_access") }
    Item { width: 1; height: 22 }
}
