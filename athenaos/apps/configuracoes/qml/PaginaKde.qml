import QtQuick

// Página ainda não refeita no visual da Athena: o ajuste funciona pelo módulo do KDE
// (Configurações avançadas), que abre com um toque. Quando a página da Athena ficar pronta, ela entra aqui.
Column {
    id: pag
    width: parent ? parent.width : 0
    property var info: null
    readonly property bool existe: !!info && Ajustes.kcmExiste(info.kcm)

    Item { width: 1; height: 22 }
    Cartao {
        preenchimento: 22
        Column {
            width: parent.width
            spacing: 14
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 56; height: 56; radius: 14
                color: pag.info ? pag.info.cor : "#8E8E93"
                Simbolo { anchors.centerIn: parent; nome: pag.info ? pag.info.icone : ""; tamanho: 34; cor: "#fff" }
            }
            Text {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: pag.info ? pag.info.nome : ""
                font { family: Tema.fonte; pixelSize: 16; weight: 700 }
                color: Tema.tx
            }
            Text {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                text: pag.existe ? "Esta página ainda está sendo redesenhada no visual da Athena. Enquanto isso, o ajuste abre nas Configurações avançadas."
                                 : "Esta página chega numa próxima atualização da Athena."
                font { family: Tema.fonte; pixelSize: 13 }
                color: Tema.tx2
            }
            Botao {
                visible: pag.existe
                anchors.horizontalCenter: parent.horizontalCenter
                texto: "Abrir nas Configurações avançadas"
                onClicado: Ajustes.abrirKcm(pag.info.kcm)
            }
        }
    }
}
