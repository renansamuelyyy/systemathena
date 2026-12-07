import QtQuick

// Impressoras: as impressoras do sistema (CUPS), qual é a padrão, a fila de cada uma e adicionar nova.
Column {
    id: pag
    width: parent ? parent.width : 0
    property var info: null

    readonly property bool temCups: Geral.existePrograma("lpstat")
    property var lista: []
    property string padrao: ""
    function ler() {
        if (!temCups) return
        const d = Geral.agora("env", ["LC_ALL=C", "lpstat", "-d"])
        const m = d.match(/:\s*(\S+)\s*$/m)
        padrao = m ? m[1] : ""
        const r = []
        for (const linha of Geral.agora("env", ["LC_ALL=C", "lpstat", "-p"]).split("\n")) {
            // "printer NOME is idle.  enabled since …" (a saída do lpstat é sempre em inglês com LANG=C)
            const p = linha.match(/^printer\s+(\S+)\s+(?:is\s+)?(\w+)/)
            if (!p) continue
            const estado = p[2] === "idle" ? "Pronta" : p[2] === "printing" ? "Imprimindo" : p[2] === "disabled" ? "Pausada" : p[2]
            r.push({ nome: p[1], estado: estado })
        }
        lista = r
    }
    Timer { interval: 5000; repeat: true; triggeredOnStart: true; running: pag.visible && pag.temCups; onTriggered: pag.ler() }

    Item { width: 1; height: 22 }
    Aviso {
        visible: !pag.temCups
        icone: "lat-impressora"; cor: "#8E8E93"
        titulo: "Impressão não instalada"
        texto: "O serviço de impressão não está nesta versão do sistema."
    }
    Cartao {
        visible: pag.temCups
        Linha {
            visible: pag.lista.length === 0
            titulo: "Nenhuma impressora ainda"
            sub: "Impressoras USB costumam aparecer sozinhas ao ligar. As de rede, adicione abaixo"
            icone: "lat-impressora"; corIcone: "#8E8E93"
        }
        Repeater {
            model: pag.lista
            delegate: Linha {
                required property var modelData
                required property int index
                titulo: modelData.nome.replace(/_/g, " ")
                sub: modelData.estado + (modelData.nome === pag.padrao ? " · padrão" : "")
                icone: "lat-impressora"; corIcone: modelData.nome === pag.padrao ? "#0A84FF" : "#8E8E93"
                Botao {
                    visible: modelData.nome !== pag.padrao
                    texto: "Usar como padrão"
                    onClicado: { Geral.agora("lpoptions", ["-d", modelData.nome]); pag.ler() }
                }
                Botao {
                    visible: Geral.existePrograma("kde-print-queue")
                    texto: "Fila"
                    onClicado: Geral.abrirPrograma("kde-print-queue", [modelData.nome])
                }
            }
        }
        Linha {
            titulo: "Adicionar impressora…"
            icone: "mais"; corIcone: "#0A84FF"
            ultima: true
            clicavel: true
            onClicado: Geral.existePrograma("kde-add-printer") ? Geral.abrirPrograma("kde-add-printer", ["--add-printer"]) : Ajustes.abrirKcm("kcm_printer_manager")
            Simbolo { nome: "chevron"; tamanho: 13; cor: Tema.tx3; anchors.verticalCenter: parent.verticalCenter }
        }
    }
    Item { width: 1; height: 14 }
    Botao { visible: pag.temCups && Ajustes.kcmExiste("kcm_printer_manager"); texto: "Mais opções de impressão…"; onClicado: Ajustes.abrirKcm("kcm_printer_manager") }
    Item { width: 1; height: 22 }
}
