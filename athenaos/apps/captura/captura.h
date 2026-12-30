#pragma once
// A tela congelada, as marcas por cima e o resultado. Quem fotografa é o KWin (org.kde.KWin.ScreenShot2), em pixels de verdade.
#include <QClipboard>
#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusUnixFileDescriptor>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QGuiApplication>
#include <QImage>
#include <QMutex>
#include <QPainter>
#include <QPainterPath>
#include <QProcess>
#include <QQuickImageProvider>
#include <QQuickPaintedItem>
#include <QScreen>
#include <QStandardPaths>
#include <QTimer>
#include <fcntl.h>
#include <functional>
#include <poll.h>
#include <thread>
#include <unistd.h>

struct Marca { QString tipo; QColor cor; QList<QPointF> p; QString texto; };       // seta | caneta | quadro | texto | borrao

class Captura : public QObject
{
    Q_OBJECT
    Q_PROPERTY(int versao READ versao NOTIFY mudou)             // muda a cada foto nova
    Q_PROPERTY(int marcas READ marcas NOTIFY marcasMudou)
public:
    using QObject::QObject;
    int versao() const { return m_versao; }
    int marcas() const { return int(m_marcas.size()); }
    static QImage foto(const QString &chave) { QMutexLocker t(&s_trava); return s_fotos.value(chave); }

    // ── fotografar: todas as telas de uma vez, antes de a ferramenta aparecer
    Q_INVOKABLE void fotografar()
    {
        const auto telas = QGuiApplication::screens(); m_faltam = int(telas.size()); m_deu = 0;
        for (QScreen *s : telas) pedir(QStringLiteral("CaptureScreen"), {s->name()}, s->geometry().size(), [this, n = s->name()](const QImage &i) {
            if (!i.isNull()) { guardarFoto(n, i); ++m_deu; }
            if (--m_faltam == 0) { ++m_versao; Q_EMIT mudou(); Q_EMIT m_deu ? pronta() : falhou(); }
        });
    }
    // a janela sozinha, sem o que está por cima dela
    // (às vezes o KWin devolve a janela vazia, logo depois de a tela mudar: tenta mais duas vezes antes de desistir)
    Q_INVOKABLE void fotografarJanela(const QString &uuid, qreal w, qreal h, int resta = 2)
    {
        pedir(QStringLiteral("CaptureWindow"), {uuid}, QSize(qRound(w), qRound(h)), [this, uuid, w, h, resta](const QImage &i) {
            if (i.isNull() && resta > 0) { QTimer::singleShot(150, this, [this, uuid, w, h, resta] { fotografarJanela(uuid, w, h, resta - 1); }); return; }
            if (!i.isNull()) { guardarFoto(uuid, i); ++m_versao; Q_EMIT mudou(); }
            Q_EMIT janelaPronta(uuid, !i.isNull());
        });
    }
    // tudo num arquivo só, sem perguntar (a tecla Print)
    void telaInteira(const QString &arq)
    {
        pedir(QStringLiteral("CaptureWorkspace"), {}, {}, [arq](const QImage &i) { QCoreApplication::exit(!i.isNull() && i.save(arq, "PNG") ? 0 : 1); });
    }

    // ── marcas (em pixels lógicos da tela)
    Q_INVOKABLE void comecar(const QString &tipo, const QColor &cor, qreal x, qreal y) { m_marcas.append({tipo, cor, {QPointF(x, y), QPointF(x, y)}, {}}); Q_EMIT marcasMudou(); }
    Q_INVOKABLE void andar(qreal x, qreal y)
    {
        if (m_marcas.isEmpty()) return; Marca &m = m_marcas.last(); const QPointF q(x, y);
        if (m.tipo == QLatin1String("caneta")) { if (QLineF(m.p.last(), q).length() < 1.5) return; m.p.append(q); } else m.p.last() = q;
        Q_EMIT marcasMudou();
    }
    Q_INVOKABLE void terminar()        // um clique sem arrastar não deixa marca invisível
    {
        if (m_marcas.isEmpty()) return; const Marca &m = m_marcas.last(); if (m.tipo != QLatin1String("caneta") && QLineF(m.p.first(), m.p.last()).length() < 4) { m_marcas.removeLast(); Q_EMIT marcasMudou(); }
    }
    Q_INVOKABLE void escrever(const QString &t, const QColor &cor, qreal x, qreal y) { if (t.trimmed().isEmpty()) return; m_marcas.append({QStringLiteral("texto"), cor, {QPointF(x, y)}, t}); Q_EMIT marcasMudou(); }
    Q_INVOKABLE void desfazer() { if (!m_marcas.isEmpty()) { m_marcas.removeLast(); Q_EMIT marcasMudou(); } }
    Q_INVOKABLE void limpar() { m_marcas.clear(); Q_EMIT marcasMudou(); }

    static void pintar(QPainter *p, const Marca &m, const QImage &fundo, const QPointF &origem)
    {
        p->setRenderHint(QPainter::Antialiasing); p->setPen(QPen(m.cor, 5, Qt::SolidLine, Qt::RoundCap, Qt::RoundJoin)); p->setBrush(Qt::NoBrush);
        const QPointF a = m.p.first(), b = m.p.last();
        if (m.tipo == QLatin1String("seta")) {
            const QLineF l(a, b); if (l.length() < 2) return; p->drawLine(l);
            const qreal t = qBound(14.0, l.length() * .28, 38.0); QLineF c(b, a); c.setLength(t);
            for (qreal g : {-32.0, 32.0}) { QLineF d = c; d.setAngle(c.angle() + g); p->drawLine(d); }
        } else if (m.tipo == QLatin1String("caneta")) {
            QPainterPath c(m.p.first()); for (qsizetype i = 1; i + 1 < m.p.size(); ++i) c.quadTo(m.p[i], (m.p[i] + m.p[i + 1]) / 2); c.lineTo(m.p.last()); p->drawPath(c);
        } else if (m.tipo == QLatin1String("quadro")) p->drawRoundedRect(QRectF(a, b).normalized(), 5, 5);
        else if (m.tipo == QLatin1String("texto")) {
            QFont f(QStringLiteral("Inter")); f.setPixelSize(24); f.setWeight(QFont::DemiBold); const QFontMetricsF met(f); QPainterPath c; c.addText(a + QPointF(0, met.ascent()), f, m.texto);
            p->setPen(QPen(m.cor.lightnessF() > .6 ? QColor(0, 0, 0, 150) : QColor(255, 255, 255, 210), 4, Qt::SolidLine, Qt::RoundCap, Qt::RoundJoin)); p->drawPath(c); p->fillPath(c, m.cor);       // o contorno deixa ler em qualquer fundo
        } else if (m.tipo == QLatin1String("borrao")) {
            const QRectF r = QRectF(a, b).normalized(); if (r.width() < 4 || r.height() < 4 || fundo.isNull()) return;
            // encolhe até sobrar um ponto a cada 14 px e estica de volta: o que estava escrito não existe mais na imagem
            const qreal k = fundo.devicePixelRatio(); const QRect px = QRectF((r.topLeft() - origem) * k, r.size() * k).toAlignedRect().intersected(fundo.rect()); if (px.isEmpty()) return;
            QImage i = fundo.copy(px); i.setDevicePixelRatio(1); const int passo = qMax(8, qRound(14 * k));
            i = i.scaled(qMax(1, px.width() / passo), qMax(1, px.height() / passo), Qt::IgnoreAspectRatio, Qt::SmoothTransformation).scaled(px.size(), Qt::IgnoreAspectRatio, Qt::SmoothTransformation);
            p->drawImage(QRectF(QPointF(px.topLeft()) / k + origem, QSizeF(px.size()) / k), i);
        }
    }
    const QList<Marca> &todas() const { return m_marcas; }
    // a parte escolhida, em pixels de verdade, com as marcas. quem: a tela, ou a janela (aí a origem é o canto dela)
    QImage compor(const QString &quem, const QRectF &sel, bool janela) const
    {
        const QImage f = foto(quem); if (f.isNull() || sel.isEmpty()) return {};
        const qreal k = f.devicePixelRatio(); const QPointF o = janela ? sel.topLeft() : QPointF();
        QImage r((sel.size() * k).toSize().expandedTo(QSize(1, 1)), janela ? QImage::Format_ARGB32_Premultiplied : QImage::Format_RGB32); r.fill(janela ? Qt::transparent : Qt::black); r.setDevicePixelRatio(k);
        QPainter p(&r); p.translate(-sel.topLeft()); p.drawImage(o, f); for (const Marca &m : m_marcas) pintar(&p, m, f, o); p.end(); r.setDevicePixelRatio(1); return r;
    }
    Q_INVOKABLE bool copiar(const QString &quem, const QRectF &sel, bool janela)
    {
        const QImage i = compor(quem, sel, janela); if (i.isNull()) return false;
        const QString arq = QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation) + QStringLiteral("/athena-captura.png"); QFile::remove(arq); if (!i.save(arq, "PNG", 60)) return false;
        // o wl-copy continua segurando a imagem depois que esta ferramenta fecha
        QProcess p; p.setStandardInputFile(arq); p.start(QStringLiteral("wl-copy"), {QStringLiteral("--type"), QStringLiteral("image/png")}); const bool ok = p.waitForFinished(5000) && p.exitCode() == 0; if (ok) avisar(QStringLiteral("captura-copiada"), QStringLiteral("%1 × %2").arg(i.width()).arg(i.height()));
        return ok;
    }
    Q_INVOKABLE bool guardar(const QString &quem, const QRectF &sel, bool janela)
    {
        const QImage i = compor(quem, sel, janela); if (i.isNull()) return false;
        const QString pasta = QStandardPaths::writableLocation(QStandardPaths::PicturesLocation) + QStringLiteral("/Prints"); QDir().mkpath(pasta);
        const QString base = pasta + QStringLiteral("/Print ") + QDateTime::currentDateTime().toString(QStringLiteral("yyyy-MM-dd 'às' HH.mm.ss")); QString arq = base + QStringLiteral(".png"); for (int n = 2; QFile::exists(arq); ++n) arq = base + QStringLiteral(" (%1).png").arg(n);
        if (!i.save(arq, "PNG", 60)) { avisar(QStringLiteral("captura-erro"), QStringLiteral("Não consegui guardar em Imagens. O disco está cheio?")); return false; }
        avisar(QStringLiteral("print"), arq); return true;
    }
    static void avisar(const QString &tipo, const QString &texto) { QDBusConnection::sessionBus().call(QDBusMessage::createMethodCall(QStringLiteral("org.athena.Barra"), QStringLiteral("/org/athena/Barra"), QStringLiteral("org.athena.Barra"), QStringLiteral("Indicador")) << tipo << texto, QDBus::Block, 800); }
Q_SIGNALS:
    void mudou();
    void marcasMudou();
    void pronta();
    void falhou();
    void janelaPronta(const QString &uuid, bool deu);
private:
    static void guardarFoto(const QString &chave, const QImage &i) { QMutexLocker t(&s_trava); s_fotos.insert(chave, i); }
    static QImage ler(int fd, const QVariantMap &m)
    {
        const int w = m.value(QStringLiteral("width")).toInt(), h = m.value(QStringLiteral("height")).toInt(), st = m.value(QStringLiteral("stride")).toInt(); const auto f = QImage::Format(m.value(QStringLiteral("format")).toInt());
        if (w < 1 || h < 1 || w > 32768 || h > 32768 || st < w * 4 || f <= QImage::Format_Invalid || f >= QImage::NImageFormats) { qWarning("athena-captura: imagem de %d x %d, linha %d, formato %d", w, h, st, int(f)); ::close(fd); return {}; }
        QImage i(w, h, f); if (i.isNull()) { ::close(fd); return {}; } pollfd p{fd, POLLIN, 0}; QByteArray linha(st, Qt::Uninitialized);
        for (int y = 0; y < h; ++y) { int c = 0; while (c < st) { if (::poll(&p, 1, 3000) <= 0) { ::close(fd); return {}; } const ssize_t n = ::read(fd, linha.data() + c, size_t(st - c)); if (n <= 0) { ::close(fd); return {}; } c += int(n); } memcpy(i.scanLine(y), linha.constData(), size_t(qMin<qsizetype>(st, i.bytesPerLine()))); }
        ::close(fd); return i;
    }
    void pedir(const QString &metodo, const QVariantList &antes, const QSize &logico, const std::function<void(const QImage &)> &feito)
    {
        const auto entregar = [feito, logico](QImage i) { if (!i.isNull() && logico.width() > 0) i.setDevicePixelRatio(qreal(i.width()) / logico.width()); feito(i); };
        // SOMENTE TESTE: na bancada o KWin não fotografa; a imagem vem de um arquivo
        if (const QString t = qEnvironmentVariable("ATHENA_TESTE_TELA"); !t.isEmpty()) { QTimer::singleShot(30, this, [entregar, t] { entregar(QImage(t)); }); return; }
        int fd[2]; if (::pipe2(fd, O_CLOEXEC) < 0) { entregar({}); return; }
        auto m = QDBusMessage::createMethodCall(QStringLiteral("org.kde.KWin"), QStringLiteral("/org/kde/KWin/ScreenShot2"), QStringLiteral("org.kde.KWin.ScreenShot2"), metodo);
        for (const QVariant &v : antes) m << v;
        m << QVariantMap{{QStringLiteral("include-cursor"), false}, {QStringLiteral("include-decoration"), true}, {QStringLiteral("include-shadow"), false}, {QStringLiteral("native-resolution"), true}} << QVariant::fromValue(QDBusUnixFileDescriptor(fd[1])); ::close(fd[1]);
        auto *w = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(m, 5000), this); const int leitura = fd[0];
        connect(w, &QDBusPendingCallWatcher::finished, this, [this, w, leitura, entregar] {
            w->deleteLater(); const QDBusMessage r = w->reply(); const QVariant a = r.arguments().value(0);
            if (r.type() != QDBusMessage::ReplyMessage || !a.canConvert<QDBusArgument>()) { qWarning("athena-captura: %s", qPrintable(r.errorMessage())); ::close(leitura); entregar({}); return; }
            const QVariantMap d = qdbus_cast<QVariantMap>(a.value<QDBusArgument>());
            std::thread([this, leitura, d, entregar] { const QImage i = ler(leitura, d); QMetaObject::invokeMethod(this, [entregar, i] { entregar(i); }, Qt::QueuedConnection); }).detach();
        });
    }
    QList<Marca> m_marcas; int m_versao = 0, m_faltam = 0, m_deu = 0;
    static inline QMutex s_trava; static inline QHash<QString, QImage> s_fotos;
};

// image://foto/<tela ou janela>?<versão>
class FotoDaTela : public QQuickImageProvider
{
public:
    FotoDaTela() : QQuickImageProvider(QQuickImageProvider::Image) {}
    QImage requestImage(const QString &id, QSize *t, const QSize &) override { QImage i = Captura::foto(QUrl::fromPercentEncoding(id.section(QLatin1Char('?'), 0, 0).toUtf8())); i.setDevicePixelRatio(1); if (t) *t = i.size(); return i; }
};

// as marcas por cima da foto, ao vivo (a mesma pintura que vai para o arquivo)
class FolhaDeMarcas : public QQuickPaintedItem
{
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(Captura *captura MEMBER m_c WRITE por NOTIFY mudou)
    Q_PROPERTY(QString quem MEMBER m_quem NOTIFY mudou)
    Q_PROPERTY(QPointF origem MEMBER m_o NOTIFY mudou)
public:
    explicit FolhaDeMarcas(QQuickItem *p = nullptr) : QQuickPaintedItem(p) { connect(this, &FolhaDeMarcas::mudou, this, [this] { update(); }); }
    void por(Captura *c) { if (m_c == c) return; m_c = c; if (c) connect(c, &Captura::marcasMudou, this, [this] { update(); }); Q_EMIT mudou(); }
    void paint(QPainter *p) override { if (!m_c) return; const QImage f = Captura::foto(m_quem); for (const Marca &m : m_c->todas()) Captura::pintar(p, m, f, m_o); }
Q_SIGNALS:
    void mudou();
private:
    Captura *m_c = nullptr; QString m_quem; QPointF m_o;
};
