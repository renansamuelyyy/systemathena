import QtQuick
import Athena.Musica.Pecas

// Lista de músicas de uma origem (todas, um álbum, uma lista, a fila…), com o que vier por cima dela como cabeçalho
ListView {
    id: v
    property var jan
    property string origem
    property alias modelo: fx
    property alias ordem: fx.ordem
    property alias contrario: fx.contrario
    property bool mostraCapa: false
    property bool mostraAlbum: false
    property bool pelaPosicao: true
    property bool arrumavel: false
    property string vazio: ""
    property real sobreY: -1
    property int escolhida: -1
    property int folga: 14
    clip: true; reuseItems: true; boundsBehavior: Flickable.StopAtBounds; cacheBuffer: 400
    model: Faixas { id: fx; origem: v.origem }
    function tocar(i) { Tocador.tocar(fx.ids(), i, v.origem) }
    function arrumar(de, y) { const para = Math.max(0, Math.min(count - 1, Math.floor((y - (headerItem ? headerItem.y + headerItem.height : 0)) / 42))); if (de !== para) { fx.mover(de, para); escolhida = para } }
    delegate: LinhaFaixa {
        width: v.width; folga: v.folga
        jan: v.jan; lista: v; mostraCapa: v.mostraCapa; mostraAlbum: v.mostraAlbum; pelaPosicao: v.pelaPosicao; arrumavel: v.arrumavel; escolhida: v.escolhida === index
        onTocar: v.tocar(index)
        onEscolher: { v.escolhida = index; v.forceActiveFocus() }
        onMenu: (de) => v.jan.menuDaFaixa(de, fid, v.origem, index)
    }
    Keys.onUpPressed: { escolhida = Math.max(0, escolhida - 1); positionViewAtIndex(escolhida, ListView.Contain) }
    Keys.onDownPressed: { escolhida = Math.min(count - 1, escolhida + 1); positionViewAtIndex(escolhida, ListView.Contain) }
    Keys.onReturnPressed: if (escolhida >= 0) tocar(escolhida)
    Keys.onDeletePressed: if (escolhida >= 0 && origem.startsWith("lista:")) Acervo.tirarDaLista(origem.slice(6), escolhida)
    Texto { visible: v.count === 0 && v.vazio !== ""; parent: v; anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: v.height * .3 } width: Math.min(parent.width - 60, 380); horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap; text: v.vazio; tamanho: 14; alturaLinha: 20; cor: Tema.tx62 }
    Rectangle { visible: v.sobreY >= 0; parent: v.contentItem; x: v.folga; width: v.width - 2 * v.folga; height: 2; radius: 1; color: Tema.destaque; z: 20; y: { const c = v.headerItem ? v.headerItem.y + v.headerItem.height : 0; return c + Math.max(0, Math.min(v.count, Math.round((v.sobreY - c) / 42))) * 42 - 1 } }
    Rolagem { alvo: v }
}
