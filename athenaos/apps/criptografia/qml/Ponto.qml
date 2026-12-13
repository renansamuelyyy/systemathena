import QtQuick

// item da lista de vantagens: "check" verde + texto
Row {
    property alias text: t.text
    spacing: 8
    Simbolo { nome: "check"; tamanho: 14; cor: "#34C759"; y: 1 }
    Texto { id: t; tamanho: 12.5; cor: Tema.tx2; width: 220; wrapMode: Text.Wrap }
}
