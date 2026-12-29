import QtQuick

// Que pastas vão na cópia
Folha {
    id: f
    largura: 460
    titulo: "O que copiar"
    texto: "O que entra na cópia de segurança a partir da próxima vez."
    property var marcadas: []
    property var outras: []
    readonly property var fixas: ["documentos", "imagens", "musicas", "videos", "mesa", "downloads", "athena"]
    onDadosChanged: { marcadas = (dados.pastas || []).slice(); outras = marcadas.filter((p) => fixas.indexOf(p) < 0) }
    onConfirmou: ir()
    function ir() { if (!marcadas.length) return; const p = dados.pronto, l = fixas.concat(outras).filter((x) => marcadas.indexOf(x) >= 0); fechar(); if (p) p(l) }
    function alternar(p) { marcadas = marcadas.indexOf(p) >= 0 ? marcadas.filter((x) => x !== p) : marcadas.concat([p]) }
    Cartao {
        Repeater {
            model: f.fixas.concat(f.outras)
            delegate: Linha {
                required property string modelData
                required property int index
                titulo: (f.dados.nomes || {})[modelData] || modelData.split("/").pop(); sub: modelData === "athena" ? "Também os lembretes, os álbuns do Fotos e os alarmes" : modelData.startsWith("/") ? modelData : ""; ultima: index === f.fixas.length + f.outras.length - 1
                Chave { ligada: f.marcadas.indexOf(modelData) >= 0; onAlternada: f.alternar(modelData) }
            }
        }
    }
    esquerda: Botao { texto: "Outra pasta…"; onClicado: AbrirSalvar.abrir({ titulo: "Que pasta copiar?", botao: "Copiar esta", pasta: true, em: "casa" }, (l) => { const c = decodeURIComponent(String(l[0]).replace(/^file:\/\//, "")); if (f.outras.indexOf(c) < 0) f.outras = f.outras.concat([c]); if (f.marcadas.indexOf(c) < 0) f.marcadas = f.marcadas.concat([c]) }) }
    botoes: [ Acao { altura: 34; texto: "Cancelar"; secundario: true; onClicado: f.fechar() }, Acao { altura: 34; texto: "Pronto"; ativo: f.marcadas.length > 0; onClicado: f.ir() } ]
}
