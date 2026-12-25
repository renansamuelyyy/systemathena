#pragma once
// Desenha as páginas fora da linha principal: image://pdf/<documento>/<página>/<versão>/<giro>/<largura>[/x/y/l/a] e image://pdf/capa/<caminho>
#include "documento.h"
#include <QQuickAsyncImageProvider>
#include <QRunnable>
#include <QThread>
#include <QThreadPool>
#include <QUrl>

class Pedido : public QQuickImageResponse, public QRunnable
{
public:
    explicit Pedido(const QString &id) : m_id(id) { setAutoDelete(false); }
    QQuickTextureFactory *textureFactory() const override { return QQuickTextureFactory::textureFactoryForImage(m_i); }
    QString errorString() const override { return m_i.isNull() ? QStringLiteral("sem imagem") : QString(); }
    void cancel() override { m_para = true; }
    void run() override
    {
        const QStringList l = m_id.split(QLatin1Char('/')); if (!m_para) { if (l[0] == QLatin1String("capa")) capa(QUrl::fromPercentEncoding(m_id.mid(5).toUtf8())); else if (l.size() >= 5) pagina(l); } Q_EMIT finished();
    }
private:
    struct Quem { std::atomic<bool> *para; std::atomic<int> *querem; };
    static bool parar(const QVariant &v) { const auto *k = static_cast<Quem *>(v.value<void *>()); return *k->para || *k->querem > 0; }
    void pagina(const QStringList &l)
    {
        const auto m = Documento::miolo(l[0].toInt()); const int p = l[1].toInt(), g = l[3].toInt() & 3, w = l[4].toInt(); if (!m || p < 0 || p >= m->tamanhos.size() || w < 1) return;
        const QSizeF t = m->tamanhos[p]; const double dpi = 72. * w / (g % 2 ? t.height() : t.width()); const bool pedaco = l.size() >= 9; Quem q{&m_para, &m->querem}; const QVariant v = QVariant::fromValue(static_cast<void *>(&q));
        while (!m_para) {
            while (m->querem > 0 && !m_para) QThread::usleep(300);
            QMutexLocker k(&m->tranca); const auto pg = m->pdf->page(p); if (!pg) return;
            const QImage i = pg->renderToImage(dpi, dpi, pedaco ? l[5].toInt() : -1, pedaco ? l[6].toInt() : -1, pedaco ? l[7].toInt() : -1, pedaco ? l[8].toInt() : -1, Poppler::Page::Rotation(g), nullptr, nullptr, &Pedido::parar, v);
            if (m->querem > 0) continue;        // alguém precisou do PDF no meio: começa esta de novo
            if (!m_para) m_i = i.format() == QImage::Format_RGB32 ? i : i.convertToFormat(QImage::Format_RGB32); return;
        }
    }
    void capa(const QString &c) { const auto d = Poppler::Document::load(c); if (!d || d->isLocked() || !d->numPages()) return; d->setRenderHint(Poppler::Document::Antialiasing); d->setRenderHint(Poppler::Document::TextAntialiasing); if (const auto pg = d->page(0)) { const double z = 72. * 260 / qMax(1., pg->pageSizeF().width()); m_i = pg->renderToImage(z, z); } }
    QString m_id; QImage m_i; std::atomic<bool> m_para{false};
};

class Pintor : public QQuickAsyncImageProvider
{
public:
    Pintor() { m_f.setMaxThreadCount(1); m_f.setExpiryTimeout(20000); }
    ~Pintor() override { m_f.clear(); m_f.waitForDone(); }
    QQuickImageResponse *requestImageResponse(const QString &id, const QSize &) override { auto *r = new Pedido(id); const int w = id.section(QLatin1Char('/'), 4, 4).toInt(); m_f.start(r, w > 300 ? ++m_vez : 0); return r; }     // a página que acabou de aparecer vem primeiro; miniaturas depois
private:
    QThreadPool m_f; int m_vez = 1;
};
