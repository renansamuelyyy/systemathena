#pragma once
// Compartilhar a tela: as telas, as imagens de prévia (pedidas ao KWin, uma de cada vez) e a escolha que a pessoa mandou lembrar.
#include "nomes.h"
#include <KConfigGroup>
#include <KSharedConfig>
#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusUnixFileDescriptor>
#include <QDateTime>
#include <QFutureWatcher>
#include <QGuiApplication>
#include <QImage>
#include <QJsonDocument>
#include <QJsonObject>
#include <QMutex>
#include <QPainter>
#include <QPainterPath>
#include <QQueue>
#include <QQuickImageProvider>
#include <QRandomGenerator>
#include <QScreen>
#include <QtConcurrent>
#include <fcntl.h>
#include <poll.h>
#include <unistd.h>

class Partilha : public QObject
{
    Q_OBJECT
public:
    using QObject::QObject;
    static QImage imagem(const QString &chave) { QMutexLocker t(&s_trava); return s_imagens.value(chave); }
    // ── quem pede
    Q_INVOKABLE QVariantMap quem(const QString &id) const
    {
        const KService::Ptr s = Nomes::servico(id); QVariantMap m = Nomes::mapa(s);
        if (!s) { m = {{QStringLiteral("id"), id}, {QStringLiteral("nome"), QString()}, {QStringLiteral("icone"), QStringLiteral("application-x-executable")}, {QStringLiteral("o"), QStringLiteral("Um app")}, {QStringLiteral("para"), QString()}, {QStringLiteral("ele"), QStringLiteral("ele")}, {QStringLiteral("chamada"), false}}; return m; }
        const QStringList c = s->categories(); static const QStringList conversa{QStringLiteral("Network"), QStringLiteral("InstantMessaging"), QStringLiteral("VideoConference"), QStringLiteral("Telephony"), QStringLiteral("Chat"), QStringLiteral("WebBrowser")};
        m[QStringLiteral("para")] = Nomes::artigo(s->name(), false); m[QStringLiteral("ele")] = Nomes::artigo(s->name(), false).startsWith(QLatin1String("a ")) ? QStringLiteral("ela") : QStringLiteral("ele");
        m[QStringLiteral("chamada")] = std::any_of(conversa.begin(), conversa.end(), [&](const QString &x) { return c.contains(x); }) && !c.contains(QStringLiteral("Recorder")); return m;
    }
    Q_INVOKABLE QVariantMap app(const QString &id) const { return Nomes::mapa(Nomes::servico(id)); }
    // ── telas: nome da saída (o KWin conhece por ele), lugar na mesa e um nome que a pessoa entende
    Q_INVOKABLE QVariantList telas() const
    {
        QVariantList r; int externas = 0;
        for (const QScreen *s : QGuiApplication::screens()) {
            const QString n = s->name(); const bool minha = n.startsWith(QLatin1String("eDP")) || n.startsWith(QLatin1String("LVDS")) || n.startsWith(QLatin1String("DSI")); const QRect g = s->geometry(); if (!minha) ++externas;
            QString nome = QGuiApplication::screens().size() == 1 ? QStringLiteral("Tela inteira") : minha ? QStringLiteral("Tela deste computador") : (s->manufacturer() + QLatin1Char(' ') + s->model()).simplified();
            if (nome.isEmpty() || nome.contains(QLatin1String("unknown"), Qt::CaseInsensitive)) nome = externas > 1 ? QStringLiteral("Monitor %1").arg(externas) : QStringLiteral("Monitor");
            r << QVariantMap{{QStringLiteral("nome"), n}, {QStringLiteral("rotulo"), nome}, {QStringLiteral("x"), g.x()}, {QStringLiteral("y"), g.y()}, {QStringLiteral("w"), g.width()}, {QStringLiteral("h"), g.height()}, {QStringLiteral("escala"), s->devicePixelRatio()}};
        }
        return r;
    }
    // ── prévias
    Q_INVOKABLE bool temImagem(const QString &chave) const { QMutexLocker t(&s_trava); return s_imagens.contains(chave); }
    Q_INVOKABLE void fotografar(const QString &tipo, const QString &quem, int lado) { m_fila.enqueue({tipo, quem, QString::number(lado)}); if (!m_ocupada) proxima(); }
    static bool comControle(const KConfigGroup &g) { return QJsonDocument::fromJson(g.readEntry("escolha", QByteArray())).object().value(QStringLiteral("controle")).toBool(); }
    // ── a escolha guardada: só vale se foi a pessoa que mandou (chave em athenarc) ou se o app está só reabrindo o que ela acabou de escolher
    Q_INVOKABLE QVariantMap lembrada(const QVariantMap &p) const
    {
        const QString id = p.value(QStringLiteral("app")).toString(); const QVariantMap antes = p.value(QStringLiteral("antes")).toMap(); const KConfigGroup g = grupo(id); const QString chave = id.isEmpty() ? QString() : g.readEntry("chave", QString());
        // quem lembrou "ver a tela" não lembrou "mexer no computador": o pedido de controle começa com a chave desligada
        QVariantMap r{{QStringLiteral("ligada"), !chave.isEmpty() && (!p.value(QStringLiteral("controle")).toBool() || comControle(g))}}; QVariantMap e;
        if (!antes.isEmpty()) {
            const QString c = antes.value(QStringLiteral("chave")).toString();
            if (c.isEmpty() ? qAbs(QDateTime::currentSecsSinceEpoch() - antes.value(QStringLiteral("quando")).toLongLong()) < 60 : id.isEmpty() || c == chave) e = antes;
        } else if (!chave.isEmpty() && p.value(QStringLiteral("guardar")).toInt() != 2) e = QJsonDocument::fromJson(g.readEntry("escolha", QByteArray())).object().toVariantMap();
        if (e.isEmpty() || (p.value(QStringLiteral("controle")).toBool() && !e.value(QStringLiteral("controle")).toBool())) return r;
        r[QStringLiteral("fontes")] = e.value(QStringLiteral("escolha")); r[QStringLiteral("vale")] = true; r[QStringLiteral("chave")] = e.value(QStringLiteral("chave")); return r;
    }
    // o que devolver ao app para a próxima vez (vazio: nada)
    Q_INVOKABLE QVariantMap guardar(const QVariantMap &p, const QVariantList &escolha, bool lembrar) const
    {
        const QString id = p.value(QStringLiteral("app")).toString(); KConfigGroup g = grupo(id); QVariantMap r{{QStringLiteral("escolha"), escolha}, {QStringLiteral("controle"), p.value(QStringLiteral("controle")).toBool()}};
        if (lembrar) {
            QString c = id.isEmpty() ? QString() : g.readEntry("chave", QString()); if (c.isEmpty()) c = QString::number(QRandomGenerator::system()->generate64(), 36);
            r[QStringLiteral("chave")] = c; if (!id.isEmpty()) { g.writeEntry("chave", c); g.writeEntry("escolha", QJsonDocument(QJsonObject::fromVariantMap(r)).toJson(QJsonDocument::Compact)); g.sync(); }
            return r;
        }
        if (!id.isEmpty() && g.exists() && (!p.value(QStringLiteral("controle")).toBool() || comControle(g))) { g.deleteGroup(); g.sync(); }
        if (p.value(QStringLiteral("guardar")).toInt() == 0) return {};
        r[QStringLiteral("quando")] = QDateTime::currentSecsSinceEpoch(); return r;
    }
Q_SIGNALS:
    void fotografada(const QString &quem, bool deu);
private:
    static KConfigGroup grupo(const QString &id) { KConfigGroup g(KSharedConfig::openConfig(QStringLiteral("athenarc")), QStringLiteral("Partilha")); return g.group(id.isEmpty() ? QStringLiteral("-") : id); }
    static QImage lerImagem(int fd, const QVariantMap &m, int lado)
    {
        const int w = m.value(QStringLiteral("width")).toInt(), h = m.value(QStringLiteral("height")).toInt(), st = m.value(QStringLiteral("stride")).toInt(); const auto f = QImage::Format(m.value(QStringLiteral("format")).toInt());
        if (w < 1 || h < 1 || w > 16384 || h > 16384 || st < w * 4 || f <= QImage::Format_Invalid || f >= QImage::NImageFormats) { ::close(fd); return {}; }
        QByteArray d(qsizetype(st) * h, Qt::Uninitialized); qsizetype c = 0; pollfd p{fd, POLLIN, 0};
        while (c < d.size()) { if (::poll(&p, 1, 3000) <= 0) break; const ssize_t n = ::read(fd, d.data() + c, size_t(d.size() - c)); if (n <= 0) break; c += n; }
        ::close(fd); if (c < d.size()) return {};
        const QImage i(reinterpret_cast<const uchar *>(d.constData()), w, h, st, f);
        return i.scaled(QSize(qMin(w, lado), qMin(h, lado)), Qt::KeepAspectRatio, Qt::SmoothTransformation).convertToFormat(QImage::Format_ARGB32_Premultiplied).copy();
    }
    void proxima()
    {
        if (m_fila.isEmpty()) { m_ocupada = false; return; }
        m_ocupada = true; const QStringList q = m_fila.dequeue(); const bool tela = q[0] == QLatin1String("tela"); int fd[2]; if (::pipe2(fd, O_CLOEXEC) < 0) { m_ocupada = false; return; }
        auto m = QDBusMessage::createMethodCall(QStringLiteral("org.kde.KWin"), QStringLiteral("/org/kde/KWin/ScreenShot2"), QStringLiteral("org.kde.KWin.ScreenShot2"), tela ? QStringLiteral("CaptureScreen") : QStringLiteral("CaptureWindow"));
        m << q[1] << QVariantMap{{QStringLiteral("include-cursor"), false}, {QStringLiteral("include-decoration"), true}, {QStringLiteral("include-shadow"), false}, {QStringLiteral("native-resolution"), false}} << QVariant::fromValue(QDBusUnixFileDescriptor(fd[1])); ::close(fd[1]);
        auto *w = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(m, 4000), this); const int leitura = fd[0], lado = q[2].toInt(); const QString chave = q[1];
        connect(w, &QDBusPendingCallWatcher::finished, this, [this, w, leitura, lado, chave] {
            w->deleteLater(); const QDBusMessage r = w->reply(); const QVariant a = r.arguments().value(0);
            if (r.type() != QDBusMessage::ReplyMessage || !a.canConvert<QDBusArgument>()) { static bool dito = false; if (!dito) { dito = true; qWarning("athena-dialogo: sem prévia: %s", qPrintable(r.errorMessage())); } ::close(leitura); Q_EMIT fotografada(chave, false); proxima(); return; }
            const QVariantMap dados = qdbus_cast<QVariantMap>(a.value<QDBusArgument>()); auto *f = new QFutureWatcher<QImage>(this);
            connect(f, &QFutureWatcher<QImage>::finished, this, [this, f, chave] { f->deleteLater(); const QImage i = f->result(); if (!i.isNull()) { QMutexLocker t(&s_trava); s_imagens.insert(chave, i); } Q_EMIT fotografada(chave, !i.isNull()); proxima(); });
            f->setFuture(QtConcurrent::run(&Partilha::lerImagem, leitura, dados, lado));
        });
    }
    QQueue<QStringList> m_fila; bool m_ocupada = false;
    static inline QMutex s_trava; static inline QHash<QString, QImage> s_imagens;
};

// image://captura/<raio>/<chave>?<vez>: já no tamanho pedido e com os cantos redondos. Enche o quadro quando a forma é parecida;
// janela muito alta ou muito larga aparece inteira, no meio
class ImagemCaptura : public QQuickImageProvider
{
public:
    ImagemCaptura() : QQuickImageProvider(QQuickImageProvider::Image) {}
    QImage requestImage(const QString &id, QSize *t, const QSize &pedido) override
    {
        const int raio = id.section(QLatin1Char('/'), 0, 0).toInt(); const QImage o = Partilha::imagem(QUrl::fromPercentEncoding(id.section(QLatin1Char('/'), 1).section(QLatin1Char('?'), 0, 0).toUtf8())); const QSize q = pedido.isValid() && !pedido.isEmpty() ? pedido : QSize(428, 262);
        QImage r(q, QImage::Format_ARGB32_Premultiplied); r.fill(Qt::transparent); if (t) *t = q; if (o.isNull()) return r;
        const double a = double(o.width()) / o.height(), b = double(q.width()) / q.height(); const bool enche = a / b < 1.35 && b / a < 1.35;
        const QImage e = o.scaled(q, enche ? Qt::KeepAspectRatioByExpanding : Qt::KeepAspectRatio, Qt::SmoothTransformation); const QPoint onde(int((q.width() - e.width()) / 2), enche ? 0 : int((q.height() - e.height()) / 2));
        QPainter p(&r); p.setRenderHint(QPainter::Antialiasing); QPainterPath c; c.addRoundedRect(enche ? QRectF(QPointF(), QSizeF(q)) : QRectF(onde, QSizeF(e.size())), raio, raio);
        QBrush t2(e); t2.setTransform(QTransform::fromTranslate(onde.x(), onde.y())); p.fillPath(c, t2); return r;
    }
};
