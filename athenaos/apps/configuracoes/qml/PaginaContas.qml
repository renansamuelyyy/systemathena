import QtQuick

// Contas online: Nextcloud, Google e outras, para os apps que usam contas (Google Drive no Arquivos: gdrive:/).
// O login é feito na janela de contas do KDE (a senha vai para o chaveiro do sistema).
Column {
    id: pag
    width: parent ? parent.width : 0
    property var info: null
    readonly property bool tem: Ajustes.kcmExiste("kcm_kaccounts")

    Item { width: 1; height: 22 }
    Aviso {
        visible: !pag.tem
        icone: "lat-nuvem"; cor: "#0A84FF"
        titulo: "Contas online não instaladas"
        texto: "O suporte a contas não está nesta versão do sistema."
    }
    Cartao {
        visible: pag.tem
        Linha {
            titulo: "Nextcloud"
            sub: "Arquivos, contatos e agenda do seu Nextcloud"
            iconeApp: "nextcloud"
            clicavel: true; onClicado: Ajustes.abrirKcm("kcm_kaccounts")
            Simbolo { nome: "chevron"; tamanho: 13; cor: Tema.tx3; anchors.verticalCenter: parent.verticalCenter }
        }
        Linha {
            titulo: "Google"
            sub: "Google Drive no Arquivos"
            iconeApp: "im-google"
            clicavel: true; onClicado: Ajustes.abrirKcm("kcm_kaccounts")
            Simbolo { nome: "chevron"; tamanho: 13; cor: Tema.tx3; anchors.verticalCenter: parent.verticalCenter }
        }
        Linha {
            titulo: "Outras contas…"
            sub: "Ver, adicionar e remover contas"
            icone: "lat-nuvem"; corIcone: "#0A84FF"
            ultima: true
            clicavel: true; onClicado: Ajustes.abrirKcm("kcm_kaccounts")
            Simbolo { nome: "chevron"; tamanho: 13; cor: Tema.tx3; anchors.verticalCenter: parent.verticalCenter }
        }
    }
    Texto {
        visible: pag.tem
        width: parent.width; leftPadding: 2; topPadding: 8
        wrapMode: Text.Wrap
        text: "Depois de entrar, os arquivos do Google abrem no Arquivos: aperte Ctrl + L e digite gdrive:/. Para tirar uma conta, abra “Outras contas…”."
        tamanho: 11.5
        cor: Tema.tx2
    }
    Item { width: 1; height: 22 }
}
