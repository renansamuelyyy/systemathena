import QtQuick

// Um app quer usar a câmera, o microfone, a localização… (portal Access)
SobreTudo {
    id: j
    readonly property var p: Dialogo.pedido
    readonly property var q: Partilha.quem(p.app || "")
    readonly property var o: {
        const i = String(p.icone || ""), O = q.o, ele = q.ele
        if (/camera-(web|video)/.test(i)) return { selo: "seg-camera", cor: "#30B158", t: O + " quer usar a câmera", s: "Se permitir, a bolinha da câmera aparece na barra enquanto " + ele + " usa" }
        if (/microphone/.test(i)) return { selo: "mic", cor: "#FF9500", t: O + " quer usar o microfone", s: "Se permitir, a bolinha do microfone aparece na barra enquanto " + ele + " usa" }
        if (/location/.test(i)) return { selo: "seg-globo", cor: "#0A84FF", t: O + " quer saber onde você está", s: "Dá para mudar de ideia depois, em Privacidade e segurança" }
        if (/screenshoo/.test(i)) return { selo: "seg-camera", cor: "#5E5CE6", t: O + " quer fotografar a sua tela", s: "Se permitir, " + ele + " pode fazer isso quando quiser" }
        if (/wallpaper/.test(i)) return { selo: "seg-globo", cor: "#30B0C7", t: O + " quer trocar o papel de parede", s: "Se permitir, " + ele + " pode trocar quando quiser" }
        return { selo: "seg-escudo", cor: "#8E8E93", t: p.titulo || O + " pede a sua permissão", s: [p.texto, p.resto].filter((x) => x).join("\n") }
    }
    escuro: .2
    title: o.t
    alturaCartao: Math.max(272, m.altura + 48)
    onCancelar: Dialogo.responder({ ok: false })
    Permissao { id: m; anchors.fill: parent; pronta: j.pronta; icone: j.q.icone; selo: j.o.selo; cor: j.o.cor; titulo: j.o.t; texto: j.o.s; onNao: j.cancelar(); onSim: Dialogo.responder({ ok: true }) }
    Component.onCompleted: { mostrar(); m.focar() }
}
