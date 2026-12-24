import QtQuick
import QtQuick.Shapes

// Símbolo de traço dos desenhos (caixa de 20 × 20, pontas redondas), pintado na cor pedida
Shape {
    id: s
    property string nome
    property real tamanho: 18
    property real grossura: 1.6
    property color cor: "#1C1F26"
    readonly property var tracos: ({
        busca: "M3.5 9a5.5 5.5 0 1 0 11 0a5.5 5.5 0 1 0 -11 0M13.2 13.2L17 17",
        baixo: "M5 8l5 5 5-5", x: "M5 5l10 10M15 5L5 15", mais: "M10 4.5v11M4.5 10h11", ok: "M4 10.5l4 4 8-9",
        lua: "M15.5 12.2A6.5 6.5 0 0 1 7.8 4.5a6.5 6.5 0 1 0 7.7 7.7z",
        reinicia: "M15.5 7A6.5 6.5 0 1 0 16.5 11M16 3.5V7h-3.5",
        forca: "M10 3v7M6 5.5a6.5 6.5 0 1 0 8 0",
        sair: "M8 4H5.5A1.5 1.5 0 0 0 4 5.5v9A1.5 1.5 0 0 0 5.5 16H8M12 6.5l3.5 3.5-3.5 3.5M15 10H8",
        cadeado: "M6.7 9h6.6a2.2 2.2 0 0 1 2.2 2.2v3.6a2.2 2.2 0 0 1-2.2 2.2H6.7a2.2 2.2 0 0 1-2.2-2.2v-3.6A2.2 2.2 0 0 1 6.7 9M7 9V6.5a3 3 0 0 1 6 0V9",
        sol: "M7 10a3 3 0 1 0 6 0a3 3 0 1 0 -6 0M10 3v1.6M10 15.4V17M3 10h1.6M15.4 10H17M5.05 5.05l1.1 1.1M13.85 13.85l1.1 1.1M14.95 5.05l-1.1 1.1M6.15 13.85l-1.1 1.1",
        som: "M4 8v4h2.5l3.5 3V5L6.5 8zM12.5 7.5a3.5 3.5 0 0 1 0 5M14.5 5.5a6.5 6.5 0 0 1 0 9",
        mudo: "M4 8v4h2.5l3.5 3V5L6.5 8zM13 8l4 4M17 8l-4 4",
        sino: "M5 13.5V9a5 5 0 0 1 10 0v4.500l1 1.500H4zM8.500 17h3",
        lixo: "M4 5.500h12M8 5.500V4h4v1.500M5.500 5.500l.7 10.500h7.600l.7-10.500",
        print: "M4 7V5.500A1.500 1.500 0 0 1 5.500 4H7M13 4h1.500A1.500 1.500 0 0 1 16 5.500V7M16 13v1.500a1.500 1.500 0 0 1-1.500 1.500H13M7 16H5.500A1.500 1.500 0 0 1 4 14.500V13M7.500 10a2.500 2.500 0 1 0 5 0a2.500 2.500 0 1 0 -5 0",
        gravar: "M5.200 5h5.600a2.400 2.400 0 0 1 2.400 2.400v5.200a2.400 2.400 0 0 1-2.400 2.400H5.200a2.400 2.400 0 0 1-2.400-2.400V7.400A2.400 2.400 0 0 1 5.200 5M13.200 9l4-2.200v6.400l-4-2.200",
        wifi: "M3 8a10.500 10.500 0 0 1 14 0M5.500 10.800a6.800 6.800 0 0 1 9 0M8 13.500a3.200 3.200 0 0 1 4 0",
        bluetooth: "M6 6.500l8 7-4 3.500V3l4 3.500-8 7",
        conta: "M6.500 3h7A1.500 1.500 0 0 1 15 4.500v11a1.500 1.500 0 0 1-1.500 1.500h-7A1.500 1.500 0 0 1 5 15.500v-11A1.500 1.500 0 0 1 6.500 3M7.500 6.500h5M7.500 10h.01M10 10h.01M12.500 10h.01M7.500 13.300h.01M10 13.300h.01M12.500 13.300h.01",
        conversao: "M4 7.500h11.500M12.500 4.500l3 3-3 3M16 12.500H4.500M7.500 9.500l-3 3 3 3",
        data: "M5 4.500h10A1.500 1.500 0 0 1 16.500 6v9a1.500 1.500 0 0 1-1.500 1.500H5A1.500 1.500 0 0 1 3.500 15V6A1.500 1.500 0 0 1 5 4.500M3.500 8.500h13M7 3v3M13 3v3",
        hora: "M3.200 10a6.800 6.800 0 1 0 13.600 0a6.800 6.800 0 1 0 -13.600 0M10 6.200V10l2.600 1.700",
        site: "M3.200 10a6.800 6.800 0 1 0 13.600 0a6.800 6.800 0 1 0 -13.600 0M3.200 10h13.600M10 3.200c2 2 2.800 4.300 2.800 6.800S12 14.800 10 16.800C8 14.800 7.200 12.500 7.200 10S8 5.200 10 3.200"
    })
    width: tamanho; height: tamanho
    preferredRendererType: Shape.CurveRenderer
    ShapePath {
        strokeColor: s.cor
        strokeWidth: s.grossura * s.tamanho / 20
        fillColor: "transparent"
        capStyle: ShapePath.RoundCap
        joinStyle: ShapePath.RoundJoin
        scale: Qt.size(s.tamanho / 20, s.tamanho / 20)
        PathSvg { path: s.tracos[s.nome] || "" }
    }
}
