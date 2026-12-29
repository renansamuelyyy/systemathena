#include "sessao.h"
#include <QDateTime>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDir>
#include <QDirIterator>
#include <QFileInfo>
#include <QGuiApplication>
#include <QImage>
#include <QPointer>
#include <QQuickItem>
#include <QQuickItemGrabResult>
#include <QRectF>
#include <algorithm>
#include <cmath>
#include <QSaveFile>
#include <QScreen>
#include <QStandardPaths>
#include <QVideoFrame>
#include <QVideoSink>
#include <QFutureWatcher>
#include <QtConcurrent/QtConcurrent>
#include <KConfigGroup>
#ifdef COM_KSCREEN
#include <KScreenDpms/Dpms>
#endif

static const QString s_arquivo = QStringLiteral("athena-bloqueiorc");

Sessao::Sessao(QObject *pai)
    : QObject(pai)
    , m_cfg(KSharedConfig::openConfig(s_arquivo, KConfig::SimpleConfig))
{
    // o outro programa grava com aviso; aqui só relê o grupo que mudou
    m_vigia = KConfigWatcher::create(m_cfg);
    connect(m_vigia.data(), &KConfigWatcher::configChanged, this, [this](const KConfigGroup &g, const QByteArrayList &) {
        m_cfg->reparseConfiguration();
        Q_EMIT mudou(g.name());
    });

    // bloqueio da sessão: o próprio KDE avisa (org.freedesktop.ScreenSaver, servido pelo ksmserver)
    auto bus = QDBusConnection::sessionBus();
    for (const QString &caminho : {QStringLiteral("/ScreenSaver"), QStringLiteral("/org/freedesktop/ScreenSaver")})
        bus.connect(QString(), caminho, QStringLiteral("org.freedesktop.ScreenSaver"), QStringLiteral("ActiveChanged"), this, SLOT(estadoDoBloqueio(bool)));
    auto m = QDBusMessage::createMethodCall(QStringLiteral("org.freedesktop.ScreenSaver"), QStringLiteral("/ScreenSaver"),
                                            QStringLiteral("org.freedesktop.ScreenSaver"), QStringLiteral("GetActive"));
    auto *w = new QDBusPendingCallWatcher(bus.asyncCall(m), this);
    connect(w, &QDBusPendingCallWatcher::finished, this, [this, w] {
        QDBusPendingReply<bool> r = *w;
        if (!r.isError()) estadoDoBloqueio(r.value());
        w->deleteLater();
    });

#ifdef COM_KSCREEN
    // tela apagada (DPMS): o vídeo para de decodificar enquanto ninguém vê
    m_dpms = new KScreen::Dpms(this);
    connect(m_dpms, &KScreen::Dpms::modeChanged, this, [this](KScreen::Dpms::Mode modo, QScreen *tela) {
        m_telas[tela] = modo == KScreen::Dpms::On;
        atualizarTela();
    });
    connect(qGuiApp, &QGuiApplication::screenRemoved, this, [this](QScreen *tela) { m_telas.remove(tela); atualizarTela(); });
#endif
}

bool Sessao::consultarBloqueio()
{
    auto m = QDBusMessage::createMethodCall(QStringLiteral("org.freedesktop.ScreenSaver"), QStringLiteral("/ScreenSaver"),
                                            QStringLiteral("org.freedesktop.ScreenSaver"), QStringLiteral("GetActive"));
    const QDBusMessage r = QDBusConnection::sessionBus().call(m, QDBus::Block, 500);
    if (r.type() == QDBusMessage::ReplyMessage && !r.arguments().isEmpty()) estadoDoBloqueio(r.arguments().constFirst().toBool());
    return m_bloqueada;
}

void Sessao::estadoDoBloqueio(bool ativo)
{
    qInfo() << "athena-bloqueio: sessão bloqueada =" << ativo;
    if (ativo == m_bloqueada) return;
    m_bloqueada = ativo;
    Q_EMIT bloqueadaMudou();
}

void Sessao::atualizarTela()
{
    bool alguma = m_telas.isEmpty();
    for (auto it = m_telas.cbegin(); it != m_telas.cend(); ++it) alguma = alguma || it.value();
    if (alguma == m_telaLigada) return;
    m_telaLigada = alguma;
    Q_EMIT telaLigadaMudou();
}

QString Sessao::pastaDados() const
{
    return QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + QStringLiteral("/athena");
}

QString Sessao::pastaCache() const
{
    const QString p = QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation) + QStringLiteral("/athena");
    QDir().mkpath(p);
    return p;
}

double Sessao::agora() const { return double(QDateTime::currentMSecsSinceEpoch()); }

QVariant Sessao::ler(const QString &grupo, const QString &chave, const QVariant &padrao) const
{
    const KConfigGroup g = m_cfg->group(grupo);
    if (!g.hasKey(chave)) return padrao;
    const QString v = g.readEntry(chave, QString());
    bool ok = false;
    const double n = v.toDouble(&ok);
    if (ok) return n;
    if (v == QLatin1String("true") || v == QLatin1String("false")) return v == QLatin1String("true");
    return v;
}

void Sessao::gravar(const QString &grupo, const QVariantMap &valores)
{
    KConfigGroup g = m_cfg->group(grupo);
    for (auto it = valores.cbegin(); it != valores.cend(); ++it) {
        const QVariant &v = it.value();
        if (v.typeId() == QMetaType::Double || v.typeId() == QMetaType::Float)
            g.writeEntry(it.key(), QString::number(v.toDouble(), 'f', 3), KConfig::Notify);
        else
            g.writeEntry(it.key(), v.toString(), KConfig::Notify);
    }
    m_cfg->sync();
}

void Sessao::apagarGrupo(const QString &grupo)
{
    m_cfg->deleteGroup(grupo, KConfig::Notify);
    m_cfg->sync();
}

void Sessao::guardarQuadro(QObject *saidaDeVideo, const QString &caminho, const QString &grupo, const QVariantMap &valores)
{
    QVideoSink *sink = saidaDeVideo ? saidaDeVideo->property("videoSink").value<QVideoSink *>() : nullptr;
    if (!sink) return;
    const QVideoFrame quadro = sink->videoFrame();
    if (!quadro.isValid()) return;
    QPointer<Sessao> eu(this);
    // converter e gravar 1920×1080 em PNG leva uns 100 ms: fora da linha da interface
    auto futuro = QtConcurrent::run([quadro, caminho]() mutable {
        QImage img = quadro.toImage().convertToFormat(QImage::Format_RGB32);
        if (img.isNull()) return false;
        QSaveFile f(caminho);
        if (!f.open(QIODevice::WriteOnly)) return false;
        if (!img.save(&f, "PNG", 30)) { f.cancelWriting(); return false; }
        return f.commit();
    });
    auto *w = new QFutureWatcher<bool>(this);
    connect(w, &QFutureWatcher<bool>::finished, this, [eu, w, caminho, grupo, valores] {
        const bool ok = w->result();
        w->deleteLater();
        if (!eu || !ok) return;
        eu->gravar(grupo, valores);
        Q_EMIT eu->quadroGuardado(caminho);
    });
    w->setFuture(futuro);
}

bool Sessao::existe(const QString &caminho) const { return QFileInfo::exists(caminho); }

QString Sessao::primeiroArquivo(const QString &pasta, const QStringList &filtros) const
{
    QDirIterator it(pasta, filtros, QDir::Files);
    QStringList achados;
    while (it.hasNext()) achados << it.next();
    achados.sort();
    return achados.isEmpty() ? QString() : achados.first();
}

// a luz (0 a 1) que 92% do pedaço não passa: um poste aceso no meio conta, um pontinho de estrela não
void Sessao::medirFundo(QObject *papel, const QVariantList &pedacos)
{
    auto *item = qobject_cast<QQuickItem *>(papel); if (!item) return;
    const auto foto = item->grabToImage(QSize(240, 135)); if (!foto) return;
    connect(foto.data(), &QQuickItemGrabResult::ready, this, [this, foto, pedacos] {
        const QImage im = foto->image().convertToFormat(QImage::Format_RGB32); if (im.isNull()) return;
        const auto luz = [](int v) { const double c = v / 255.; return c <= .04045 ? c / 12.92 : std::pow((c + .055) / 1.055, 2.4); };
        QVariantList r;
        for (const QVariant &p : pedacos) {
            const QRectF q = p.toRectF(); QList<double> l; const QRect a = QRect(int(q.x() * im.width()), int(q.y() * im.height()), qMax(1, int(q.width() * im.width())), qMax(1, int(q.height() * im.height()))).intersected(im.rect());
            for (int y = a.top(); y <= a.bottom(); ++y) for (int x = a.left(); x <= a.right(); ++x) { const QRgb c = im.pixel(x, y); l << .2126 * luz(qRed(c)) + .7152 * luz(qGreen(c)) + .0722 * luz(qBlue(c)); }
            std::sort(l.begin(), l.end()); r << (l.isEmpty() ? 0. : l[qsizetype(double(l.size() - 1) * .92)]);
        }
        Q_EMIT fundoMedido(r);
    });
}
