// Disposição inicial da Athena OS: só a barra do topo (a doca é um componente à parte, athena-doca).
var telas = desktopsForActivity(currentActivity());
for (var i = 0; i < telas.length; i++) {
    telas[i].wallpaperPlugin = "org.kde.image";
    telas[i].currentConfigGroup = ["Wallpaper", "org.kde.image", "General"];
    telas[i].writeConfig("Image", "file:///usr/share/wallpapers/AthenaFloresta/");
}
var barra = new Panel;
barra.location = "top";
barra.height = 30;
barra.floating = false;
barra.hiding = "none";
barra.alignment = "left";
barra.addWidget("org.athena.barra");
barra.addWidget("org.athena.doca");   // não ocupa espaço: a doca é uma janela própria embaixo da tela
