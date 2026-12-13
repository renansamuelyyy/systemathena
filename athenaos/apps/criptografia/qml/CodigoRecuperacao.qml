import QtQuick

// O código de recuperação (aparece uma vez só): 6 grupos, Imprimir, aviso, conferência do 4º grupo e a marcação
// "Anotei". Não dá para copiar (a área de transferência pode vazar).
Column {
    id: cr
    property string codigo: ""
    property string nomeCofre: ""
    property string recado: ""
    readonly property var grupos: codigo ? codigo.split("-") : []
    readonly property bool confirmado: anotei.marcado && conf.texto.trim().toUpperCase() === (grupos[3] || "#")
    function limpar() { conf.texto = ""; anotei.marcado = false; recado = "" }
    width: parent ? parent.width : 0
    spacing: 0
    Column {
        width: parent.width
        spacing: 8
        Escudo { anchors.horizontalCenter: parent.horizontalCenter; lado: 56 }
        Text { anchors.horizontalCenter: parent.horizontalCenter; text: "Anote o código de recuperação"; font { family: Tema.fonte; pixelSize: 18; weight: 700 } color: Tema.tx }
        Text { anchors.horizontalCenter: parent.horizontalCenter; text: "Ele abre o cofre em qualquer computador, mesmo sem a chave física."; font { family: Tema.fonte; pixelSize: 13 } color: Tema.tx2 }
    }
    Item { width: 1; height: 16 }
    Grid {
        id: grade
        width: parent.width
        columns: 3
        spacing: 8
        Repeater {
            model: cr.grupos
            delegate: Rectangle {
                required property var modelData
                width: (grade.width - 16) / 3; height: 40; radius: 9
                color: Tema.seg
                Text { anchors.centerIn: parent; text: modelData; font { family: "JetBrains Mono"; pixelSize: 18; weight: 600; letterSpacing: 2 } color: Tema.tx }
            }
        }
    }
    Item { width: 1; height: 12 }
    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        width: rImp.implicitWidth + 24; height: 26; radius: 7
        color: Tema.seg
        Row { id: rImp; anchors.centerIn: parent; spacing: 6
            Simbolo { anchors.verticalCenter: parent.verticalCenter; nome: "impressora"; tamanho: 15; cor: Tema.tx }
            Text { anchors.verticalCenter: parent.verticalCenter; text: "Imprimir"; font { family: Tema.fonte; pixelSize: 13; weight: 500 } color: Tema.tx } }
        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor
            onClicked: cr.recado = Fortes.imprimir(cr.codigo, cr.nomeCofre) ? "Mandado para a impressora. A cópia da impressão é apagada logo depois." : "Nenhuma impressora configurada." }
    }
    Item { width: 1; height: cr.recado ? 6 : 0 }
    Texto { visible: cr.recado !== ""; anchors.horizontalCenter: parent.horizontalCenter; text: cr.recado; tamanho: 12; cor: Tema.tx2 }
    Item { width: 1; height: 14 }
    Rectangle {
        width: parent.width; height: av.implicitHeight + 20; radius: 10
        color: Qt.rgba(1, 149 / 255, 0, .12)
        Row {
            id: av
            x: 12; y: 10; width: parent.width - 24
            spacing: 10
            Simbolo { nome: "alerta"; tamanho: 18; cor: "#FF9500" }
            Column {
                width: parent.width - 28
                spacing: 2
                Texto { text: "Este código aparece só agora"; tamanho: 12.5; peso: 600 }
                Texto { width: parent.width; wrapMode: Text.Wrap; tamanho: 12; cor: Tema.tx2
                    text: "Ele não fica salvo no computador e não dá para copiar (a área de transferência pode vazar). Se perder a senha, as chaves ou o PC, só ele abre o cofre." }
            }
        }
    }
    Item { width: 1; height: 14 }
    Row {
        spacing: 10
        Text { anchors.verticalCenter: parent.verticalCenter; text: "Para confirmar, digite o 4º grupo:"; font { family: Tema.fonte; pixelSize: 13; weight: 500 } color: Tema.tx }
        Campo { id: conf; width: 96 }
    }
    Item { width: 1; height: 12 }
    Item {
        id: anotei
        property bool marcado: false
        width: rAn.implicitWidth; height: 18
        Row {
            id: rAn
            spacing: 8
            Rectangle {
                width: 16; height: 16; radius: 5
                anchors.verticalCenter: parent.verticalCenter
                color: anotei.marcado ? "#3478F6" : Tema.card
                border { width: anotei.marcado ? 0 : 1.5; color: Tema.chaveOff }
                Simbolo { visible: anotei.marcado; anchors.centerIn: parent; nome: "check"; tamanho: 14; cor: "#FFFFFF" }
            }
            Text { anchors.verticalCenter: parent.verticalCenter; text: "Anotei e guardei num lugar seguro, longe do computador"; font { family: Tema.fonte; pixelSize: 13 } color: Tema.tx }
        }
        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: anotei.marcado = !anotei.marcado }
    }
}
