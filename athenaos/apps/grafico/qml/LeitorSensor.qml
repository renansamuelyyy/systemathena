import QtQuick

// Lê um sensor de temperatura a cada 2 s (só enquanto a página de Temperatura está aberta)
Item {
    id: l
    property string arquivo
    property real valor: -1
    Timer { interval: 2000; running: true; repeat: true; triggeredOnStart: true; onTriggered: l.valor = Estatisticas.lerSensor(l.arquivo) }
}
