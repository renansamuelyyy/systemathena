import QtQuick

// O arquivo compactado tem senha: pede, e tenta de novo (senha errada: avisa em vermelho)
Folha {
    id: f
    largura: 380
    property var info: ({})
    property bool errada: false
    property string explica: "Digite a senha que quem criou o arquivo usou."
    property string botao: "Extrair"
    signal tentar(var info, string senha)
    function pedir(i, foiErrada) { info = i; errada = foiErrada; senha.text = ""; abrir(); Qt.callLater(senha.focar) }
    function confirmar() { if (!senha.text) return; tentar(info, senha.text); senha.text = ""; fechar() }

    Rectangle { width: 44; height: 44; radius: 12; color: "#8E8E93"; Simbolo { anchors.centerIn: parent; nome: "cadeado"; tamanho: 24; cor: "#FFFFFF" } }
    Item { width: 1; height: 14 }
    Text { width: parent.width; wrapMode: Text.WordWrap; text: "“" + decodeURIComponent(String(f.info.arquivo || "")).split("/").pop() + "” tem senha"
           font { family: Tema.fonte; pixelSize: 17; weight: 650 } color: Tema.tx }
    Item { width: 1; height: 6 }
    Texto { width: parent.width; wrapMode: Text.WordWrap; tamanho: 13; cor: f.errada ? "#FF3B30" : Tema.tx2
            text: f.errada ? "A senha não confere. Tente de novo." : f.explica }
    Item { width: 1; height: 14 }
    CampoFolha { onEditado: f.errada = false; id: senha; width: parent.width; ehSegredo: true; dica: "Senha"; onConfirmar: f.confirmar() }
    Item { width: 1; height: 20 }
    Row {
        anchors.right: parent.right
        spacing: 8
        BotaoFolha { texto: "Cancelar"; onClicado: f.fechar() }
        BotaoFolha { texto: f.botao; principal: true; larguraMinima: 90; ativo: senha.text !== ""; onClicado: f.confirmar() }
    }
}
