#include "imagens.h"
#include <QColorSpace>
#include <QCryptographicHash>
#include <QDir>
#include <QImageReader>
#include <QPainter>
#include <QPainterPath>
#include <QSaveFile>
#include <QUrl>
#include <algorithm>
#include <atomic>
#include <cmath>
#include "biblioteca.h"
#include "video.h"

QImage lerImagem(const QString &caminho, const QSize &cabe)
{
    QImageReader r(caminho);
    r.setAutoTransform(true);
    r.setAllocationLimit(1024);
    const QSize t = r.size();
    if (!cabe.isEmpty() && t.isValid()) {
        QSize alvo = cabe;
        if (r.transformation() & QImageIOHandler::TransformationRotate90) alvo.transpose();
        const bool vetor = r.format().startsWith("svg");
        if (vetor || t.width() > alvo.width() || t.height() > alvo.height()) r.setScaledSize(t.scaled(alvo, Qt::KeepAspectRatio).expandedTo(QSize(1, 1)));
    }
    QImage i = r.read();
    if (i.isNull()) {        // extensão errada (um .jpg que é .png): deixa o conteúdo dizer
        QImageReader s(caminho);
        s.setDecideFormatFromContent(true);
        s.setAutoTransform(true);
        s.setAllocationLimit(1024);
        i = s.read();
    }
    if (!i.isNull() && !cabe.isEmpty() && (i.width() > cabe.width() || i.height() > cabe.height())) i = i.scaled(cabe, Qt::KeepAspectRatio, Qt::SmoothTransformation);
    // cores no padrão da tela (fotos de iPhone vêm em P3)
    if (i.colorSpace().isValid() && i.colorSpace() != QColorSpace(QColorSpace::SRgb)) i.convertToColorSpace(QColorSpace(QColorSpace::SRgb));
    return i;
}

QImage miniatura(const QString &caminho, qint64 mtime, bool video)
{
    static const QString pasta = [] { const QString p = Biblioteca::pastaCache() + QStringLiteral("/mini"); QDir().mkpath(p); return p; }();
    const QString nome = pasta + QLatin1Char('/') + QString::fromLatin1(QCryptographicHash::hash((caminho + QLatin1Char('|') + QString::number(mtime)).toUtf8(), QCryptographicHash::Md5).toHex());
    QImage i;
    if (i.load(nome, "JPG") || i.load(nome + QLatin1Char('a'), "PNG")) return i;
    i = video ? quadroVideo(caminho, 512) : lerImagem(caminho, QSize(512, 512));
    if (i.isNull()) return i;
    const bool alfa = i.hasAlphaChannel();
    QSaveFile f(alfa ? nome + QLatin1Char('a') : nome);
    if (f.open(QIODevice::WriteOnly)) { if (i.save(&f, alfa ? "PNG" : "JPG", alfa ? -1 : 86)) f.commit(); else f.cancelWriting(); }
    return i;
}

quint64 impressao(const QImage &img)
{
    if (img.isNull()) return 0;
    const QImage p = img.convertToFormat(QImage::Format_RGB32).scaled(9, 8, Qt::IgnoreAspectRatio, Qt::SmoothTransformation).convertToFormat(QImage::Format_Grayscale8);
    quint64 h = 0; int iguais = 0;
    for (int y = 0; y < 8; ++y) {
        const uchar *l = p.constScanLine(y);
        for (int x = 0; x < 8; ++x) { h = h << 1 | (l[x] > l[x + 1]); iguais += std::abs(l[x] - l[x + 1]) < 2; }
    }
    return iguais > 40 ? 0 : h;     // quase lisa (tela branca, céu): não dá para comparar com segurança
}

quint32 tomDaFoto(const QImage &img)
{
    if (img.isNull()) return 0;
    const QImage p = img.convertToFormat(QImage::Format_RGB32).scaled(32, 32, Qt::IgnoreAspectRatio, Qt::SmoothTransformation);
    int r = 0, g = 0, b = 0, c = 0;
    for (int y = 0; y < 32; ++y) { const QRgb *l = reinterpret_cast<const QRgb *>(p.constScanLine(y)); for (int x = 0; x < 32; ++x) { const int R = qRed(l[x]), G = qGreen(l[x]), B = qBlue(l[x]); r += R; g += G; b += B; c += std::max({R, G, B}) - std::min({R, G, B}); } }
    return quint32(r / 1024) << 24 | quint32(g / 1024) << 16 | quint32(b / 1024) << 8 | quint32(c / 1024);
}

QVariantList coresDaFoto(const Foto &f)
{
    const QImage m = miniatura(f.caminho, f.mtime, f.video);
    if (m.isNull()) return {};
    const QImage p = m.convertToFormat(QImage::Format_RGB32).scaled(48, 48, Qt::IgnoreAspectRatio, Qt::SmoothTransformation);
    struct C { double r, g, b; };
    std::vector<C> v;
    for (int y = 0; y < p.height(); ++y) { const QRgb *l = reinterpret_cast<const QRgb *>(p.constScanLine(y)); for (int x = 0; x < p.width(); ++x) v.push_back({double(qRed(l[x])), double(qGreen(l[x])), double(qBlue(l[x]))}); }
    const auto dist = [](const C &a, const C &b) { return 2 * (a.r - b.r) * (a.r - b.r) + 4 * (a.g - b.g) * (a.g - b.g) + 3 * (a.b - b.b) * (a.b - b.b); };
    // cinco grupos: o primeiro é a média; os outros começam no ponto mais longe dos que já existem
    std::vector<C> k{v[v.size() / 2]};
    while (k.size() < 5) {
        double pior = -1; C c{};
        for (const C &x : v) { double d = 1e18; for (const C &q : k) d = std::min(d, dist(x, q)); if (d > pior) { pior = d; c = x; } }
        k.push_back(c);
    }
    std::vector<int> n(5);
    for (int volta = 0; volta < 10; ++volta) {
        std::vector<C> s(5, C{0, 0, 0});
        std::fill(n.begin(), n.end(), 0);
        for (const C &x : v) {
            int q = 0; double d = 1e18;
            for (int i = 0; i < 5; ++i) if (const double e = dist(x, k[i]); e < d) { d = e; q = i; }
            s[q].r += x.r; s[q].g += x.g; s[q].b += x.b; ++n[q];
        }
        for (int i = 0; i < 5; ++i) if (n[i]) k[i] = {s[i].r / n[i], s[i].g / n[i], s[i].b / n[i]};
    }
    std::vector<int> o{0, 1, 2, 3, 4};
    std::sort(o.begin(), o.end(), [&](int a, int b) { return n[a] > n[b]; });
    QVariantList r;
    for (int i : o) if (n[i] > int(v.size()) / 60)
        r << QVariantMap{{QStringLiteral("cor"), QColor(int(k[i].r), int(k[i].g), int(k[i].b)).name().toUpper()}, {QStringLiteral("peso"), std::max(.08, double(n[i]) / v.size())}};
    return r;
}

// três passadas de média (≈ gaussiano)
QImage desfocar(const QImage &img, int raio)
{
    QImage a = img.convertToFormat(QImage::Format_RGB32);
    const int w = a.width(), h = a.height();
    std::vector<int> l(std::max(w, h) * 3);
    const auto passar = [&](auto pega, int n) {
        for (int c = 0; c < 3; ++c) {
            const auto ler = [&](int i) { return int(pega(std::clamp(i, 0, n - 1))[c]); };
            int s = 0;
            for (int i = -raio; i <= raio; ++i) s += ler(i);
            for (int i = 0; i < n; ++i) { l[i] = s / (2 * raio + 1); s += ler(i + raio + 1) - ler(i - raio); }
            for (int i = 0; i < n; ++i) pega(i)[c] = uchar(l[i]);
        }
    };
    for (int v = 0; v < 3; ++v) {
        for (int y = 0; y < h; ++y) { uchar *b = a.scanLine(y); passar([&](int x) { return b + 4 * x; }, w); }
        uchar *b = a.bits(); const qsizetype p = a.bytesPerLine();
        for (int x = 0; x < w; ++x) passar([&](int y) { return b + y * p + 4 * x; }, h);
    }
    return a;
}

static QString endereco(const char *tipo, const QString &meio, const Foto &f)
{
    return QStringLiteral("image://%1/%2/%3/").arg(QLatin1String(tipo), meio).arg(f.mtime) + QString::fromLatin1(QUrl::toPercentEncoding(f.caminho));
}
QString enderecoMini(const Foto &f) { return endereco("mini", f.video ? QStringLiteral("v") : QStringLiteral("f"), f); }
QString enderecoGrande(const Foto &f) { return endereco("foto", f.video ? QStringLiteral("v") : QStringLiteral("f"), f); }

namespace {
class Resposta : public QQuickImageResponse, public QRunnable
{
public:
    Resposta(Imagens::Tipo t, const QString &id, const QSize &s) : m_tipo(t), m_id(id), m_tam(s) { setAutoDelete(false); }
    QQuickTextureFactory *textureFactory() const override { return QQuickTextureFactory::textureFactoryForImage(m_img); }
    QString errorString() const override { return m_erro; }
    void cancel() override { m_cancelada = true; }
    void run() override
    {
        if (!m_cancelada) fazer();
        Q_EMIT finished();
    }
private:
    void fazer()
    {
        const bool video = m_id.startsWith(QLatin1Char('v'));
        const qint64 mt = m_id.section(QLatin1Char('/'), 1, 1).toLongLong();
        const QString c = QUrl::fromPercentEncoding(m_id.section(QLatin1Char('/'), 2).toUtf8());
        if (m_tipo == Imagens::Luz) {
            QImage i = miniatura(c, mt, video);
            if (!i.isNull()) {
                // pequena e bem desfocada: ampliada na tela vira a luz da foto (e ocupa quase nada de memória)
                QImage f(96, 60, QImage::Format_RGB32);
                f.fill(QColor(40, 40, 46));
                QPainter p(&f);
                p.setRenderHint(QPainter::SmoothPixmapTransform);
                p.drawImage(f.rect(), i.scaled(96, 60, Qt::IgnoreAspectRatio, Qt::SmoothTransformation));
                p.end();
                m_img = desfocar(f, 9).scaled(384, 240, Qt::IgnoreAspectRatio, Qt::SmoothTransformation);
            }
        } else if (m_tipo == Imagens::Mini) {
            QImage i = miniatura(c, mt, video);
            if (m_id.section(QLatin1Char('/'), 0, 0).size() > 1 && !i.isNull()) {
                // tira do visor: já cortada e com os cantos (quadrada, ou larga para a foto atual)
                const QSize s = m_id[1] == QLatin1Char('l') ? QSize(172, 108) : QSize(92, 92);
                m_img = QImage(s, QImage::Format_ARGB32_Premultiplied);
                m_img.fill(Qt::transparent);
                QPainter p(&m_img);
                p.setRenderHint(QPainter::Antialiasing);
                const QImage g = i.scaled(s, Qt::KeepAspectRatioByExpanding, Qt::SmoothTransformation);
                QBrush b(g.copy((g.width() - s.width()) / 2, (g.height() - s.height()) / 2, s.width(), s.height()));
                p.setPen(Qt::NoPen);
                p.setBrush(b);
                p.drawRoundedRect(m_img.rect(), 14, 14);
                return;
            }
            const int alt = m_tam.height();
            if (!i.isNull() && alt > 0 && i.height() > alt * 5 / 4) i = i.scaledToHeight(alt, Qt::SmoothTransformation);
            m_img = i.hasAlphaChannel() ? i.convertToFormat(QImage::Format_ARGB32_Premultiplied) : i.convertToFormat(QImage::Format_RGB32);
        } else {
            m_img = video ? quadroVideo(c, qMax(m_tam.width(), 640)) : lerImagem(c, m_tam.isEmpty() ? QSize(8192, 8192) : m_tam);
        }
        if (m_img.isNull()) m_erro = QStringLiteral("não deu para ler");
    }
    Imagens::Tipo m_tipo;
    QString m_id, m_erro;
    QSize m_tam;
    QImage m_img;
    std::atomic_bool m_cancelada = false;
};
}

Imagens::Imagens(Tipo t) : m_tipo(t) { m_fila.setMaxThreadCount(t == Mini ? 2 : 1); m_fila.setExpiryTimeout(5000); }
Imagens::~Imagens() { m_fila.clear(); m_fila.waitForDone(2000); }
QQuickImageResponse *Imagens::requestImageResponse(const QString &id, const QSize &t)
{
    auto *r = new Resposta(m_tipo, id, t);
    m_fila.start(r);
    return r;
}

QImage Cantos::requestImage(const QString &id, QSize *size, const QSize &)
{
    const QColor cor = QColor::fromString(QLatin1Char('#') + id.section(QLatin1Char('/'), 0, 0).right(6));
    const int r = qBound(1, id.section(QLatin1Char('/'), 1, 1).toInt(), 128);
    QImage i(2 * r + 2, 2 * r + 2, QImage::Format_ARGB32_Premultiplied);
    i.fill(cor);
    QPainter p(&i);
    p.setRenderHint(QPainter::Antialiasing);
    p.setCompositionMode(QPainter::CompositionMode_DestinationOut);
    p.setPen(Qt::NoPen);
    p.setBrush(Qt::black);
    p.drawRoundedRect(QRectF(0, 0, i.width(), i.height()), r, r);
    p.end();
    if (size) *size = i.size();
    return i;
}
