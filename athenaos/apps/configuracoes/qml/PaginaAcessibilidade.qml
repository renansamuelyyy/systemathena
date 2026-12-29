import QtQuick

// Acessibilidade (desenho "Bloco 4", prancha 13): ampliar, inverter, ponteiro, daltonismo, ajudas do teclado, audição e leitor de tela.
Column {
    id: pag
    width: parent ? parent.width : 0
    property var info: null
    readonly property int v: Geral.versao
    function lig(arq, g, k, p) { return v >= 0 && !!Geral.ler(arq, g, k, p) }
    // o atalho que vale agora (a pessoa pode ter trocado em Teclado › Atalhos)
    function atalho(acao, padrao) {
        const s = v >= 0 ? String(Geral.ler("kglobalshortcutsrc", ["kwin"], acao, "")).split(",")[0].split("\\t")[0].split("\t")[0] : ""
        return s === "none" ? "" : s || padrao
    }

    Titulo { text: "Visão" }
    Cartao {
        Linha {
            titulo: "Lupa"
            sub: "Aproxima a tela inteira em volta do ponteiro"
            espaco: 10
            Teclas { visible: lupa.ligada; atalho: "Meta++"; anchors.verticalCenter: parent.verticalCenter }
            Chave { id: lupa; anchors.verticalCenter: parent.verticalCenter; ligada: pag.lig("kwinrc", ["Plugins"], "zoomEnabled", true); onAlternada: (l) => Geral.efeitoKWin("zoom", l) }
        }
        Linha {
            titulo: "Inverter cores"
            espaco: 10
            Teclas { visible: inv.ligada; atalho: pag.atalho("Invert", "Meta+Ctrl+I"); anchors.verticalCenter: parent.verticalCenter }
            Chave {
                id: inv; anchors.verticalCenter: parent.verticalCenter
                ligada: pag.lig("kwinrc", ["Plugins"], "invertEnabled", false)
                // ligar já inverte a tela toda; o atalho vai e volta
                onAlternada: (l) => { Geral.efeitoKWin("invert", l); if (l) Geral.chamarDbus(false, "org.kde.kglobalaccel", "/component/kwin", "org.kde.kglobalaccel.Component", "invokeShortcut", ["Invert"]) }
            }
        }
        Linha {
            titulo: "Tamanho do ponteiro"
            Segmentos {
                readonly property var tamanhos: [24, 36, 48, 64]
                opcoes: ["Normal", "Grande", "Maior", "Enorme"]
                atual: pag.v >= 0 ? Math.max(0, tamanhos.indexOf(Number(Geral.ler("kcminputrc", ["Mouse"], "cursorSize", 24)))) : 0
                onEscolhido: (i) => { Geral.gravar("kcminputrc", ["Mouse"], "cursorSize", tamanhos[i]); Geral.sinalDbus("/KGlobalSettings", "org.kde.KGlobalSettings", "notifyChange") }
            }
        }
        Linha {
            titulo: "Achar o ponteiro"
            sub: "Sacuda o mouse e o ponteiro cresce"
            Chave { ligada: pag.lig("kwinrc", ["Plugins"], "shakecursorEnabled", true); onAlternada: (l) => Geral.efeitoKWin("shakecursor", l) }
        }
        Linha {
            titulo: "Reduzir movimento"
            sub: "Janelas e menus aparecem sem animação"
            ultima: true
            Chave {
                ligada: pag.v >= 0 && Number(Geral.ler("kdeglobals", ["KDE"], "AnimationDurationFactor", 1)) === 0
                onAlternada: (l) => { if (l) Geral.gravar("kdeglobals", ["KDE"], "AnimationDurationFactor", 0); else Geral.apagar("kdeglobals", ["KDE"], "AnimationDurationFactor") }
            }
        }
    }

    // ─── daltonismo: o KWin muda as cores da tela inteira
    Item { width: 1; height: 10 }
    Cartao {
        preenchimento: 16
        Text { text: "Ajuste para daltonismo"; font { family: Tema.fonte; pixelSize: 13 } color: Tema.tx; bottomPadding: 12 }
        Row {
            id: dalt
            width: parent.width; spacing: 10
            readonly property int modo: pag.lig("kwinrc", ["Plugins"], "colorblindnesscorrectionEnabled", false) ? Number(Geral.ler("kwinrc", ["Effect-colorblindnesscorrection"], "Mode", 0)) : -1
            function usar(m) {
                if (m < 0) { Geral.efeitoKWin("colorblindnesscorrection", false); return }
                Geral.gravar("kwinrc", ["Effect-colorblindnesscorrection"], "Mode", m)
                if (modo < 0 || !pag.lig("kwinrc", ["Plugins"], "colorblindnesscorrectionEnabled", false)) Geral.efeitoKWin("colorblindnesscorrection", true)
                Geral.chamarDbus(false, "org.kde.KWin", "/Effects", "org.kde.kwin.Effects", "reconfigureEffect", ["colorblindnesscorrection"])
            }
            Repeater {
                model: [{ n: "Desligado", m: -1, c: ["#E5484D", "#30A46C", "#3478F6", "#F2B705"] }, { n: "Vermelho fraco", m: 0, c: ["#D9772B", "#5C8FD6", "#3478F6", "#F2C94C"] },
                        { n: "Verde fraco", m: 1, c: ["#E0632F", "#4C9BE8", "#3D63DD", "#F0C23A"] }, { n: "Azul fraco", m: 2, c: ["#E5484D", "#12A594", "#8E4EC6", "#F7A8B8"] }]
                delegate: OpcaoDesenho {
                    required property var modelData
                    width: (dalt.width - 30) / 4; folga: 14; espaco: 10
                    nome: modelData.n; escolhida: dalt.modo === modelData.m
                    onClicado: dalt.usar(modelData.m)
                    Row { spacing: 4; Repeater { model: modelData.c; delegate: Rectangle { required property var modelData; width: 22; height: 34; radius: 6; color: modelData } } }
                }
            }
        }
    }

    Item { visible: dalt.modo >= 0; width: 1; height: 10 }
    Cartao {
        visible: dalt.modo >= 0
        Linha {
            titulo: "Intensidade do ajuste de cores"; ultima: true
            Deslizante {
                width: 220
                valor: pag.v >= 0 ? Number(Geral.ler("kwinrc", ["Effect-colorblindnesscorrection"], "Intensity", 1.0)) : 1
                onSolto: (x) => { Geral.gravar("kwinrc", ["Effect-colorblindnesscorrection"], "Intensity", Math.max(.1, Math.round(x * 100) / 100)); Geral.chamarDbus(false, "org.kde.KWin", "/Effects", "org.kde.kwin.Effects", "reconfigureEffect", ["colorblindnesscorrection"]) }
            }
        }
    }

    Titulo { text: "Teclado e mouse" }
    Cartao {
        Linha {
            titulo: "Teclas de aderência"
            sub: "Ctrl, Shift e Alt ficam apertadas sozinhas, para fazer atalhos uma tecla de cada vez"
            Chave { ligada: pag.lig("kaccessrc", ["Keyboard"], "StickyKeys", false); onAlternada: (l) => Geral.gravar("kaccessrc", ["Keyboard"], "StickyKeys", l) }
        }
        Linha {
            titulo: "Ignorar toques repetidos"
            sub: "A mesma tecla duas vezes seguidas, sem querer, conta uma vez só"
            Chave { ligada: pag.lig("kaccessrc", ["Keyboard"], "BounceKeys", false); onAlternada: (l) => Geral.gravar("kaccessrc", ["Keyboard"], "BounceKeys", l) }
        }
        Linha {
            titulo: "Teclas lentas"
            sub: "Só vale quando a tecla fica apertada um instante"
            espaco: 14
            Escolha {
                visible: lentas.ligada; anchors.verticalCenter: parent.verticalCenter
                readonly property var tempos: [300, 500, 800, 1200]
                opcoes: ["Bem curto", "Curto", "Médio", "Longo"]
                atual: pag.v >= 0 ? Math.max(0, tempos.indexOf(Number(Geral.ler("kaccessrc", ["Keyboard"], "SlowKeysDelay", 500)))) : 1
                onEscolhido: (i) => Geral.gravar("kaccessrc", ["Keyboard"], "SlowKeysDelay", tempos[i])
            }
            Chave { id: lentas; anchors.verticalCenter: parent.verticalCenter; ligada: pag.lig("kaccessrc", ["Keyboard"], "SlowKeys", false); onAlternada: (l) => Geral.gravar("kaccessrc", ["Keyboard"], "SlowKeys", l) }
        }
        Linha {
            titulo: "Mover o ponteiro com o teclado numérico"
            sub: num.ligada ? "2, 4, 6 e 8 movem, 5 clica, + clica duas vezes. O sinal de menos escolhe o botão direito e a barra, o esquerdo" : ""
            ultima: true
            Chave { id: num; ligada: pag.lig("kaccessrc", ["Mouse"], "MouseKeys", false); onAlternada: (l) => Geral.gravar("kaccessrc", ["Mouse"], "MouseKeys", l) }
        }
    }

    Titulo { text: "Audição e fala" }
    Cartao {
        Linha {
            titulo: "Piscar a tela nos alertas"
            ultima: !voz.visible
            Chave { ligada: pag.lig("kaccessrc", ["Bell"], "VisibleBell", false); onAlternada: (l) => { Geral.gravar("kaccessrc", ["Bell"], "VisibleBellInvert", true); Geral.gravar("kaccessrc", ["Bell"], "VisibleBell", l) } }
        }
        Linha {
            id: voz
            visible: Geral.existePrograma("orca")
            titulo: "Ler a tela em voz alta"
            sub: "Lê botões, menus e textos"
            ultima: true
            Chave {
                ligada: pag.lig("kaccessrc", ["ScreenReader"], "Enabled", false)
                onAlternada: (l) => { Geral.gravar("kaccessrc", ["ScreenReader"], "Enabled", l); if (l) Geral.abrirPrograma("orca", ["--replace"]); else Geral.agora("pkill", ["-x", "orca"]) }
            }
        }
    }
    Item { width: 1; height: 22 }
}
