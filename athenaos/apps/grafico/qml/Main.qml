import QtQuick
import Qt.labs.platform as Plataforma

Moldura {
    id: jan
    title: "Gráfico"

    // ── barra de cima
    Plataforma.MenuBar {
        Plataforma.Menu { title: "Ver"
            Plataforma.MenuItem { text: "Visão geral"; shortcut: "Ctrl+1"; checkable: true; checked: jan.pagina === "geral"; onTriggered: jan.pagina = "geral" }
            Plataforma.MenuItem { text: "Processador"; shortcut: "Ctrl+2"; checkable: true; checked: jan.pagina === "processador"; onTriggered: jan.pagina = "processador" }
            Plataforma.MenuItem { text: "Memória"; shortcut: "Ctrl+3"; checkable: true; checked: jan.pagina === "memoria"; onTriggered: jan.pagina = "memoria" }
            Plataforma.MenuItem { text: "Temperatura"; shortcut: "Ctrl+4"; checkable: true; checked: jan.pagina === "temperatura"; onTriggered: jan.pagina = "temperatura" }
            Plataforma.MenuItem { text: "Disco"; shortcut: "Ctrl+5"; checkable: true; checked: jan.pagina === "disco"; onTriggered: jan.pagina = "disco" }
            Plataforma.MenuItem { text: "Rede"; shortcut: "Ctrl+6"; checkable: true; checked: jan.pagina === "rede"; onTriggered: jan.pagina = "rede" }
            Plataforma.MenuItem { text: "Bateria"; shortcut: "Ctrl+7"; checkable: true; checked: jan.pagina === "bateria"; onTriggered: jan.pagina = "bateria" }
        }
        MenuJanela { janela: jan }
    }

    readonly property var paginas: [
        { id: "geral", nome: "Visão geral", s: "geral", cor: "#5E5CE6" },
        { id: "processador", nome: "Processador", s: "cpu", cor: "#0A84FF" },
        { id: "memoria", nome: "Memória", s: "mem", cor: "#30B0C7" },
        { id: "temperatura", nome: "Temperatura", s: "temp", cor: "#FF6B35" },
        { id: "disco", nome: "Disco", s: "disco", cor: "#8E8E93" },
        { id: "rede", nome: "Rede", s: "rede", cor: "#34C759" },
        { id: "bateria", nome: "Bateria", s: "bat", cor: "#30D158" }]
    property string pagina: paginas.some(p => p.id === paginaInicial) ? paginaInicial : "geral"
    readonly property var pag: paginas.find(p => p.id === pagina)
    readonly property var periodos: [300, 1800, 3600, 21600]

    readonly property var a: Estatisticas.agora
    readonly property var s: Estatisticas.series
    readonly property var info: Estatisticas.info
    readonly property var raiz: (info.discos || []).find(d => d.onde === "/") || (info.discos || [])[0] || null
    readonly property var casa: (info.discos || []).find(d => d.onde === "/home") || null
    readonly property bool temBateria: a.bateria >= 0

    function textoTemp(v) { return v >= 0 ? Math.round(v) + " °C" : "—" }

    function simples(t) { return t.toLowerCase().normalize("NFD").replace(/[\u0300-\u036f]/g, "") }
    readonly property var achadas: { const t = simples(busca.texto.trim()); return paginas.filter((p) => simples(p.nome).indexOf(t) >= 0) }

    lateral: [
        Busca {
            id: busca
            x: 12; y: 16; width: 238
            onTextoChanged: {
                if (texto.trim() && jan.achadas.length) jan.pagina = jan.achadas[0].id
            }
        },
        Column {
            x: 4; y: 54; width: parent.width - 8
            spacing: 1
            Repeater {
                model: jan.achadas
                delegate: ItemLateral {
                    required property var modelData
                    nome: modelData.nome
                    selecionado: jan.pagina === modelData.id
                    onClicado: jan.pagina = modelData.id
                    Quadradinho { simbolo: modelData.s; color: modelData.cor; lado: 20 }
                }
            }
            Texto { visible: !jan.achadas.length; x: 12; width: parent.width - 24; topPadding: 8; wrapMode: Text.Wrap; text: "Nada com “" + busca.texto.trim() + "”"; tamanho: 12.5; cor: Tema.tx62 }
        }
    ]

    cabecalho: [
        Row {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 12
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: jan.pag.nome
                font { family: Tema.fonte; pixelSize: 15; weight: 600 }
                color: Tema.tx
            }
            Texto { anchors.verticalCenter: parent.verticalCenter; text: "agora"; tamanho: 12.5; cor: Tema.tx2 }
        },
        Segmentos {
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            opcoes: ["5 min", "30 min", "1 h", "6 h"]
            atual: jan.periodos.indexOf(Estatisticas.periodo)
            onEscolhido: (i) => Estatisticas.periodo = jan.periodos[i]
        }
    ]

    Flickable {
        id: rolagem
        anchors.fill: parent
        contentHeight: carregador.height + 4 + 24
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        flickDeceleration: 4000
        maximumFlickVelocity: 4500
        Loader {
            id: carregador
            x: 40; y: 4
            width: rolagem.width - 80
            sourceComponent: ({ geral: geral, processador: processador, memoria: memoria, temperatura: temperatura,
                                disco: disco, rede: rede, bateria: bateria })[jan.pagina]
            onSourceComponentChanged: { rolagem.contentY = 0; entrada.restart() }
            NumberAnimation { id: entrada; target: carregador; property: "opacity"; from: 0; to: 1; duration: Tema.duracao; easing.type: Easing.OutCubic }
        }
    }

    // ─── Visão geral (o desenho)
    Component {
        id: geral
        Column {
            Grid {
                id: grade
                width: parent.width
                topPadding: 20
                columns: 2
                columnSpacing: 14
                rowSpacing: 14
                readonly property real col: (width - 14) / 2
                CartaoMetrica {
                    width: grade.col
                    nome: "Processador"
                    detalhe: (jan.info.nucleos || 0) + " núcleos" + (jan.a.frequencia > 0 ? " · " + Formato.decimal(jan.a.frequencia, 1) + " GHz" : "")
                    valor: Math.round(jan.a.cpu || 0) + "%"
                    cor: "#0A84FF"
                    valores: jan.s.cpu || []; inicio: jan.s.inicio; maximo: 100
                    onClicado: jan.pagina = "processador"
                }
                CartaoMetrica {
                    width: grade.col
                    nome: "Memória"
                    detalhe: "de " + Formato.memoria(jan.a.memTotal) + " · " + Math.round(100 * jan.a.memUsada / Math.max(1, jan.a.memTotal)) + "%"
                    valor: Formato.memoria(jan.a.memUsada)
                    cor: "#30B0C7"
                    valores: jan.s.mem || []; inicio: jan.s.inicio; maximo: jan.a.memTotal || 1
                    onClicado: jan.pagina = "memoria"
                }
                CartaoMetrica {
                    width: grade.col
                    nome: "Temperatura"
                    detalhe: "processador" + (jan.a.ventoinha > 0 ? " · ventoinha " + Formato.milhar(jan.a.ventoinha) + " rpm" : "")
                    valor: jan.textoTemp(jan.a.temp)
                    cor: "#FF6B35"
                    valores: jan.s.temp || []; inicio: jan.s.inicio; maximo: jan.s.maxTemp || 100
                    semDados: "sem sensor de temperatura"
                    onClicado: jan.pagina = "temperatura"
                }
                CartaoMetrica {
                    width: grade.col
                    nome: "Rede"
                    detalhe: "download " + Formato.taxa(jan.a.rx) + " · upload " + Formato.taxa(jan.a.tx)
                    valor: Formato.taxa(jan.a.rx)
                    cor: "#34C759"
                    valores: jan.s.rx || []; inicio: jan.s.inicio; maximo: jan.s.maxRede || 1
                    onClicado: jan.pagina = "rede"
                }
            }
            Item { width: 1; height: 14 }
            Cartao {
                Item {
                    width: parent.width
                    height: 14 + 16 + 8 + 56 + 5 + 14 + 14
                    Column {
                        id: colNucleos
                        x: 16; y: 14
                        spacing: 8
                        Text { text: "Núcleos do processador"; font { family: Tema.fonte; pixelSize: 13; weight: 600 } color: Tema.tx }
                        Nucleos { usos: jan.a.nucleos || []; larguraMax: (parent.parent.width - 32) / 2 - 28 }
                    }
                    Column {
                        anchors { left: colNucleos.right; leftMargin: 28; right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter }
                        spacing: 8
                        Item {
                            width: parent.width; height: 16
                            Text { text: "Disco"; font { family: Tema.fonte; pixelSize: 13; weight: 600 } color: Tema.tx }
                            Texto {
                                anchors.right: parent.right
                                text: jan.raiz ? Formato.bytes(jan.raiz.livre + (jan.casa ? jan.casa.livre : 0)) + " livres de " + Formato.bytes(jan.raiz.total + (jan.casa ? jan.casa.total : 0)) : ""
                                tamanho: 11.5; cor: Tema.tx2
                            }
                        }
                        BarraUso {
                            width: parent.width
                            readonly property real total: jan.raiz ? jan.raiz.total + (jan.casa ? jan.casa.total : 0) : 1
                            partes: jan.raiz ? [{ fracao: jan.raiz.usado / total, cor: "#8E8E93" }].concat(jan.casa ? [{ fracao: jan.casa.usado / total, cor: "#5E5CE6" }] : []) : []
                        }
                        Row {
                            spacing: 14
                            Texto { text: "Leitura " + Formato.taxa(jan.a.leitura); tamanho: 11.5; cor: Tema.tx2 }
                            Texto { text: "Escrita " + Formato.taxa(jan.a.escrita); tamanho: 11.5; cor: Tema.tx2 }
                        }
                    }
                }
            }
        }
    }

    // ─── páginas de cada medida: o gráfico grande e os detalhes
    Component {
        id: processador
        Column {
            Item { width: 1; height: 20 }
            CartaoMetrica {
                nome: "Uso do processador"; detalhe: "média de todos os núcleos"
                valor: Math.round(jan.a.cpu || 0) + "%"; cor: "#0A84FF"; alturaCurva: 170
                valores: jan.s.cpu || []; inicio: jan.s.inicio; maximo: 100
            }
            Titulo { text: "Núcleos" }
            Cartao {
                Item {
                    width: parent.width; height: 56 + 5 + 14 + 28
                    Nucleos { x: 16; y: 14; usos: jan.a.nucleos || []; larguraMax: parent.width - 32 }
                }
            }
            Titulo { text: "Informações" }
            Cartao {
                Linha { titulo: "Modelo"; valor: jan.info.modelo || "—" }
                Linha { titulo: "Núcleos"; valor: String(jan.info.nucleos || "—") }
                Linha { titulo: "Frequência agora"; valor: jan.a.frequencia > 0 ? Formato.decimal(jan.a.frequencia, 2) + " GHz" : "—" }
                Linha { titulo: "Ligado há"; valor: Formato.tempoLigado(jan.info.ligadoHa || 0); ultima: true }
            }
            ListaProcessos { por: "cpu" }
        }
    }
    Component {
        id: memoria
        Column {
            Item { width: 1; height: 20 }
            CartaoMetrica {
                nome: "Memória em uso"; detalhe: "de " + Formato.memoria(jan.a.memTotal)
                valor: Formato.memoria(jan.a.memUsada); cor: "#30B0C7"; alturaCurva: 170
                valores: jan.s.mem || []; inicio: jan.s.inicio; maximo: jan.a.memTotal || 1
            }
            Titulo { text: "Como a memória está sendo usada" }
            Cartao {
                Item {
                    width: parent.width; height: 52
                    BarraUso {
                        x: 16; y: 14; width: parent.width - 32; height: 12
                        partes: [{ fracao: (jan.a.memUsada || 0) / Math.max(1, jan.a.memTotal), cor: "#30B0C7" },
                                 { fracao: Math.min(jan.a.memCache || 0, (jan.a.memTotal || 0) - (jan.a.memUsada || 0)) / Math.max(1, jan.a.memTotal), cor: Qt.rgba(48/255, 176/255, 199/255, .35) }]
                    }
                }
                Linha { titulo: "Em uso pelos programas"; valor: Formato.memoria(jan.a.memUsada) }
                Linha { titulo: "Guardada para abrir rápido (cache)"; valor: Formato.memoria(jan.a.memCache) }
                Linha { titulo: "Livre"; valor: Formato.memoria(Math.max(0, (jan.a.memTotal || 0) - (jan.a.memUsada || 0))) }
                Linha { titulo: "Memória de troca (swap)"; valor: jan.a.swapTotal > 0 ? Formato.memoria(jan.a.swapUsada) + " de " + Formato.memoria(jan.a.swapTotal) : "desligada"; ultima: true }
            }
            ListaProcessos { por: "mem" }
        }
    }
    Component {
        id: temperatura
        Column {
            id: ct
            Item { width: 1; height: 20 }
            CartaoMetrica {
                nome: "Temperatura do processador"; detalhe: jan.a.ventoinha > 0 ? "ventoinha " + Formato.milhar(jan.a.ventoinha) + " rpm" : ""
                valor: jan.textoTemp(jan.a.temp); cor: "#FF6B35"; alturaCurva: 170
                valores: jan.s.temp || []; inicio: jan.s.inicio; maximo: jan.s.maxTemp || 100
                semDados: "este computador não mostra a temperatura do processador"
            }
            Titulo { text: "Sensores" }
            Cartao {
                Repeater {
                    model: jan.info.sensores || []
                    delegate: Linha {
                        required property var modelData
                        required property int index
                        titulo: modelData.nome
                        valor: jan.textoTemp(leitor.valor)
                        ultima: index === (jan.info.sensores || []).length - 1
                        LeitorSensor { id: leitor; arquivo: modelData.arquivo }
                    }
                }
                Linha { visible: (jan.info.sensores || []).length === 0; titulo: "Este computador não mostra sensores de temperatura"; ultima: true }
            }
        }
    }
    Component {
        id: disco
        Column {
            Item { width: 1; height: 20 }
            CartaoMetrica {
                nome: "Leitura e escrita"; detalhe: "leitura " + Formato.taxa(jan.a.leitura) + " · escrita " + Formato.taxa(jan.a.escrita)
                valor: Formato.taxa((jan.a.leitura || 0) + (jan.a.escrita || 0)); cor: "#0A84FF"; alturaCurva: 170
                valores: jan.s.leitura || []; segunda: jan.s.escrita || []; corSegunda: "#FF9F0A"
                inicio: jan.s.inicio; maximo: jan.s.maxDisco || 1
            }
            Row {
                topPadding: 8; leftPadding: 2; spacing: 14
                Row { spacing: 6; Rectangle { width: 8; height: 8; radius: 4; color: "#0A84FF"; anchors.verticalCenter: parent.verticalCenter } Texto { text: "Leitura"; tamanho: 11.5; cor: Tema.tx2 } }
                Row { spacing: 6; Rectangle { width: 8; height: 8; radius: 4; color: "#FF9F0A"; anchors.verticalCenter: parent.verticalCenter } Texto { text: "Escrita"; tamanho: 11.5; cor: Tema.tx2 } }
            }
            Titulo { text: "Espaço" }
            Repeater {
                model: jan.info.discos || []
                delegate: Column {
                    required property var modelData
                    width: parent.width
                    bottomPadding: 10
                    Cartao {
                        Item {
                            width: parent.width; height: 76
                            Text { x: 16; y: 14; text: modelData.nome; font { family: Tema.fonte; pixelSize: 13; weight: 600 } color: Tema.tx }
                            Texto { anchors { right: parent.right; rightMargin: 16 } y: 15; text: Formato.bytes(modelData.livre) + " livres de " + Formato.bytes(modelData.total); tamanho: 11.5; cor: Tema.tx2 }
                            BarraUso { x: 16; y: 40; width: parent.width - 32; partes: [{ fracao: modelData.usado / modelData.total, cor: "#0A84FF" }] }
                            Texto { x: 16; y: 56; text: modelData.onde + " · " + modelData.tipo; tamanho: 11.5; cor: Tema.tx3 }
                        }
                    }
                }
            }
        }
    }
    Component {
        id: rede
        Column {
            Item { width: 1; height: 20 }
            CartaoMetrica {
                nome: "Download e upload"; detalhe: "upload " + Formato.taxa(jan.a.tx)
                valor: Formato.taxa(jan.a.rx); cor: "#34C759"; alturaCurva: 170
                valores: jan.s.rx || []; segunda: jan.s.tx || []; corSegunda: "#0A84FF"
                inicio: jan.s.inicio; maximo: jan.s.maxRede || 1
            }
            Row {
                topPadding: 8; leftPadding: 2; spacing: 14
                Row { spacing: 6; Rectangle { width: 8; height: 8; radius: 4; color: "#34C759"; anchors.verticalCenter: parent.verticalCenter } Texto { text: "Download"; tamanho: 11.5; cor: Tema.tx2 } }
                Row { spacing: 6; Rectangle { width: 8; height: 8; radius: 4; color: "#0A84FF"; anchors.verticalCenter: parent.verticalCenter } Texto { text: "Upload"; tamanho: 11.5; cor: Tema.tx2 } }
            }
            Titulo { text: "Informações" }
            Cartao {
                id: cr
                readonly property var r: jan.info.rede || {}
                Linha { titulo: "Conexão"; valor: cr.r.interface ? (cr.r.semFio ? "Wi-Fi" : "Cabo") + " (" + cr.r.interface + ")" : "sem conexão" }
                Linha { titulo: "Recebido desde que ligou"; valor: Formato.bytes(cr.r.recebido || 0) }
                Linha { titulo: "Enviado desde que ligou"; valor: Formato.bytes(cr.r.enviado || 0); ultima: true }
            }
        }
    }
    Component {
        id: bateria
        Column {
            Item { width: 1; height: 20 }
            Item {
                visible: !jan.temBateria
                width: parent.width; height: 320
                Column {
                    anchors.centerIn: parent
                    spacing: 10
                    Quadradinho { anchors.horizontalCenter: parent.horizontalCenter; simbolo: "bat"; color: Tema.tx3; lado: 48; proporcao: .7 }
                    Text { anchors.horizontalCenter: parent.horizontalCenter; text: "Este computador não tem bateria"; font { family: Tema.fonte; pixelSize: 15; weight: 600 } color: Tema.tx }
                    Texto { anchors.horizontalCenter: parent.horizontalCenter; text: "Ele funciona ligado na tomada."; tamanho: 12.5; cor: Tema.tx2 }
                }
            }
            Column {
                visible: jan.temBateria
                width: parent.width
                CartaoMetrica {
                    nome: "Carga da bateria"
                    detalhe: ({ Charging: "carregando", Discharging: "usando a bateria", Full: "carregada", "Not charging": "na tomada, sem carregar" })[jan.a.estadoBateria] || ""
                    valor: Math.round(jan.a.bateria) + "%"; cor: "#30D158"; alturaCurva: 170
                    valores: jan.s.bateria || []; inicio: jan.s.inicio; maximo: 100
                }
                Titulo { text: "Informações" }
                Cartao {
                    id: cb
                    readonly property var b: jan.info.bateria || {}
                    Linha { titulo: "Saúde"; valor: cb.b.saude >= 0 ? Math.round(cb.b.saude) + "% da carga de quando era nova" : "—" }
                    Linha { titulo: "Ciclos de carga"; valor: cb.b.ciclos > 0 ? String(cb.b.ciclos) : "—" }
                    Linha { titulo: "Modelo"; valor: cb.b.modelo || "—"; ultima: true }
                }
            }
        }
    }
}
