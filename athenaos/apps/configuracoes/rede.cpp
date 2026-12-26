#include "rede.h"
#include "../comum/entrar_trabalho.h"
#include "../comum/entrar_wifi.h"
#include <KConfig>
#include <KConfigGroup>
#include <NetworkManagerQt/ActiveConnection>
#include <NetworkManagerQt/Connection>
#include <NetworkManagerQt/ConnectionSettings>
#include <NetworkManagerQt/Ipv4Setting>
#include <NetworkManagerQt/Ipv6Setting>
#include <NetworkManagerQt/Manager>
#include <NetworkManagerQt/Settings>
#include <NetworkManagerQt/VpnConnection>
#include <NetworkManagerQt/VpnSetting>
#include <NetworkManagerQt/WiredDevice>
#include <NetworkManagerQt/WireguardSetting>
#include <NetworkManagerQt/WirelessDevice>
#include <NetworkManagerQt/WirelessSetting>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDir>
#include <QHostAddress>
#include <QFile>
#include <QFileInfo>
#include <QPointer>
#include <QRegularExpression>
#include <QSaveFile>
#include <QStandardPaths>
#include <QTemporaryDir>
#include <QTimer>
#include <bit>
#include <memory>

namespace NM = NetworkManager;
using CS = NM::ConnectionSettings;

namespace {
// v0: o cabo de mentira do teste; num computador de verdade essas placas são de programas, não de cabo
bool ehCabo(const NM::Device::Ptr &d) { return d->type() == NM::Device::Ethernet || (d->type() == NM::Device::Veth && qEnvironmentVariableIsSet("ATHENA_TESTE_VETH")); }
QString velocidade(int kbits)
{
    const int mb = kbits / 1000; if (mb <= 0) return {};
    if (mb < 1000) return QStringLiteral("%1 Mb por segundo").arg(mb);
    QString g = QString::number(mb / 1000.0, 'f', mb % 1000 ? 1 : 0); return g.replace(QLatin1Char('.'), QLatin1Char(',')) + QStringLiteral(" Gb por segundo");
}
bool ehVpn(const CS::Ptr &s) { return s && (s->connectionType() == CS::Vpn || s->connectionType() == CS::WireGuard); }
NM::ActiveConnection::Ptr ativaDe(const QString &uuid) { for (const auto &a : NM::activeConnections()) if (a->uuid() == uuid) return a; return {}; }
quint32 numero(const QString &ip) { const QHostAddress a(ip); return a.toIPv4Address(); }
int bitsDaMascara(QString m)
{
    m = m.trimmed(); if (m.startsWith(QLatin1Char('/'))) m = m.mid(1);
    bool ok; const int n = m.toInt(&ok); if (ok) return n >= 1 && n <= 32 ? n : -1;
    static const QRegularExpression re(QStringLiteral("^\\d{1,3}(\\.\\d{1,3}){3}$")); if (!re.match(m).hasMatch() || QHostAddress(m).isNull()) return -1;
    const quint32 v = numero(m); const quint32 inv = ~v; if (!v || (inv & (inv + 1))) return -1; return 32 - std::popcount(inv);
}
bool ipBom(const QString &t) { static const QRegularExpression re(QStringLiteral("^\\d{1,3}(\\.\\d{1,3}){3}$")); return re.match(t.trimmed()).hasMatch() && !QHostAddress(t.trimmed()).isNull(); }
struct Dns { const char *id, *v4, *v6; };
const Dns PRONTOS[] = {{"cloudflare", "1.1.1.1 1.0.0.1", "2606:4700:4700::1111 2606:4700:4700::1001"}, {"google", "8.8.8.8 8.8.4.4", "2001:4860:4860::8888 2001:4860:4860::8844"}, {"quad9", "9.9.9.9 149.112.112.112", "2620:fe::fe 2620:fe::9"}, {"adguard", "94.140.14.14 94.140.15.15", "2a10:50c0::ad1:ff 2a10:50c0::ad2:ff"}};
QStringList separar(const QString &t) { static const QRegularExpression re(QStringLiteral("[\\s,;]+")); return t.split(re, Qt::SkipEmptyParts); }
QString tipoDaVpn(const CS::Ptr &s)
{
    if (s->connectionType() == CS::WireGuard) return QStringLiteral("WireGuard");
    const QString t = s->setting(NM::Setting::Vpn).staticCast<NM::VpnSetting>()->serviceType().section(QLatin1Char('.'), -1);
    static const QHash<QString, QString> n{{QStringLiteral("openvpn"), QStringLiteral("OpenVPN")}, {QStringLiteral("l2tp"), QStringLiteral("L2TP")}, {QStringLiteral("openconnect"), QStringLiteral("AnyConnect")}, {QStringLiteral("strongswan"), QStringLiteral("IPsec")}, {QStringLiteral("pptp"), QStringLiteral("PPTP")}, {QStringLiteral("vpnc"), QStringLiteral("Cisco")}};
    return n.value(t, t);
}
QString servidorDaVpn(const CS::Ptr &s)
{
    if (s->connectionType() == CS::WireGuard) { for (const QVariantMap &p : s->setting(NM::Setting::WireGuard).staticCast<NM::WireGuardSetting>()->peers()) if (p.contains(QStringLiteral("endpoint"))) return p.value(QStringLiteral("endpoint")).toString().section(QLatin1Char(':'), 0, -2); return {}; }
    const NMStringMap d = s->setting(NM::Setting::Vpn).staticCast<NM::VpnSetting>()->data();
    return d.value(QStringLiteral("remote"), d.value(QStringLiteral("gateway"), d.value(QStringLiteral("address")))).section(QLatin1Char(','), 0, 0).section(QLatin1Char(':'), 0, 0).trimmed();
}
// o usuário das que pedem usuário e senha (nas outras, vazio e "pede" falso)
QString usuarioDaVpn(const CS::Ptr &s, bool *pede = nullptr)
{
    if (pede) *pede = false;
    if (s->connectionType() != CS::Vpn) return {};
    const auto v = s->setting(NM::Setting::Vpn).staticCast<NM::VpnSetting>(); const NMStringMap d = v->data(); const QString tipo = d.value(QStringLiteral("connection-type"));
    const bool p = d.contains(QStringLiteral("user")) || d.contains(QStringLiteral("username")) || tipo == QLatin1String("password") || tipo == QLatin1String("password-tls"); if (pede) *pede = p;
    return p ? d.value(QStringLiteral("username"), d.value(QStringLiteral("user"), v->username())) : QString();
}
QString porQue(uint r)
{
    switch (r) {
    case NM::VpnConnection::ConnectTimeoutReason: return QStringLiteral("O servidor não respondeu");
    case NM::VpnConnection::LoginFailedReason: case NM::VpnConnection::NoSecretsReason: return QStringLiteral("O servidor não aceitou o usuário ou a senha");
    case NM::VpnConnection::IpConfigInvalidReason: return QStringLiteral("O servidor respondeu com um endereço que não serve");
    case NM::VpnConnection::ServiceStartFailedReason: case NM::VpnConnection::ServiceStartTimeoutReason: case NM::VpnConnection::ServiceStoppedReason: return QStringLiteral("Não conseguiu ligar. Confira os dados da VPN");
    default: return QStringLiteral("Não conseguiu ligar");
    }
}
// nas listas do nmcli a vírgula separa: a da senha vai com barra na frente
QString comBarra(QString t) { t.replace(QLatin1Char('\\'), QLatin1String("\\\\")); t.replace(QLatin1Char(','), QLatin1String("\\,")); return t; }
QString pastaSegura() { return QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation); }      // na memória, só desta pessoa
}

Rede::Rede(QObject *pai) : QObject(pai)
{
    m_juntar.setSingleShot(true); m_juntar.setInterval(120);
    connect(&m_juntar, &QTimer::timeout, this, [this] { ouvir(); Q_EMIT mudou(); });
}

void Rede::comecar()
{
    if (m_ouvindo) return;
    m_ouvindo = true;
    const auto j = [this] { m_juntar.start(); };
    auto *n = NM::notifier();
    connect(n, &NM::Notifier::deviceAdded, this, j); connect(n, &NM::Notifier::deviceRemoved, this, j); connect(n, &NM::Notifier::connectivityChanged, this, j);
    connect(n, &NM::Notifier::networkingEnabledChanged, this, j); connect(n, &NM::Notifier::activeConnectionsChanged, this, j); connect(n, &NM::Notifier::statusChanged, this, j);
    connect(NM::settingsNotifier(), &NM::SettingsNotifier::connectionAdded, this, j); connect(NM::settingsNotifier(), &NM::SettingsNotifier::connectionRemoved, this, j);
    ouvir(); QMetaObject::invokeMethod(this, &Rede::mudou, Qt::QueuedConnection);
}
// as placas e as conexões aparecem e somem: liga o que ainda não estava ligado
void Rede::ouvir()
{
    const auto j = [this] { m_juntar.start(); };
    const auto uma = [](QObject *o, const char *marca) { if (o->property(marca).toBool()) return false; o->setProperty(marca, true); return true; };
    for (const auto &d : NM::networkInterfaces()) {
        if (!ehCabo(d) || !uma(d.data(), "_athena")) continue;
        connect(d.data(), &NM::Device::stateChanged, this, j); connect(d.data(), &NM::Device::ipV4ConfigChanged, this, j); connect(d.data(), &NM::Device::availableConnectionChanged, this, j);
        if (auto w = d.objectCast<NM::WiredDevice>()) { connect(w.data(), &NM::WiredDevice::carrierChanged, this, j); connect(w.data(), &NM::WiredDevice::bitRateChanged, this, j); }
    }
    for (const auto &c : NM::listConnections()) if (uma(c.data(), "_athena")) connect(c.data(), &NM::Connection::updated, this, j);
    for (const auto &a : NM::activeConnections()) {
        if (!uma(a.data(), "_athena")) continue;
        connect(a.data(), &NM::ActiveConnection::stateChanged, this, j);
        if (auto v = a.objectCast<NM::VpnConnection>()) connect(v.data(), &NM::VpnConnection::stateChanged, this, [this, u = a->uuid()](NM::VpnConnection::State e, NM::VpnConnection::StateChangeReason r) {
            if (e == NM::VpnConnection::Failed || (e == NM::VpnConnection::Disconnected && r != NM::VpnConnection::UserDisconnectedReason && r != NM::VpnConnection::NoneReason && r != NM::VpnConnection::UnknownReason)) m_falhas[u] = porQue(r);
            else if (e == NM::VpnConnection::Activated) m_falhas.remove(u);
            m_juntar.start();
        });
    }
}
bool Rede::ligada() const { return NM::isNetworkingEnabled(); }
void Rede::ligarTudo(bool sim) { NM::setNetworkingEnabled(sim); m_juntar.start(); }

void Rede::nmcli(const QStringList &args, const std::function<void(bool, const QString &)> &fim, const QByteArray &entrada)
{
    auto *p = new QProcess(this); p->setProcessChannelMode(QProcess::MergedChannels);
    auto amb = QProcessEnvironment::systemEnvironment(); amb.insert(QStringLiteral("LC_ALL"), QStringLiteral("C.UTF-8")); p->setProcessEnvironment(amb);
    connect(p, &QProcess::finished, this, [p, fim](int c, QProcess::ExitStatus e) { const QString t = QString::fromUtf8(p->readAll()).trimmed(); p->deleteLater(); fim(e == QProcess::NormalExit && c == 0, t); });
    connect(p, &QProcess::errorOccurred, this, [p, fim](QProcess::ProcessError e) { if (e == QProcess::FailedToStart) { p->deleteLater(); fim(false, QStringLiteral("nmcli")); } });
    p->start(QStringLiteral("nmcli"), args);
    if (!entrada.isEmpty()) p->write(entrada);
    p->closeWriteChannel();
}

// ── cabo
QVariantList Rede::cabos()
{
    QVariantList r; const auto cn = NM::connectivity();
    const auto principal = NM::primaryConnection();
    for (const auto &d : NM::networkInterfaces()) {
        if (!ehCabo(d) || d->state() == NM::Device::Unmanaged) continue;
        const auto w = d.objectCast<NM::WiredDevice>(); const auto a = d->activeConnection();
        static const QStringList doCelular{QStringLiteral("rndis_host"), QStringLiteral("ipheth"), QStringLiteral("cdc_ether"), QStringLiteral("cdc_ncm")};
        QString uuid; if (a) uuid = a->uuid(); else if (const auto l = d->availableConnections(); !l.isEmpty()) uuid = l.first()->uuid();
        QString t; bool ligado = false, pode = true;
        const int e = d->state();
        if (!NM::isNetworkingEnabled()) { t = QStringLiteral("A rede está desligada"); pode = false; }
        else if (e == NM::Device::Activated) {
            ligado = true; const bool dela = principal && a && principal->path() == a->path();
            t = dela && cn == NM::Limited ? QStringLiteral("Conectado, mas sem internet") : dela && cn == NM::Portal ? QStringLiteral("Falta entrar na página da rede. Abra o navegador") : QStringLiteral("Conectado");
            const QString v = w ? velocidade(w->bitRate()) : QString(); if (!v.isEmpty() && t == QLatin1String("Conectado")) t += QStringLiteral(", ") + v;
        } else if (e == NM::Device::Unavailable || (w && !w->carrier() && e <= NM::Device::Disconnected)) { t = QStringLiteral("Sem cabo na entrada"); pode = false; }
        else if (e >= NM::Device::Preparing && e < NM::Device::Activated) { ligado = true; t = QStringLiteral("Conectando"); }
        else if (e == NM::Device::Failed) t = QStringLiteral("Não conseguiu conectar");
        else t = QStringLiteral("Desligado");
        r << QVariantMap{{QStringLiteral("id"), d->uni()}, {QStringLiteral("nome"), doCelular.contains(d->driver()) ? QStringLiteral("Internet do celular pelo cabo") : QStringLiteral("Cabo")}, {QStringLiteral("texto"), t}, {QStringLiteral("ligado"), ligado}, {QStringLiteral("pode"), pode}, {QStringLiteral("conexao"), uuid}};
    }
    if (r.size() > 1) { int n = 0; for (QVariant &v : r) { QVariantMap m = v.toMap(); if (m.value(QStringLiteral("nome")) == QLatin1String("Cabo")) { if (++n > 1) m[QStringLiteral("nome")] = QStringLiteral("Cabo %1").arg(n); v = m; } } }
    return r;
}
void Rede::ligarCabo(const QString &i, bool sim)
{
    const auto d = NM::findNetworkInterface(i); if (!d) return;
    const QString nome = d->interfaceName();
    nmcli({QStringLiteral("device"), sim ? QStringLiteral("connect") : QStringLiteral("disconnect"), nome}, [this, i, sim](bool ok, const QString &) { if (!ok) Q_EMIT aviso(QStringLiteral("cabo:") + i, sim ? QStringLiteral("Não conseguiu conectar. Confira o cabo e o roteador") : QStringLiteral("Não deu para desligar")); m_juntar.start(); });
}

QVariantMap Rede::endereco(const QString &uuid)
{
    const auto c = NM::findConnectionByUuid(uuid); if (!c) return {};
    const auto s = c->settings(); const auto v4 = s->setting(NM::Setting::Ipv4).staticCast<NM::Ipv4Setting>();
    QVariantMap m{{QStringLiteral("fixo"), v4->method() == NM::Ipv4Setting::Manual}, {QStringLiteral("limitada"), s->metered() == CS::MeteredYes}, {QStringLiteral("ip"), QString()}, {QStringLiteral("mascara"), QString()}, {QStringLiteral("roteador"), QString()}, {QStringLiteral("dns"), QString()}, {QStringLiteral("dnsOutro"), QString()}};
    if (m.value(QStringLiteral("fixo")).toBool() && !v4->addresses().isEmpty()) {
        const NM::IpAddress a = v4->addresses().first();
        m[QStringLiteral("ip")] = a.ip().toString(); m[QStringLiteral("mascara")] = a.netmask().toString(); m[QStringLiteral("roteador")] = a.gateway().isNull() || a.gateway().toIPv4Address() == 0 ? QString() : a.gateway().toString();
    } else if (const auto a = ativaDe(uuid); a && a->ipV4Config().isValid() && !a->ipV4Config().addresses().isEmpty()) {    // o que está valendo agora: já preenche o "Fixo"
        const auto cfg = a->ipV4Config(); const NM::IpAddress p = cfg.addresses().first();
        m[QStringLiteral("ip")] = p.ip().toString(); m[QStringLiteral("mascara")] = p.netmask().toString(); m[QStringLiteral("roteador")] = cfg.gateway();
    }
    // o DNS só conta como escolhido se não for o do roteador
    QStringList dns; for (const QHostAddress &h : v4->dns()) dns << h.toString();
    if (!dns.isEmpty()) {
        QString qual; for (const Dns &p : PRONTOS) if (dns.join(QLatin1Char(' ')) == QLatin1String(p.v4) || dns.first() == QString::fromLatin1(p.v4).section(QLatin1Char(' '), 0, 0)) qual = QString::fromLatin1(p.id);
        m[QStringLiteral("dns")] = qual.isEmpty() ? QStringLiteral("outro") : qual; if (qual.isEmpty()) m[QStringLiteral("dnsOutro")] = dns.join(QStringLiteral(", "));
    }
    return m;
}
QVariantMap Rede::conferir(const QVariantMap &e) const
{
    QVariantMap r; const auto t = [&](const char *k) { return e.value(QLatin1String(k)).toString().trimmed(); };
    if (e.value(QStringLiteral("fixo")).toBool()) {
        const QString ip = t("ip"), rot = t("roteador"); const int bits = bitsDaMascara(t("mascara"));
        if (!ipBom(ip)) r[QStringLiteral("ip")] = QStringLiteral("São quatro números de 0 a 255, como 192.168.0.25");
        if (bits < 0) r[QStringLiteral("mascara")] = QStringLiteral("Quase sempre é 255.255.255.0");
        if (!rot.isEmpty() && !ipBom(rot)) r[QStringLiteral("roteador")] = QStringLiteral("São quatro números de 0 a 255, como 192.168.0.1");
        if (r.isEmpty()) {
            const quint32 m = bits == 32 ? ~0u : ~(~0u >> bits), i = numero(ip);
            if (bits < 31 && ((i & ~m) == 0 || (i & ~m) == ~m)) r[QStringLiteral("ip")] = QStringLiteral("Esse endereço é reservado nesta rede. Troque o último número");
            else if (!rot.isEmpty() && ip == rot) r[QStringLiteral("ip")] = QStringLiteral("Esse é o endereço do roteador. Troque o último número");
            else if (!rot.isEmpty() && (numero(rot) & m) != (i & m)) r[QStringLiteral("roteador")] = QStringLiteral("Não está na mesma rede do IP deste PC");
        }
        if (t("dns").isEmpty() && rot.isEmpty()) r[QStringLiteral("dns")] = QStringLiteral("Sem roteador, escolha um DNS");
    }
    if (t("dns") == QLatin1String("outro")) { const QStringList l = separar(t("dnsOutro")); bool ok = !l.isEmpty(); for (const QString &x : l) if (QHostAddress(x).isNull() || (!x.contains(QLatin1Char(':')) && !ipBom(x))) ok = false; if (!ok) r[QStringLiteral("dnsOutro")] = QStringLiteral("Escreva o endereço, como 1.1.1.1. Mais de um: separe com vírgula"); }
    return r;
}
void Rede::aplicar(const QString &uuid, const QVariantMap &e)
{
    if (!conferir(e).isEmpty()) return;
    const auto t = [&](const char *k) { return e.value(QLatin1String(k)).toString().trimmed(); };
    const bool fixo = e.value(QStringLiteral("fixo")).toBool(); const QString dns = t("dns");
    QString d4, d6; for (const Dns &p : PRONTOS) if (dns == QLatin1String(p.id)) { d4 = QString::fromLatin1(p.v4); d6 = QString::fromLatin1(p.v6); }
    if (dns == QLatin1String("outro")) { QStringList a, b; for (const QString &x : separar(t("dnsOutro"))) (x.contains(QLatin1Char(':')) ? b : a) << x; d4 = a.join(QLatin1Char(' ')); d6 = b.join(QLatin1Char(' ')); }
    else if (dns.isEmpty() && fixo) d4 = t("roteador");         // com IP fixo ninguém entrega o DNS: vale o do roteador, como no automático
    const bool escolhido = !dns.isEmpty();
    QStringList a{QStringLiteral("connection"), QStringLiteral("modify"), QStringLiteral("uuid"), uuid};
    if (fixo) a << QStringLiteral("ipv4.method") << QStringLiteral("manual") << QStringLiteral("ipv4.addresses") << t("ip") + QLatin1Char('/') + QString::number(bitsDaMascara(t("mascara"))) << QStringLiteral("ipv4.gateway") << t("roteador");
    else a << QStringLiteral("ipv4.method") << QStringLiteral("auto") << QStringLiteral("ipv4.addresses") << QString() << QStringLiteral("ipv4.gateway") << QString();
    a << QStringLiteral("ipv4.dns") << d4 << QStringLiteral("ipv4.ignore-auto-dns") << (escolhido ? QStringLiteral("yes") : QStringLiteral("no"));
    a << QStringLiteral("connection.metered") << (e.value(QStringLiteral("limitada")).toBool() ? QStringLiteral("yes") : QStringLiteral("unknown"));
    const auto c = NM::findConnectionByUuid(uuid); const auto v6 = c ? c->settings()->setting(NM::Setting::Ipv6).staticCast<NM::Ipv6Setting>() : NM::Ipv6Setting::Ptr();
    if (v6 && v6->method() != NM::Ipv6Setting::ConfigDisabled && v6->method() != NM::Ipv6Setting::Ignored) a << QStringLiteral("ipv6.dns") << d6 << QStringLiteral("ipv6.ignore-auto-dns") << (escolhido ? QStringLiteral("yes") : QStringLiteral("no"));
    const bool ativa = bool(ativaDe(uuid));
    nmcli(a, [this, uuid, ativa](bool ok, const QString &saida) {
        if (!ok) { qWarning("rede: %s", qPrintable(saida)); Q_EMIT aplicou(uuid, saida.contains(QLatin1String("privileges")) || saida.contains(QLatin1String("authorized")) ? QStringLiteral("Esta conta não pode mudar a rede") : QStringLiteral("O sistema recusou essas mudanças")); return; }
        if (!ativa) { Q_EMIT aplicou(uuid, QString()); m_juntar.start(); return; }
        nmcli({QStringLiteral("--wait"), QStringLiteral("25"), QStringLiteral("connection"), QStringLiteral("up"), QStringLiteral("uuid"), uuid}, [this, uuid](bool ok, const QString &) { Q_EMIT aplicou(uuid, ok ? QString() : QStringLiteral("As mudanças foram guardadas, mas a rede não voltou com elas. Confira os números")); m_juntar.start(); });
    });
}
QString Rede::uuidDoWifi(const QString &rede) const
{
    for (const auto &c : NM::listConnections()) { const auto s = c->settings(); if (s->connectionType() == CS::Wireless && QString::fromUtf8(s->setting(NM::Setting::Wireless).staticCast<NM::WirelessSetting>()->ssid()) == rede) return s->uuid(); }
    return {};
}

void Rede::entrarWifi(const QString &placa, const QString &antena, const QString &nome, const QString &senha, bool wep) { EntrarWifi::entrar(this, placa, antena, nome, senha, wep); }
void Rede::entrarTrabalho(const QString &placa, const QString &antena, const QString &nome) { EntrarTrabalho::entrar(this, placa, antena, nome); }
// Rede escondida: ela não diz o nome, então a placa chama por ele; quando a rede responde, entra como em qualquer outra.
// (só pedir para "ligar" deixava o NetworkManager esperando para sempre quando a placa já estava procurando redes)
void Rede::entrarEscondida(const QString &rede, const QString &senha)
{
    NM::WirelessDevice::Ptr placa; for (const auto &d : NM::networkInterfaces()) if (d->type() == NM::Device::Wifi && d->managed()) { placa = d.objectCast<NM::WirelessDevice>(); if (placa) break; }
    if (!placa) { QMetaObject::invokeMethod(this, [this] { Q_EMIT entrou(QStringLiteral("Este computador está sem Wi-Fi agora")); }, Qt::QueuedConnection); return; }
    auto *t = new QTimer(this); t->setInterval(1000);
    struct Passo { int seg = 0, pedindo = 0; bool achou = false; }; auto p = std::make_shared<Passo>(); const QByteArray nome = rede.toUtf8();
    const auto fim = [this, t = QPointer<QTimer>(t)](const QString &e) { if (!t || !t->isActive()) return; t->stop(); t->deleteLater(); Q_EMIT entrou(e); m_juntar.start(); };      // responde uma vez só
    const auto passo = [=, this] {
        ++p->seg;
        if (!p->achou) {
            if (p->seg % 4 == 1) placa->requestScan(QVariantMap{{QStringLiteral("ssids"), QVariant::fromValue(QByteArrayList{nome})}});
            NM::AccessPoint::Ptr boa; for (const QString &c : placa->accessPoints()) if (const auto a = placa->findAccessPoint(c); a && a->rawSsid() == nome && (!boa || a->signalStrength() > boa->signalStrength())) boa = a;
            if (!boa) { if (p->seg >= 30) fim(QStringLiteral("Não achei essa rede por perto. Confira o nome: maiúsculas e minúsculas contam")); return; }
            const bool aberta = !boa->wpaFlags() && !boa->rsnFlags(), wep = aberta && boa->capabilities().testFlag(NM::AccessPoint::Privacy);
            const auto so8021x = NM::AccessPoint::KeyMgmt8021x; const auto comSenha = NM::AccessPoint::WpaFlags(NM::AccessPoint::KeyMgmtPsk) | NM::AccessPoint::KeyMgmtSAE;
            if (((boa->wpaFlags() | boa->rsnFlags()) & so8021x) && !((boa->wpaFlags() | boa->rsnFlags()) & comSenha)) { EntrarTrabalho::entrar(this, placa->uni(), boa->uni(), rede, true); return fim(QString()); }       // escola ou trabalho: outra janela pede o usuário
            if ((!aberta || wep) && senha.isEmpty()) return fim(QStringLiteral("Essa rede tem senha"));
            p->achou = true; p->seg = 0;
            if (const auto velha = NM::findConnectionByUuid(uuidDoWifi(rede))) velha->remove();      // já existia com esse nome: vale o que foi digitado agora
            EntrarWifi::entrar(this, placa->uni(), boa->uni(), rede, aberta && !wep ? QString() : senha, wep, [fim](const QString &e) { if (!e.isEmpty()) fim(QStringLiteral("Essa rede não aceita entrar só com a senha")); }, true);
            return;
        }
        const auto a = placa->activeConnection(); const bool dela = a && a->connection() && a->connection()->settings()->connectionType() == CS::Wireless && a->connection()->settings()->setting(NM::Setting::Wireless).staticCast<NM::WirelessSetting>()->ssid() == nome;
        if (dela && a->state() == NM::ActiveConnection::Activated) return fim(QString());
        p->pedindo = placa->state() == NM::Device::NeedAuth ? p->pedindo + 1 : 0;
        if (p->pedindo >= 2) return fim(QString());           // a senha não serviu: a janela da senha já está perguntando
        if (p->seg >= 45) fim(QStringLiteral("Achei a rede, mas ela não deixou entrar. Tente de novo mais perto do roteador"));
    };
    connect(t, &QTimer::timeout, this, passo); t->start(); QTimer::singleShot(0, t, passo);
}

// ── VPN
QVariantList Rede::vpns()
{
    QVariantList r;
    for (const auto &c : NM::listConnections()) {
        const auto s = c->settings(); if (!ehVpn(s)) continue;
        const auto a = ativaDe(s->uuid()); const bool ligada = a && a->state() == NM::ActiveConnection::Activated, indo = a && a->state() == NM::ActiveConnection::Activating;
        const QString tipo = tipoDaVpn(s), veio = m_falhas.value(s->uuid()); bool pede; const QString usuario = usuarioDaVpn(s, &pede);
        const QString falha = pede && veio == QStringLiteral("Não conseguiu ligar") ? QStringLiteral("Não conseguiu ligar. Confira o usuário e a senha") : veio;       // o OpenVPN nem sempre diz que foi a senha
        r << QVariantMap{{QStringLiteral("id"), s->uuid()}, {QStringLiteral("nome"), s->id()}, {QStringLiteral("tipo"), tipo}, {QStringLiteral("servidor"), servidorDaVpn(s)}, {QStringLiteral("ligada"), ligada || indo}, {QStringLiteral("sozinha"), s->autoconnect()}, {QStringLiteral("login"), pede}, {QStringLiteral("usuario"), usuario},
            {QStringLiteral("texto"), ligada ? tipo + QStringLiteral(", ligada") : indo ? QStringLiteral("Ligando") : falha.isEmpty() ? tipo + QStringLiteral(", desligada") : falha}, {QStringLiteral("falhou"), !ligada && !indo && !falha.isEmpty()}};
    }
    std::sort(r.begin(), r.end(), [](const QVariant &a, const QVariant &b) { return QString::localeAwareCompare(a.toMap().value(QStringLiteral("nome")).toString(), b.toMap().value(QStringLiteral("nome")).toString()) < 0; });
    return r;
}
void Rede::ligarVpn(const QString &u, bool sim)
{
    m_falhas.remove(u);
    if (!sim) { if (const auto a = ativaDe(u)) NM::deactivateConnection(a->path()); m_juntar.start(); return; }
    const auto c = NM::findConnectionByUuid(u); if (!c) return;
    auto *w = new QDBusPendingCallWatcher(NM::activateConnection(c->path(), QStringLiteral("/"), QStringLiteral("/")), this);
    connect(w, &QDBusPendingCallWatcher::finished, this, [this, u](QDBusPendingCallWatcher *w) { w->deleteLater(); if (w->isError()) { qWarning("rede: %s", qPrintable(w->error().message())); m_falhas[u] = NM::primaryConnection() ? QStringLiteral("Não conseguiu ligar") : QStringLiteral("Precisa estar na internet para ligar"); } m_juntar.start(); });
}
void Rede::vpnSozinha(const QString &u, bool sim) { nmcli({QStringLiteral("connection"), QStringLiteral("modify"), QStringLiteral("uuid"), u, QStringLiteral("connection.autoconnect"), sim ? QStringLiteral("yes") : QStringLiteral("no")}, [this](bool, const QString &) { m_juntar.start(); }); }
void Rede::tirarVpn(const QString &u) { nmcli({QStringLiteral("connection"), QStringLiteral("delete"), QStringLiteral("uuid"), u}, [this](bool, const QString &) { m_juntar.start(); }); }

void Rede::mudarLogin(const QString &u, const QString &usuario, const QString &senha)
{
    const auto c = NM::findConnectionByUuid(u); if (!c) return;
    const bool l2tp = tipoDaVpn(c->settings()) == QLatin1String("L2TP");
    nmcli({QStringLiteral("connection"), QStringLiteral("modify"), QStringLiteral("uuid"), u, QStringLiteral("+vpn.data"), (l2tp ? QStringLiteral("user=") : QStringLiteral("username=")) + comBarra(usuario) + QStringLiteral(", password-flags=0")}, [this, u, senha](bool ok, const QString &s) {
        if (!ok) { qWarning("rede: %s", qPrintable(s)); Q_EMIT vpnPronta(QStringLiteral("Não deu para guardar")); return; }
        // "+vpn.secrets" troca só a senha: a chave compartilhada do L2TP continua lá
        nmcli({QStringLiteral("connection"), QStringLiteral("edit"), QStringLiteral("uuid"), u}, [this, u](bool, const QString &) { m_falhas.remove(u); m_juntar.start(); Q_EMIT vpnPronta(QString()); }, "set vpn.secrets password=" + comBarra(senha).toUtf8() + "\nsave persistent\nquit\n");
    });
}

QVariantMap Rede::olharVpn(const QUrl &url) const
{
    const QString caminho = url.isLocalFile() ? url.toLocalFile() : url.toString(); QFile f(caminho);
    if (!f.open(QIODevice::ReadOnly) || f.size() > 2 * 1024 * 1024) return {{QStringLiteral("erro"), QStringLiteral("Não deu para ler esse arquivo")}};
    const QString t = QString::fromUtf8(f.readAll()); QString nome = QFileInfo(caminho).completeBaseName(); nome.replace(QLatin1Char('_'), QLatin1Char(' ')); if (!nome.isEmpty()) nome[0] = nome[0].toUpper();
    const auto linha = [&](const char *re) { return QRegularExpression(QLatin1String(re), QRegularExpression::MultilineOption | QRegularExpression::CaseInsensitiveOption).match(t); };
    if (linha("^\\s*\\[Interface\\]").hasMatch() && linha("^\\s*PrivateKey\\s*=").hasMatch()) {
        if (!linha("^\\s*\\[Peer\\]").hasMatch()) return {{QStringLiteral("erro"), QStringLiteral("Falta o servidor nesse arquivo. Baixe de novo do serviço da VPN")}};
        return {{QStringLiteral("tipo"), QStringLiteral("WireGuard")}, {QStringLiteral("nome"), nome}, {QStringLiteral("servidor"), linha("^\\s*Endpoint\\s*=\\s*(.+?):\\d+\\s*$").captured(1)}, {QStringLiteral("login"), false}};
    }
    if (const auto m = linha("^\\s*remote\\s+(\\S+)"); m.hasMatch()) {
        QStringList faltam; auto it = QRegularExpression(QStringLiteral("^\\s*(ca|cert|key|tls-auth|tls-crypt|pkcs12)\\s+(\"[^\"]+\"|\\S+)"), QRegularExpression::MultilineOption).globalMatch(t);
        while (it.hasNext()) { QString a = it.next().captured(2); a.remove(QLatin1Char('"')); if (a != QLatin1String("[inline]") && !QFileInfo::exists(QFileInfo(caminho).absoluteDir().absoluteFilePath(a))) faltam << QFileInfo(a).fileName(); }
        if (!faltam.isEmpty()) return {{QStringLiteral("erro"), QStringLiteral("Esse arquivo precisa de outro: %1. Deixe os dois na mesma pasta").arg(faltam.join(QStringLiteral(", ")))}};
        return {{QStringLiteral("tipo"), QStringLiteral("OpenVPN")}, {QStringLiteral("nome"), nome}, {QStringLiteral("servidor"), m.captured(1)}, {QStringLiteral("login"), linha("^\\s*auth-user-pass\\s*$").hasMatch()}};
    }
    return {{QStringLiteral("erro"), QStringLiteral("Esse arquivo não é de VPN. Procure um .conf do WireGuard ou um .ovpn do OpenVPN")}};
}
void Rede::terminarVpn(bool ok, const QString &saida, const QString &nome, const QString &usuario, const QString &segredos)
{
    static const QRegularExpression re(QStringLiteral("\\(([0-9a-f]{8}-[0-9a-f-]{27})\\)"));
    const QString u = re.match(saida).captured(1);
    if (!ok || u.isEmpty()) { qWarning("rede: %s", qPrintable(saida)); Q_EMIT vpnPronta(saida.contains(QLatin1String("plugin")) ? QStringLiteral("Este computador não tem o programa desse tipo de VPN") : QStringLiteral("O sistema não entendeu esses dados. Confira com quem oferece a VPN")); return; }
    // o nome que a pessoa vê, e só liga quando ela mandar. Usuário e senha vão pela entrada do nmcli, nunca na linha de comando
    QByteArray cmd = "set connection.id " + nome.toUtf8() + "\nset connection.autoconnect no\n";
    if (!usuario.isEmpty()) cmd += "set vpn.user-name " + usuario.toUtf8() + "\n";
    if (!segredos.isEmpty()) cmd += "set vpn.secrets " + segredos.toUtf8() + "\n";
    cmd += "save persistent\nquit\n";
    QStringList dados{QStringLiteral("connection"), QStringLiteral("modify"), QStringLiteral("uuid"), u, QStringLiteral("connection.autoconnect"), QStringLiteral("no")};
    if (!usuario.isEmpty()) dados << QStringLiteral("+vpn.data") << QStringLiteral("username=") + comBarra(usuario);
    if (!segredos.isEmpty()) dados << QStringLiteral("+vpn.data") << QStringLiteral("password-flags=0");
    nmcli(dados, [this, u, cmd](bool, const QString &) {
        nmcli({QStringLiteral("connection"), QStringLiteral("edit"), QStringLiteral("uuid"), u}, [this, u](bool ok, const QString &s) { if (!ok) qWarning("rede: %s", qPrintable(s)); if (const auto a = ativaDe(u)) NM::deactivateConnection(a->path()); m_juntar.start(); Q_EMIT vpnPronta(QString()); }, cmd);
    });
}
void Rede::importarVpn(const QUrl &url, const QString &nome, const QString &usuario, const QString &senha)
{
    const QVariantMap o = olharVpn(url); if (o.contains(QStringLiteral("erro"))) { Q_EMIT vpnPronta(o.value(QStringLiteral("erro")).toString()); return; }
    const bool wg = o.value(QStringLiteral("tipo")) == QLatin1String("WireGuard"); QString caminho = url.isLocalFile() ? url.toLocalFile() : url.toString();
    auto pasta = std::make_shared<QTemporaryDir>(pastaSegura() + QStringLiteral("/athena-vpn-XXXXXX"));
    if (wg) {   // no WireGuard o nome do arquivo vira o nome da placa: 15 letras, sem espaço nem acento
        QString base; for (const QChar c : nome.normalized(QString::NormalizationForm_D).toLower()) if (c.unicode() < 128 && c.isLetterOrNumber()) base += c;
        QStringList usados; for (const auto &c : NM::listConnections()) usados << c->settings()->interfaceName();
        QString placa = QStringLiteral("vpn-") + base.left(9); for (int i = 2; usados.contains(placa); ++i) placa = QStringLiteral("vpn-") + base.left(7) + QString::number(i);
        const QString novo = pasta->filePath(placa + QStringLiteral(".conf")); if (!QFile::copy(caminho, novo)) { Q_EMIT vpnPronta(QStringLiteral("Não deu para ler esse arquivo")); return; }
        QFile::setPermissions(novo, QFile::ReadOwner | QFile::WriteOwner); caminho = novo;
    }
    nmcli({QStringLiteral("connection"), QStringLiteral("import"), QStringLiteral("type"), wg ? QStringLiteral("wireguard") : QStringLiteral("openvpn"), QStringLiteral("file"), caminho}, [this, pasta, nome, usuario, senha](bool ok, const QString &s) { terminarVpn(ok, s, nome, usuario, senha.isEmpty() ? QString() : QStringLiteral("password=") + comBarra(senha)); });
}
QVariantMap Rede::conferirVpn(const QVariantMap &d) const
{
    QVariantMap r; const auto t = [&](const char *k) { return d.value(QLatin1String(k)).toString().trimmed(); };
    static const QRegularExpression chave(QStringLiteral("^[A-Za-z0-9+/]{42}[AEIMQUYcgkosw048]=$")), porta(QStringLiteral("^\\S+:\\d{1,5}$"));
    if (t("nome").isEmpty()) r[QStringLiteral("nome")] = QStringLiteral("Dê um nome");
    if (t("servidor").isEmpty()) r[QStringLiteral("servidor")] = QStringLiteral("Falta o servidor");
    if (t("tipo") == QLatin1String("wireguard")) {
        if (!r.contains(QStringLiteral("servidor")) && !porta.match(t("servidor")).hasMatch()) r[QStringLiteral("servidor")] = QStringLiteral("Com a porta no fim, como vpn.exemplo.com:51820");
        for (const char *k : {"privada", "publica"}) if (!chave.match(t(k)).hasMatch()) r[QLatin1String(k)] = QStringLiteral("São 44 letras e números, com = no fim");
        if (!t("extra").isEmpty() && !chave.match(t("extra")).hasMatch()) r[QStringLiteral("extra")] = QStringLiteral("São 44 letras e números, com = no fim");
        const QStringList l = separar(t("endereco")); bool ok = !l.isEmpty(); for (const QString &x : l) if (QHostAddress(x.section(QLatin1Char('/'), 0, 0)).isNull()) ok = false; if (!ok) r[QStringLiteral("endereco")] = QStringLiteral("O serviço dá esse número, como 10.8.0.2/32");
    } else {
        if (t("usuario").isEmpty()) r[QStringLiteral("usuario")] = QStringLiteral("Falta o usuário");
        if (d.value(QStringLiteral("senha")).toString().isEmpty()) r[QStringLiteral("senha")] = QStringLiteral("Falta a senha");
        if (t("tipo") == QLatin1String("openvpn") && !QFileInfo(t("certificado")).isFile()) r[QStringLiteral("certificado")] = QStringLiteral("Escolha o certificado que o serviço dá (ca.crt)");
    }
    return r;
}
void Rede::criarVpn(const QVariantMap &d)
{
    if (!conferirVpn(d).isEmpty()) return;
    const auto t = [&](const char *k) { return d.value(QLatin1String(k)).toString().trimmed(); }; const QString tipo = t("tipo"), nome = t("nome"), senha = d.value(QStringLiteral("senha")).toString();
    if (tipo == QLatin1String("wireguard")) {
        auto pasta = std::make_shared<QTemporaryDir>(pastaSegura() + QStringLiteral("/athena-vpn-XXXXXX")); const QString arq = pasta->filePath(QStringLiteral("vpn.conf")); QSaveFile f(arq);
        if (!f.open(QIODevice::WriteOnly)) return; f.setPermissions(QFile::ReadOwner | QFile::WriteOwner);
        QString c = QStringLiteral("[Interface]\nPrivateKey = %1\nAddress = %2\n").arg(t("privada"), separar(t("endereco")).join(QStringLiteral(", "))); if (!t("dns").isEmpty()) c += QStringLiteral("DNS = %1\n").arg(separar(t("dns")).join(QStringLiteral(", ")));
        c += QStringLiteral("\n[Peer]\nPublicKey = %1\nEndpoint = %2\nAllowedIPs = 0.0.0.0/0, ::/0\nPersistentKeepalive = 25\n").arg(t("publica"), t("servidor")); if (!t("extra").isEmpty()) c += QStringLiteral("PresharedKey = %1\n").arg(t("extra"));
        f.write(c.toUtf8()); f.commit();
        auto *espera = new QTimer(this); espera->setSingleShot(true); connect(espera, &QTimer::timeout, this, [pasta, espera] { espera->deleteLater(); }); espera->start(20000);    // o arquivo com a chave some logo depois
        importarVpn(QUrl::fromLocalFile(arq), nome, {}, {});
        return;
    }
    QStringList dados;
    if (tipo == QLatin1String("openvpn")) dados << QStringLiteral("connection-type=password") << QStringLiteral("remote=") + comBarra(t("servidor")) << QStringLiteral("ca=") + comBarra(t("certificado")) << QStringLiteral("username=") + comBarra(t("usuario")) << QStringLiteral("password-flags=0") << QStringLiteral("remote-cert-tls=server");
    else dados << QStringLiteral("gateway=") + comBarra(t("servidor")) << QStringLiteral("user=") + comBarra(t("usuario")) << QStringLiteral("password-flags=0") << QStringLiteral("ipsec-enabled=yes");
    const QString extra = tipo == QLatin1String("l2tp") ? t("extra") : QString();
    nmcli({QStringLiteral("connection"), QStringLiteral("add"), QStringLiteral("type"), QStringLiteral("vpn"), QStringLiteral("vpn-type"), tipo, QStringLiteral("con-name"), nome, QStringLiteral("autoconnect"), QStringLiteral("no"), QStringLiteral("vpn.data"), dados.join(QStringLiteral(", "))},
          [this, nome, senha, extra](bool ok, const QString &s) { terminarVpn(ok, s, nome, {}, QStringLiteral("password=") + comBarra(senha) + (extra.isEmpty() ? QString() : QStringLiteral(", ipsec-psk=") + comBarra(extra))); });
}

// ── proxy: o KDE lê o kioslaverc, o Firefox e os apps GTK leem o gsettings, o Terminal lê as variáveis ao entrar
QVariantMap Rede::proxy() const
{
    const KConfig arq(QStringLiteral("kioslaverc"), KConfig::NoGlobals); const KConfigGroup g = arq.group(QStringLiteral("Proxy Settings")); const int t = g.readEntry("ProxyType", 0);
    const QString socks = g.readEntry("socksProxy", QString()), http = g.readEntry("httpProxy", QString()); QString s = http.isEmpty() ? socks : http; s.remove(QRegularExpression(QStringLiteral("^[a-z0-9]+://")));
    static const QRegularExpression re(QStringLiteral("^(.*?)[ :](\\d+)/?$")); const auto m = re.match(s);
    return {{QStringLiteral("modo"), t == 1 ? 2 : t == 2 || t == 3 ? 1 : 0}, {QStringLiteral("script"), t == 2 ? g.readEntry("Proxy Config Script", QString()) : QString()}, {QStringLiteral("servidor"), m.captured(1)}, {QStringLiteral("porta"), m.captured(2)}, {QStringLiteral("socks"), http.isEmpty() && !socks.isEmpty()}, {QStringLiteral("fora"), separar(g.readEntry("NoProxyFor", QStringLiteral("localhost, 127.0.0.1"))).join(QStringLiteral(", "))}};
}
void Rede::definirProxy(const QVariantMap &p)
{
    const int modo = p.value(QStringLiteral("modo")).toInt(); const bool socks = p.value(QStringLiteral("socks")).toBool();
    const QString script = p.value(QStringLiteral("script")).toString().trimmed(), sv = p.value(QStringLiteral("servidor")).toString().trimmed().remove(QRegularExpression(QStringLiteral("^[a-z0-9]+://"))), porta = p.value(QStringLiteral("porta")).toString().trimmed(); const QStringList fora = separar(p.value(QStringLiteral("fora")).toString());
    KConfig c(QStringLiteral("kioslaverc"), KConfig::NoGlobals); KConfigGroup g = c.group(QStringLiteral("Proxy Settings"));
    g.writeEntry("ProxyType", modo == 0 ? 0 : modo == 2 ? 1 : script.isEmpty() ? 3 : 2);
    if (modo == 1) g.writeEntry("Proxy Config Script", script);
    if (modo == 2) { const QString h = QStringLiteral("http://") + sv + QLatin1Char(' ') + porta; g.writeEntry("httpProxy", socks ? QString() : h); g.writeEntry("httpsProxy", socks ? QString() : h); g.writeEntry("ftpProxy", QString()); g.writeEntry("socksProxy", socks ? QStringLiteral("socks://") + sv + QLatin1Char(' ') + porta : QString()); g.writeEntry("NoProxyFor", fora.join(QLatin1Char(','))); }
    c.sync();
    QDBusConnection::sessionBus().send([] { auto m = QDBusMessage::createSignal(QStringLiteral("/KIO/Scheduler"), QStringLiteral("org.kde.KIO.Scheduler"), QStringLiteral("reparseSlaveConfiguration")); m << QString(); return m; }());
    // gsettings
    const auto gs = [](const QString &e, const QString &k, const QString &v) { QProcess::execute(QStringLiteral("gsettings"), {QStringLiteral("set"), e, k, v}); };
    const QString R = QStringLiteral("org.gnome.system.proxy"); QStringList l; for (const QString &f : fora) l << QLatin1Char('\'') + QString(f).remove(QLatin1Char('\'')) + QLatin1Char('\'');
    if (modo == 1) gs(R, QStringLiteral("autoconfig-url"), QLatin1Char('\'') + QString(script).remove(QLatin1Char('\'')) + QLatin1Char('\''));
    if (modo == 2) {
        for (const char *k : {"http", "https", "socks"}) { const bool vale = (qstrcmp(k, "socks") == 0) == socks; gs(R + QLatin1Char('.') + QLatin1String(k), QStringLiteral("host"), vale ? QLatin1Char('\'') + QString(sv).remove(QLatin1Char('\'')) + QLatin1Char('\'') : QStringLiteral("''")); gs(R + QLatin1Char('.') + QLatin1String(k), QStringLiteral("port"), vale ? porta : QStringLiteral("0")); }
        gs(R, QStringLiteral("ignore-hosts"), QLatin1Char('[') + l.join(QStringLiteral(", ")) + QLatin1Char(']'));
    }
    gs(R, QStringLiteral("mode"), modo == 0 ? QStringLiteral("'none'") : modo == 1 ? QStringLiteral("'auto'") : QStringLiteral("'manual'"));
    // Terminal e programas de texto
    const QString dir = QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + QStringLiteral("/environment.d"), arq = dir + QStringLiteral("/60-athena-proxy.conf");
    if (modo != 2) QFile::remove(arq);
    else { QDir().mkpath(dir); QSaveFile f(arq); if (f.open(QIODevice::WriteOnly)) { const QString u = (socks ? QStringLiteral("socks5h://") : QStringLiteral("http://")) + sv + QLatin1Char(':') + porta; QString t; for (const char *k : {"http_proxy", "https_proxy", "all_proxy", "HTTP_PROXY", "HTTPS_PROXY", "ALL_PROXY"}) t += QLatin1String(k) + QLatin1Char('=') + u + QLatin1Char('\n'); t += QStringLiteral("no_proxy=%1\nNO_PROXY=%1\n").arg(fora.join(QLatin1Char(','))); f.write(t.toUtf8()); f.commit(); } }
    Q_EMIT mudou();
}
