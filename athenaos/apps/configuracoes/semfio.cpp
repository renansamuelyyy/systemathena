#include "semfio.h"
#include <KConfig>
#include <KConfigGroup>
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusMessage>
#include <QDBusObjectPath>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QProcess>
#include <QStandardPaths>

namespace {
const QString OBEX = QStringLiteral("org.bluez.obex"), TR = QStringLiteral("org.bluez.obex.Transfer1");
QDBusConnection ses() { return QDBusConnection::sessionBus(); }
}

// ── som: o PipeWire dá ao fone um "perfil": A2DP (música, sem microfone) ou HFP (chamada, com microfone)
void SemFio::verSom()
{
    auto *p = new QProcess(this);
    connect(p, &QProcess::finished, this, [this, p] {
        p->deleteLater(); QVariantMap n; QHash<QString, QStringList> perfis;
        for (const QJsonValue &v : QJsonDocument::fromJson(p->readAllStandardOutput()).array()) {
            const QJsonObject c = v.toObject(); const QString nome = c.value(QStringLiteral("name")).toString(); if (!nome.startsWith(QLatin1String("bluez_card."))) continue;
            QString musica, chamada; int pm = -1, pc = -1; const QJsonObject ps = c.value(QStringLiteral("profiles")).toObject();
            for (auto i = ps.begin(); i != ps.end(); ++i) {
                const QJsonObject o = i.value().toObject(); const int pr = o.value(QStringLiteral("priority")).toInt(); if (o.contains(QStringLiteral("available")) && !o.value(QStringLiteral("available")).toBool()) continue;
                if (i.key().startsWith(QLatin1String("a2dp-sink")) && pr > pm) { pm = pr; musica = i.key(); } else if (i.key().startsWith(QLatin1String("headset-head-unit")) && pr > pc) { pc = pr; chamada = i.key(); }
            }
            if (musica.isEmpty() || chamada.isEmpty()) continue;
            const QString e = nome.mid(11).replace(QLatin1Char('_'), QLatin1Char(':')); perfis[e] = {nome, musica, chamada};
            n[e] = c.value(QStringLiteral("active_profile")).toString().startsWith(QLatin1String("headset-head-unit"));
        }
        m_perfis = perfis; if (n != m_som) { m_som = n; Q_EMIT somMudou(); }
    });
    connect(p, &QProcess::errorOccurred, p, &QObject::deleteLater);
    p->start(QStringLiteral("pactl"), {QStringLiteral("-f"), QStringLiteral("json"), QStringLiteral("list"), QStringLiteral("cards")});
}
void SemFio::definirSom(const QString &e, bool chamada)
{
    const QStringList l = m_perfis.value(e); if (l.size() < 3) return;
    m_som[e] = chamada; Q_EMIT somMudou();
    auto *p = new QProcess(this); connect(p, &QProcess::finished, this, [this, p] { p->deleteLater(); verSom(); }); connect(p, &QProcess::errorOccurred, p, &QObject::deleteLater);
    p->start(QStringLiteral("pactl"), {QStringLiteral("set-card-profile"), l[0], chamada ? l[2] : l[1]});
}

// ── mandar arquivos: um de cada vez, pela mesma conversa com o aparelho
void SemFio::dizer(const QString &t) { if (t.isEmpty()) m_enviando.remove(m_para); else m_enviando[m_para] = t; Q_EMIT enviandoMudou(); }
void SemFio::mandar(const QString &e, const QList<QUrl> &arquivos)
{
    if (!m_para.isEmpty()) return;
    for (const QUrl &u : arquivos) if (u.isLocalFile() && QFileInfo(u.toLocalFile()).isFile()) m_fila << u.toLocalFile();
    if (m_fila.isEmpty()) return;
    m_para = e; dizer(QStringLiteral("Esperando o aparelho aceitar"));
    auto m = QDBusMessage::createMethodCall(OBEX, QStringLiteral("/org/bluez/obex"), QStringLiteral("org.bluez.obex.Client1"), QStringLiteral("CreateSession")); m << e << QVariantMap{{QStringLiteral("Target"), QStringLiteral("opp")}};
    auto *w = new QDBusPendingCallWatcher(ses().asyncCall(m, 60000), this);
    connect(w, &QDBusPendingCallWatcher::finished, this, [this](QDBusPendingCallWatcher *w) {
        w->deleteLater(); const QDBusPendingReply<QDBusObjectPath> r = *w;
        if (r.isError()) { qWarning("bluetooth: %s", qPrintable(r.error().message())); acabou(QStringLiteral("O aparelho não respondeu. Veja se ele está por perto e com o Bluetooth ligado")); return; }
        m_sessao = r.value().path(); proximo();
    });
}
void SemFio::proximo()
{
    if (m_fila.isEmpty()) { acabou({}); return; }
    const QString f = m_fila.takeFirst(); m_arquivo = QFileInfo(f).fileName(); m_tamanho = QFileInfo(f).size();
    auto m = QDBusMessage::createMethodCall(OBEX, m_sessao, QStringLiteral("org.bluez.obex.ObjectPush1"), QStringLiteral("SendFile")); m << f;
    auto *w = new QDBusPendingCallWatcher(ses().asyncCall(m, 60000), this);
    connect(w, &QDBusPendingCallWatcher::finished, this, [this](QDBusPendingCallWatcher *w) {
        w->deleteLater(); const QDBusPendingReply<QDBusObjectPath, QVariantMap> r = *w;
        if (r.isError()) { qWarning("bluetooth: %s", qPrintable(r.error().message())); acabou(QStringLiteral("Não deu para mandar %1").arg(m_arquivo)); return; }
        m_caminho = r.argumentAt<0>().path();
        ses().connect(OBEX, m_caminho, QStringLiteral("org.freedesktop.DBus.Properties"), QStringLiteral("PropertiesChanged"), this, SLOT(transferencia(QString,QVariantMap,QStringList)));
        transferencia(TR, r.argumentAt<1>(), {});
    });
}
void SemFio::transferencia(const QString &i, const QVariantMap &p, const QStringList &)
{
    if (i != TR || m_para.isEmpty()) return;
    const QString e = p.value(QStringLiteral("Status")).toString();
    if (p.contains(QStringLiteral("Transferred")) && m_tamanho && e != QLatin1String("complete")) { const int por = int(p.value(QStringLiteral("Transferred")).toULongLong() * 100 / m_tamanho); dizer(por > 0 ? QStringLiteral("Mandando %1, %2%").arg(m_arquivo).arg(por) : QStringLiteral("Esperando o aparelho aceitar")); }
    if (e != QLatin1String("complete") && e != QLatin1String("error")) return;
    ses().disconnect(OBEX, m_caminho, QStringLiteral("org.freedesktop.DBus.Properties"), QStringLiteral("PropertiesChanged"), this, SLOT(transferencia(QString,QVariantMap,QStringList)));
    if (e == QLatin1String("error")) acabou(QStringLiteral("O aparelho não aceitou %1").arg(m_arquivo)); else proximo();
}
void SemFio::acabou(const QString &erro)
{
    if (!m_sessao.isEmpty()) { auto m = QDBusMessage::createMethodCall(OBEX, QStringLiteral("/org/bluez/obex"), QStringLiteral("org.bluez.obex.Client1"), QStringLiteral("RemoveSession")); m << QVariant::fromValue(QDBusObjectPath(m_sessao)); ses().send(m); }
    const QString para = m_para; dizer({}); m_para.clear(); m_sessao.clear(); m_fila.clear(); Q_EMIT mandou(para, erro);
}

// ── receber: quem recebe é o obexd; quem pergunta e guarda é a barra (shell/barra/receber.h)
bool SemFio::recebe() const { return qEnvironmentVariableIsSet("ATHENA_TESTE_DBUS") || QFileInfo::exists(QStringLiteral("/usr/lib/systemd/user/obex.service")); }
int SemFio::modoReceber() const
{
    if (QFileInfo(QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + QStringLiteral("/systemd/user/obex.service")).symLinkTarget() == QLatin1String("/dev/null")) return 2;
    const KConfig c(QStringLiteral("bluedevilreceiverrc"), KConfig::NoGlobals); return c.group(QStringLiteral("General")).readEntry("autoAccept", 0) > 0 ? 1 : 0;
}
void SemFio::definirModoReceber(int modo)
{
    if (modo < 2) { KConfig c(QStringLiteral("bluedevilreceiverrc"), KConfig::NoGlobals); c.group(QStringLiteral("General")).writeEntry("autoAccept", modo); c.sync(); }
    const bool era = modoReceber() == 2; const auto sc = [](const QStringList &a) { QProcess::execute(QStringLiteral("systemctl"), QStringList{QStringLiteral("--user")} + a); };
    if (modo == 2 && !era) sc({QStringLiteral("mask"), QStringLiteral("--now"), QStringLiteral("obex.service")});
    if (modo < 2 && era) { sc({QStringLiteral("unmask"), QStringLiteral("obex.service")}); sc({QStringLiteral("start"), QStringLiteral("--no-block"), QStringLiteral("obex.service")}); }
}
QUrl SemFio::pasta() const { const KConfig c(QStringLiteral("bluedevilreceiverrc"), KConfig::NoGlobals); return c.group(QStringLiteral("General")).readEntry("saveUrl", QUrl::fromLocalFile(QStandardPaths::writableLocation(QStandardPaths::DownloadLocation))); }
void SemFio::definirPasta(const QUrl &p) { KConfig c(QStringLiteral("bluedevilreceiverrc"), KConfig::NoGlobals); KConfigGroup g = c.group(QStringLiteral("General")); if (p.isEmpty()) g.deleteEntry("saveUrl"); else g.writeEntry("saveUrl", p); c.sync(); }
bool SemFio::recebeSempre(const QString &e) const { const KConfig c(QStringLiteral("athenarc"), KConfig::NoGlobals); return c.group(QStringLiteral("Bluetooth")).readEntry("ReceberSempre", QStringList()).contains(e.toUpper()); }
void SemFio::definirRecebeSempre(const QString &e, bool sim)
{
    KConfig c(QStringLiteral("athenarc"), KConfig::NoGlobals); KConfigGroup g = c.group(QStringLiteral("Bluetooth")); QStringList l = g.readEntry("ReceberSempre", QStringList());
    l.removeAll(e.toUpper()); if (sim) l << e.toUpper(); if (l.isEmpty()) g.deleteEntry("ReceberSempre"); else g.writeEntry("ReceberSempre", l); c.sync();
}
