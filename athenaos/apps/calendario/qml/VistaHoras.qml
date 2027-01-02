import QtQuick
import QtQuick.Window

// Dia e semana: as horas de cima a baixo, os compromissos no lugar deles. Arrastar move, puxar o pé muda a duração, arrastar no vazio cria.
Item {
    id: v
    property var jan
    property int quantos: 7
    readonly property date inicio: quantos === 7 ? Datas.domingo(jan.data) : Datas.dia(jan.data)
    readonly property var dias: { Agenda.versao; return Agenda.dias(inicio, quantos) }
    readonly property real hora: 52
    readonly property real calha: 58
    readonly property real lar: (width - calha - 8) / quantos
    readonly property color risco: Tema.escuro ? Qt.rgba(1, 1, 1, .08) : Qt.rgba(28 / 255, 31 / 255, 38 / 255, .08)
    readonly property int maisInteiros: { let m = 0; for (const d of dias) m = Math.max(m, d.inteiros.length); return m }
    readonly property int inteirosA: Math.min(maisInteiros, 4) * 27 + (maisInteiros ? 8 : 0)
    readonly property int topo: quantos === 7 ? 62 : 8
    function etiqueta(uid, rid) {
        for (let i = 0; i < rd.count; ++i) { const c = rd.itemAt(i); if (!c) continue; for (let j = 0; j < c.blocos.count; ++j) { const b = c.blocos.itemAt(j); if (b && b.d.uid === uid && (!rid || b.d.rid === rid)) return b } }
        for (let i = 0; i < ri.count; ++i) { const c = ri.itemAt(i); if (!c) continue; for (let j = 0; j < c.eti.count; ++j) { const b = c.eti.itemAt(j); if (b && b.d.uid === uid && (!rid || b.d.rid === rid)) return b } }
        return null
    }
    // se o primeiro compromisso ficaria escondido acima, a vista começa nele
    function verPrimeiro() { let m = 99; for (const d of dias) for (const e of d.eventos) m = Math.min(m, e.de); if (m < 99 && m * hora - 10 < rolo.contentY) rolo.contentY = Math.max(0, m * hora - 10) }
    function verHora(h) { rolo.contentY = Math.max(0, Math.min(rolo.contentHeight - rolo.height, h * hora - rolo.height / 3)) }
    Component.onCompleted: Qt.callLater(() => { verHora(quantos === 7 || !Datas.igual(jan.data, Agenda.hoje) ? 9.5 : new Date().getHours()); verPrimeiro() })
    onInicioChanged: Qt.callLater(verPrimeiro)

    // cabeça: dia da semana e número (na semana)
    Repeater {
        model: v.quantos === 7 ? v.dias : []
        delegate: Item {
            id: cb
            required property var modelData
            required property int index
            x: v.calha + index * v.lar; width: v.lar; height: 62
            Texto { anchors.horizontalCenter: parent.horizontalCenter; text: v.lar < 80 ? cb.modelData.semana.slice(0, 3) : cb.modelData.semana; tamanho: 12.5; peso: 500; cor: Tema.tx62 }
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter; y: 21; width: 32; height: 32; radius: 16; color: cb.modelData.hoje ? Tema.destaque : mh.containsMouse ? Tema.passar : "transparent"
                Texto { anchors.centerIn: parent; text: cb.modelData.dia; tamanho: 17; peso: cb.modelData.hoje ? 700 : 500; cor: cb.modelData.hoje ? "#FFFFFF" : Tema.tx }
                Toque { id: mh; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: v.jan.irPara("dia", new Date(cb.modelData.data)) }
            }
        }
    }
    // os de dia inteiro
    Item {
        id: inteiros
        y: v.topo; width: parent.width; height: v.inteirosA
        visible: v.maisInteiros > 0
        Texto { x: 0; width: v.calha - 10; horizontalAlignment: Text.AlignRight; y: 5; text: "o dia todo"; tamanho: 10.5; cor: Tema.tx62; wrapMode: Text.WordWrap; visible: v.calha > 50 }
        Repeater {
            id: ri
            model: v.dias
            delegate: Item {
                id: ci
                required property var modelData
                required property int index
                readonly property alias eti: ei
                x: v.calha + index * v.lar; width: v.lar; height: parent.height
                Repeater { id: ei; model: ci.modelData.inteiros.slice(0, 4); delegate: Etiqueta { required property var modelData; required property int index; d: modelData; x: 3; width: ci.width - 6; y: index * 27; escolhido: v.jan.aberto && v.jan.aberto.uid === d.uid && v.jan.aberto.rid === d.rid; onClicado: v.jan.abrirCartao(d, this); onEditar: v.jan.editar(d); onMenu: (de) => v.jan.menuDe(de, d, this)
                    onSoltou: (x, y) => { const p = inteiros.mapFromItem(v.jan.contentItem, x, y), k = Math.max(0, Math.min(v.quantos - 1, Math.floor((p.x - v.calha) / v.lar))); if (p.y > v.inteirosA + 6) { const q = area.mapFromItem(v.jan.contentItem, x, y); const h = Math.max(0, Math.min(23.5, Math.round(q.y / v.hora * 2) / 2)), a = new Date(v.dias[k].data); a.setHours(Math.floor(h), (h % 1) * 60); v.jan.porEm(d, a.getTime(), a.getTime() + 3600000, false) } else v.jan.mover(d, k - ci.index) } } }
            }
        }
    }
    Rectangle { y: v.topo + v.inteirosA; width: parent.width; height: 1; color: v.risco }
    Flickable {
        id: rolo
        anchors { fill: parent; topMargin: v.topo + v.inteirosA + 1 }
        contentHeight: 24 * v.hora + 16; clip: true; boundsBehavior: Flickable.StopAtBounds
        Item {
            id: area
            y: 8; width: rolo.width; height: 24 * v.hora
            Repeater {
                model: 24
                delegate: Item {
                    required property int index
                    y: index * v.hora; width: area.width; height: v.hora
                    Texto { visible: parent.index > 0 && !(agora.visible && Math.abs(agora.y - parent.y) < 11); width: v.calha - 10; horizontalAlignment: Text.AlignRight; y: -height / 2; text: parent.index + ":00"; tamanho: 11; cor: Tema.tx62 }
                    Rectangle { x: v.calha; width: parent.width - v.calha; height: 1; color: v.risco }
                }
            }
            Repeater {
                id: rd
                model: v.dias
                delegate: Item {
                    id: co
                    required property var modelData
                    required property int index
                    readonly property alias blocos: rb
                    x: v.calha + index * v.lar; width: v.lar; height: area.height
                    Rectangle { visible: co.modelData.hoje && v.quantos > 1; anchors.fill: parent; color: Qt.rgba(52 / 255, 120 / 255, 246 / 255, Tema.escuro ? .08 : .04) }
                    Rectangle { visible: co.index > 0; width: 1; height: parent.height; color: v.risco }
                    MouseArea {
                        id: vazio
                        property real de: -1
                        property real ate: -1
                        property bool puxou: false
                        anchors.fill: parent; preventStealing: !Uso.dedo; acceptedButtons: Qt.LeftButton
                        function q(y) { return Math.max(0, Math.min(24, Math.round(y / v.hora * 4) / 4)) }
                        onPressed: (m) => { de = Math.floor(m.y / v.hora * 2) / 2; ate = de + 1; puxou = false }
                        onPositionChanged: (m) => { if (pressed && !Uso.dedo && (puxou || Math.abs(m.y - de * v.hora) > 14)) { puxou = true; ate = Math.max(de + .25, q(m.y)) } }
                        onReleased: { if (puxou) criar() }
                        onClicked: { v.jan.fecharCartao(); if (!puxou) v.jan.data = new Date(co.modelData.data) }
                        onDoubleClicked: criar()
                        function criar() { const a = new Date(co.modelData.data), z = new Date(co.modelData.data); a.setMinutes(de * 60); z.setMinutes(Math.min(24, ate) * 60); v.jan.novoEm(a, z); puxou = false }
                    }
                    Rectangle { visible: vazio.pressed && vazio.puxou; x: 3; width: parent.width - 8; y: vazio.de * v.hora; height: (vazio.ate - vazio.de) * v.hora; radius: 8; color: Qt.rgba(Tema.destaque.r, Tema.destaque.g, Tema.destaque.b, .2); border { width: 1.5; color: Tema.destaque } Texto { x: 8; y: 5; tamanho: 12; peso: 600; cor: Tema.destaque; text: v.texto(vazio.de) + " às " + v.texto(vazio.ate) } }
                    Repeater {
                        id: rb
                        model: co.modelData.eventos
                        delegate: Rectangle {
                            id: b
                            required property var modelData
                            readonly property var d: modelData
                            readonly property color base: d.cor
                            readonly property bool escolhido: v.jan.aberto && v.jan.aberto.uid === d.uid && v.jan.aberto.rid === d.rid
                            property real anda: 0
                            property real pe: 0
                            property int lado: 0
                            readonly property real de: d.de + anda
                            readonly property real ate: Math.max(d.ate + anda + pe, d.de + anda + .25)
                            readonly property real faixa: (co.width - 8) / d.colunas
                            z: mb.puxando || mp.pressed ? 50 : 1
                            x: 3 + d.coluna * faixa + lado * v.lar; width: faixa - 2; y: de * v.hora + 1; height: Math.max(20, (ate - de) * v.hora - 2); radius: Math.min(8, height / 3)
                            color: Tema.conteudo
                            Rectangle { anchors.fill: parent; radius: parent.radius; color: b.escolhido ? b.base : Qt.rgba(b.base.r, b.base.g, b.base.b, (Tema.escuro ? .28 : .16) + (mb.containsMouse ? .06 : 0)); clip: true
                                Rectangle { visible: !b.escolhido; x: 3; y: 4; width: 3; height: parent.height - 8; radius: 1.5; color: b.base } }
                            Texto { id: tb; x: 12; y: b.height < 34 ? b.height / 2 - height / 2 : 5; width: parent.width - 18; elide: Text.ElideRight; text: b.height < 34 ? b.d.titulo + ", " + v.texto(b.de) : b.d.titulo; tamanho: 12.5; peso: 600; cor: b.escolhido ? "#FFFFFF" : Tema.tx }
                            Texto { visible: b.height >= 34; x: 12; y: 21; width: parent.width - 18; elide: Text.ElideRight; text: v.texto(b.de) + " às " + v.texto(b.ate) + (b.height >= 34 && b.height < 54 && b.d.onde ? ", " + b.d.onde : ""); tamanho: 11.5; cor: b.escolhido ? "#FFFFFF" : Tema.tx62 }
                            Texto { visible: b.height >= 54 && !!b.d.onde; x: 12; y: 37; width: parent.width - 18; elide: Text.ElideRight; text: b.d.onde; tamanho: 11.5; cor: b.escolhido ? "#FFFFFF" : Tema.tx62 }
                            Accessible.role: Accessible.Button; Accessible.name: d.titulo + ", " + d.hora
                            MouseArea {
                                id: mb
                                property bool puxando: false
                                property real x0; property real y0
                                anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.LeftButton | Qt.RightButton; preventStealing: !Uso.dedo
                                onPressed: (m) => { const p = mapToItem(area, m.x, m.y); x0 = p.x; y0 = p.y }
                                onPositionChanged: (m) => {
                                    if (!(pressedButtons & Qt.LeftButton) || Uso.dedo || b.d.fixo || b.d.vemDeOntem || b.d.vaiAmanha) return
                                    const p = mapToItem(area, m.x, m.y)
                                    if (!puxando && Math.abs(p.x - x0) + Math.abs(p.y - y0) > 6) { puxando = true; v.jan.fecharCartao() }
                                    if (puxando) { b.anda = Math.max(-b.d.de, Math.min(24 - b.d.ate, Math.round((p.y - y0) / v.hora * 4) / 4)); b.lado = Math.max(-co.index, Math.min(v.quantos - 1 - co.index, Math.round((p.x - x0) / v.lar))) }
                                }
                                onReleased: { if (puxando) { puxando = false; if (b.anda || b.lado) { const a = new Date(v.dias[co.index + b.lado].data); a.setMinutes(Math.round(b.de * 60)); const i = a.getTime(); v.jan.porEm(b.d, i, i + (b.d.fim - b.d.ini), false) } b.anda = 0; b.lado = 0 } }
                                onCanceled: { puxando = false; b.anda = 0; b.lado = 0 }
                                onClicked: (m) => { if (m.button === Qt.RightButton) { ck.x = m.x; ck.y = m.y; v.jan.menuDe(ck, b.d, b) } else v.jan.abrirCartao(b.d, b) }
                                onDoubleClicked: if (!b.d.fixo) v.jan.editar(b.d)
                                Item { id: ck; width: 1; height: 1 }
                            }
                            MouseArea {   // o pé: muda a duração
                                id: mp
                                visible: !b.d.fixo && !b.d.vaiAmanha
                                anchors { left: parent.left; right: parent.right; bottom: parent.bottom } height: 7; cursorShape: Qt.SizeVerCursor; preventStealing: true
                                property real y0
                                onPressed: (m) => { y0 = mapToItem(area, 0, m.y).y }
                                onPositionChanged: (m) => { if (pressed) b.pe = Math.min(24 - b.d.ate, Math.max(b.d.de + .25 - b.d.ate, Math.round((mapToItem(area, 0, m.y).y - y0) / v.hora * 4) / 4)) }
                                onReleased: { if (b.pe) v.jan.porEm(b.d, b.d.ini, b.d.fim + b.pe * 3600000, false); b.pe = 0 }
                                onCanceled: b.pe = 0
                            }
                        }
                    }
                }
            }
            Item {   // agora
                id: agora
                readonly property int qual: { for (let i = 0; i < v.dias.length; ++i) if (v.dias[i].hoje) return i; return -1 }
                property real h: 0
                function acertar() { const d = new Date(); h = d.getHours() + d.getMinutes() / 60 }
                Component.onCompleted: acertar()
                Connections { target: Agenda; function onSeguirMudou() { agora.acertar() } }
                visible: qual >= 0; y: h * v.hora; z: 60
                Texto { width: v.calha - 10; horizontalAlignment: Text.AlignRight; y: -height / 2; text: v.texto(agora.h); tamanho: 11; peso: 700; cor: "#E5372B" }
                Rectangle { x: v.calha + agora.qual * v.lar - 4; y: -4; width: 8; height: 8; radius: 4; color: "#E5372B" }
                Rectangle { x: v.calha + agora.qual * v.lar; y: -1; width: v.lar; height: 2; radius: 1; color: "#E5372B" }
            }
        }
    }
    function texto(h) { const m = Math.round(h * 60); return Math.floor(m / 60) % 24 + ":" + String(m % 60).padStart(2, "0") }
}
