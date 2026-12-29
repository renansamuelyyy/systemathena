import QtQuick

// Cópia de segurança (desenho 27): o disco, como copiar e as versões para voltar. Quem copia é o athena-copia (só o que mudou).
Item {
    id: pag
    readonly property var e: Copia.estado
    readonly property bool lado: width >= 700
    property bool todas: false
    property string aviso: ""
    property bool ruim: false
    width: parent ? parent.width : 0
    height: e.escolhido === undefined ? 200 : e.escolhido ? topo.height + 32 + (lado ? Math.max(esq.height, dir.height) : esq.height + 22 + dir.height) + 24 : comeco.height + 34
    Component.onCompleted: { Copia.ler(true); Copia.ler(false); Copia.lerDiscos() }
    Timer { interval: 4000; repeat: true; running: true; onTriggered: { Copia.lerDiscos(); if (pag.e.escolhido && !Copia.copiando) { const a = pag.e.ligado; Copia.ler(true); if (!a && pag.e.ligado) Copia.ler(false) } } }
    Timer { id: some; interval: 7000; onTriggered: pag.aviso = "" }
    function dizer(t, erro) { aviso = t; ruim = !!erro; some.restart() }

    readonly property var sem: ["domingo", "segunda", "terça", "quarta", "quinta", "sexta", "sábado"]
    readonly property var mes: ["janeiro", "fevereiro", "março", "abril", "maio", "junho", "julho", "agosto", "setembro", "outubro", "novembro", "dezembro"]
    function hora(d) { return Qt.formatTime(d, Formatos.hora || "HH:mm") }
    function dias(d) { const a = new Date(), x = new Date(a.getFullYear(), a.getMonth(), a.getDate()), y = new Date(d.getFullYear(), d.getMonth(), d.getDate()); return Math.round((x - y) / 86400000) }
    function quando(ms, curto) { const d = new Date(ms), n = dias(d); if (n === 0) return (curto ? "hoje às " : "Hoje, ") + hora(d); if (n === 1) return (curto ? "ontem às " : "Ontem, ") + hora(d); const t = (n < 7 ? sem[d.getDay()] + ", " : "") + d.getDate() + " de " + mes[d.getMonth()] + (d.getFullYear() !== new Date().getFullYear() ? " de " + d.getFullYear() : ""); return curto ? "em " + d.getDate() + " de " + mes[d.getMonth()] : t.charAt(0).toUpperCase() + t.slice(1) + (n < 7 ? "" : ", " + hora(d)) }
    function tam(b) { b = Number(b); if (!(b >= 0)) return "—"; if (b < 1000) return b === 1 ? "1 byte" : b + " bytes"; const u = [" KB", " MB", " GB", " TB"]; let i = 0; b /= 1000; while (b >= 999.5 && i < 3) { b /= 1000; ++i } let t = b.toFixed(i === 0 || b >= 99.95 ? 0 : 1); if (t.endsWith(".0")) t = t.slice(0, -2); return t.replace(".", ",") + u[i] }
    function n(q, um, varios) { return q === 1 ? "1 " + um : Number(q).toLocaleString(Qt.locale("pt_BR"), "f", 0) + " " + varios }
    readonly property var nomesDasPastas: ({ documentos: "Documentos", imagens: "Imagens", musicas: "Músicas", videos: "Vídeos", mesa: "Área de trabalho", downloads: "Downloads", athena: "Notas e Calendário" })
    function nomeDaPasta(p) { return nomesDasPastas[p] || String(p).split("/").pop() }
    function juntar(l) { return l.length < 2 || / e /.test(l[l.length - 1]) ? l.join(", ") : l.slice(0, -1).join(", ") + " e " + l[l.length - 1] }
    function usar(d) {
        const comecar = (trancar, senha) => Copia.fazer(["escolher", d.uuid, d.nome].concat(trancar ? ["--trancar"] : []), senha, (r) => {
            if (r.erro) { if (r.pedeSenha) Tema.abrirFolha("FolhaCopiaSenha.qml", { titulo: "Este disco já tem uma cópia", texto: r.erro + ".", botao: "Usar", pronto: (s) => comecar(true, s) }); else dizer(r.erro, true); return }
            Copia.ler(false); if (!r.jaTinha) copiar()
        })
        if (d.temCopia) comecar(false, ""); else Tema.abrirFolha("FolhaCopiaNova.qml", { disco: d, pronto: comecar })
    }
    function copiar() { Copia.copiar((r) => { if (r.erro) dizer(r.erro, true); else if (r.parou) dizer("Parou. O que já foi copiado fica, e a próxima continua daí"); else dizer(r.mudaram ? "Pronto. " + n(r.mudaram, "arquivo copiado", "arquivos copiados") + (r.pulados ? ". Alguns não deixaram ler e ficaram de fora" : "") : "Pronto. Nada tinha mudado") }) }
    function trancar(sim) {
        if (!e.ligado) { dizer("Ligue " + (e.nome || "o disco") + " para mudar isso", true); return }
        if (sim) Tema.abrirFolha("FolhaCopiaSenha.qml", { nova: true, titulo: "Trancar a cópia com senha", texto: "Quem achar o disco não abre a cópia. Guarde bem esta senha: sem ela, nem você.", botao: "Trancar", pronto: (s) => Copia.fazer(["trancar"], s, (r) => { if (r.erro) dizer(r.erro, true); Copia.ler(true) }) })
        else Tema.abrirFolha("FolhaConfirmar.qml", { titulo: "Tirar a senha da cópia?", texto: "Quem ligar este disco em outro computador vai poder ver os seus arquivos.", botao: "Tirar a senha", perigo: true, sim: () => Copia.fazer(["destrancar"], "", (r) => { if (r.erro) dizer(r.erro, true); Copia.ler(true) }) })
    }

    component Quadro: Rectangle { property string nome; property int lado: 52; width: lado; height: lado; radius: Math.round(lado * .23); Simbolo { anchors.centerIn: parent; nome: parent.nome; tamanho: Math.round(parent.lado * .54); cor: "#FFFFFF" } }

    // ─── ainda sem disco
    Column {
        id: comeco; y: 10
        visible: pag.e.escolhido === false
        width: parent.width
        Cartao {
            Item {
                width: parent.width; height: Math.max(92, tc.implicitHeight + 40)
                Quadro { x: 18; y: 20; nome: "seg-caixa"; color: "#5E5CE6" }
                Column { id: tc; x: 88; y: 22; width: parent.width - 108; spacing: 5
                    Text { width: parent.width; wrapMode: Text.Wrap; text: "Guarde uma cópia dos seus arquivos"; font { family: Tema.fonte; pixelSize: 15; weight: 650 } color: Tema.tx }
                    Texto { width: parent.width; wrapMode: Text.Wrap; tamanho: 13; cor: Tema.tx2; text: "Se o computador quebrar, sumir ou você apagar algo sem querer, dá para trazer de volta. Cada cópia guarda só o que mudou, e as versões antigas continuam lá." } }
            }
        }
        Titulo { text: "Onde guardar" }
        Cartao {
            Repeater {
                model: Copia.discos
                delegate: Linha {
                    required property var modelData
                    required property int index
                    icone: modelData.tipo === "Pendrive" ? "seg-usb" : "seg-disco"; corIcone: modelData.tipo === "Pendrive" ? "#FF9500" : modelData.solto ? "#30B0C7" : "#0A84FF"; tamIcone: 34
                    titulo: modelData.nome; sub: modelData.tipo + ", " + (modelData.livre >= 0 ? pag.tam(modelData.livre) + " livres de " : "") + pag.tam(modelData.total) + (modelData.temCopia ? ". Já tem uma cópia" : ""); ultima: index === Copia.discos.length - 1
                    Acao { texto: Copia.ocupada ? "Preparando…" : "Usar"; ativo: !Copia.ocupada; Accessible.name: "Usar " + modelData.nome; onClicado: pag.usar(modelData) }
                }
            }
            Linha { visible: Copia.discos.length === 0; titulo: "Ligue um HD ou um pendrive"; sub: "Ele aparece aqui sozinho. O que já está nele não é apagado"; ultima: true; icone: "seg-usb"; corIcone: "#8E8E93"; tamIcone: 34 }
        }
        Text { visible: pag.aviso !== ""; topPadding: 12; width: parent.width; wrapMode: Text.Wrap; text: pag.aviso; font { family: Tema.fonte; pixelSize: 13 } color: pag.ruim ? (Tema.escuro ? "#FF6B5E" : "#C4271B") : Tema.tx2 }
    }

    // ─── com o disco escolhido
    Column {
        id: topo; y: 10
        visible: pag.e.escolhido === true
        width: parent.width
        Cartao {
            Item {
                width: parent.width; height: Copia.copiando ? 108 : Math.max(88, tt.implicitHeight + 36)
                Behavior on height { NumberAnimation { duration: Tema.duracao; easing.type: Easing.OutCubic } }
                Quadro { x: 18; y: 18; nome: pag.e.tipo === "Pendrive" ? "seg-usb" : "seg-disco"; color: pag.e.tipo === "Pendrive" ? "#FF9500" : "#30B0C7"; opacity: pag.e.ligado ? 1 : .55 }
                Column { id: tt; x: 86; y: 25; width: agora.x - x - 16; spacing: 4
                    Text { width: parent.width; elide: Text.ElideRight; text: pag.e.nome || ""; font { family: Tema.fonte; pixelSize: 15; weight: 650 } color: Tema.tx }
                    Texto {
                        width: parent.width; wrapMode: Text.Wrap; tamanho: 13; cor: Tema.tx2
                        text: Copia.copiando ? Math.floor(Copia.pct * 100) + "%, " + Copia.fazendo : (pag.e.ligado ? "" : "Não está ligado. ") + (pag.e.ultima ? "Última cópia " + pag.quando(pag.e.ultima, true) + ". " + pag.tam(pag.e.ocupa) + " em " + pag.n(pag.e.versoes.length, "versão", "versões") + (pag.e.livre >= 0 ? ", " + pag.tam(pag.e.livre) + " livres" : "") : "Nenhuma cópia ainda" + (pag.e.livre >= 0 ? ". " + pag.tam(pag.e.livre) + " livres" : ""))
                    }
                }
                Acao { id: agora; anchors { right: parent.right; rightMargin: 18 } y: 27; altura: 34; secundario: Copia.copiando; texto: Copia.copiando ? "Parar" : "Copiar agora"; ativo: Copia.copiando || pag.e.ligado === true; onClicado: Copia.copiando ? Copia.parar() : pag.copiar() }
                Rectangle { visible: Copia.copiando; x: 86; y: 82; width: parent.width - 104; height: 6; radius: 3; color: Tema.seg; Rectangle { width: Math.max(6, parent.width * Copia.pct); height: 6; radius: 3; color: Tema.destaque; Behavior on width { NumberAnimation { duration: 250 } } } }
            }
        }
        Text { visible: text !== ""; topPadding: 10; leftPadding: 2; width: parent.width; wrapMode: Text.Wrap; text: pag.aviso || (pag.e.falha && !Copia.copiando ? "A última tentativa não deu certo: " + pag.e.falha : ""); font { family: Tema.fonte; pixelSize: 13 } color: pag.aviso && !pag.ruim ? Tema.tx2 : (Tema.escuro ? "#FF6B5E" : "#C4271B") }
    }
    Column {
        id: esq
        visible: topo.visible; y: topo.y + topo.height + 22; width: pag.lado ? (pag.width - 21) / 2 : pag.width
        Titulo { acima: 0; text: "Como copiar" }
        Cartao {
            Linha { titulo: "Copiar sozinho"; sub: "Quando o disco estiver ligado"
                Escolha { readonly property var v: ["hora", "dia", "semana", "nunca"]; opcoes: ["Toda hora", "Todo dia", "Toda semana", "Nunca"]; atual: v.indexOf(pag.e.quando); onEscolhido: (i) => Copia.definir("Quando", v[i]) } }
            Linha { titulo: "Pastas"; sub: pag.juntar((pag.e.pastas || []).map(pag.nomeDaPasta))
                Botao { texto: "Escolher"; onClicado: Tema.abrirFolha("FolhaCopiaPastas.qml", { pastas: pag.e.pastas, nomes: pag.nomesDasPastas, pronto: (l) => Copia.definir("Pastas", l) }) } }
            Linha { titulo: "Trancar com senha"; sub: "Quem achar o disco não abre a cópia"
                Chave { ligada: pag.e.trancada === true; enabled: !Copia.ocupada && !Copia.copiando; onAlternada: (l) => pag.trancar(l) } }
            Linha { titulo: "Guardar versões por"; ultima: true
                Escolha { readonly property var v: ["1m", "3m", "6m", "1y", "sempre"]; opcoes: ["1 mês", "3 meses", "6 meses", "1 ano", "Sempre"]; atual: v.indexOf(pag.e.guardar); onEscolhido: (i) => Copia.definir("Guardar", v[i]) } }
        }
        Row { topPadding: 14; leftPadding: 2; spacing: 20
            Botao { texto: "Usar outro disco…"; ativo: !Copia.copiando; onClicado: Tema.abrirFolha("FolhaConfirmar.qml", { titulo: "Usar outro disco?", texto: "A cópia que está em “" + pag.e.nome + "” continua lá, e dá para voltar a usar depois. Aqui a cópia para até você escolher o outro.", botao: "Escolher outro", sim: () => Copia.fazer(["esquecer"], "", () => { Copia.ler(true); Copia.lerDiscos() }) }) } }
    }
    Column {
        id: dir
        visible: topo.visible; x: pag.lado ? esq.width + 21 : 0; y: pag.lado ? esq.y : esq.y + esq.height + 22; width: esq.width
        property var vs: []                     // só troca quando muda de verdade: o estado é relido a cada 4 segundos, e a lista não pode ser refeita debaixo do clique
        readonly property string qual: JSON.stringify(pag.e.versoes || [])
        onQualChanged: vs = JSON.parse(qual)
        Titulo { acima: 0; text: "Voltar uma versão" }
        Cartao {
            Repeater {
                model: dir.vs.slice(0, pag.todas ? 400 : 3)
                delegate: Linha {
                    required property var modelData
                    required property int index
                    icone: "seg-caixa"; corIcone: "#5E5CE6"; tamIcone: 30; titulo: pag.quando(modelData.quando); ultima: index === Math.min(dir.vs.length, pag.todas ? 400 : 3) - 1
                    sub: modelData.primeira ? "Primeira cópia, " + pag.n(modelData.arquivos, "arquivo", "arquivos") : modelData.mudaram ? pag.n(modelData.mudaram, "arquivo mudou", "arquivos mudaram") : "Nada tinha mudado"
                    Botao { texto: "Ver arquivos"; ativo: pag.e.ligado === true; Accessible.name: "Ver os arquivos de " + parent.parent.titulo; onClicado: Tema.abrirFolha("FolhaCopiaVersao.qml", { id: modelData.id, quando: pag.quando(modelData.quando), tam: pag.tam, disse: pag.dizer }) }
                }
            }
            Linha { visible: dir.vs.length === 0; titulo: "Nenhuma versão ainda"; sub: "Depois da primeira cópia elas aparecem aqui"; ultima: true }
        }
        Botao { visible: dir.vs.length > 3; x: 2; texto: pag.todas ? "Mostrar só as últimas" : "Mostrar as mais antigas"; onClicado: pag.todas = !pag.todas }
    }
}
