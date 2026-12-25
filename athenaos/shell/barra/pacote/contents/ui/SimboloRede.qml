import QtQuick
import org.kde.plasma.plasmoid

// O estado da rede num símbolo só: força do Wi-Fi, conectando, desligado, sem internet, cabo e modo avião
Item {
    id: r
    property color cor
    readonly property var rede: Plasmoid.rede
    readonly property string estado: rede ? rede.estado : "nenhuma"
    readonly property real apagado: 0.35
    readonly property string descricao: {
        const n = rede ? rede.nome : ""
        switch (estado) {
        case "wifi": return "Wi-Fi: " + (n || "conectado") + (rede.internet ? ", sinal " + ["fraco", "médio", "forte"][rede.barras - 1] : ", sem internet")
        case "procurando": return "Wi-Fi ligado, sem rede"
        case "conectando": return "Wi-Fi: conectando"
        case "desligado": return "Wi-Fi desligado"
        case "cabo": return rede.internet ? "Rede com cabo" : "Rede com cabo, sem internet"
        case "aviao": return "Modo avião"
        }
        return "Sem rede"
    }
    width: 17; height: 12
    // conectando: as faixas acendem uma por uma (só anda enquanto conecta)
    property int passo: 1
    Timer { running: r.estado === "conectando" && r.visible; interval: 380; repeat: true; onTriggered: r.passo = r.passo % 3 + 1; onRunningChanged: r.passo = 1 }
    function faixas(n, qual) { return [1, 2, 3].map(i => [(qual || "wifi") + i, i <= n ? 1 : apagado]) }
    Simbolo {
        anchors.fill: parent
        cor: r.cor
        partes: {
            switch (r.estado) {
            case "wifi": return r.rede.internet ? r.faixas(r.rede.barras) : r.faixas(r.rede.barras, "wifiSem").concat([["wifiAviso", 1]])
            case "procurando": return r.faixas(0)
            case "conectando": return r.faixas(r.passo)
            case "desligado": return [["wifiDesligado", r.apagado], ["wifiRisco", 1]]
            case "cabo": return r.rede.internet ? [["cabo", 1]] : [["caboSem", 1], ["wifiAviso", 1]]
            case "aviao": return [["aviao", 1]]
            }
            return [["caboDesligado", r.apagado], ["caboRisco", 1]]
        }
    }
}
