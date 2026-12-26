import QtQuick

// Mouse e touchpad (desenho "Bloco 4", prancha 11). Cada ajuste vai direto para os aparelhos: o KWin aplica na hora e guarda
// para os próximos logins. Só aparece o que o aparelho aceita.
Column {
    id: pag
    width: parent ? parent.width : 0
    property var info: null
    readonly property int v: Geral.versao

    readonly property string kwin: "org.kde.KWin"
    readonly property string iface: "org.kde.KWin.InputDevice"
    function prop(sys, p) { return Geral.lerDbus(false, kwin, "/org/kde/KWin/InputDevice/" + sys, iface, p) }

    // aparelhos: [{sys, nome, touchpad}]
    property var aparelhos: []
    function lerAparelhos() {
        const nomes = Geral.lerDbus(false, kwin, "/org/kde/KWin/InputDevice", "org.kde.KWin.InputDeviceManager", "devicesSysNames") || []
        const r = []
        for (const s of nomes) {
            if (!prop(s, "pointer")) continue
            const nome = String(prop(s, "name") || "")
            if (/keyboard|teclado|power button|video bus/i.test(nome)) continue
            r.push({ sys: s, nome: nome, touchpad: !!prop(s, "touchpad") })
        }
        if (JSON.stringify(r) !== JSON.stringify(aparelhos)) aparelhos = r
    }
    // ligar um mouse com a página aberta: ele aparece sozinho
    Timer { interval: 2500; repeat: true; triggeredOnStart: true; running: pag.visible; onTriggered: pag.lerAparelhos() }
    readonly property var mouses: aparelhos.filter(a => !a.touchpad)
    readonly property var pads: aparelhos.filter(a => a.touchpad)

    // vale para todos os aparelhos do tipo (dois mouses ficam iguais)
    function definir(lista, p, valor) { for (const a of lista) Geral.gravarDbus(false, kwin, "/org/kde/KWin/InputDevice/" + a.sys, iface, p, valor) }
    function valor(lista, p, padrao) { if (v < 0 || !lista.length) return padrao; const r = prop(lista[0].sys, p); return r === undefined || r === null ? padrao : r }
    function aceita(lista, p) { return lista.some((a) => !!prop(a.sys, p)) }

    component Velocidade: Row {
        id: ve
        property real valor: .5
        signal solto(real x)
        spacing: 6
        anchors.verticalCenter: parent ? parent.verticalCenter : undefined
        Texto { text: "devagar"; tamanho: 12; cor: Tema.tx2; anchors.verticalCenter: parent.verticalCenter }
        Deslizante { width: 200; valor: ve.valor; onSolto: (x) => ve.solto(x) }
        Texto { text: "rápido"; tamanho: 12; cor: Tema.tx2; anchors.verticalCenter: parent.verticalCenter }
    }
    component LinhaChave: Linha {
        id: lc
        property var lista: []
        property string qual
        property bool padrao: false
        Chave { ligada: !!pag.valor(lc.lista, lc.qual, lc.padrao); onAlternada: (l) => pag.definir(lc.lista, lc.qual, l) }
    }

    Item { visible: pag.aparelhos.length === 0; width: 1; height: 22 }
    Aviso {
        visible: pag.aparelhos.length === 0
        icone: "lat-mouse"; cor: "#8E8E93"
        titulo: "Nenhum mouse ou touchpad encontrado"
        texto: "Ligue o mouse ou o touchpad. Ele aparece aqui sozinho"
    }

    // ─── touchpad
    Column {
        id: tp
        visible: pag.pads.length > 0
        width: parent.width
        readonly property bool ligado: !!pag.valor(pag.pads, "enabled", true)
        Titulo { text: "Touchpad" }
        Cartao {
            LinhaChave { titulo: "Usar o touchpad"; lista: pag.pads; qual: "enabled"; padrao: true; visible: pag.v >= 0 && pag.aceita(pag.pads, "supportsDisableEvents"); ultima: !tp.ligado }
            LinhaChave { titulo: "Desligar quando tiver um mouse"; lista: pag.pads; qual: "disableEventsOnExternalMouse"; visible: tp.ligado && pag.aceita(pag.pads, "supportsDisableEventsOnExternalMouse") }
            Linha { visible: tp.ligado; titulo: "Velocidade"; Velocidade { valor: (Number(pag.valor(pag.pads, "pointerAcceleration", 0)) + 1) / 2; onSolto: (x) => pag.definir(pag.pads, "pointerAcceleration", Math.round((x * 2 - 1) * 100) / 100) } }
            LinhaChave { visible: tp.ligado; titulo: "Tocar para clicar"; sub: "Um toque leve vale como clique"; lista: pag.pads; qual: "tapToClick" }
            LinhaChave { visible: tp.ligado && !!pag.valor(pag.pads, "tapToClick", false); titulo: "Tocar duas vezes e arrastar"; lista: pag.pads; qual: "tapAndDrag"; padrao: true }
            LinhaChave { visible: tp.ligado; titulo: "Desligar enquanto digita"; lista: pag.pads; qual: "disableWhileTyping"; padrao: true }
            LinhaChave { visible: tp.ligado; titulo: "Rolagem natural"; sub: "O conteúdo acompanha o dedo, como no celular"; lista: pag.pads; qual: "naturalScroll"; ultima: true }
        }
        Item { visible: direito.visible; width: 1; height: 10 }
        Cartao {
            id: direito
            // só pergunta quando o touchpad aceita os dois jeitos
            visible: tp.ligado && pag.aceita(pag.pads, "supportsClickMethodClickfinger") && pag.aceita(pag.pads, "supportsClickMethodAreas")
            preenchimento: 16
            Text { text: "Botão direito"; font { family: Tema.fonte; pixelSize: 13 } color: Tema.tx; bottomPadding: 12 }
            Row {
                id: escolha
                width: parent.width; spacing: 12
                readonly property bool dedos: !!pag.valor(pag.pads, "clickMethodClickfinger", false)
                component Pad: Rectangle { width: 212; height: 126; radius: 12; color: Tema.escuro ? "#2F323C" : "#FFFFFF"; border { width: 1; color: Tema.escuro ? Qt.rgba(1, 1, 1, .18) : Qt.rgba(0, 0, 0, .16) } }
                OpcaoDesenho {
                    width: (parent.width - 12) / 2; nome: "Clicar com dois dedos"; escolhida: escolha.dedos
                    onClicado: pag.definir(pag.pads, "clickMethodClickfinger", true)
                    Pad { Rectangle { x: 83; y: 53; width: 18; height: 18; radius: 9; color: Tema.destaque } Rectangle { x: 109; y: 47; width: 18; height: 18; radius: 9; color: Tema.destaque } }
                }
                OpcaoDesenho {
                    width: (parent.width - 12) / 2; nome: "Clicar no canto de baixo"; escolhida: !escolha.dedos
                    onClicado: pag.definir(pag.pads, "clickMethodAreas", true)
                    Pad { Rectangle { x: 160; y: 92; width: 51; height: 33; color: Tema.destaque; bottomRightRadius: 11 } }
                }
            }
        }
    }

    // ─── mouse
    Column {
        visible: pag.mouses.length > 0
        width: parent.width
        Titulo { text: "Mouse" }
        Cartao {
            Linha { titulo: "Velocidade"; Velocidade { valor: (Number(pag.valor(pag.mouses, "pointerAcceleration", 0)) + 1) / 2; onSolto: (x) => pag.definir(pag.mouses, "pointerAcceleration", Math.round((x * 2 - 1) * 100) / 100) } }
            // no meio é a rolagem normal; as pontas são 4 vezes mais devagar e 4 vezes mais rápido
            Linha { titulo: "Rolagem"; Velocidade { valor: Math.max(0, Math.min(1, .5 + Math.log(Math.max(.05, Number(pag.valor(pag.mouses, "scrollFactor", 1)))) / Math.log(16))); onSolto: (x) => pag.definir(pag.mouses, "scrollFactor", Math.round(Math.pow(16, x - .5) * 100) / 100) } }
            Linha {
                titulo: "Aceleração"; sub: "Movimento rápido leva o ponteiro mais longe. Desligue para jogos e desenho"
                Chave { ligada: !pag.valor(pag.mouses, "pointerAccelerationProfileFlat", false); onAlternada: (l) => pag.definir(pag.mouses, l ? "pointerAccelerationProfileAdaptive" : "pointerAccelerationProfileFlat", true) }
            }
            LinhaChave { titulo: "Rolagem natural"; sub: "Girar a roda para cima leva a página para cima"; lista: pag.mouses; qual: "naturalScroll" }
            Linha {
                titulo: "Botão principal"; ultima: true
                Segmentos { opcoes: ["Esquerdo", "Direito"]; atual: pag.valor(pag.mouses, "leftHanded", false) ? 1 : 0; onEscolhido: (i) => pag.definir(pag.mouses, "leftHanded", i === 1) }
            }
        }
    }
    Item { width: 1; height: 22 }
}
