import QtQuick

// Compartilhamento: o nome deste computador na rede e o celular (KDE Connect: arquivos, avisos e área de
// transferência entre o celular e o computador). O KDE Connect só fica rodando se estiver ligado aqui.
Column {
    id: pag
    width: parent ? parent.width : 0
    property var info: null
    readonly property int v: Geral.versao

    readonly property string hostnamed: "org.freedesktop.hostname1"
    readonly property string nomeAtual: v >= 0 ? String(Geral.lerDbus(true, hostnamed, "/org/freedesktop/hostname1", hostnamed, "Hostname") || "") : ""
    property string erro: ""

    readonly property bool temConnect: Geral.existePrograma("kdeconnect-cli")
    readonly property string autoConnect: "org.kde.kdeconnect.daemon.desktop"
    readonly property bool connectLigado: v >= 0 && temConnect && Geral.inicioAutomatico().some(a => a.id === autoConnect && a.ligado)
    property var celulares: []
    function lerCelulares() {
        if (!connectLigado) { celulares = []; return }
        const ids = Geral.chamarDbus(false, "org.kde.kdeconnect", "/modules/kdeconnect", "org.kde.kdeconnect.daemon", "devices", [false, false], 1500)
        const r = []
        if (Array.isArray(ids)) for (const id of ids) {
            const c = "/modules/kdeconnect/devices/" + id
            r.push({ id: id,
                     nome: String(Geral.lerDbus(false, "org.kde.kdeconnect", c, "org.kde.kdeconnect.device", "name") || id),
                     perto: !!Geral.lerDbus(false, "org.kde.kdeconnect", c, "org.kde.kdeconnect.device", "isReachable"),
                     pareado: !!Geral.lerDbus(false, "org.kde.kdeconnect", c, "org.kde.kdeconnect.device", "isPaired") })
        }
        celulares = r
    }
    Timer { interval: 4000; repeat: true; triggeredOnStart: true; running: pag.visible && pag.connectLigado; onTriggered: pag.lerCelulares() }

    Item { width: 1; height: 22 }
    Cartao {
        Linha {
            titulo: "Nome deste computador"
            sub: "É como ele aparece para outros aparelhos na rede"
            icone: "computador"; corIcone: "#8E8E93"
            Rectangle {
                width: 180; height: 28; radius: 7
                color: Tema.seg
                border { width: nome.activeFocus ? 1.5 : 0; color: Tema.destaque }
                TextInput { activeFocusOnTab: true
                    id: nome
                    anchors { fill: parent; leftMargin: 9; rightMargin: 9 }
                    verticalAlignment: TextInput.AlignVCenter
                    text: pag.nomeAtual
                    font { family: Tema.fonte; pixelSize: 13 }
                    color: Tema.tx
                    selectionColor: Tema.destaque
                    clip: true
                    // nome de rede: letras sem acento, números e hífen
                    validator: RegularExpressionValidator { regularExpression: /[A-Za-z0-9-]{1,63}/ }
                    onAccepted: salvar.clicado()
                }
            }
            Acao {
                id: salvar
                texto: "Salvar"
                ativo: nome.text.length > 0 && nome.text !== pag.nomeAtual
                onClicado: {
                    pag.erro = ""
                    const r = Geral.chamarDbus(true, pag.hostnamed, "/org/freedesktop/hostname1", pag.hostnamed, "SetStaticHostname", [nome.text, true], 60000)
                    if (String(r).startsWith("erro:")) pag.erro = "Não foi possível mudar o nome."
                    else Geral.chamarDbus(true, pag.hostnamed, "/org/freedesktop/hostname1", pag.hostnamed, "SetPrettyHostname", [nome.text, true], 60000)
                }
            }
        }
        Linha {
            visible: pag.erro !== ""
            titulo: pag.erro
            ultima: true
        }
    }

    Titulo { text: "Celular" }
    Cartao {
        Linha {
            visible: !pag.temConnect
            titulo: "KDE Connect não está instalado"
            ultima: true
        }
        Linha {
            visible: pag.temConnect
            titulo: "Conectar o celular"
            icone: "celular"; corIcone: "#30D158"
            sub: "Mande arquivos, veja avisos do celular aqui e copie e cole entre os dois. No celular, instale o app KDE Connect."
            ultima: !pag.connectLigado
            Chave {
                ligada: pag.connectLigado
                onAlternada: (l) => {
                    Geral.definirInicioAutomatico(pag.autoConnect, l)
                    if (l) Geral.abrirPrograma(Geral.existePrograma("kdeconnectd") ? "kdeconnectd" : "/usr/lib/x86_64-linux-gnu/libexec/kdeconnectd", [])
                    else Geral.agora("pkill", ["-x", "kdeconnectd"])
                }
            }
        }
        Linha {
            visible: pag.connectLigado && pag.celulares.length === 0
            titulo: "Procurando celulares na mesma rede…"
            ultima: true
        }
        Repeater {
            model: pag.connectLigado ? pag.celulares : []
            delegate: Linha {
                required property var modelData
                required property int index
                titulo: modelData.nome
                sub: modelData.pareado ? (modelData.perto ? "Conectado" : "Pareado, fora de alcance") : "Por perto, ainda não pareado"
                icone: "celular"; corIcone: modelData.perto ? "#30D158" : "#8E8E93"
                ultima: index === pag.celulares.length - 1
                Acao {
                    visible: !modelData.pareado
                    texto: "Parear"
                    onClicado: Geral.chamarDbus(false, "org.kde.kdeconnect", "/modules/kdeconnect/devices/" + modelData.id, "org.kde.kdeconnect.device", "requestPairing", [])
                }
                Botao {
                    visible: modelData.pareado
                    texto: "Abrir"
                    onClicado: Geral.abrirPrograma("kdeconnect-app", [])
                }
            }
        }
    }
    Item { width: 1; height: 22 }
}
