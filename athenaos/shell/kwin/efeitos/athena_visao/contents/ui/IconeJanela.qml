import org.kde.kirigami as Kirigami

// O ícone do app da janela
Kirigami.Icon {
    property var janela
    source: janela ? janela.icon : ""
}
