import QtQuick

// Linha com um campo de texto à direita; quando está errado, o porquê aparece embaixo do nome
Linha {
    id: l
    property alias text: c.text
    property alias campo: c
    property string erro: ""
    property string dica: ""
    property string ajuda: ""
    property int larguraCampo: 230
    property bool segredo: false
    signal editado()
    signal pronto()
    sub: erro || ajuda
    corSub: erro ? (Tema.escuro ? "#FF6B5E" : "#C4271B") : Tema.tx2
    CampoTexto { id: c; width: l.larguraCampo; dica: l.dica; errado: l.erro !== ""; segredo: l.segredo; nome: l.titulo; anchors.verticalCenter: parent.verticalCenter; onEditado: l.editado(); onPronto: l.pronto() }
}
