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
barra.addWidget("org.athena.marca");
barra.addWidget("org.kde.plasma.appmenu");
barra.addWidget("org.kde.plasma.panelspacer");
barra.addWidget("org.athena.estado");
barra.addWidget("org.athena.relogio");
