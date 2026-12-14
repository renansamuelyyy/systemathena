// Vigia dos cofres fortes (athena-criptografia --vigia): roda só enquanto houver cofre forte aberto, sem janela.
// Tranca (à força, fechando os programas que estiverem com arquivo do cofre aberto) quando:
//   a tela bloqueia · o PC vai suspender · o PC vai desligar · a chave física sai · fica parado o tempo escolhido.
#include "vigia.h"
#include "rastros.h"
#include <QDateTime>
#include <QFileInfo>
#include <KConfigGroup>
#include <KSharedConfig>
#include <QCoreApplication>
#include <QCryptographicHash>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusReply>
#include <QDBusUnixFileDescriptor>
#include <QDir>
#include <QFile>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLockFile>
#include <QStandardPaths>
#include <QTimer>
#include <unistd.h>

namespace
{
QString pastaDados() { return QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + QStringLiteral("/athena/cofres"); }
QString arquivoAbertos() { return QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation) + QStringLiteral("/athena/cofres-abertos.json"); }
QString nomeMapa(const QString &arquivo, quint64 inicio)
{
    const QString real = QFileInfo(arquivo).canonicalFilePath();
    const QByteArray h = QCryptographicHash::hash((real + QLatin1Char('|') + QString::number(inicio)).toUtf8(), QCryptographicHash::Sha256).toHex().left(16);
    return QStringLiteral("athena-cofre-%1-%2").arg(::getuid()).arg(QString::fromLatin1(h));
}
}

Vigia::Vigia(QObject *pai) : QObject(pai)
{
    QDBusConnection s = QDBusConnection::sessionBus();
    for (const QString &caminho : {QStringLiteral("/ScreenSaver"), QStringLiteral("/org/freedesktop/ScreenSaver")})
        s.connect(QStringLiteral("org.freedesktop.ScreenSaver"), caminho, QStringLiteral("org.freedesktop.ScreenSaver"), QStringLiteral("ActiveChanged"), this,
                  SLOT(telaBloqueada(bool)));
    QDBusConnection y = QDBusConnection::systemBus();
    y.connect(QStringLiteral("org.freedesktop.login1"), QStringLiteral("/org/freedesktop/login1"), QStringLiteral("org.freedesktop.login1.Manager"),
              QStringLiteral("PrepareForSleep"), this, SLOT(vaiSuspender(bool)));
    y.connect(QStringLiteral("org.freedesktop.login1"), QStringLiteral("/org/freedesktop/login1"), QStringLiteral("org.freedesktop.login1.Manager"),
              QStringLiteral("PrepareForShutdown"), this, SLOT(vaiDesligar(bool)));
    segurar();
    auto *t = new QTimer(this);
    t->setInterval(2000);
    connect(t, &QTimer::timeout, this, &Vigia::conferir);
    t->start();
    conferir();
}

// segura a suspensão e o desligamento um instante, para dar tempo de trancar antes
void Vigia::segurar()
{
    QDBusMessage m = QDBusMessage::createMethodCall(QStringLiteral("org.freedesktop.login1"), QStringLiteral("/org/freedesktop/login1"),
                                                    QStringLiteral("org.freedesktop.login1.Manager"), QStringLiteral("Inhibit"));
    m << QStringLiteral("sleep:shutdown") << QStringLiteral("Athena") << QStringLiteral("Trancar os cofres fortes") << QStringLiteral("delay");
    const QDBusReply<QDBusUnixFileDescriptor> r = QDBusConnection::systemBus().call(m);
    if (r.isValid()) m_inibidor = r.value();
}

QList<Vigia::Aberto> Vigia::abertos() const
{
    QList<Aberto> r;
    KSharedConfig::Ptr cfg = KSharedConfig::openConfig(QStringLiteral("athena-cofresrc"), KConfig::SimpleConfig);
    cfg->reparseConfiguration();
    const QJsonArray l = QJsonDocument::fromJson(cfg->group(QStringLiteral("Cofres")).readEntry("Lista", QStringLiteral("[]")).toUtf8()).array();
    QFile fa(arquivoAbertos());
    const QJsonObject com = fa.open(QIODevice::ReadOnly) ? QJsonDocument::fromJson(fa.readAll()).object() : QJsonObject();
    for (const QJsonValue &v : l) {
        const QJsonObject c = v.toObject();
        if (!c.value(QStringLiteral("forte")).toBool()) continue;
        const QString id = c.value(QStringLiteral("id")).toString();
        QFile fm(pastaDados() + QLatin1Char('/') + id + QStringLiteral(".meta"));
        if (!fm.open(QIODevice::ReadOnly)) continue;
        const quint64 total = quint64(QJsonDocument::fromJson(fm.readAll()).object().value(QStringLiteral("tamanho")).toDouble()) / (1024 * 1024) * (1024 * 1024);
        const quint64 reserva = (total / 4) / (1024 * 1024) * (1024 * 1024);
        const QString arq = pastaDados() + QLatin1Char('/') + id + QStringLiteral(".cofre");
        for (quint64 inicio : {quint64(0), total - reserva}) {
            if (!QFile::exists(QStringLiteral("/dev/mapper/") + nomeMapa(arq, inicio))) continue;
            r.append({id, arq, inicio, c.value(QStringLiteral("trancarTela")).toBool(true), c.value(QStringLiteral("trancarSuspender")).toBool(true),
                      c.value(QStringLiteral("trancarChave")).toBool(true), c.value(QStringLiteral("trancarApos")).toInt(15), com.value(id).toString(), c.value(QStringLiteral("nome")).toString()});
        }
    }
    return r;
}

void Vigia::trancar(const Aberto &a, const char *motivo)
{
    QDBusMessage m = QDBusMessage::createMethodCall(QStringLiteral("org.athena.Cofre"), QStringLiteral("/org/athena/Cofre"), QStringLiteral("org.athena.Cofre1"),
                                                    QStringLiteral("Trancar"));
    m << a.arquivo << qulonglong(a.inicio) << true;
    const QDBusMessage r = QDBusConnection::systemBus().call(m, QDBus::Block, 60000);
    qInfo("athena-cofre-vigia: trancou (%s): %s", motivo, qPrintable(r.arguments().value(0).toString()));
    // registro curto (só o motivo e a hora, nunca nada do conteúdo), na pasta temporária da sessão
    QFile reg(QFileInfo(arquivoAbertos()).absolutePath() + QStringLiteral("/vigia.log"));
    if (reg.open(QIODevice::Append)) reg.write(QStringLiteral("%1 %2 %3\n").arg(QDateTime::currentDateTime().toString(Qt::ISODate), a.id, QLatin1String(motivo)).toUtf8());
    // tira da lista dos abertos
    QFile f(arquivoAbertos());
    QJsonObject o;
    if (f.open(QIODevice::ReadOnly)) { o = QJsonDocument::fromJson(f.readAll()).object(); f.close(); }
    o.remove(a.id);
    if (f.open(QIODevice::WriteOnly | QIODevice::Truncate)) f.write(QJsonDocument(o).toJson(QJsonDocument::Compact));
    f.close();
    // miniaturas, recentes e histórico do que estava no cofre
    if (!a.nome.isEmpty()) limparRastrosAgora(QDir::homePath() + QStringLiteral("/Cofres/") + a.nome);
}

namespace
{
bool pontoMontado(const QString &pasta)
{
    QFile f(QStringLiteral("/proc/self/mounts"));
    if (!f.open(QIODevice::ReadOnly)) return true;   // sem como saber: não tranca por engano
    QString alvo = QDir::cleanPath(pasta);
    alvo.replace(QLatin1Char(' '), QStringLiteral("\\040"));
    for (const QByteArray &l : f.readAll().split('\n')) {
        const QList<QByteArray> c = l.split(' ');
        if (c.size() > 1 && QString::fromUtf8(c[1]) == alvo) return true;
    }
    return false;
}
}

void Vigia::conferir()
{
    const QList<Aberto> l = abertos();
    if (l.isEmpty()) { QCoreApplication::quit(); return; }
    // tempo parado (o ScreenSaver do Plasma responde em segundos)
    QDBusMessage m = QDBusMessage::createMethodCall(QStringLiteral("org.freedesktop.ScreenSaver"), QStringLiteral("/ScreenSaver"),
                                                    QStringLiteral("org.freedesktop.ScreenSaver"), QStringLiteral("GetSessionIdleTime"));
    const QDBusMessage r = QDBusConnection::sessionBus().call(m, QDBus::Block, 3000);
    // o Plasma responde em milissegundos (KIdleTime), não em segundos como diz a especificação
    const qint64 parado = r.type() == QDBusMessage::ReplyMessage ? r.arguments().value(0).toLongLong() / 1000 : -1;
    for (const Aberto &a : l) {
        if (a.apos > 0 && parado >= qint64(a.apos) * 60) { trancar(a, "tempo parado"); continue; }
        if (!a.trancarChave || a.chave.isEmpty()) continue;
        // a chave com que abriu saiu?
        const QString tipo = a.chave.section(QLatin1Char('|'), 0, 0), onde = a.chave.section(QLatin1Char('|'), 1);
        // pendrive: a pasta dele precisa continuar montada (a chave fica numa pasta escondida, então "pasta vazia" não serve de sinal)
        const bool saiu = tipo == QLatin1String("pendrive") ? !pontoMontado(onde) : tipo == QLatin1String("fido") ? !QFile::exists(onde) : false;
        if (saiu) trancar(a, "chave retirada");
    }
}

void Vigia::telaBloqueada(bool ativa)
{
    if (!ativa) return;
    for (const Aberto &a : abertos())
        if (a.trancarTela) trancar(a, "tela bloqueada");
}

void Vigia::vaiSuspender(bool vai)
{
    if (!vai) { segurar(); return; }
    for (const Aberto &a : abertos())
        if (a.trancarSuspender) trancar(a, "suspensão");
    m_inibidor = QDBusUnixFileDescriptor();   // pronto: pode suspender
}

void Vigia::vaiDesligar(bool vai)
{
    if (!vai) return;
    for (const Aberto &a : abertos()) trancar(a, "desligando");
    m_inibidor = QDBusUnixFileDescriptor();
}

int rodarVigia(int argc, char **argv)
{
    QCoreApplication app(argc, argv);
    QDir().mkpath(QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation) + QStringLiteral("/athena"));
    QLockFile trava(QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation) + QStringLiteral("/athena/cofre-vigia.lock"));
    if (!trava.tryLock(0)) return 0;   // já tem um vigia
    Vigia v;
    return app.exec();
}
