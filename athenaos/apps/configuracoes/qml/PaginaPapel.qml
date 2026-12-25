import QtQuick
import QtQuick.Effects

// Papel de parede — medidas do desenho (Config, página Papel de parede)
Column {
    id: pag
    width: parent ? parent.width : 0

    readonly property var atual: {
        for (const p of Ajustes.papeis) if (p.caminho === Ajustes.papel) return p
        return Ajustes.papeis.length ? Ajustes.papeis[0] : null
    }
    readonly property var daAthena: Ajustes.papeis.filter(p => p.daAthena && !p.animado)
    readonly property var animados: Ajustes.papeis.filter(p => p.daAthena && p.animado)
    readonly property var proprios: Ajustes.papeis.filter(p => !p.daAthena && !p.animado)
    readonly property var videosProprios: Ajustes.papeis.filter(p => !p.daAthena && p.animado)

    Item { width: 1; height: 14 }
    // prévia (320 × 200) + nome e ajustes
    Row {
        width: parent.width
        spacing: 22
        height: 200
        Item {
            width: 320; height: 200
            // sombra 0 10px 28px rgba(0,0,0,.28)
            Rectangle {
                id: baseSombra
                anchors.fill: parent; radius: 14; color: "black"
                layer.enabled: true
                layer.effect: MultiEffect { shadowEnabled: true; shadowColor: Qt.rgba(0, 0, 0, .28); shadowVerticalOffset: 10; shadowBlur: 1; blurMax: 28; autoPaddingEnabled: true }
            }
            Item {
                id: tela
                anchors.fill: parent
                visible: false
                layer.enabled: true
                Image {
                    anchors.fill: parent
                    source: pag.atual ? (Tema.escuro ? pag.atual.grandeEscura : pag.atual.grande) : ""
                    sourceSize.width: 640
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                }
                Rectangle { width: parent.width; height: 9; color: Qt.rgba(1, 1, 1, .22) }                   // barra
                Rectangle {                                                                                   // doca
                    width: 150; height: 18; radius: 6
                    anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 7 }
                    color: Qt.rgba(1, 1, 1, .35)
                    border { width: 1; color: Qt.rgba(1, 1, 1, .3) }
                }
                Rectangle { id: janelinha; x: 70; y: 34; width: 150; height: 96; radius: 7; color: Tema.conteudo; visible: false }   // janela
                MultiEffect {
                    source: janelinha; anchors.fill: janelinha
                    shadowEnabled: true; shadowColor: Qt.rgba(0, 0, 0, .3); shadowVerticalOffset: 6; shadowBlur: .8; blurMax: 20
                    autoPaddingEnabled: true
                }
            }
            Rectangle { id: masc; anchors.fill: parent; radius: 14; visible: false; layer.enabled: true }
            MultiEffect { anchors.fill: parent; source: tela; maskEnabled: true; maskSource: masc; maskThresholdMin: .5; maskSpreadAtMin: 1 }
            Rectangle { anchors.fill: parent; anchors.margins: -1; radius: 15; color: "transparent"; border { width: 1; color: Tema.contorno } }
        }
        Item {
            width: parent.width - 320 - 22
            height: 200
            Column {
                Text {
                    text: pag.atual ? pag.atual.nome : ""
                    font { family: Tema.fonte; pixelSize: 20; weight: 700; letterSpacing: -.2 }
                    color: Tema.tx
                }
                Texto {
                    topPadding: 2
                    text: Ajustes.papelCadaHora ? "Troca sozinho a cada hora"
                          : (pag.atual && pag.atual.animado ? (Ajustes.vivoReduzir ? "Animado · parado (Reduzir movimento)" : "Animado · anda na tela de bloqueio e para devagar ao entrar")
                          : (pag.atual && pag.atual.daAthena ? "Papel de parede atual · claro e escuro" : "Papel de parede atual"))
                    tamanho: 12.5
                    cor: Tema.tx2
                }
            }
            Cartao {
                anchors.bottom: parent.bottom
                width: parent.width
                Item {
                    width: parent.width; height: 44
                    Text { x: 14; anchors.verticalCenter: parent.verticalCenter; text: "Ajuste"; font { family: Tema.fonte; pixelSize: 13 } color: Tema.tx }
                    Escolha {
                        anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                        opcoes: ["Preencher a tela", "Ajustar à tela", "Esticar", "Centralizar", "Lado a lado"]
                        atual: Ajustes.papelAjuste
                        onEscolhido: (i) => Ajustes.definirAjustePapel(i)
                    }
                    Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Tema.linha }
                }
                Item {
                    width: parent.width; height: 44
                    Text { x: 14; anchors.verticalCenter: parent.verticalCenter; text: "Usar também na tela de bloqueio"; font { family: Tema.fonte; pixelSize: 13 } color: Tema.tx }
                    Chave {
                        anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                        ligada: Ajustes.papelBloqueio
                        onAlternada: (l) => Ajustes.definirPapelBloqueio(l)
                    }
                    Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Tema.linha }
                }
                Item {
                    width: parent.width; height: 44
                    Text { x: 14; anchors.verticalCenter: parent.verticalCenter; text: "Trocar sozinho a cada hora"; font { family: Tema.fonte; pixelSize: 13 } color: Tema.tx }
                    Chave {
                        anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                        ligada: Ajustes.papelCadaHora
                        onAlternada: (l) => Ajustes.definirPapelCadaHora(l)
                    }
                }
            }
        }
    }

    // ── Papéis de parede da Athena (margem 24 2 10)
    Item {
        width: parent.width; height: 24 + 17 + 10
        Text {
            x: 2; y: 24
            text: "Papéis de parede da Athena"
            font { family: Tema.fonte; pixelSize: 13; weight: 650 }
            color: Tema.tx
        }
        Botao {
            anchors { right: parent.right; rightMargin: 2 }
            y: 24 + (17 - height) / 2
            texto: "Adicionar foto"; icone: "mais"
            onClicado: seletor.open()
        }
    }
    Grade { lista: pag.daAthena }

    // fotos que a pessoa adicionou
    Titulo { visible: pag.proprios.length > 0; text: "Suas fotos"; acima: 24; abaixo: 10 }
    Grade { visible: pag.proprios.length > 0; lista: pag.proprios }

    // ── Papéis animados: andam na tela de bloqueio e param devagar ao entrar (a prévia anda com o mouse em cima)
    Item {
        width: parent.width; height: 28 + 17 + 10
        Text {
            x: 2; y: 28
            text: "Papéis animados"
            font { family: Tema.fonte; pixelSize: 13; weight: 650 }
            color: Tema.tx
        }
        Botao {
            anchors { right: parent.right; rightMargin: 2 }
            y: 28 + (17 - height) / 2
            texto: Ajustes.adicionandoVideo ? "Preparando o vídeo…" : "Adicionar vídeo"; icone: "mais"
            enabled: !Ajustes.adicionandoVideo
            onClicado: seletorVideo.open()
        }
    }
    Grade { lista: pag.animados.concat(pag.videosProprios) }
    Item { width: 1; height: 18 }
    Cartao {
        width: parent.width
        Item {
            width: parent.width; height: 44
            Text { x: 14; anchors.verticalCenter: parent.verticalCenter; text: "Ao desbloquear"; font { family: Tema.fonte; pixelSize: 13 } color: Tema.tx }
            Escolha {
                anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                readonly property var chaves: ["suave", "impulso", "misto"]
                opcoes: ["Continua e para devagar", "Impulso e freada", "Misto"]
                atual: Math.max(0, chaves.indexOf(Ajustes.vivoSaida))
                onEscolhido: (i) => Ajustes.definirVivoSaida(chaves[i])
            }
            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Tema.linha }
        }
        Item {
            width: parent.width; height: 44
            Text { x: 14; anchors.verticalCenter: parent.verticalCenter; text: "Também animar na área de trabalho"; font { family: Tema.fonte; pixelSize: 13 } color: Tema.tx }
            Chave {
                anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                ligada: Ajustes.vivoNaArea
                onAlternada: (l) => Ajustes.definirVivoNaArea(l)
            }
            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Tema.linha }
        }
        Item {
            width: parent.width; height: 44
            Text { x: 14; anchors.verticalCenter: parent.verticalCenter; text: "Reduzir movimento"; font { family: Tema.fonte; pixelSize: 13 } color: Tema.tx }
            Chave {
                anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                ligada: Ajustes.vivoReduzir
                onAlternada: (l) => Ajustes.definirVivoReduzir(l)
            }
        }
    }
    Item { width: 1; height: 24 }

    component Grade: Grid {
        property var lista: []
        width: pag.width
        columns: 3
        columnSpacing: 14
        rowSpacing: 16
        readonly property real lado: (width - 2 * columnSpacing) / 3
        Repeater {
            model: parent.lista
            delegate: Column {
                id: cel
                required property var modelData
                readonly property bool sel: modelData.caminho === Ajustes.papel && !Ajustes.papelCadaHora
                spacing: 7
                width: parent.lado
                Miniatura {
                    width: parent.width; height: 122
                    raio: 12
                    fonte: cel.modelData.miniatura
                    video: cel.modelData.video || ""
                    escolhida: cel.sel
                    onClicada: Ajustes.definirPapel(cel.modelData.caminho)
                    // papel animado: selo "▶ Animado" no canto (anda na tela de bloqueio)
                    Rectangle {
                        visible: !!cel.modelData.animado
                        x: 8; y: parent.height - height - 8
                        height: 18; radius: 9
                        width: selo.implicitWidth + 18
                        color: Qt.rgba(0, 0, 0, .38)
                        Row {
                            id: selo
                            anchors.centerIn: parent
                            spacing: 4
                            Text { text: "\u25B6"; color: "white"; font { pixelSize: 8 } anchors.verticalCenter: parent.verticalCenter }
                            Text { text: "Animado"; color: "white"; font { family: Tema.fonte; pixelSize: 11; weight: 600 } anchors.verticalCenter: parent.verticalCenter }
                        }
                    }
                }
                Texto {
                    leftPadding: 2
                    width: parent.width
                    elide: Text.ElideRight
                    text: cel.modelData.nome
                    tamanho: 12.5; peso: cel.sel ? 600 : 500
                    cor: Tema.tx
                }
            }
        }
    }

    QtObject { id: seletorVideo; function open() { AbrirSalvar.abrir({ titulo: "Escolha um vídeo para o papel de parede animado", em: "videos", filtros: [["Vídeos", ["*.mp4", "*.webm", "*.mkv", "*.mov"]]] }, (l) => Ajustes.adicionarVideo(l[0])) } }
    QtObject { id: seletor; function open() { AbrirSalvar.abrir({ titulo: "Escolha uma foto para o papel de parede", em: "fotos", filtros: [["Fotos", ["*.jpg", "*.jpeg", "*.png", "*.webp"]]] }, (l) => Ajustes.adicionarPapel(l[0])) } }
}
