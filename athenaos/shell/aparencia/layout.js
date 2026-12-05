// Disposição inicial da Athena OS: só a barra do topo (a doca é um componente à parte, athena-doca).
var telas = desktopsForActivity(currentActivity());
for (var i = 0; i < telas.length; i++) {
    telas[i].wallpaperPlugin = "org.kde.image";
    telas[i].currentConfigGroup = ["Wallpaper", "org.kde.image", "General"];
    telas[i].writeConfig("Image", "file:///usr/share/wallpapers/AthenaFloresta/");
    // ícones da área de trabalho como no desenho: no canto de cima à direita, em coluna, 64 px
    telas[i].currentConfigGroup = ["General"];
    telas[i].writeConfig("alignment", 1);
    telas[i].writeConfig("arrangement", 1);
    telas[i].writeConfig("iconSize", 4);
    // widgets do desenho: grade a 24 px da esquerda e 50 px do topo (o widget se ajusta ao pixel sozinho)
    telas[i].addWidget("org.athena.widgets", 4, 4, 400, 620);   // (0, 0) o Plasma trata como "sem posição"
}
var barra = new Panel;
barra.location = "top";
barra.height = 30;
barra.floating = false;
barra.hiding = "none";
barra.alignment = "left";
barra.addWidget("org.athena.barra");
barra.addWidget("org.athena.doca");   // não ocupa espaço: a doca é uma janela própria embaixo da tela
