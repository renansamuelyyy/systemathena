import QtQuick
import QtQuick.Effects

// Sistema: sobre este computador, data e hora (automática e fuso), idioma e atualizações.
Column {
    id: pag
    width: parent ? parent.width : 0
    property var info: null
    readonly property int v: Geral.versao
    readonly property var sobre: Geral.sobre()

    readonly property string td: "org.freedesktop.timedate1"
    readonly property bool ntp: v >= 0 && !!Geral.lerDbus(true, td, "/org/freedesktop/timedate1", td, "NTP")
    readonly property string fuso: v >= 0 ? String(Geral.lerDbus(true, td, "/org/freedesktop/timedate1", td, "Timezone") || "") : ""
    property date agora: new Date()
    Timer { interval: 1000; repeat: true; running: pag.visible; onTriggered: pag.agora = new Date() }

    Item { width: 1; height: 22 }
    // ── a conta da pessoa: foto (a escolhida, ou a padrão anônima), nome e os botões (desenho Foto da conta)
    Cartao {
        preenchimento: 20
        Item {
            width: parent.width; height: 64
            Item {
                id: fotoCaixa
                width: 64; height: 64
                readonly property bool temFoto: Ajustes.fotoConta.toString() !== ""
                Item {
                    anchors.fill: parent
                    visible: !fotoCaixa.temFoto
                    layer.enabled: true
                    layer.effect: MultiEffect { maskEnabled: true; maskSource: mascaraFoto; maskThresholdMin: .5; maskSpreadAtMin: 1 }
                    Rectangle { anchors.fill: parent; color: "#F2F2F2" }
                    Rectangle { x: 21; y: 11; width: 22; height: 22; radius: 11; color: "#9E9E9E" }
                    Rectangle { x: 5; y: 38; width: 54; height: 54; radius: 27; color: "#9E9E9E" }
                }
                Image {
                    anchors.fill: parent
                    visible: fotoCaixa.temFoto
                    source: Ajustes.fotoConta
                    sourceSize: Qt.size(128, 128)
                    fillMode: Image.PreserveAspectCrop
                    cache: false
                    layer.enabled: true
                    layer.effect: MultiEffect { maskEnabled: true; maskSource: mascaraFoto; maskThresholdMin: .5; maskSpreadAtMin: 1 }
                }
                Rectangle { id: mascaraFoto; anchors.fill: parent; radius: 32; visible: false; layer.enabled: true }
                Rectangle { anchors.fill: parent; radius: 32; color: "transparent"; border { width: 1; color: Qt.rgba(0, 0, 0, .06) } }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: escolherFoto.open() }
            }
            Column {
                anchors { left: fotoCaixa.right; leftMargin: 16; right: botoesFoto.left; rightMargin: 16; verticalCenter: parent.verticalCenter }
                spacing: 3
                Text { text: Ajustes.nomeConta; font { family: Tema.fonte; pixelSize: 17; weight: 700 } color: Tema.tx; elide: Text.ElideRight; width: parent.width }
                Texto { text: "Conta local · a foto aparece na tela de descanso"; tamanho: 12.5; cor: Tema.tx2; width: parent.width; elide: Text.ElideRight }
            }
            Row {
                id: botoesFoto
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                spacing: 8
                Acao { visible: fotoCaixa.temFoto; texto: "Usar a padrão"; secundario: true; onClicado: Ajustes.usarFotoPadrao() }
                Acao { texto: "Escolher foto…"; onClicado: escolherFoto.open() }
            }
        }
    }
    QtObject { id: escolherFoto; function open() { AbrirSalvar.abrir({ titulo: "Escolha uma foto para a sua conta", em: "fotos", filtros: [["Fotos", ["*.jpg", "*.jpeg", "*.png", "*.webp"]]] }, (l) => { Tema.fotoParaAjustar = l[0] }) } }
    Item { width: 1; height: 14 }
    Cartao {
        preenchimento: 20
        Row {
            spacing: 16
            Simbolo { nome: "marca"; tamanho: 56; cor: Tema.tx; anchors.verticalCenter: parent.verticalCenter }
            Column {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 3
                Text { text: "Athena OS"; font { family: Tema.fonte; pixelSize: 22; weight: 700 } color: Tema.tx }
                Texto { text: String(pag.sobre.sistema || "").replace(/^Athena OS\s*/, "Versão "); tamanho: 12.5; cor: Tema.tx2 }
            }
        }
    }

    Titulo { text: "Este computador" }
    Cartao {
        Repeater {
            id: fatos
            model: [["Nome", pag.sobre.nome], ["Processador", pag.sobre.processador], ["Memória", pag.sobre.memoria]]
                .concat((pag.sobre.placas || ["—"]).map((p, i, l) => ["Placa de vídeo" + (l.length > 1 ? " " + (i + 1) : ""), p]))
                .concat([["Disco", pag.sobre.disco], ["Núcleo (kernel)", pag.sobre.kernel]])
            delegate: Linha {
                required property var modelData
                required property int index
                titulo: modelData[0]
                altura: 40
                ultima: index === fatos.count - 1
                Texto { text: modelData[1] || "—"; tamanho: 12.5; cor: Tema.tx2 }
            }
        }
    }

    Titulo { text: "Data e hora" }
    Cartao {
        Linha {
            titulo: pag.agora.toLocaleString(Qt.locale("pt_BR"), "dddd, d 'de' MMMM 'de' yyyy, ") + pag.agora.toLocaleString(Qt.locale("pt_BR"), Geral.versao >= 0 && Geral.ler("athenarc", ["Formatos"], "Relogio24", true) ? "HH:mm" : "h:mm AP")
            altura: 40
        }
        Linha {
            titulo: "Acertar sozinho pela internet"
            Chave {
                ligada: pag.ntp
                onAlternada: (l) => Geral.chamarDbus(true, pag.td, "/org/freedesktop/timedate1", pag.td, "SetNTP", [l, true], 60000)
            }
        }
        Linha {
            id: mao
            visible: !pag.ntp; height: visible ? altura : 0
            titulo: "Acertar à mão"
            property string erro: ""
            sub: erro || "Dia, mês e ano, e a hora em 24 horas"
            corSub: erro ? "#E5372B" : Tema.tx2
            function ler() { const d = dia.text.match(/^\s*(\d{1,2})\D(\d{1,2})\D(\d{4})\s*$/), h = hor.text.match(/^\s*(\d{1,2})\D?(\d{2})\s*$/); return d && h && +h[1] < 24 && +h[2] < 60 ? [+d[3], +d[2], +d[1], +h[1], +h[2]] : null }
            function acertar() { const l = ler(); erro = l ? Geral.acertarRelogio(...l) : "Escreva como 28/12/2026 e 20:15"; if (!erro) pag.agora = new Date() }
            onVisibleChanged: if (visible) { const a = new Date(); dia.text = Qt.formatDate(a, "dd/MM/yyyy"); hor.text = Qt.formatTime(a, "HH:mm"); erro = "" }
            CampoTexto { id: dia; width: 104; nome: "Data"; text: Qt.formatDate(new Date(), "dd/MM/yyyy"); entrada.onAccepted: mao.acertar() }
            CampoTexto { id: hor; width: 62; nome: "Hora"; text: Qt.formatTime(new Date(), "HH:mm"); entrada.onAccepted: mao.acertar() }
            Acao { texto: "Acertar"; onClicado: mao.acertar() }
        }
        Linha {
            titulo: "Fuso horário"
            sub: { const c = Formatos.cidades("", pag.fuso)[0]; return c ? c.cidade + ", " + c.lugar : "" }
            ultima: true
            clicavel: true; onClicado: Tema.irPara("idioma")
            Simbolo { nome: "chevron"; tamanho: 13; cor: Tema.tx3; anchors.verticalCenter: parent.verticalCenter }
        }
    }

    Titulo { text: "Mais" }
    Cartao {
        Linha {
            titulo: "Idioma, formatos e fuso"
            sub: "Português do Brasil, data, dinheiro, medidas e a hora de cada lugar"
            clicavel: true; onClicado: Tema.irPara("idioma")
            Simbolo { nome: "chevron"; tamanho: 13; cor: Tema.tx3; anchors.verticalCenter: parent.verticalCenter }
        }
        Linha {
            visible: Geral.existePrograma("athena-loja")
            titulo: "Procurar atualizações…"
            ultima: true
            clicavel: true; onClicado: Geral.abrirPrograma("athena-loja", ["--atualizacoes"])
            Simbolo { nome: "chevron"; tamanho: 13; cor: Tema.tx3; anchors.verticalCenter: parent.verticalCenter }
        }
    }
    Item { width: 1; height: 22 }
}
