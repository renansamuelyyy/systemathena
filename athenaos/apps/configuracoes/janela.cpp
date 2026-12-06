#include "janela.h"

#include <KWindowEffects>
#include <KWindowShadow>

#include <QImage>
#include <QPainter>
#include <QPainterPath>
#include <QRegion>
#include <algorithm>
#include <cmath>
#include <vector>

void desfocarAlfa(std::vector<float> &a, int w, int h, int r)
{
    if (r < 1) return;
    std::vector<float> t(a.size());
    for (int passo = 0; passo < 3; ++passo) {
        for (int y = 0; y < h; ++y) {              // horizontal
            float s = 0;
            const float *l = &a[size_t(y) * w];
            float *o = &t[size_t(y) * w];
            for (int x = -r; x <= r; ++x) s += l[std::clamp(x, 0, w - 1)];
            for (int x = 0; x < w; ++x) {
                o[x] = s / (2 * r + 1);
                s += l[std::min(x + r + 1, w - 1)] - l[std::max(x - r, 0)];
            }
        }
        for (int x = 0; x < w; ++x) {              // vertical
            float s = 0;
            for (int y = -r; y <= r; ++y) s += t[size_t(std::clamp(y, 0, h - 1)) * w + x];
            for (int y = 0; y < h; ++y) {
                a[size_t(y) * w + x] = s / (2 * r + 1);
                s += t[size_t(std::min(y + r + 1, h - 1)) * w + x] - t[size_t(std::max(y - r, 0)) * w + x];
            }
        }
    }
}

namespace
{
QPainterPath cantosRedondos(const QRectF &r, qreal raio)
{
    QPainterPath p;
    p.addRoundedRect(r, raio, raio);
    return p;
}
}

Janela::Janela(QObject *pai) : QObject(pai) {}

void Janela::preparar(QWindow *janela, int raio, int lateral, bool escuro)
{
    if (!janela) return;
    m_janela = janela;
    m_raio = raio;
    m_lateral = lateral;
    m_escuro = escuro;

    // Sombra do desenho: 0 30px 80px (forte) + 0 8px 24px (curta). Desfoque de 80 px ≈ sigma 40.
    const int sig1 = 40, sig2 = 12, dy1 = 30, dy2 = 8;
    const float op1 = escuro ? .55f : .30f, op2 = escuro ? .35f : .14f;
    const int alcance = 3 * sig1;                       // até onde a sombra vai
    const int L = alcance, R = alcance, T = alcance - dy1, B = alcance + dy1;
    const int lado = 2 * (raio + alcance) + 1;          // retângulo modelo (longe dos cantos, a borda é uniforme)
    const int W = L + lado + R, H = T + lado + B;

    auto camada = [&](int sig, int dy, float op) {
        std::vector<float> a(size_t(W) * H, 0.f);
        QImage forma(W, H, QImage::Format_Grayscale8);
        forma.fill(0);
        {
            QPainter p(&forma);
            p.setRenderHint(QPainter::Antialiasing);
            p.setPen(Qt::NoPen);
            p.setBrush(Qt::white);
            p.drawPath(cantosRedondos(QRectF(L, T + dy, lado, lado), raio));
        }
        for (int y = 0; y < H; ++y) {
            const uchar *l = forma.constScanLine(y);
            for (int x = 0; x < W; ++x) a[size_t(y) * W + x] = l[x] / 255.f * op;
        }
        desfocarAlfa(a, W, H, sig);
        return a;
    };
    const auto a1 = camada(sig1, dy1, op1), a2 = camada(sig2, dy2, op2);

    const QColor cor = escuro ? QColor(0, 0, 0) : QColor(20, 25, 50);
    QImage img(W, H, QImage::Format_ARGB32_Premultiplied);
    for (int y = 0; y < H; ++y) {
        QRgb *l = reinterpret_cast<QRgb *>(img.scanLine(y));
        for (int x = 0; x < W; ++x) {
            const size_t i = size_t(y) * W + x;
            const float al = std::clamp(1.f - (1.f - a1[i]) * (1.f - a2[i]), 0.f, 1.f);
            l[x] = qPremultiply(qRgba(cor.red(), cor.green(), cor.blue(), int(std::lround(al * 255))));
        }
    }
    // a sombra nunca aparece por baixo da janela (a lateral é de vidro): recorta a forma da janela
    {
        QPainter p(&img);
        p.setRenderHint(QPainter::Antialiasing);
        p.setCompositionMode(QPainter::CompositionMode_DestinationOut);
        p.setPen(Qt::NoPen);
        p.setBrush(Qt::black);
        p.drawPath(cantosRedondos(QRectF(L, T, lado, lado), raio));
    }

    // peças: cantos com o raio + o alcance todo para dentro (a borda só fica uniforme longe do canto),
    // laterais com 1 px tirado do meio
    const int cx = L + raio + alcance, cy = T + raio + alcance;
    auto peca = [&](const QRect &r) {
        auto t = KWindowShadowTile::Ptr::create();
        t->setImage(img.copy(r));
        return t;
    };
    delete m_sombra;
    m_sombra = new KWindowShadow(this);
    m_sombra->setTopLeftTile(peca(QRect(0, 0, cx, cy)));
    m_sombra->setTopTile(peca(QRect(cx, 0, 1, T)));
    m_sombra->setTopRightTile(peca(QRect(cx + 1, 0, W - cx - 1, cy)));
    m_sombra->setRightTile(peca(QRect(W - R, cy, R, 1)));
    m_sombra->setBottomRightTile(peca(QRect(cx + 1, cy + 1, W - cx - 1, H - cy - 1)));
    m_sombra->setBottomTile(peca(QRect(cx, H - B, 1, B)));
    m_sombra->setBottomLeftTile(peca(QRect(0, cy + 1, cx, H - cy - 1)));
    m_sombra->setLeftTile(peca(QRect(0, cy, L, 1)));
    m_sombra->setPadding(QMargins(L, T, R, B));
    m_sombra->setWindow(janela);
    m_sombra->create();

    aplicarDesfoque();
    connect(janela, &QWindow::heightChanged, this, &Janela::aplicarDesfoque, Qt::UniqueConnection);
}

void Janela::aplicarDesfoque()
{
    if (!m_janela) return;
    // vidro só atrás da lateral, com os cantos de fora arredondados
    const int h = m_janela->height(), w = m_lateral, r = m_raio;
    QRegion reg(0, 0, w, h);
    const QRegion cantoA(QRect(0, 0, r, r)), cantoB(QRect(0, h - r, r, r));
    reg -= cantoA;
    reg -= cantoB;
    reg += QRegion(0, 0, 2 * r, 2 * r, QRegion::Ellipse) & QRegion(0, 0, r, r);
    reg += QRegion(0, h - 2 * r, 2 * r, 2 * r, QRegion::Ellipse) & QRegion(0, h - r, r, r);
    KWindowEffects::enableBlurBehind(m_janela, true, reg);
}

bool Janela::vidroDisponivel() const
{
    return KWindowEffects::isEffectAvailable(KWindowEffects::BlurBehind);
}

void Janela::mover(QWindow *janela)
{
    if (janela) janela->startSystemMove();
}

void Janela::redimensionar(QWindow *janela, int bordas)
{
    if (janela) janela->startSystemResize(Qt::Edges(bordas));
}
