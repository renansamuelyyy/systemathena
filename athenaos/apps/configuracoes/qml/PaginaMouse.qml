import QtQuick

// Mouse e touchpad: velocidade, rolagem natural, botão principal, tocar para clicar. Cada ajuste vai direto
// para os aparelhos (o KWin aplica na hora e guarda para os próximos logins).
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
        aparelhos = r
    }
    Component.onCompleted: lerAparelhos()
    readonly property var mouses: aparelhos.filter(a => !a.touchpad)
    readonly property var touchpads: aparelhos.filter(a => a.touchpad)

    // vale para todos os aparelhos do tipo (dois mouses ficam iguais)
    function definir(lista, p, valor) { for (const a of lista) Geral.gravarDbus(false, kwin, "/org/kde/KWin/InputDevice/" + a.sys, iface, p, valor) }
    function valor(lista, p, padrao) { return v >= 0 && lista.length ? prop(lista[0].sys, p) : padrao }

    component Grupo: Cartao {
        id: cj
        property var lista: []
        property bool touchpad: false
        Linha {
            titulo: "Velocidade do ponteiro"
            Texto { text: "Devagar"; tamanho: 11.5; cor: Tema.tx3; anchors.verticalCenter: parent.verticalCenter }
            Deslizante {
                width: 200
                valor: (Number(pag.valor(cj.lista, "pointerAcceleration", 0)) + 1) / 2
                onSolto: (x) => pag.definir(cj.lista, "pointerAcceleration", Math.round((x * 2 - 1) * 100) / 100)
            }
            Texto { text: "Rápido"; tamanho: 11.5; cor: Tema.tx3; anchors.verticalCenter: parent.verticalCenter }
        }
        Linha {
            visible: !cj.touchpad
            titulo: "Aceleração do ponteiro"
            sub: "Movimento rápido leva o ponteiro mais longe. Desligue para jogos e desenho"
            Chave {
                ligada: !pag.valor(cj.lista, "pointerAccelerationProfileFlat", false)
                onAlternada: (l) => { pag.definir(cj.lista, "pointerAccelerationProfileFlat", !l); pag.definir(cj.lista, "pointerAccelerationProfileAdaptive", l) }
            }
        }
        Linha {
            visible: cj.touchpad
            titulo: "Tocar para clicar"
            sub: "Um toque leve no touchpad vale como clique"
            Chave { ligada: !!pag.valor(cj.lista, "tapToClick", false); onAlternada: (l) => pag.definir(cj.lista, "tapToClick", l) }
        }
        Linha {
            visible: cj.touchpad
            titulo: "Desligar enquanto digita"
            Chave { ligada: !!pag.valor(cj.lista, "disableWhileTyping", true); onAlternada: (l) => pag.definir(cj.lista, "disableWhileTyping", l) }
        }
        Linha {
            titulo: "Rolagem natural"
            sub: "O conteúdo acompanha o dedo, como no celular"
            ultima: cj.touchpad
            Chave { ligada: !!pag.valor(cj.lista, "naturalScroll", false); onAlternada: (l) => pag.definir(cj.lista, "naturalScroll", l) }
        }
        Linha {
            visible: !cj.touchpad
            titulo: "Botão principal à direita"
            sub: "Para quem usa o mouse com a mão esquerda"
            ultima: true
            Chave { ligada: !!pag.valor(cj.lista, "leftHanded", false); onAlternada: (l) => pag.definir(cj.lista, "leftHanded", l) }
        }
    }

    Item { width: 1; height: 22 }
    Aviso {
        visible: pag.aparelhos.length === 0
        icone: "lat-mouse"; cor: "#8E8E93"
        titulo: "Nenhum mouse ou touchpad encontrado"
        texto: "Ligue o mouse ou o touchpad e abra esta página de novo."
    }
    Titulo { visible: pag.mouses.length > 0; text: "Mouse"; acima: 0 }
    Grupo { visible: pag.mouses.length > 0; lista: pag.mouses }
    Titulo { visible: pag.touchpads.length > 0; text: "Touchpad" }
    Grupo { visible: pag.touchpads.length > 0; lista: pag.touchpads; touchpad: true }

    Item { width: 1; height: 14 }
    Botao { texto: "Mais ajustes do mouse e do touchpad…"; onClicado: Ajustes.abrirKcm(pag.touchpads.length ? "kcm_touchpad" : "kcm_mouse") }
    Item { width: 1; height: 22 }
}
