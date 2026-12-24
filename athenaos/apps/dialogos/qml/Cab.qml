import QtQuick

// Título dos avisos (700 17 px) e o texto de apoio embaixo (400 13,5 px, entrelinha 1,5)
Column {
    id: c
    property string titulo
    property string texto
    spacing: 5
    Text { width: c.width; text: c.titulo; wrapMode: Text.Wrap; textFormat: Text.PlainText; font { family: Tema.fonte; pixelSize: 17; weight: 700; letterSpacing: -.17 } lineHeight: 22; lineHeightMode: Text.FixedHeight; color: Tema.tx }
    Texto { visible: c.texto !== ""; width: c.width; text: c.texto; wrapMode: Text.Wrap; tamanho: 13.5; alturaLinha: 20; cor: Tema.tx62 }
}
