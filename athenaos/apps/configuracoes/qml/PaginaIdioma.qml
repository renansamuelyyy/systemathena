import QtQuick

// Idioma, formatos e fuso (desenho "Bloco 4", prancha 9)
Column {
    id: pag
    width: parent ? parent.width : 0
    property var info: null
    readonly property int v: Geral.versao
    readonly property var idiomas: Formatos.idiomas
    readonly property bool vq: v >= 0 && !!Geral.ler("athenarc", ["Formatos"], "Relogio24", true)
    readonly property string td: "org.freedesktop.timedate1"
    readonly property string fuso: v >= 0 ? String(Geral.lerDbus(true, td, "/org/freedesktop/timedate1", td, "Timezone") || "") : ""
    property int tique: 0
    Timer { interval: 5000; repeat: true; running: pag.visible; onTriggered: ++pag.tique }

    // ─── idioma
    Titulo { text: "Idioma" }
    Cartao {
        Repeater {
            model: pag.idiomas.length === 1 && pag.idiomas[0] === "pt_BR" ? ["pt_BR", "en_US"] : pag.idiomas
            delegate: Linha {
                id: li
                required property string modelData
                required property int index
                titulo: Formatos.nomeIdioma(modelData)
                sub: modelData === "pt_BR" ? "Menus, avisos e apps da Athena" : "Muda os apps de fora. Os da Athena são em português"
                espaco: 12
                Text { visible: li.index === 0; anchors.verticalCenter: parent.verticalCenter; text: "em uso"; font { family: Tema.fonte; pixelSize: 13 } color: Tema.tx2 }
                Botao { visible: li.index > 0 && li.modelData !== "pt_BR" && pag.idiomas.indexOf(li.modelData) >= 0; anchors.verticalCenter: parent.verticalCenter; texto: "Tirar"; onClicado: Formatos.definirIdiomas(pag.idiomas.filter((x) => x !== li.modelData)) }
                Acao { visible: li.index > 0; anchors.verticalCenter: parent.verticalCenter; texto: "Usar este"; secundario: true; onClicado: Formatos.definirIdiomas([li.modelData].concat(pag.idiomas.filter((x) => x !== li.modelData))) }
            }
        }
        Linha {
            id: mais
            titulo: "Adicionar idioma…"
            ultima: true; clicavel: true
            onClicado: { const l = Formatos.todosIdiomas().filter((x) => pag.idiomas.indexOf(x.codigo) < 0); Tema.pedirMenu(mais, l.map((x) => x.nome), -1, (i) => Formatos.definirIdiomas(pag.idiomas.concat([l[i].codigo]))) }
            Simbolo { nome: "chevron"; tamanho: 13; cor: Tema.tx3; anchors.verticalCenter: parent.verticalCenter }
        }
    }

    // ─── formatos
    Cabeca {
        texto: "Formatos"
        Escolha { readonly property var l: Formatos.todasRegioes(); opcoes: l.map((x) => x.nome); atual: l.findIndex((x) => x.codigo === Formatos.regiao); onEscolhido: (i) => Formatos.definirRegiao(l[i].codigo) }
    }
    Cartao {
        Row {
            id: ex
            readonly property var e: { pag.tique; return Formatos.exemplos(Formatos.regiao, pag.vq) }
            width: parent.width
            Repeater {
                model: [["Data", ex.e.data], ["Hora", ex.e.hora], ["Dinheiro", ex.e.dinheiro], ["Medidas", ex.e.medidas]]
                delegate: Item {
                    required property var modelData
                    width: ex.width / 4; height: 66
                    Texto { x: 16; y: 14; width: parent.width - 24; text: modelData[0]; tamanho: 12; cor: Tema.tx2 }
                    Text { x: 16; y: 33; width: parent.width - 24; text: modelData[1]; elide: Text.ElideRight; font { family: Tema.fonte; pointSize: 10.5; weight: 600 } color: Tema.tx }
                }
            }
        }
    }
    Texto { visible: Formatos.regiao !== "pt_BR"; width: parent.width; leftPadding: 2; topPadding: 8; wrapMode: Text.Wrap; tamanho: 12; cor: Tema.tx2; text: "Vale para os apps de fora. Os da Athena continuam no formato do Brasil" }
    Item { width: 1; height: 10 }
    // mudou o idioma ou o formato: só vale depois de entrar de novo
    Cartao {
        visible: Formatos.faltaEntrar
        Linha { titulo: "Falta entrar de novo"; sub: "O idioma e o formato novos valem na próxima vez que você entrar"; ultima: true
                Acao { texto: "Sair agora…"; onClicado: Geral.chamarDbus(false, "org.kde.LogoutPrompt", "/LogoutPrompt", "org.kde.LogoutPrompt", "promptLogout", []) } }
    }
    Item { visible: Formatos.faltaEntrar; width: 1; height: 10 }
    Cartao {
        Linha {
            titulo: "A semana começa em"
            Segmentos { opcoes: ["Domingo", "Segunda"]; atual: pag.v >= 0 && Geral.ler("athenarc", ["Formatos"], "SemanaSegunda", false) ? 1 : 0; onEscolhido: (i) => Geral.gravar("athenarc", ["Formatos"], "SemanaSegunda", i === 1) }
        }
        Linha { titulo: "Relógio de 24 horas"; ultima: true; Chave { ligada: pag.vq; onAlternada: (l) => Geral.gravar("athenarc", ["Formatos"], "Relogio24", l) } }
    }

    // ─── fuso
    Titulo { text: "Fuso horário" }
    CampoBusca { id: busca; width: parent.width; dica: "Buscar uma cidade" }
    Item { width: 1; height: 10 }
    Cartao {
        Linha { visible: rep.count === 0; titulo: "Nenhuma cidade com esse nome"; sub: "Procure por uma cidade grande perto dela"; ultima: true }
        Repeater {
            id: rep
            model: Formatos.cidades(busca.text, pag.fuso)
            delegate: Linha {
                id: cid
                required property var modelData
                required property int index
                readonly property bool esta: modelData.zona === pag.fuso
                titulo: modelData.cidade; sub: modelData.lugar
                realcada: esta && index === 0 || esta && busca.text !== ""
                ultima: index === rep.count - 1
                clicavel: true; espaco: 10
                onClicado: if (!esta) { Geral.chamarDbus(true, pag.td, "/org/freedesktop/timedate1", pag.td, "SetTimezone", [modelData.zona, true], 60000); busca.text = "" }
                Text { anchors.verticalCenter: parent.verticalCenter; text: { pag.tique; return Formatos.horaEm(cid.modelData.zona, pag.vq) } font { family: Tema.fonte; pixelSize: 13; weight: cid.esta ? 600 : 400; features: { "tnum": 1 } } color: Tema.tx }
                Item { width: 18; height: 18; anchors.verticalCenter: parent.verticalCenter; Simbolo { visible: cid.esta; anchors.centerIn: parent; nome: "check"; tamanho: 16; cor: Tema.destaque } }
            }
        }
    }
    Item { width: 1; height: 22 }
}
