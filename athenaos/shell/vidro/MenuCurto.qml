import QtQuick
import org.kde.plasma.extras as PlasmaExtras

// Menu do botão direito da barra e dos widgets: só com as opções da Athena (o do Plasma tinha "Remover Painel" e "Modo de edição").
// A caixa, as cores e os desenhos são os do menu da área de trabalho (apps/comum/menus.h).
//   menu.abrirEm(item, x, y, [{ id: "bloquear", texto: "Bloquear", desenho: "cadeado" }, "-", …])   →   onEscolhido: (id) => …
PlasmaExtras.Menu {
    id: menu
    signal escolhido(string id)
    property bool aberto: status === PlasmaExtras.Menu.Open
    property list<QtObject> itens
    readonly property Component modelo: Component { PlasmaExtras.MenuItem {} }
    function abrirEm(item, x, y, lista) {
        clearMenuItems(); for (const v of itens) v.destroy(); const novos = []
        for (const o of lista) {
            const i = modelo.createObject(menu, o === "-" ? { separator: true } : { text: o.texto })
            if (o !== "-") { const qual = o.id; if (o.desenho && i.action) i.action.objectName = "desenho:" + o.desenho; i.clicked.connect(() => menu.escolhido(qual)) }
            addMenuItem(i); novos.push(i)
        }
        itens = novos; visualParent = item; open(x, y)
    }
}
