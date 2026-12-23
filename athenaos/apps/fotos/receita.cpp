#include "receita.h"
#include <QFont>
#include <QFontMetricsF>
#include <QJsonArray>
#include <QPainter>
#include <QPainterPath>
#include <QThread>
#include <QTransform>
#include <QtConcurrent>
#include <algorithm>
#include <cmath>
#include <vector>

QJsonObject Receita::json() const
{
    QJsonObject o{{QStringLiteral("expo"), expo}, {QStringLiteral("cont"), cont}, {QStringLiteral("sat"), sat}, {QStringLiteral("temp"), temp}, {QStringLiteral("filtro"), filtro}, {QStringLiteral("giro"), giro},
                  {QStringLiteral("espelho"), espelho}, {QStringLiteral("nivel"), nivel}, {QStringLiteral("corte"), QJsonArray{corte.x(), corte.y(), corte.width(), corte.height()}}};
    QJsonArray rs, ts;
    for (const Retoque &q : retoques) { QJsonArray p; for (const QPointF &x : q.pontos) { p << x.x() << x.y(); } rs << QJsonObject{{QStringLiteral("p"), p}, {QStringLiteral("r"), q.raio}, {QStringLiteral("dx"), q.de.x()}, {QStringLiteral("dy"), q.de.y()}}; }
    for (const Texto &t : textos) ts << QJsonObject{{QStringLiteral("t"), t.t}, {QStringLiteral("x"), t.x}, {QStringLiteral("y"), t.y}, {QStringLiteral("tam"), t.tam}, {QStringLiteral("cor"), t.cor}, {QStringLiteral("fonte"), t.fonte}, {QStringLiteral("faixa"), t.faixa}};
    o[QStringLiteral("retoques")] = rs;
    o[QStringLiteral("textos")] = ts;
    return o;
}

Receita Receita::ler(const QJsonObject &o)
{
    Receita r;
    const auto lim = [](double v, double a, double b) { return std::clamp(v, a, b); };
    r.expo = lim(o[QStringLiteral("expo")].toDouble(), -100, 100); r.cont = lim(o[QStringLiteral("cont")].toDouble(), -100, 100);
    r.sat = lim(o[QStringLiteral("sat")].toDouble(), -100, 100); r.temp = lim(o[QStringLiteral("temp")].toDouble(), -100, 100);
    r.filtro = std::clamp(o[QStringLiteral("filtro")].toInt(), 0, 4); r.giro = ((o[QStringLiteral("giro")].toInt() % 4) + 4) % 4;
    r.espelho = o[QStringLiteral("espelho")].toBool(); r.nivel = lim(o[QStringLiteral("nivel")].toDouble(), -45, 45);
    const QJsonArray c = o[QStringLiteral("corte")].toArray();
    if (c.size() == 4) { const QRectF q = QRectF(c[0].toDouble(), c[1].toDouble(), c[2].toDouble(), c[3].toDouble()).intersected(QRectF(0, 0, 1, 1)); if (q.width() > .01 && q.height() > .01) r.corte = q; }
    for (const auto &v : o[QStringLiteral("retoques")].toArray()) {
        Retoque q;
        const QJsonArray p = v[QStringLiteral("p")].toArray();
        for (int i = 0; i + 1 < p.size(); i += 2) q.pontos << QPointF(p[i].toDouble(), p[i + 1].toDouble());
        q.raio = lim(v[QStringLiteral("r")].toDouble(.02), .001, .3); q.de = {v[QStringLiteral("dx")].toDouble(), v[QStringLiteral("dy")].toDouble()};
        if (!q.pontos.isEmpty()) r.retoques << q;
    }
    for (const auto &v : o[QStringLiteral("textos")].toArray()) {
        Texto t;
        t.t = v[QStringLiteral("t")].toString(); t.x = v[QStringLiteral("x")].toDouble(.5); t.y = v[QStringLiteral("y")].toDouble(.5); t.tam = lim(v[QStringLiteral("tam")].toDouble(.08), .01, .6);
        t.cor = v[QStringLiteral("cor")].toString(QStringLiteral("#FFFFFF")); t.fonte = v[QStringLiteral("fonte")].toInt(); t.faixa = v[QStringLiteral("faixa")].toBool();
        r.textos << t;
    }
    return r;
}

QSizeF tamanhoVirado(const QSize &b, const Receita &r) { return r.giro % 2 ? QSizeF(b.height(), b.width()) : QSizeF(b); }

// ── retoque ────────────────────────────────────────────────────────────────

namespace {
struct Mancha { QRect caixa; std::vector<uchar> m; int w = 0, h = 0; bool em(int x, int y) const { return x >= 0 && y >= 0 && x < w && y < h && m[y * w + x]; } };

// a pincelada em pixels, com uma borda de 2 px de folga em volta
Mancha mancha(const QSize &s, const Receita::Retoque &q)
{
    Mancha r;
    const double raio = std::max(1.5, q.raio * s.width());
    double x0 = 1e9, y0 = 1e9, x1 = -1e9, y1 = -1e9;
    for (const QPointF &p : q.pontos) { x0 = std::min(x0, p.x() * s.width()); x1 = std::max(x1, p.x() * s.width()); y0 = std::min(y0, p.y() * s.height()); y1 = std::max(y1, p.y() * s.height()); }
    r.caixa = QRect(QPoint(int(x0 - raio) - 2, int(y0 - raio) - 2), QPoint(int(x1 + raio) + 2, int(y1 + raio) + 2)).intersected(QRect(QPoint(0, 0), s));
    if (r.caixa.isEmpty()) return r;
    r.w = r.caixa.width(); r.h = r.caixa.height();
    QImage i(r.w, r.h, QImage::Format_Grayscale8);
    i.fill(0);
    QPainter p(&i);
    p.translate(-r.caixa.topLeft());
    QPainterPath c;
    c.moveTo(q.pontos.first().x() * s.width(), q.pontos.first().y() * s.height());
    for (const QPointF &x : q.pontos) c.lineTo(x.x() * s.width(), x.y() * s.height());
    if (q.pontos.size() == 1) c.lineTo(q.pontos.first().x() * s.width() + .01, q.pontos.first().y() * s.height());
    p.setPen(QPen(Qt::white, 2 * raio, Qt::SolidLine, Qt::RoundCap, Qt::RoundJoin));
    p.drawPath(c);
    p.end();
    r.m.resize(size_t(r.w) * r.h);
    for (int y = 0; y < r.h; ++y) { const uchar *l = i.constScanLine(y); for (int x = 0; x < r.w; ++x) r.m[y * r.w + x] = l[x] > 127; }
    return r;
}
inline const QRgb *linha(const QImage &i, int y) { return reinterpret_cast<const QRgb *>(i.constScanLine(y)); }
}

QPointF acharPedaco(const QImage &img, const Receita::Retoque &q)
{
    const Mancha m = mancha(img.size(), q);
    if (m.w <= 0) return {};
    // a borda em volta da mancha: é por ela que se mede se outro pedaço combina
    std::vector<QPoint> borda;
    for (int y = -3; y < m.h + 3; ++y) for (int x = -3; x < m.w + 3; ++x) {
        if (m.em(x, y)) continue;
        bool perto = false;
        for (int d = 1; d <= 3 && !perto; ++d) perto = m.em(x - d, y) || m.em(x + d, y) || m.em(x, y - d) || m.em(x, y + d);
        const QPoint p = m.caixa.topLeft() + QPoint(x, y);
        if (perto && img.rect().contains(p)) borda.push_back(p);
    }
    if (borda.size() > 900) { std::vector<QPoint> b; for (size_t i = 0; i < 900; ++i) b.push_back(borda[i * borda.size() / 900]); borda.swap(b); }
    const double raio = std::max(2.0, q.raio * img.width());
    const int passo = std::max(1, int(raio / 5));
    const int longeX = int(std::max(m.w * 1.6, raio * 7)), longeY = int(std::max(m.h * 1.6, raio * 7));
    double melhor = 1e30; QPoint de(0, 0);
    const auto medir = [&](int dx, int dy) {
        // o pedaço copiado não pode cair em cima da própria mancha nem fora da foto
        if (!img.rect().contains(m.caixa.translated(dx, dy))) return;
        for (int k = 0; k < int(m.m.size()); k += std::max(1, int(m.m.size() / 400))) if (m.m[k] && m.em(k % m.w + dx, k / m.w + dy)) return;
        double s = 0; int n = 0;
        for (const QPoint &p : borda) {
            const QPoint o = p + QPoint(dx, dy);
            if (!img.rect().contains(o)) continue;
            const QRgb a = linha(img, p.y())[p.x()], b = linha(img, o.y())[o.x()];
            const int r = qRed(a) - qRed(b), g = qGreen(a) - qGreen(b), z = qBlue(a) - qBlue(b);
            s += r * r + g * g + z * z; ++n;
        }
        if (n < int(borda.size()) / 2) return;
        s = s / n + 0.02 * std::hypot(dx, dy);      // parecidos: prefere o mais perto
        if (s < melhor) { melhor = s; de = {dx, dy}; }
    };
    for (int dy = -longeY; dy <= longeY; dy += passo) for (int dx = -longeX; dx <= longeX; dx += passo) medir(dx, dy);
    const QPoint c = de;
    if (melhor < 1e30 && passo > 1) for (int dy = -passo; dy <= passo; ++dy) for (int dx = -passo; dx <= passo; ++dx) medir(c.x() + dx, c.y() + dy);
    return {double(de.x()) / img.width(), double(de.y()) / img.height()};
}

void retocar(QImage &img, const Receita::Retoque &q)
{
    const Mancha m = mancha(img.size(), q);
    if (m.w <= 2 || m.h <= 2) return;
    const QPoint de(int(std::lround(q.de.x() * img.width())), int(std::lround(q.de.y() * img.height())));
    const bool copia = !de.isNull() && img.rect().contains(m.caixa.translated(de));
    const QImage fonte = copia ? img.copy(m.caixa.translated(de)) : QImage();
    // o pedaço entra somado a uma diferença suave, que na borda faz as cores baterem com as de fora (Laplace);
    // sem pedaço bom, só a parte suave preenche
    const int W = m.w, H = m.h;
    std::vector<float> d(size_t(W) * H * 3, 0.f);
    const auto fora = [&](int x, int y, int c) {
        const QRgb a = linha(img, m.caixa.y() + y)[m.caixa.x() + x];
        const int va = c == 0 ? qRed(a) : c == 1 ? qGreen(a) : qBlue(a);
        if (!copia) return float(va);
        const QRgb b = linha(fonte, y)[x];
        return float(va - (c == 0 ? qRed(b) : c == 1 ? qGreen(b) : qBlue(b)));
    };
    double media[3] = {0, 0, 0}; int n = 0;
    for (int y = 0; y < H; ++y) for (int x = 0; x < W; ++x) if (!m.em(x, y) && (m.em(x - 1, y) || m.em(x + 1, y) || m.em(x, y - 1) || m.em(x, y + 1))) { for (int c = 0; c < 3; ++c) media[c] += fora(x, y, c); ++n; }
    for (int y = 0; y < H; ++y) for (int x = 0; x < W; ++x) for (int c = 0; c < 3; ++c) d[(y * W + x) * 3 + c] = m.em(x, y) ? float(n ? media[c] / n : 0) : fora(x, y, c);
    const int voltas = std::clamp(std::min(W, H) * 2, 40, 400);
    const float w = 2.f / (1.f + float(M_PI) / std::max(8, std::min(W, H)));       // sobre-relaxação: chega bem mais rápido
    for (int v = 0; v < voltas; ++v)
        for (int cor = 0; cor < 2; ++cor)
            for (int y = 0; y < H; ++y) for (int x = (y + cor) & 1; x < W; x += 2) {
                if (!m.m[y * W + x]) continue;
                const int xa = std::max(0, x - 1), xb = std::min(W - 1, x + 1), ya = std::max(0, y - 1), yb = std::min(H - 1, y + 1);
                for (int c = 0; c < 3; ++c) {
                    float &p = d[(y * W + x) * 3 + c];
                    p += w * ((d[(y * W + xa) * 3 + c] + d[(y * W + xb) * 3 + c] + d[(ya * W + x) * 3 + c] + d[(yb * W + x) * 3 + c]) / 4 - p);
                }
            }
    for (int y = 0; y < H; ++y) {
        QRgb *l = reinterpret_cast<QRgb *>(img.scanLine(m.caixa.y() + y)) + m.caixa.x();
        for (int x = 0; x < W; ++x) if (m.m[y * W + x]) {
            const QRgb b = copia ? linha(fonte, y)[x] : 0;
            const float *p = &d[(y * W + x) * 3];
            const auto v = [](float f) { return std::clamp(int(std::lround(f)), 0, 255); };
            l[x] = qRgba(v(p[0] + (copia ? qRed(b) : 0)), v(p[1] + (copia ? qGreen(b) : 0)), v(p[2] + (copia ? qBlue(b) : 0)), qAlpha(l[x]));
        }
    }
}

// ── virar, nivelar e cortar ────────────────────────────────────────────────

QImage virarECortar(const QImage &img, const Receita &r, bool cortar)
{
    if (r.giro == 0 && !r.espelho && r.nivel == 0 && (!cortar || r.corte == QRectF(0, 0, 1, 1))) return img;
    const QSizeF v = tamanhoVirado(img.size(), r);
    const QRectF c = cortar ? QRectF(r.corte.x() * v.width(), r.corte.y() * v.height(), r.corte.width() * v.width(), r.corte.height() * v.height()) : QRectF(QPointF(0, 0), v);
    const QSize saida(qMax(1, int(std::lround(c.width()))), qMax(1, int(std::lround(c.height()))));
    if (r.nivel == 0) {
        QImage i = img;
        if (r.giro) i = i.transformed(QTransform().rotate(90 * r.giro));
        if (r.espelho) i = i.mirrored(true, false);
        const QRect q(int(std::lround(c.x())), int(std::lround(c.y())), saida.width(), saida.height());
        return q == i.rect() ? i : i.copy(q.intersected(i.rect()));
    }
    // nivelar: gira pelo meio e aumenta o bastante para não sobrar canto vazio
    const double a = std::abs(r.nivel) * M_PI / 180, w = v.width(), h = v.height();
    const double esc = std::max((w * std::cos(a) + h * std::sin(a)) / w, (w * std::sin(a) + h * std::cos(a)) / h);
    QImage o(saida, img.format());
    o.fill(Qt::black);
    QPainter p(&o);
    p.setRenderHint(QPainter::SmoothPixmapTransform);
    p.translate(-c.topLeft());
    p.translate(w / 2, h / 2);
    p.rotate(r.nivel);
    p.scale(esc, esc);
    if (r.espelho) p.scale(-1, 1);
    p.rotate(90 * r.giro);
    p.translate(-img.width() / 2.0, -img.height() / 2.0);
    p.drawImage(0, 0, img);
    p.end();
    return o;
}

// ── luz e cor ──────────────────────────────────────────────────────────────

void colorir(QImage &img, const Receita &r)
{
    double expo = r.expo / 100, cont = r.cont / 100, sat = r.sat / 100, temp = r.temp / 100;
    double desbota = 0;
    switch (r.filtro) {
    case 1: sat += .42; cont += .14; break;
    case 2: temp += .45; sat += .14; expo += .04; break;
    case 3: cont -= .10; sat -= .28; desbota = .075; temp += .08; break;
    case 4: cont += .16; break;
    }
    const bool pb = r.filtro == 4;
    if (expo == 0 && cont == 0 && sat == 0 && temp == 0 && desbota == 0 && !pb) return;
    uchar lut[3][256];
    const double g = std::pow(2.0, expo * 1.5);
    const double ganho[3] = {temp > 0 ? 1 + .13 * temp : 1 + .16 * temp, 1 + .015 * temp, temp > 0 ? 1 - .24 * temp : 1 - .16 * temp};
    for (int c = 0; c < 3; ++c)
        for (int i = 0; i < 256; ++i) {
            double v = std::pow(i / 255.0, 2.2) * std::pow(ganho[c], 2.2) * g;      // luz de verdade (linear)
            const double teto = std::max(1.0, g * std::pow(ganho[c], 2.2));
            if (teto > 1.0001 && v > .55) {                                          // claros comprimidos, sem estourar
                const double t = (v - .55) / (teto - .55), p = (teto - .55) / .45;
                v = .55 + .45 * (1 - std::pow(std::max(0.0, 1 - t), p));
            }
            v = std::pow(std::clamp(v, 0.0, 1.0), 1 / 2.2);
            if (cont > 0) { const double k = cont * 5.5, a = 1 / (1 + std::exp(k * .5)), b = 1 / (1 + std::exp(-k * .5)); v = (1 / (1 + std::exp(-k * (v - .5))) - a) / (b - a); }
            else if (cont < 0) v = .5 + (v - .5) * (1 + cont * .7);
            if (desbota > 0) v = desbota + v * (1 - desbota * 1.35);
            lut[c][i] = uchar(std::clamp(int(std::lround(v * 255)), 0, 255));
        }
    const int isat = pb ? 0 : int(std::lround(std::max(0.0, 1 + sat) * 256)), reforco = pb || sat <= 0 ? 0 : int(std::lround(sat * 256));
    const int n = std::max(1, QThread::idealThreadCount()), H = img.height(), W = img.width();
    uchar *base = img.bits(); const qsizetype bpl = img.bytesPerLine();
    QList<int> partes(n);
    std::iota(partes.begin(), partes.end(), 0);
    const auto faixa = [&](int k) {
        for (int y = H * k / n; y < H * (k + 1) / n; ++y) {
            QRgb *l = reinterpret_cast<QRgb *>(base + y * bpl);
            for (int x = 0; x < W; ++x) {
                const QRgb q = l[x];
                int R = lut[0][qRed(q)], G = lut[1][qGreen(q)], B = lut[2][qBlue(q)];
                if (isat != 256) {
                    const int Y = (R * 77 + G * 150 + B * 29) >> 8;
                    int s = isat;
                    if (reforco) {       // quem já é bem colorido ganha menos (pele e céu não estouram)
                        const int mx = std::max({R, G, B}), mn = std::min({R, G, B});
                        s = 256 + reforco * (256 - (mx - mn) * 160 / 255) / 256;
                    }
                    R = std::clamp(Y + ((R - Y) * s >> 8), 0, 255); G = std::clamp(Y + ((G - Y) * s >> 8), 0, 255); B = std::clamp(Y + ((B - Y) * s >> 8), 0, 255);
                }
                l[x] = (q & 0xff000000) | R << 16 | G << 8 | B;
            }
        }
    };
    if (qint64(W) * H < 60000) { for (int k : std::as_const(partes)) faixa(k); }
    else QtConcurrent::blockingMap(partes, [&](int k) { faixa(k); });
}

void melhorar(const QImage &img, Receita &r)
{
    const QImage p = img.scaled(160, 160, Qt::KeepAspectRatio, Qt::SmoothTransformation).convertToFormat(QImage::Format_RGB32);
    std::vector<int> luz; double mr = 0, mg = 0, mb = 0, cor = 0; int cinzas = 0;
    for (int y = 0; y < p.height(); ++y) for (int x = 0; x < p.width(); ++x) {
        const QRgb q = linha(p, y)[x];
        const int R = qRed(q), G = qGreen(q), B = qBlue(q), Y = (R * 77 + G * 150 + B * 29) >> 8, c = std::max({R, G, B}) - std::min({R, G, B});
        luz.push_back(Y); cor += c;
        if (c < 60 && Y > 40 && Y < 230) { mr += R; mg += G; mb += B; ++cinzas; }
    }
    const int n = int(luz.size());
    if (!n) return;
    std::sort(luz.begin(), luz.end());
    const double p2 = luz[n * 2 / 100], meio = luz[n / 2], p98 = luz[n * 98 / 100];
    const auto lim = [](double v, double a, double b) { return double(std::lround(std::clamp(v, a, b))); };
    r.expo = lim((118 - meio) * .42 + (p98 < 215 ? (215 - p98) * .22 : 0), -28, 45);
    r.cont = lim((205 - (p98 - p2)) * .30 + 6, 0, 38);
    r.sat = lim((62 - cor / n) * .5 + 6, 0, 28);
    // cores puxando para um lado: corrige só uma parte, para não matar um pôr do sol
    r.temp = cinzas > n / 4 ? lim((mb - mr) / cinzas * .4, -10, 10) : 0;
}

// ── texto ──────────────────────────────────────────────────────────────────

static QFont fonteDo(const Receita::Texto &t, double alturaTela)
{
    static const char *fam[] = {"Inter", "Caladea", "Comic Neue", "JetBrains Mono"};
    QFont f(QString::fromLatin1(fam[std::clamp(t.fonte, 0, 3)]));
    f.setPixelSize(std::max(4, int(std::lround(t.tam * alturaTela))));
    f.setWeight(t.fonte == 0 ? QFont::Bold : t.fonte == 3 ? QFont::Medium : QFont::Bold);
    f.setStyleStrategy(QFont::PreferAntialias);
    f.setHintingPreference(QFont::PreferNoHinting);
    return f;
}
QRectF caixaDoTexto(const Receita::Texto &t, const QSizeF &tela)
{
    const QFontMetricsF m(fonteDo(t, tela.height()));
    const QStringList l = (t.t.isEmpty() ? QStringLiteral("Texto") : t.t).split(QLatin1Char('\n'));
    double w = 0;
    for (const QString &x : l) w = std::max(w, m.horizontalAdvance(x));
    const double h = m.height() * l.size(), px = m.height() * .28, py = m.height() * .08;
    return QRectF(t.x * tela.width() - w / 2 - px, t.y * tela.height() - h / 2 - py, w + 2 * px, h + 2 * py);
}
void escrever(QImage &img, const QList<Receita::Texto> &textos)
{
    if (textos.isEmpty()) return;
    QPainter p(&img);
    p.setRenderHints(QPainter::Antialiasing | QPainter::TextAntialiasing);
    for (const auto &t : textos) {
        if (t.t.trimmed().isEmpty()) continue;
        const QFont f = fonteDo(t, img.height());
        const QFontMetricsF m(f);
        const QRectF c = caixaDoTexto(t, img.size());
        const QColor cor(t.cor);
        const bool clara = qGray(cor.rgb()) > 130;
        QPainterPath letras;
        const QStringList l = t.t.split(QLatin1Char('\n'));
        double y = c.y() + m.height() * .08 + m.ascent();
        for (const QString &x : l) { letras.addText(c.center().x() - m.horizontalAdvance(x) / 2, y, f, x); y += m.height(); }
        p.setPen(Qt::NoPen);
        if (t.faixa) {                                   // faixa: fundo na cor escolhida e a letra em preto ou branco
            p.setBrush(cor);
            p.drawRoundedRect(c, m.height() * .2, m.height() * .2);
            p.setBrush(clara ? QColor(28, 31, 38) : QColor(Qt::white));
        } else {
            // sombra leve, para ler em cima de qualquer foto
            const double s = std::max(1.0, m.height() * .035);
            p.setBrush(clara ? QColor(0, 0, 0, 26) : QColor(255, 255, 255, 30));
            for (int k = 1; k <= 3; ++k) for (int a = 0; a < 8; ++a) p.drawPath(letras.translated(std::cos(a * M_PI / 4) * s * k * .6, std::sin(a * M_PI / 4) * s * k * .6 + s * .4));
            p.setBrush(cor);
        }
        p.drawPath(letras);
    }
}

QImage aplicar(QImage base, const Receita &r)
{
    base.convertTo(base.hasAlphaChannel() ? QImage::Format_ARGB32 : QImage::Format_RGB32);
    for (const auto &q : r.retoques) retocar(base, q);
    QImage i = virarECortar(base, r, true);
    base = QImage();
    if (i.format() != QImage::Format_RGB32 && i.format() != QImage::Format_ARGB32) i.convertTo(i.hasAlphaChannel() ? QImage::Format_ARGB32 : QImage::Format_RGB32);
    colorir(i, r);
    escrever(i, r.textos);
    return i;
}
