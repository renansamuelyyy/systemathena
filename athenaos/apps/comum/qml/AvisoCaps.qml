import QtQuick

// "Caps Lock" dentro de um campo de senha, à direita, só enquanto as letras saem maiúsculas sem querer
Rectangle {
    id: a
    required property TextInput campo
    visible: campo.activeFocus && campo.echoMode === TextInput.Password && Uso.maiusculas
    width: t.implicitWidth + 12; height: 18; radius: 5
    color: Tema.escuro ? "#5A4A1E" : "#FFF1CC"
    Text { id: t; anchors.centerIn: parent; text: "Caps Lock"; font { family: Tema.fonte; pixelSize: 11; weight: 600 } color: Tema.escuro ? "#FFD479" : "#7A5200" }
}
