#pragma once
// As miniaturas das janelas na doca: uma foto da janela pedida ao KWin (o mesmo pedido da prévia de "Compartilhar a tela"),
// já reduzida aqui, uma de cada vez. Antes vinham por vídeo (PipeWire) e, em máquina virtual, saíam em listras.
#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusUnixFileDescriptor>
#include <QFutureWatcher>
#include <QImage>
#include <QMutex>
#include <QQueue>
#include <QQuickImageProvider>
#include <QtConcurrent>
#include <fcntl.h>
#include <poll.h>
#include <unistd.h>

class Miniaturas : public QObject
{
    Q_OBJECT
public:
    using QObject::QObject;
    static QImage imagem(const QString &janela) { QMutexLocker t(&s_trava); return s_imagens.value(janela); }
    Q_INVOKABLE void fotografar(const QString &janela, int lado) { if (janela.isEmpty()) return; for (const Pedido &p : std::as_const(m_fila)) if (p.janela == janela) return; m_fila.enqueue({janela, qBound(64, lado, 1024)}); if (!m_ocupada) proxima(); }
    Q_INVOKABLE void esquecer(const QString &janela) { QMutexLocker t(&s_trava); s_imagens.remove(janela); }
Q_SIGNALS:
    void fotografada(const QString &janela);
private:
    struct Pedido { QString janela; int lado; };
    static QImage ler(int fd, const QVariantMap &m, int lado)
    {
        const int w = m.value(QStringLiteral("width")).toInt(), h = m.value(QStringLiteral("height")).toInt(), st = m.value(QStringLiteral("stride")).toInt(); const auto f = QImage::Format(m.value(QStringLiteral("format")).toInt());
        if (w < 1 || h < 1 || w > 16384 || h > 16384 || st < w * 4 || f <= QImage::Format_Invalid || f >= QImage::NImageFormats) { ::close(fd); return {}; }
        QByteArray d(qsizetype(st) * h, Qt::Uninitialized); qsizetype c = 0; pollfd p{fd, POLLIN, 0};
        while (c < d.size()) { if (::poll(&p, 1, 3000) <= 0) break; const ssize_t n = ::read(fd, d.data() + c, size_t(d.size() - c)); if (n <= 0) break; c += n; }
        ::close(fd); if (c < d.size()) return {};
        // reduz em dois passos: primeiro pela média até o dobro, depois liso (de uma vez, o texto vira pontinhos)
        const QImage i(reinterpret_cast<const uchar *>(d.constData()), w, h, st, f); const double k = double(lado) / qMax(w, h); if (k >= 1) return i.convertToFormat(QImage::Format_ARGB32_Premultiplied).copy();
        return i.scaled(QSize(qMax(1, int(w * k)), qMax(1, int(h * k))), Qt::IgnoreAspectRatio, Qt::SmoothTransformation).convertToFormat(QImage::Format_ARGB32_Premultiplied).copy();
    }
    void proxima()
    {
        if (m_fila.isEmpty()) { m_ocupada = false; return; }
        const Pedido q = m_fila.dequeue(); int fd[2]; if (::pipe2(fd, O_CLOEXEC) < 0) { m_ocupada = false; return; }
        m_ocupada = true; auto m = QDBusMessage::createMethodCall(QStringLiteral("org.kde.KWin"), QStringLiteral("/org/kde/KWin/ScreenShot2"), QStringLiteral("org.kde.KWin.ScreenShot2"), QStringLiteral("CaptureWindow"));
        m << q.janela << QVariantMap{{QStringLiteral("include-cursor"), false}, {QStringLiteral("include-decoration"), true}, {QStringLiteral("include-shadow"), false}, {QStringLiteral("native-resolution"), false}} << QVariant::fromValue(QDBusUnixFileDescriptor(fd[1])); ::close(fd[1]);
        auto *w = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(m, 4000), this); const int leitura = fd[0];
        connect(w, &QDBusPendingCallWatcher::finished, this, [this, w, leitura, q] {
            w->deleteLater(); const QDBusMessage r = w->reply(); const QVariant a = r.arguments().value(0);
            if (r.type() != QDBusMessage::ReplyMessage || !a.canConvert<QDBusArgument>()) { static bool dito = false; if (!dito) { dito = true; qWarning("athena-doca: sem miniatura: %s", qPrintable(r.errorMessage())); } ::close(leitura); proxima(); return; }
            const QVariantMap dados = qdbus_cast<QVariantMap>(a.value<QDBusArgument>()); auto *f = new QFutureWatcher<QImage>(this);
            connect(f, &QFutureWatcher<QImage>::finished, this, [this, f, q] { f->deleteLater(); const QImage i = f->result(); if (!i.isNull()) { { QMutexLocker t(&s_trava); s_imagens.insert(q.janela, i); } Q_EMIT fotografada(q.janela); } proxima(); });
            f->setFuture(QtConcurrent::run(&Miniaturas::ler, leitura, dados, q.lado));
        });
    }
    QQueue<Pedido> m_fila; bool m_ocupada = false;
    static inline QMutex s_trava; static inline QHash<QString, QImage> s_imagens;
};

class ImagemJanela : public QQuickImageProvider      // image://athena-janela/<janela>?<vez>
{
public:
    ImagemJanela() : QQuickImageProvider(QQuickImageProvider::Image) {}
    QImage requestImage(const QString &id, QSize *t, const QSize &) override { const QImage i = Miniaturas::imagem(QUrl::fromPercentEncoding(id.section(QLatin1Char('?'), 0, 0).toUtf8())); if (t) *t = i.size(); return i; }
};
