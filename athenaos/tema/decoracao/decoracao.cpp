// Decoração das janelas da Athena OS.
// Medidas do desenho (1920 × 1080 a 100%): cantos de 22 px, botões de 13 px à direita
// (minimizar #FEBC2E, maximizar #28C840, fechar #FF5F57), 8 px entre eles, 14 px da borda,
// sombra 0 30px 80px + 0 8px 24px e contorno de 0,5 px.
#include <KDecoration3/DecoratedWindow>
#include <KDecoration3/Decoration>
#include <KDecoration3/DecorationButton>
#include <KDecoration3/DecorationButtonGroup>
#include <KDecoration3/DecorationSettings>
#include <KDecoration3/DecorationShadow>
#include <KPluginFactory>
#include <QImage>
#include <QHash>
#include <QPainter>
#include <QRegularExpression>
#include <QPainterPath>
#include <QCoreApplication>
#include <QTimer>
#include <cmath>
#include <malloc.h>
#include <memory>

namespace Athena
{
constexpr qreal RAIO = 22;
constexpr qreal ALTURA = 38;     // barra de título dos apps de terceiros (os apps da Athena desenham o próprio cabeçalho)
constexpr qreal BOTAO = 13;
constexpr qreal ESPACO = 8;
constexpr qreal MARGEM = 14;   // medido no desenho: 14 px do último botão até a borda

static bool escuro(const QColor &c) { return c.lightness() < 128; }

// desfoque gaussiano aproximado (3 passadas de caixa) só no canal alfa
static void desfocar(QImage &img, int raio)
{
    if (raio < 1) return;
    const int w = img.width(), h = img.height();
    std::vector<int> buf(std::max(w, h));
    for (int passo = 0; passo < 3; ++passo) {
        for (int y = 0; y < h; ++y) {
            auto *l = reinterpret_cast<QRgb *>(img.scanLine(y));
            for (int x = 0; x < w; ++x) buf[x] = qAlpha(l[x]);
            int soma = 0, n = 2 * raio + 1;
            for (int x = -raio; x <= raio; ++x) soma += buf[std::clamp(x, 0, w - 1)];
            for (int x = 0; x < w; ++x) {
                l[x] = qRgba(0, 0, 0, soma / n);
                soma += buf[std::min(x + raio + 1, w - 1)] - buf[std::max(x - raio, 0)];
            }
        }
        for (int x = 0; x < w; ++x) {
            for (int y = 0; y < h; ++y) buf[y] = qAlpha(reinterpret_cast<QRgb *>(img.scanLine(y))[x]);
            int soma = 0, n = 2 * raio + 1;
            for (int y = -raio; y <= raio; ++y) soma += buf[std::clamp(y, 0, h - 1)];
            for (int y = 0; y < h; ++y) {
                reinterpret_cast<QRgb *>(img.scanLine(y))[x] = qRgba(0, 0, 0, soma / n);
                soma += buf[std::min(y + raio + 1, h - 1)] - buf[std::max(y - raio, 0)];
            }
        }
    }
}

// camada de sombra: deslocamento y, desfoque (CSS), opacidade
static void camada(QImage &alvo, const QRectF &forma, qreal dy, qreal blur, qreal opac, const QColor &cor)
{
    QImage tmp(alvo.size(), QImage::Format_ARGB32_Premultiplied);
    tmp.fill(Qt::transparent);
    {
        QPainter p(&tmp);
        p.setRenderHint(QPainter::Antialiasing);
        p.setPen(Qt::NoPen);
        p.setBrush(QColor(0, 0, 0, 255));
        p.drawRoundedRect(forma.translated(0, dy), RAIO, RAIO);
    }
    desfocar(tmp, int(std::round(blur / 2)));  // CSS: sigma = blur/2; 3 passadas de caixa de raio r ≈ gauss de sigma r
    QPainter p(&alvo);
    QImage cor_img(alvo.size(), QImage::Format_ARGB32_Premultiplied);
    cor_img.fill(cor);
    {
        QPainter q(&cor_img);
        q.setCompositionMode(QPainter::CompositionMode_DestinationIn);
        q.drawImage(0, 0, tmp);
    }
    p.setOpacity(opac);
    p.drawImage(0, 0, cor_img);
}

// Título da janela sem o nome antigo do programa: "~ : bash — Konsole" vira "~ : bash"; "KCalc" vira "Calculadora"
static QString titulo(const QString &inteiro)
{
    static const QHash<QString, QString> nomes{
        {QStringLiteral("Konsole"), QStringLiteral("Terminal")}, {QStringLiteral("KWrite"), QStringLiteral("Editor de texto")},
        {QStringLiteral("Kate"), QStringLiteral("Editor de texto")}, {QStringLiteral("KCalc"), QStringLiteral("Calculadora")},
        {QStringLiteral("Elisa"), QStringLiteral("Música")}, {QStringLiteral("Haruna"), QStringLiteral("Vídeos")},
        {QStringLiteral("Marknote"), QStringLiteral("Notas")}, {QStringLiteral("KNotes"), QStringLiteral("Notas")},
        {QStringLiteral("Merkuro Calendar"), QStringLiteral("Calendário")}, {QStringLiteral("Falkon"), QStringLiteral("Navegador")},
        {QStringLiteral("Okular"), QStringLiteral("Leitor de PDF")}, {QStringLiteral("Discover"), QStringLiteral("Loja")},
        {QStringLiteral("Spectacle"), QStringLiteral("Captura de tela")}, {QStringLiteral("Monitor do sistema"), QStringLiteral("Monitor")},
        {QStringLiteral("System Monitor"), QStringLiteral("Monitor")}, {QStringLiteral("Cliente do KIO"), QStringLiteral("Athena")},
        {QStringLiteral("Portal"), QStringLiteral("Athena")}, {QStringLiteral("KDialog"), QStringLiteral("Athena")},
        {QStringLiteral("Dolphin"), QStringLiteral("Arquivos")}, {QStringLiteral("Configurações do sistema"), QStringLiteral("Configurações")},
        {QStringLiteral("Editor de partições KDE"), QStringLiteral("Unidades")}, {QStringLiteral("KDE Partition Manager"), QStringLiteral("Unidades")}};
    // "(não está respondendo)", "<2>"… que o próprio sistema põe no fim continuam
    static const QRegularExpression fim(QStringLiteral("^(.*?)((?: \\([^()]*\\)| <\\d+>)*)$"), QRegularExpression::DotMatchesEverythingOption);
    const QRegularExpressionMatch m = fim.match(inteiro);
    const QString t = m.captured(1), resto = m.captured(2);
    if (nomes.contains(t)) return nomes.value(t) + resto;
    for (const QString &sep : {QStringLiteral(" \u2014 "), QStringLiteral(" \u2013 "), QStringLiteral(" - ")}) {
        const int i = t.lastIndexOf(sep);
        if (i > 0 && nomes.contains(t.mid(i + sep.size()))) return t.left(i) + resto;
    }
    return inteiro;
}

class Botao : public KDecoration3::DecorationButton
{
    Q_OBJECT
public:
    Botao(KDecoration3::DecorationButtonType tipo, KDecoration3::Decoration *dec, QObject *pai)
        : KDecoration3::DecorationButton(tipo, dec, pai)
    {
        setGeometry(QRectF(0, 0, BOTAO, BOTAO));
        connect(this, &DecorationButton::hoveredChanged, this, [this] { update(); });
    }
    static Botao *criar(KDecoration3::DecorationButtonType tipo, KDecoration3::Decoration *dec, QObject *pai)
    {
        switch (tipo) {
        case KDecoration3::DecorationButtonType::Minimize:
        case KDecoration3::DecorationButtonType::Maximize:
        case KDecoration3::DecorationButtonType::Close:
            return new Botao(tipo, dec, pai);
        default:
            return nullptr;
        }
    }
    void paint(QPainter *p, const QRectF &) override
    {
        auto dec = decoration();
        const auto *w = dec->window();
        const bool ativo = w->isActive();
        const bool esc = escuro(w->color(KDecoration3::ColorGroup::Active, KDecoration3::ColorRole::TitleBar));
        QColor cor;
        switch (type()) {
        case KDecoration3::DecorationButtonType::Minimize: cor = QColor(0xFE, 0xBC, 0x2E); break;
        case KDecoration3::DecorationButtonType::Maximize: cor = QColor(0x28, 0xC8, 0x40); break;
        default: cor = QColor(0xFF, 0x5F, 0x57); break;
        }
        if (!ativo && !isHovered()) cor = esc ? QColor(0x4A, 0x4C, 0x55) : QColor(0xD8, 0xD9, 0xDD);
        if (isPressed()) cor = cor.darker(118);
        const QRectF r = geometry();
        p->save();
        p->setRenderHint(QPainter::Antialiasing);
        p->setPen(Qt::NoPen);
        p->setBrush(cor);
        p->drawEllipse(r);
        p->setPen(QPen(QColor(0, 0, 0, 31), 0.5));   // contorno 0,5 px rgba(0,0,0,.12)
        p->setBrush(Qt::NoBrush);
        p->drawEllipse(r.adjusted(0.25, 0.25, -0.25, -0.25));
        if (isHovered()) {   // símbolo ao passar o mouse
            p->setPen(QPen(QColor(0, 0, 0, 140), 1.4, Qt::SolidLine, Qt::RoundCap));
            const QPointF c = r.center();
            const qreal k = 3.2;
            switch (type()) {
            case KDecoration3::DecorationButtonType::Minimize: p->drawLine(QPointF(c.x() - k, c.y()), QPointF(c.x() + k, c.y())); break;
            case KDecoration3::DecorationButtonType::Maximize:
                p->drawLine(QPointF(c.x() - k, c.y()), QPointF(c.x() + k, c.y()));
                p->drawLine(QPointF(c.x(), c.y() - k), QPointF(c.x(), c.y() + k));
                break;
            default:
                p->drawLine(QPointF(c.x() - k * .8, c.y() - k * .8), QPointF(c.x() + k * .8, c.y() + k * .8));
                p->drawLine(QPointF(c.x() + k * .8, c.y() - k * .8), QPointF(c.x() - k * .8, c.y() + k * .8));
            }
        }
        p->restore();
    }
};

class Decoracao : public KDecoration3::Decoration
{
    Q_OBJECT
public:
    explicit Decoracao(QObject *pai = nullptr, const QVariantList &args = QVariantList())
        : KDecoration3::Decoration(pai, args)
    {
    }

    bool init() override
    {
        // esta peça roda dentro do KWin: uma vez, com tudo já aberto, a memória que sobrou da entrada volta para o sistema
        static const bool umaVez = [] { for (int t : {20, 60}) QTimer::singleShot(t * 1000, qApp, [] { malloc_trim(0); }); return true; }();
        Q_UNUSED(umaVez)
        auto *w = window();
        m_direita = new KDecoration3::DecorationButtonGroup(KDecoration3::DecorationButtonGroup::Position::Right, this, &Botao::criar);
        m_direita->setSpacing(ESPACO);
        const auto atualizar = [this] { recalcular(); };
        connect(w, &KDecoration3::DecoratedWindow::widthChanged, this, atualizar);
        connect(w, &KDecoration3::DecoratedWindow::maximizedChanged, this, atualizar);
        connect(w, &KDecoration3::DecoratedWindow::activeChanged, this, [this] { update(); });
        connect(w, &KDecoration3::DecoratedWindow::captionChanged, this, [this] { update(); });
        connect(w, &KDecoration3::DecoratedWindow::paletteChanged, this, [this] { m_sombraEscura = -1; recalcular(); });
        recalcular();
        return true;
    }

    void paint(QPainter *p, const QRectF &) override
    {
        auto *w = window();
        const bool max = w->isMaximized();
        const QColor fundo = w->color(KDecoration3::ColorGroup::Active, KDecoration3::ColorRole::TitleBar);
        QColor texto = w->color(w->isActive() ? KDecoration3::ColorGroup::Active : KDecoration3::ColorGroup::Inactive,
                                KDecoration3::ColorRole::Foreground);
        const QRectF barra(0, 0, w->width(), ALTURA);
        p->save();
        p->setRenderHint(QPainter::Antialiasing);
        p->setPen(Qt::NoPen);
        p->setBrush(fundo);
        if (max) {
            p->drawRect(barra);
        } else {
            QPainterPath c;
            c.moveTo(0, ALTURA);
            c.lineTo(0, RAIO);
            c.arcTo(QRectF(0, 0, 2 * RAIO, 2 * RAIO), 180, -90);
            c.lineTo(barra.width() - RAIO, 0);
            c.arcTo(QRectF(barra.width() - 2 * RAIO, 0, 2 * RAIO, 2 * RAIO), 90, -90);
            c.lineTo(barra.width(), ALTURA);
            c.closeSubpath();
            p->drawPath(c);
        }
        QFont f(QStringLiteral("Inter"));
        f.setPixelSize(13);
        f.setWeight(QFont::DemiBold);
        p->setFont(f);
        p->setPen(texto);
        // título centrado na janela inteira (como no desenho); se for comprido, encolhe por igual dos dois lados
        // para nunca passar por cima dos botões
        const qreal livreDireita = barra.width() - m_direita->geometry().left() + MARGEM;
        const qreal folga = std::max(livreDireita, MARGEM + 2);
        const QRectF areaTitulo(folga, 0, std::max<qreal>(0, barra.width() - 2 * folga), ALTURA);
        p->drawText(areaTitulo, Qt::AlignHCenter | Qt::AlignVCenter,
                    p->fontMetrics().elidedText(titulo(w->caption()), Qt::ElideRight, int(areaTitulo.width())));
        p->restore();
        m_direita->paint(p, barra);
    }

private:
    void recalcular()
    {
        auto *w = window();
        const bool max = w->isMaximized();
        setBorders(QMarginsF(0, ALTURA, 0, 0));
        setResizeOnlyBorders(max ? QMarginsF() : QMarginsF(5, 5, 5, 5));
        setTitleBar(QRectF(0, 0, w->width(), ALTURA));
        m_direita->setPos(QPointF(std::round(w->width() - MARGEM - m_direita->geometry().width()), std::floor((ALTURA - BOTAO) / 2)));   // pixel inteiro: sem meia-borda borrada
#ifdef ATHENA_TEM_RAIO
        setBorderRadius(max ? KDecoration3::BorderRadius() : KDecoration3::BorderRadius(RAIO));
#endif
        const bool esc = escuro(w->color(KDecoration3::ColorGroup::Active, KDecoration3::ColorRole::TitleBar));
        if (m_sombraEscura != int(esc)) {
            m_sombraEscura = int(esc);
            setShadow(criarSombra(esc));
        }
        update();
    }

    static std::shared_ptr<KDecoration3::DecorationShadow> criarSombra(bool esc)
    {
        // padding = alcance da sombra maior (deslocamento 30 + desfoque 80)
        const int pe = 80, pt = 50, pb = 110;
        const int miolo = int(2 * RAIO + 2 * 100);   // miolo grande: a sombra não perde força no centro esticado
        const QSize tam(pe * 2 + miolo, pt + pb + miolo);
        QImage img(tam, QImage::Format_ARGB32_Premultiplied);
        img.fill(Qt::transparent);
        const QRectF forma(pe, pt, miolo, miolo);
        const QColor azulado = esc ? QColor(0, 0, 0) : QColor(20, 25, 50);
        camada(img, forma, 30, 80, esc ? .55 : .30, azulado);
        camada(img, forma, 8, 24, esc ? .35 : .14, azulado);
        {
            QPainter p(&img);
            p.setRenderHint(QPainter::Antialiasing);
            p.setPen(QPen(esc ? QColor(255, 255, 255, 31) : QColor(0, 0, 0, 31), 1.0));
            p.setBrush(Qt::NoBrush);
            p.drawRoundedRect(forma.adjusted(-0.5, -0.5, 0.5, 0.5), RAIO + .5, RAIO + .5);
            // o miolo fica vazio: a janela cobre
            p.setCompositionMode(QPainter::CompositionMode_Clear);
            p.setPen(Qt::NoPen);
            p.setBrush(Qt::black);
            p.drawRoundedRect(forma, RAIO, RAIO);
        }
        auto s = std::make_shared<KDecoration3::DecorationShadow>();
        s->setShadow(img);
        s->setPadding(QMarginsF(pe, pt, pe, pb));
        s->setInnerShadowRect(QRectF(forma.center(), QSizeF(1, 1)));
        return s;
    }

    KDecoration3::DecorationButtonGroup *m_direita = nullptr;
    int m_sombraEscura = -1;
};
} // namespace Athena

K_PLUGIN_FACTORY_WITH_JSON(AthenaDecoracaoFactory, "athena.json", registerPlugin<Athena::Decoracao>();)

#include "decoracao.moc"
