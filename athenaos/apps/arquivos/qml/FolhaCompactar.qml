import QtQuick

// "Compactar 3 itens" (desenho "Uso de verdade", prancha 4): nome, formato (ZIP recomendado ou 7z), senha opcional
Folha {
    id: f
    largura: 420
    property var urls: []
    property string forma: "zip"
    property string recado: ""
    signal compactar(var urls, string nome, string forma, string senha)
    function mostrar(lista) {
        urls = lista; forma = "zip"; comSenha.ligada = false; senha.text = ""; outra.text = ""; recado = ""
        nome.text = lista.length === 1 ? decodeURIComponent(String(lista[0])).split("/").pop().replace(/\.[^.\/]+$/, "") : "Arquivos"
        abrir(); Qt.callLater(nome.focar)
    }
    onConfirmado: confirmar()
    function confirmar() {
        if (comSenha.ligada && !senha.text) { senha.focar(); return }
        // um erro de dedo aqui trancaria o arquivo com uma senha que ninguém sabe
        if (comSenha.ligada && senha.text !== outra.text) { recado = outra.text ? "As senhas não são iguais" : "Repita a senha: um erro de dedo trancaria o arquivo"; outra.focar(); return }
        if (comSenha.ligada && forma === "zip" && /[^ -~]/.test(senha.text)) { recado = "No ZIP, a senha não pode ter acento nem ç. Tire o acento ou escolha o 7z"; senha.focar(); return }
        compactar(urls, nome.text, forma, comSenha.ligada ? senha.text : ""); fechar()
    }

    Text { text: f.urls.length === 1 ? "Compactar" : "Compactar " + f.urls.length + " itens"; font { family: Tema.fonte; pixelSize: 17; weight: 650 } color: Tema.tx }
    Item { width: 1; height: 16 }
    Texto { text: "Nome"; tamanho: 12; peso: 500; cor: Tema.tx2 }
    Item { width: 1; height: 6 }
    CampoFolha { id: nome; width: parent.width; onConfirmar: f.confirmar() }
    Item { width: 1; height: 16 }
    Texto { text: "Formato"; tamanho: 12; peso: 500; cor: Tema.tx2 }
    Item { width: 1; height: 8 }
    Repeater {
        model: [{ f: "zip", t: "ZIP", s: "Abre em qualquer computador ou celular", selo: "Recomendado" },
                { f: "7z", t: "7z", s: "Fica menor; no Windows, precisa do 7-Zip", selo: "" }]
        delegate: Item {
            required property var modelData
            width: parent.width; height: 70
            Rectangle {
                width: parent.width; height: 62; radius: 12
                color: Tema.escuro ? "#262830" : "#FFFFFF"
                border { width: f.forma === modelData.f ? 2 : 1; color: f.forma === modelData.f ? Tema.destaque : Tema.contorno }
                Rectangle {
                    x: 14; y: 14; width: 18; height: 18; radius: 9
                    color: f.forma === modelData.f ? Tema.destaque : "transparent"
                    border { width: f.forma === modelData.f ? 0 : 1.5; color: Tema.tx3 }
                    Rectangle { visible: f.forma === modelData.f; anchors.centerIn: parent; width: 7; height: 7; radius: 4; color: "#FFFFFF" }
                }
                Column {
                    x: 44; y: 12; width: parent.width - 62; spacing: 3
                    Row {
                        spacing: 8
                        Text { text: modelData.t; font { family: Tema.fonte; pixelSize: 13; weight: 600 } color: Tema.tx }
                        Rectangle { visible: modelData.selo !== ""; height: 18; width: selo.implicitWidth + 12; radius: 5; color: Qt.rgba(52 / 255, 199 / 255, 89 / 255, .16)
                            Texto { id: selo; anchors.centerIn: parent; text: modelData.selo; tamanho: 10.5; peso: 600; cor: Tema.escuro ? "#30D158" : "#248A3D" } }
                    }
                    Texto { width: parent.width; text: modelData.s; tamanho: 12; cor: Tema.tx2; wrapMode: Text.WordWrap }
                }
                MouseArea { anchors.fill: parent; onClicked: f.forma = modelData.f }
            }
        }
    }
    Item { width: 1; height: 8 }
    Rectangle {
        width: parent.width; height: 58; radius: 12
        color: Tema.escuro ? "#262830" : "#FFFFFF"
        border { width: 1; color: Tema.contorno }
        Simbolo { x: 14; anchors.verticalCenter: parent.verticalCenter; nome: "cadeado"; tamanho: 18; cor: Tema.tx2 }
        Column {
            x: 44; anchors.verticalCenter: parent.verticalCenter; spacing: 2
            Text { text: "Proteger com senha"; font { family: Tema.fonte; pixelSize: 13; weight: 500 } color: Tema.tx }
            Texto { text: "Quem abrir vai precisar da senha"; tamanho: 11.5; cor: Tema.tx2 }
        }
        Rectangle {
            id: comSenha
            property bool ligada: false
            anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
            width: 38; height: 22; radius: 11
            color: ligada ? Tema.destaque : (Tema.escuro ? Qt.rgba(1, 1, 1, .18) : Qt.rgba(0, 0, 0, .14))
            Rectangle { x: comSenha.ligada ? 18 : 2; y: 2; width: 18; height: 18; radius: 9; color: "#FFFFFF"; Behavior on x { NumberAnimation { duration: 140 } } }
            MouseArea { anchors.fill: parent; anchors.margins: -6; onClicked: { comSenha.ligada = !comSenha.ligada; if (comSenha.ligada) Qt.callLater(senha.focar) } }
        }
    }
    Item { width: 1; height: comSenha.ligada ? 8 : 0 }
    CampoFolha { id: senha; visible: comSenha.ligada; width: parent.width; ehSegredo: true; dica: "Senha"; onEditado: f.recado = ""; onConfirmar: outra.focar() }
    Item { visible: comSenha.ligada; width: 1; height: 8 }
    CampoFolha { id: outra; visible: comSenha.ligada; width: parent.width; ehSegredo: true; ruim: f.recado !== "" && senha.text !== text; dica: "Repita a senha"; onEditado: f.recado = ""; onConfirmar: f.confirmar() }
    Texto { visible: comSenha.ligada && f.recado !== ""; topPadding: 6; width: parent.width; wrapMode: Text.WordWrap; text: f.recado; tamanho: 12; cor: Tema.escuro ? "#FF8A80" : "#B42318" }
    Item { width: 1; height: 20 }
    Row {
        anchors.right: parent.right
        spacing: 8
        BotaoFolha { texto: "Cancelar"; onClicado: f.fechar() }
        BotaoFolha { texto: "Compactar"; principal: true; larguraMinima: 100; ativo: nome.text.trim() !== ""; onClicado: f.confirmar() }
    }
}
