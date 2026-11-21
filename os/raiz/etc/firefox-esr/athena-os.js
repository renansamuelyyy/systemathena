// Athena OS: a extensão da Athena é local (não passa pela loja da Mozilla)
pref("xpinstall.signatures.required", false);
pref("browser.aboutwelcome.enabled", false);
pref("browser.shell.checkDefaultBrowser", false);
pref("sidebar.position_start", false);
pref("browser.tabs.inTitlebar", 1);
pref("toolkit.legacyUserProfileCustomizations.stylesheets", true);
pref("browser.toolbars.bookmarks.visibility", "never");
// Sem compositor de janelas (Openbox puro), uma janela com transparência (ARGB) mostra restos da tela enquanto carrega:
// o Firefox abria "lavado", com a Athena aparecendo por baixo. Janela sólida resolve.
pref("mozilla.widget.use-argb-visuals", false);
