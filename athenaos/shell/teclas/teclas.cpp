// Teclas lentas: a tecla só vale depois de ficar apertada um instante (kaccessrc [Keyboard] SlowKeys, SlowKeysDelay).
// Ponteiro pelo teclado numérico (kaccessrc [Mouse] MouseKeys): 1 a 9 movem, 5 clica, + clica duas vezes, 0 segura, vírgula solta,
// / * - escolhem o botão esquerdo, do meio ou o direito.
#include <kwin/core/inputdevice.h>
#include <kwin/input.h>
#include <kwin/input_event.h>
#include <kwin/plugin.h>

#include <KConfigGroup>
#include <KConfigWatcher>
#include <KSharedConfig>
#include <QHash>
#include <QTimer>
#include <cmath>
#include <linux/input-event-codes.h>

using namespace std::chrono;

class TecladoDaAthena : public KWin::InputDevice
{
    Q_OBJECT
public:
    QString name() const override { return QStringLiteral("Athena: teclas"); }
    bool isEnabled() const override { return true; }
    void setEnabled(bool) override {}
    bool isKeyboard() const override { return true; }
    bool isPointer() const override { return true; }
    bool isTouchpad() const override { return false; }
    bool isTouch() const override { return false; }
    bool isTabletTool() const override { return false; }
    bool isTabletPad() const override { return false; }
    bool isTabletModeSwitch() const override { return false; }
    bool isLidSwitch() const override { return false; }
};

class AthenaTeclas : public KWin::Plugin, public KWin::InputEventFilter
{
    Q_OBJECT
public:
    AthenaTeclas() : KWin::InputEventFilter(KWin::InputFilterOrder::BounceKeys)
    {
        m_config = KConfigWatcher::create(KSharedConfig::openConfig(QStringLiteral("kaccessrc")));
        connect(m_config.data(), &KConfigWatcher::configChanged, this, &AthenaTeclas::ler);
        m_passo.setInterval(16);
        connect(&m_passo, &QTimer::timeout, this, &AthenaTeclas::mover);
        ler();
    }
    ~AthenaTeclas() override { desligar(); }

    bool keyboardKey(KWin::KeyboardKeyEvent *e) override
    {
        if (e->device == &m_nosso) return false;
        if (m_ponteiro && doPonteiro(e)) return true;
        if (!m_lentas) return false;
        // Ctrl, Shift, Alt e Meta valem na hora: sozinhas não escrevem nada
        switch (e->key) { case Qt::Key_Control: case Qt::Key_Shift: case Qt::Key_Alt: case Qt::Key_AltGr: case Qt::Key_Meta: case Qt::Key_CapsLock: case Qt::Key_NumLock: return false; default: break; }
        const quint32 k = e->nativeScanCode;
        switch (e->state) {
        case KWin::KeyboardKeyState::Pressed: {
            auto *t = new QTimer(this); t->setSingleShot(true);
            connect(t, &QTimer::timeout, this, [this, k, t] { t->deleteLater(); m_esperando.remove(k); m_valendo.insert(k); Q_EMIT m_nosso.keyChanged(k, KWin::KeyboardKeyState::Pressed, agora(), &m_nosso); });
            if (QTimer *velho = m_esperando.take(k)) velho->deleteLater();
            m_esperando.insert(k, t); t->start(m_demora);
            return true;
        }
        case KWin::KeyboardKeyState::Released:
            if (QTimer *t = m_esperando.take(k)) { t->deleteLater(); return true; }          // soltou cedo: não valeu
            if (m_valendo.remove(k)) { Q_EMIT m_nosso.keyChanged(k, KWin::KeyboardKeyState::Released, agora(), &m_nosso); return true; }
            return false;
        default: return m_esperando.contains(k);                                              // repetição antes de valer
        }
    }

private:
    static microseconds agora() { return duration_cast<microseconds>(steady_clock::now().time_since_epoch()); }

    void ler()
    {
        const KConfigGroup t = m_config->config()->group(QStringLiteral("Keyboard")), m = m_config->config()->group(QStringLiteral("Mouse"));
        const bool lentas = t.readEntry("SlowKeys", false), ponteiro = m.readEntry("MouseKeys", false);
        m_demora = std::clamp(t.readEntry("SlowKeysDelay", 500), 100, 2000);
        if (lentas == m_lentas && ponteiro == m_ponteiro) return;
        const bool antes = m_lentas || m_ponteiro;
        m_lentas = lentas; m_ponteiro = ponteiro;
        soltarTudo();
        if (!antes && (lentas || ponteiro)) { KWin::input()->addInputDevice(&m_nosso); KWin::input()->installInputEventFilter(this); m_dentro = true; }
        else if (antes && !lentas && !ponteiro) desligar();
    }
    void desligar()
    {
        if (!m_dentro || !KWin::input()) return;
        soltarTudo(); KWin::input()->uninstallInputEventFilter(this); KWin::input()->removeInputDevice(&m_nosso); m_dentro = false;
    }
    void soltarTudo()
    {
        for (QTimer *t : std::as_const(m_esperando)) t->deleteLater();
        m_esperando.clear();
        for (quint32 k : std::as_const(m_valendo)) Q_EMIT m_nosso.keyChanged(k, KWin::KeyboardKeyState::Released, agora(), &m_nosso);
        m_valendo.clear();
        if (m_segurando || m_clicando) botao(false);
        m_segurando = m_clicando = false; m_dir.clear(); m_passo.stop();
    }

    // ── o ponteiro pelo teclado numérico
    void botao(bool apertado) { Q_EMIT m_nosso.pointerButtonChanged(m_botao, apertado ? KWin::PointerButtonState::Pressed : KWin::PointerButtonState::Released, agora(), &m_nosso); Q_EMIT m_nosso.pointerFrame(&m_nosso); }
    bool doPonteiro(KWin::KeyboardKeyEvent *e)
    {
        static const QHash<quint32, QPoint> dirs{{KEY_KP1, {-1, 1}}, {KEY_KP2, {0, 1}}, {KEY_KP3, {1, 1}}, {KEY_KP4, {-1, 0}}, {KEY_KP6, {1, 0}}, {KEY_KP7, {-1, -1}}, {KEY_KP8, {0, -1}}, {KEY_KP9, {1, -1}}};
        const quint32 k = e->nativeScanCode; const bool aperta = e->state == KWin::KeyboardKeyState::Pressed, solta = e->state == KWin::KeyboardKeyState::Released;
        if (const auto d = dirs.constFind(k); d != dirs.constEnd()) {
            if (aperta) { m_dir.insert(k, *d); if (!m_passo.isActive()) { m_quadros = 0; mover(); m_passo.start(); } }
            else if (solta) { m_dir.remove(k); if (m_dir.isEmpty()) m_passo.stop(); }
            return true;
        }
        switch (k) {
        case KEY_KP5:
            if (aperta && m_segurando) { botao(false); m_segurando = false; }        // solta o que estava segurando
            else if (aperta && !m_clicando) { m_clicando = true; botao(true); }
            else if (solta && m_clicando) { m_clicando = false; botao(false); }
            return true;
        case KEY_KPPLUS: if (aperta) for (int i = 0; i < 2; ++i) { botao(true); botao(false); } return true;
        case KEY_KP0: if (aperta && !m_segurando) { m_segurando = true; botao(true); } return true;
        case KEY_KPDOT: case KEY_KPCOMMA: if (aperta && m_segurando) { botao(false); m_segurando = false; } return true;
        case KEY_KPSLASH: m_botao = BTN_LEFT; return true;
        case KEY_KPASTERISK: m_botao = BTN_MIDDLE; return true;
        case KEY_KPMINUS: m_botao = BTN_RIGHT; return true;
        default: return false;
        }
    }
    void mover()
    {
        // um toque anda 1 ponto; segurando, começa devagar e chega a uns 900 pontos por segundo depois de 1,2 s
        QPoint d; for (const QPoint &p : std::as_const(m_dir)) d += p;
        const double t = m_quadros++ * .016, v = m_quadros == 1 ? 1. : t < .25 ? 0. : std::min(14., .6 + 13.4 * std::pow(std::min(1., (t - .25) / 1.2), 2.));
        if (v <= 0 || d.isNull()) return;
        const double n = std::hypot(d.x(), d.y());
        const QPointF q(d.x() / n * v, d.y() / n * v);
        Q_EMIT m_nosso.pointerMotion(q, q, agora(), &m_nosso);
        Q_EMIT m_nosso.pointerFrame(&m_nosso);
    }

    KConfigWatcher::Ptr m_config;
    TecladoDaAthena m_nosso;
    bool m_lentas = false, m_ponteiro = false, m_dentro = false, m_segurando = false, m_clicando = false;
    int m_demora = 500, m_quadros = 0;
    quint32 m_botao = BTN_LEFT;
    QHash<quint32, QTimer *> m_esperando;
    QSet<quint32> m_valendo;
    QHash<quint32, QPoint> m_dir;
    QTimer m_passo;
};

class KWIN_EXPORT FabricaTeclas : public KWin::PluginFactory
{
    Q_OBJECT
    Q_PLUGIN_METADATA(IID PluginFactory_iid FILE "metadata.json")
    Q_INTERFACES(KWin::PluginFactory)
public:
    std::unique_ptr<KWin::Plugin> create() const override { return std::make_unique<AthenaTeclas>(); }
};

#include "teclas.moc"
