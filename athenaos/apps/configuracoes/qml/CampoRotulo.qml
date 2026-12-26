import QtQuick

// Campo das folhas: o nome em cima, o campo na largura toda e, se estiver errado, o porquê embaixo
Column {
    id: c
    property string rotulo
    property string erro: ""
    property alias text: campo.text
    property alias dica: campo.dica
    property alias segredo: campo.segredo
    property alias campo: campo
    signal editado()
    width: parent ? parent.width : 0
    spacing: 6
    Text { text: c.rotulo; font { family: Tema.fonte; pointSize: 9.375; weight: 500 } color: Tema.tx }
    CampoTexto { id: campo; width: parent.width; height: 34; nome: c.rotulo; errado: c.erro !== ""; onEditado: c.editado() }
    Text { visible: c.erro !== ""; width: parent.width; wrapMode: Text.Wrap; text: c.erro; font { family: Tema.fonte; pixelSize: 12 } color: Tema.escuro ? "#FF6B5E" : "#C4271B"; Accessible.role: Accessible.AlertMessage; Accessible.name: text }
}
