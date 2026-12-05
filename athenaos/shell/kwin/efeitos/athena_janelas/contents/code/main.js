/*
    Janelas da Athena: abrir e fechar janelas.
    Abrir: a janela cresce saindo do ícone do app na doca (onde o clique foi) até o lugar dela, como no desenho.
    Se o app não foi aberto pela doca (menu, atalho, outro app), cresce do próprio lugar, de leve.
    Fechar: diminui um pouco e some. Minimizar fica com a Lâmpada Mágica do KWin (vai até o ícone da doca).
    Baseado no efeito "Scale" do KWin (GPL-2.0-or-later).
*/
"use strict";

const naoAnimar = [
    "ksmserver ksmserver", "ksmserver-logout-greeter ksmserver-logout-greeter", "ksplashqml ksplashqml",
    "spectacle spectacle", "spectacle org.kde.spectacle",
];
const DOCA = 96;          // a doca ocupa a faixa de baixo da tela (ícones + folga)

class JanelasAthena {
    constructor() {
        effect.configChanged.connect(this.lerConfig.bind(this));
        effect.animationEnded.connect(this.limpar.bind(this));
        effects.windowAdded.connect(this.abriu.bind(this));
        effects.windowClosed.connect(this.fechou.bind(this));
        effects.windowDataChanged.connect(this.dadosMudaram.bind(this));
        this.lerConfig();
    }

    lerConfig() {
        this.tAbrir = animationTime(effect.readConfig("DuracaoAbrir", 320) || 320);
        this.tFechar = animationTime(effect.readConfig("DuracaoFechar", 180) || 180);
    }

    static animar(w) {
        if (w.windowClass == "plasmashell plasmashell" || w.windowClass == "plasmashell org.kde.plasmashell")
            return w.hasDecoration;
        if (naoAnimar.indexOf(w.windowClass) != -1) return false;
        if (w.hasDecoration) return true;
        if (w.popupWindow || w.lockScreen || w.outline || !w.managed) return false;
        return w.normalWindow || w.dialog;
    }

    // de onde a janela sai: o ícone dela na doca, se o KWin já sabe onde é; senão, o clique na doca
    origem(w) {
        const g = w.iconGeometry;
        if (g && g.width > 0 && g.height > 0) return { x: g.x + g.width / 2, y: g.y + g.height / 2, doca: true };
        const tela = effects.virtualScreenGeometry, c = effects.cursorPos;
        if (c.y >= tela.y + tela.height - DOCA) return { x: c.x, y: c.y, doca: true };
        return { doca: false };
    }

    reforcar(w, sim) {
        w.setData(Effect.WindowForceBackgroundContrastRole, sim ? true : null);
        w.setData(Effect.WindowForceBlurRole, sim ? true : null);
    }
    limpar(w) { this.reforcar(w, false); }

    abriu(w) {
        if (effects.hasActiveFullScreenEffect || !JanelasAthena.animar(w) || !w.visible) return;
        if (effect.isGrabbed(w, Effect.WindowAddedGrabRole)) return;
        this.reforcar(w, true);
        const o = this.origem(w);
        if (o.doca && !w.dialog) {
            const g = w.geometry;
            const dx = o.x - (g.x + g.width / 2), dy = o.y - (g.y + g.height / 2);
            const e = Math.max(54 / Math.max(g.width, g.height), 0.06);
            w.athenaAbrir = animate({
                window: w,
                curve: QEasingCurve.OutCubic,
                duration: this.tAbrir,
                animations: [
                    { type: Effect.Scale, from: { value1: e, value2: e }, to: { value1: 1, value2: 1 } },
                    { type: Effect.Translation, from: { value1: dx, value2: dy }, to: { value1: 0, value2: 0 } },
                    { type: Effect.Opacity, from: 0, to: 1, curve: QEasingCurve.OutQuad, duration: Math.round(this.tAbrir * 0.55) }
                ]
            });
        } else {
            w.athenaAbrir = animate({
                window: w,
                curve: QEasingCurve.OutCubic,
                duration: Math.round(this.tAbrir * 0.75),
                animations: [
                    { type: Effect.Scale, from: { value1: 0.9, value2: 0.9 } },
                    { type: Effect.Opacity, from: 0 }
                ]
            });
        }
    }

    fechou(w) {
        if (effects.hasActiveFullScreenEffect || !JanelasAthena.animar(w)) return;
        if (!w.visible || w.skipsCloseAnimation) return;
        if (effect.isGrabbed(w, Effect.WindowClosedGrabRole)) return;
        if (w.athenaAbrir) { cancel(w.athenaAbrir); delete w.athenaAbrir; }
        this.reforcar(w, true);
        w.athenaFechar = animate({
            window: w,
            curve: QEasingCurve.InCubic,
            duration: this.tFechar,
            animations: [
                { type: Effect.Scale, to: { value1: 0.92, value2: 0.92 } },
                { type: Effect.Opacity, to: 0 }
            ]
        });
    }

    dadosMudaram(w, papel) {
        if (papel == Effect.WindowAddedGrabRole && w.athenaAbrir && effect.isGrabbed(w, papel)) {
            cancel(w.athenaAbrir); delete w.athenaAbrir; this.reforcar(w, false);
        } else if (papel == Effect.WindowClosedGrabRole && w.athenaFechar && effect.isGrabbed(w, papel)) {
            cancel(w.athenaFechar); delete w.athenaFechar; this.reforcar(w, false);
        }
    }
}

new JanelasAthena();
