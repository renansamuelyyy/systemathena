import QtQuick

// Contas online (desenho "Bloco 4"): Nextcloud no Arquivos. O Google não deixa apps de Linux abrirem o Drive: ele abre no navegador
Column {
    id: pag
    width: parent ? parent.width : 0
    property var info: null
    property var lista: Contas.lista()
    property string aberta: ""
    Connections { target: Contas; function onMudou() { pag.lista = Contas.lista() } }

    component Bola: Rectangle { property string letra; width: 38; height: 38; radius: 19; color: "#0369A1"; Text { anchors.centerIn: parent; text: letra; font { family: Tema.fonte; pixelSize: 16; weight: 600 } color: "#fff" } }

    Titulo { visible: pag.lista.length > 0; text: "Conectadas" }
    Cartao {
        visible: pag.lista.length > 0
        Repeater {
            model: pag.lista
            delegate: Column {
                id: c
                required property var modelData
                required property int index
                readonly property bool abre: pag.aberta === modelData.id
                readonly property bool fim: index === pag.lista.length - 1
                width: parent.width
                Item {
                    width: parent.width; height: 62
                    Rectangle { anchors { fill: parent; margins: 1 } radius: 13; color: mc.containsMouse ? Tema.passar : "transparent" }
                    Bola { id: b; x: 16; anchors.verticalCenter: parent.verticalCenter; letra: c.modelData.nome.charAt(0).toUpperCase() }
                    Column { anchors { left: b.right; leftMargin: 11; right: dc.left; rightMargin: 12; verticalCenter: parent.verticalCenter } spacing: 2
                        Text { width: parent.width; elide: Text.ElideRight; text: c.modelData.nome; font { family: Tema.fonte; pixelSize: 13; weight: 500 } color: Tema.tx }
                        Text { width: parent.width; elide: Text.ElideRight; text: "Nextcloud, " + c.modelData.texto; font { family: Tema.fonte; pixelSize: 12 } color: Tema.tx2 } }
                    Acao { id: dc; anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter } texto: c.abre ? "Fechar" : "Ajustar"; secundario: true; onClicado: pag.aberta = c.abre ? "" : c.modelData.id }
                    MouseArea { id: mc; anchors { fill: parent; rightMargin: 100 } hoverEnabled: true; onClicked: pag.aberta = c.abre ? "" : c.modelData.id }
                    Rectangle { visible: !c.fim || c.abre; anchors { left: parent.left; right: parent.right; bottom: parent.bottom } height: 1; color: Tema.linha }
                }
                Column { visible: c.abre; width: parent.width
                    Linha { recuo: 49; titulo: "Nextcloud no Arquivos"; sub: "Aparece na lateral, junto das suas pastas"; Chave { ligada: c.modelData.arquivos; onAlternada: (l) => Contas.noArquivos(c.modelData.id, l) } }
                    Linha { recuo: 49; ultima: c.fim; esquerda: Botao { texto: "Abrir agora"; onClicado: Contas.abrir(c.modelData.id) }
                        Botao { texto: "Sair desta conta"; perigo: true; onClicado: Tema.abrirFolha("FolhaConfirmar.qml", { titulo: "Sair de “" + c.modelData.nome + "”?", texto: "Os arquivos continuam no Nextcloud. A permissão da Athena é apagada aqui e lá", botao: "Sair", perigo: true, sim: () => { pag.aberta = ""; Contas.sair(c.modelData.id) } }) } }
                }
            }
        }
    }

    Titulo { text: "Adicionar conta" }
    Cartao {
        Linha { titulo: "Nextcloud"; sub: "Os arquivos do seu servidor"; icone: "lat-nuvem"; corIcone: "#0369A1"; tamIcone: 34; clicavel: true; onClicado: Tema.abrirFolha("FolhaNextcloud.qml", {})
            Simbolo { nome: "chevron"; tamanho: 15; cor: Tema.tx3; anchors.verticalCenter: parent.verticalCenter } }
        Linha { titulo: "Google Drive"; sub: "O Google só deixa o Drive entrar no Arquivos em apps que ele aprova, e os de Linux ficaram de fora. No navegador funciona"; icone: "lat-nuvem"; corIcone: "#C2410C"; tamIcone: 34; ultima: true
            Acao { texto: "Abrir no navegador"; secundario: true; onClicado: Qt.openUrlExternally("https://drive.google.com") } }
    }
    Text { width: parent.width; topPadding: 10; leftPadding: 2; wrapMode: Text.Wrap; lineHeight: 1.15; font { family: Tema.fonte; pixelSize: 12 } color: Tema.tx2
        text: "Você entra na página do próprio serviço. A Athena não vê a sua senha: guarda só a permissão, no cofre deste computador." }
}
