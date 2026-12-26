#include "energia.h"

#include <KConfigGroup>
#include <KSharedConfig>

#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusReply>
#include <QDBusVariant>
#include <QFile>
#include <QTimer>
#include <algorithm>
#include <functional>

namespace
{
const QString UPOWER = QStringLiteral("org.freedesktop.UPower");
const QString TELA_DA_BATERIA = QStringLiteral("/org/freedesktop/UPower/devices/DisplayDevice");
const QString PD = QStringLiteral("org.kde.Solid.PowerManagement");
const QString PD_PERFIL = QStringLiteral("/org/kde/Solid/PowerManagement/Actions/PowerProfile");
const QString PD_PERFIL_IF = QStringLiteral("org.kde.Solid.PowerManagement.Actions.PowerProfile");

KSharedConfig::Ptr powerdevilrc() { return KSharedConfig::openConfig(QStringLiteral("powerdevilrc")); }

// os padrões do KDE (powerdevil) para quando o arquivo ainda não tem o valor
int padraoTela(const QString &p) { return p == QLatin1String("Battery") ? 300 : 600; }
int padraoSuspender(const QString &p) { return p == QLatin1String("Battery") ? 600 : 900; }

bool emMaquinaVirtual()
{
    QFile f(QStringLiteral("/sys/class/dmi/id/sys_vendor"));
    if (!f.open(QIODevice::ReadOnly)) return false;
    const QByteArray v = f.readAll().toLower();
    return v.contains("qemu") || v.contains("vmware") || v.contains("innotek") || v.contains("microsoft") || v.contains("xen");
}

QString duracao(qint64 s)
{
    const qint64 h = s / 3600, m = (s % 3600) / 60;
    if (h > 0) return m > 0 ? QStringLiteral("%1 h %2 min").arg(h).arg(m) : QStringLiteral("%1 h").arg(h);
    return QStringLiteral("%1 min").arg(std::max<qint64>(1, m));
}
}

Energia::Energia(QObject *pai) : QObject(pai)
{
    auto bus = QDBusConnection::systemBus();
    bus.connect(UPOWER, TELA_DA_BATERIA, QStringLiteral("org.freedesktop.DBus.Properties"), QStringLiteral("PropertiesChanged"), this, SLOT(lerBateria()));
    QDBusConnection::sessionBus().connect(PD, PD_PERFIL, PD_PERFIL_IF, QStringLiteral("currentProfileChanged"), this, SLOT(lerModo()));
    QDBusConnection::sessionBus().connect(PD, PD_PERFIL, PD_PERFIL_IF, QStringLiteral("profileChoicesChanged"), this, SLOT(lerModo()));
    lerBateria();
    lerModo();
    lerAparelho();
}

void Energia::lerBateria()
{
    auto m = QDBusMessage::createMethodCall(UPOWER, TELA_DA_BATERIA, QStringLiteral("org.freedesktop.DBus.Properties"), QStringLiteral("GetAll"));
    m << QStringLiteral("org.freedesktop.UPower.Device");
    auto *w = new QDBusPendingCallWatcher(QDBusConnection::systemBus().asyncCall(m), this);
    connect(w, &QDBusPendingCallWatcher::finished, this, [this, w] {
        w->deleteLater();
        QDBusReply<QVariantMap> r = *w;
        const QVariantMap p = r.isValid() ? r.value() : QVariantMap();
        // tipo 2 = bateria; IsPresent diz se ela existe mesmo
        const bool tem = p.value(QStringLiteral("IsPresent")).toBool() && p.value(QStringLiteral("Type")).toUInt() == 2;
        const int pc = qRound(p.value(QStringLiteral("Percentage")).toDouble());
        const uint estado = p.value(QStringLiteral("State")).toUInt();   // 1 carregando, 2 descarregando, 4 cheia, 5 esperando
        const bool carregando = estado == 1;
        QString s;
        if (tem) {
            if (estado == 4) s = QStringLiteral("Carregada");
            else if (carregando) {
                const qint64 t = p.value(QStringLiteral("TimeToFull")).toLongLong();
                s = t > 0 ? QStringLiteral("Carregando, falta %1").arg(duracao(t)) : QStringLiteral("Carregando");
            } else if (estado == 5) s = QStringLiteral("Na tomada, sem carregar");
            else {
                const qint64 t = p.value(QStringLiteral("TimeToEmpty")).toLongLong();
                s = t > 0 ? QStringLiteral("Dura mais %1").arg(duracao(t)) : QStringLiteral("Na bateria");
            }
        }
        if (tem == m_bateria && pc == m_porcentagem && carregando == m_carregando && s == m_situacao) return;
        m_bateria = tem; m_porcentagem = pc; m_carregando = carregando; m_situacao = s;
        Q_EMIT bateriaMudou();
    });
}

void Energia::lerModo()
{
    auto chamar = [this](const QString &metodo, std::function<void(const QDBusMessage &)> fim) {
        auto *w = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(
            QDBusMessage::createMethodCall(PD, PD_PERFIL, PD_PERFIL_IF, metodo)), this);
        connect(w, &QDBusPendingCallWatcher::finished, this, [w, fim] { w->deleteLater(); fim(w->reply()); });
    };
    chamar(QStringLiteral("profileChoices"), [this](const QDBusMessage &r) {
        const QStringList l = r.type() == QDBusMessage::ReplyMessage && !r.arguments().isEmpty() ? r.arguments().first().toStringList() : QStringList();
        // na ordem da tela: economia, equilibrado, desempenho
        QStringList ordem;
        for (const QString &p : {QStringLiteral("power-saver"), QStringLiteral("balanced"), QStringLiteral("performance")})
            if (l.contains(p)) ordem << p;
        if (ordem != m_modos) { m_modos = ordem; Q_EMIT modoMudou(); }
    });
    chamar(QStringLiteral("currentProfile"), [this](const QDBusMessage &r) {
        const QString a = r.type() == QDBusMessage::ReplyMessage && !r.arguments().isEmpty() ? r.arguments().first().toString() : QString();
        if (a != m_modo) { m_modo = a; Q_EMIT modoMudou(); }
    });
}

void Energia::definirModo(const QString &modo)
{
    auto m = QDBusMessage::createMethodCall(PD, PD_PERFIL, PD_PERFIL_IF, QStringLiteral("setProfile"));
    m << modo;
    QDBusConnection::sessionBus().asyncCall(m);
    m_modo = modo;
    Q_EMIT modoMudou();
    QTimer::singleShot(600, this, &Energia::lerModo);
}

bool Energia::podeSuspender() const
{
    QDBusMessage m = QDBusMessage::createMethodCall(QStringLiteral("org.freedesktop.login1"), QStringLiteral("/org/freedesktop/login1"),
                                                    QStringLiteral("org.freedesktop.login1.Manager"), QStringLiteral("CanSuspend"));
    const QDBusReply<QString> r = QDBusConnection::systemBus().call(m, QDBus::Block, 1500);
    return r.isValid() && (r.value() == QLatin1String("yes") || r.value() == QLatin1String("challenge"));
}

int Energia::desligarTela(const QString &perfil) const
{
    const KConfigGroup g = powerdevilrc()->group(perfil).group(QStringLiteral("Display"));
    if (!g.readEntry("TurnOffDisplayWhenIdle", true)) return 0;
    return g.readEntry("TurnOffDisplayIdleTimeoutSec", padraoTela(perfil));
}

void Energia::definirDesligarTela(const QString &perfil, int segundos)
{
    KConfigGroup g = powerdevilrc()->group(perfil).group(QStringLiteral("Display"));
    g.writeEntry("TurnOffDisplayWhenIdle", segundos > 0);
    if (segundos > 0) {
        g.writeEntry("TurnOffDisplayIdleTimeoutSec", segundos);
        // a tela escurece antes de apagar: se o tempo de escurecer passou do de apagar, ele acompanha (metade)
        if (g.readEntry("DimDisplayWhenIdle", true) && g.readEntry("DimDisplayIdleTimeoutSec", perfil == QLatin1String("Battery") ? 120 : 300) >= segundos)
            g.writeEntry("DimDisplayIdleTimeoutSec", std::max(30, segundos / 2));
    }
    g.sync();
    avisarPowerdevil();
}

int Energia::suspender(const QString &perfil) const
{
    const KConfigGroup g = powerdevilrc()->group(perfil).group(QStringLiteral("SuspendAndShutdown"));
    const uint acao = g.readEntry("AutoSuspendAction", emMaquinaVirtual() ? 0u : 1u);
    if (acao == 0) return 0;
    return g.readEntry("AutoSuspendIdleTimeoutSec", padraoSuspender(perfil));
}

void Energia::definirSuspender(const QString &perfil, int segundos)
{
    KConfigGroup g = powerdevilrc()->group(perfil).group(QStringLiteral("SuspendAndShutdown"));
    g.writeEntry("AutoSuspendAction", segundos > 0 ? 1u : 0u);
    if (segundos > 0) g.writeEntry("AutoSuspendIdleTimeoutSec", segundos);
    g.sync();
    avisarPowerdevil();
}

int Energia::tampa(const QString &perfil) const
{
    const KConfigGroup g = powerdevilrc()->group(perfil).group(QStringLiteral("SuspendAndShutdown"));
    return int(g.readEntry("LidAction", emMaquinaVirtual() ? 0u : 1u));
}

void Energia::definirTampa(const QString &perfil, int acao)
{
    KConfigGroup g = powerdevilrc()->group(perfil).group(QStringLiteral("SuspendAndShutdown"));
    g.writeEntry("LidAction", uint(acao));
    g.sync();
    avisarPowerdevil();
}

QVariant Energia::ler(const QStringList &grupos, const QString &chave, const QVariant &padrao) const
{
    auto c = powerdevilrc(); c->reparseConfiguration();
    KConfigGroup g = c->group(grupos.value(0));
    for (int i = 1; i < grupos.size(); ++i) g = g.group(grupos.at(i));
    return padrao.typeId() == QMetaType::Bool ? QVariant(g.readEntry(chave, padrao.toBool())) : QVariant(g.readEntry(chave, padrao.toInt()));
}

void Energia::gravar(const QStringList &grupos, const QString &chave, const QVariant &valor)
{
    KConfigGroup g = powerdevilrc()->group(grupos.value(0));
    for (int i = 1; i < grupos.size(); ++i) g = g.group(grupos.at(i));
    if (valor.typeId() == QMetaType::Bool) g.writeEntry(chave, valor.toBool()); else g.writeEntry(chave, valor.toInt());
    g.sync();
    avisarPowerdevil();
}

// ── a bateria de verdade (não o resumo): quanto ela ainda guarda e se aceita parar antes do fim
void Energia::lerAparelho()
{
    const auto bus = QDBusConnection::systemBus();
    auto *w = new QDBusPendingCallWatcher(bus.asyncCall(QDBusMessage::createMethodCall(UPOWER, QStringLiteral("/org/freedesktop/UPower"), UPOWER, QStringLiteral("EnumerateDevices"))), this);
    connect(w, &QDBusPendingCallWatcher::finished, this, [this, w, bus] {
        w->deleteLater();
        const QDBusReply<QList<QDBusObjectPath>> l = *w;
        for (const QDBusObjectPath &p : l.value()) {
            auto m = QDBusMessage::createMethodCall(UPOWER, p.path(), QStringLiteral("org.freedesktop.DBus.Properties"), QStringLiteral("GetAll")); m << QStringLiteral("org.freedesktop.UPower.Device");
            auto *v = new QDBusPendingCallWatcher(bus.asyncCall(m), this);
            connect(v, &QDBusPendingCallWatcher::finished, this, [this, v, p] {
                v->deleteLater();
                const QDBusReply<QVariantMap> r = *v; const QVariantMap d = r.value();
                // a do notebook: é bateria (2) e alimenta o computador (a do mouse sem fio não)
                if (d.value(QStringLiteral("Type")).toUInt() != 2 || !d.value(QStringLiteral("PowerSupply")).toBool() || !d.value(QStringLiteral("IsPresent"), true).toBool()) return;
                m_aparelho = p.path();
                m_saude = std::clamp(qRound(d.value(QStringLiteral("Capacity")).toDouble()), 0, 100);
                m_podeLimitar = d.value(QStringLiteral("ChargeThresholdSupported")).toBool();
                m_limitada = d.value(QStringLiteral("ChargeThresholdEnabled")).toBool();
                const int f = d.value(QStringLiteral("ChargeEndThreshold")).toInt();
                m_limite = f > 0 && f < 100 ? f : 80;
                Q_EMIT aparelhoMudou();
            });
        }
    });
}

void Energia::limitar(bool sim)
{
    if (m_aparelho.isEmpty()) return;
    auto m = QDBusMessage::createMethodCall(UPOWER, m_aparelho, QStringLiteral("org.freedesktop.UPower.Device"), QStringLiteral("EnableChargeThreshold"));
    m.setInteractiveAuthorizationAllowed(true);
    m << sim;
    auto *w = new QDBusPendingCallWatcher(QDBusConnection::systemBus().asyncCall(m, 120000), this);
    connect(w, &QDBusPendingCallWatcher::finished, this, [this, w] { w->deleteLater(); lerAparelho(); });
}

bool Energia::podeHibernar() const
{
    const QDBusReply<QString> r = QDBusConnection::systemBus().call(QDBusMessage::createMethodCall(QStringLiteral("org.freedesktop.login1"), QStringLiteral("/org/freedesktop/login1"), QStringLiteral("org.freedesktop.login1.Manager"), QStringLiteral("CanHibernate")), QDBus::Block, 1500);
    return r.isValid() && (r.value() == QLatin1String("yes") || r.value() == QLatin1String("challenge"));
}

void Energia::avisarPowerdevil()
{
    // o KDE relê o arquivo e aplica na hora
    auto bus = QDBusConnection::sessionBus();
    bus.asyncCall(QDBusMessage::createMethodCall(PD, QStringLiteral("/org/kde/Solid/PowerManagement"), PD, QStringLiteral("reparseConfiguration")));
    bus.asyncCall(QDBusMessage::createMethodCall(PD, QStringLiteral("/org/kde/Solid/PowerManagement"), PD, QStringLiteral("refreshStatus")));
    ++m_versao;
    Q_EMIT temposMudaram();
}
