#pragma once
// Bluetooth da sessão, no lugar do módulo do KDE (kded bluedevil):
//   AgenteBt: quando um aparelho novo pede um código, o BlueZ pergunta ao "agente" da sessão. As perguntas são os cartões do
//             desenho 17 (athena-dialogo parear).
//   LembraBt: o Bluetooth volta como estava (ligado ou desligado) e os aparelhos que estavam em uso reconectam, ao entrar na
//             conta e quando o computador acorda.
// Sem Bluetooth no computador, o org.bluez não existe e nada disto roda.
#include <KConfigGroup>
#include <KSharedConfig>
#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusContext>
#include <QDBusMessage>
#include <QDBusMetaType>
#include <QDBusObjectPath>
#include <QDBusPendingCallWatcher>
#include <QDBusServiceWatcher>
#include <QDBusVariant>
#include <QDeadlineTimer>
#include <QDebug>
#include <QDir>
#include <QFile>
#include <QJsonDocument>
#include <QJsonObject>
#include <QProcess>
#include <QTimer>
#include <functional>

using PartesBt = QMap<QString, QVariantMap>;                  // interface → propriedades
using ObjetosBt = QMap<QDBusObjectPath, PartesBt>;            // a{oa{sa{sv}}}

namespace Bt {
inline QString BZ() { return QStringLiteral("org.bluez"); }
inline QString AP() { return QStringLiteral("org.bluez.Device1"); }
inline QString PLACA() { return QStringLiteral("org.bluez.Adapter1"); }
inline QString PR() { return QStringLiteral("org.freedesktop.DBus.Properties"); }
inline void chamar(QObject *dono, const QDBusMessage &m, std::function<void(const QDBusMessage &)> f = {}, const QDBusConnection &b = QDBusConnection::systemBus(), int prazo = 25000)
{
    auto *w = new QDBusPendingCallWatcher(b.asyncCall(m, prazo), dono);
    QObject::connect(w, &QDBusPendingCallWatcher::finished, dono, [w, f] { w->deleteLater(); if (f) f(w->reply()); });
}
inline void ler(QObject *dono, const QString &servico, const QString &caminho, const QString &interface, const QDBusConnection &b, std::function<void(const QVariantMap &)> f)
{
    auto m = QDBusMessage::createMethodCall(servico, caminho, PR(), QStringLiteral("GetAll")); m << interface;
    chamar(dono, m, [f](const QDBusMessage &r) { f(r.type() == QDBusMessage::ReplyMessage && !r.arguments().isEmpty() ? qdbus_cast<QVariantMap>(r.arguments().at(0)) : QVariantMap()); }, b, 6000);
}
inline void por(QObject *dono, const QString &caminho, const QString &interface, const QString &nome, const QVariant &v)
{
    auto m = QDBusMessage::createMethodCall(BZ(), caminho, PR(), QStringLiteral("Set")); m << interface << nome << QVariant::fromValue(QDBusVariant(v));
    chamar(dono, m, [nome](const QDBusMessage &r) { if (r.type() == QDBusMessage::ErrorMessage) qWarning().noquote() << "athena-barra: bluetooth:" << nome << r.errorName() << r.errorMessage(); });
}
inline void objetos(QObject *dono, std::function<void(const ObjetosBt &)> f)
{
    qDBusRegisterMetaType<PartesBt>(); qDBusRegisterMetaType<ObjetosBt>();
    chamar(dono, QDBusMessage::createMethodCall(BZ(), QStringLiteral("/"), QStringLiteral("org.freedesktop.DBus.ObjectManager"), QStringLiteral("GetManagedObjects")), [f](const QDBusMessage &r) {
        f(r.type() == QDBusMessage::ReplyMessage && !r.arguments().isEmpty() ? qdbus_cast<ObjetosBt>(r.arguments().at(0).value<QDBusArgument>()) : ObjetosBt()); }, QDBusConnection::systemBus(), 6000);
}
// o nome que a pessoa conhece; sem nome, o BlueZ põe o endereço no lugar
inline QString nome(const QVariantMap &a)
{
    const QString n = a.value(QStringLiteral("Alias")).toString().simplified(), e = a.value(QStringLiteral("Address")).toString();
    return n.isEmpty() || n.compare(QString(e).replace(QLatin1Char(':'), QLatin1Char('-')), Qt::CaseInsensitive) == 0 ? QString() : n.left(48);
}
// o símbolo do aparelho (os mesmos da página Bluetooth)
inline QString tipo(const QVariantMap &a)
{
    const QString i = a.value(QStringLiteral("Icon")).toString();
    if (i == QLatin1String("phone") || i == QLatin1String("modem")) return QStringLiteral("celular");
    if (i == QLatin1String("computer") || i == QLatin1String("video-display")) return QStringLiteral("computador");
    if (i == QLatin1String("input-keyboard")) return QStringLiteral("teclado");
    if (i == QLatin1String("input-mouse") || i == QLatin1String("input-tablet")) return QStringLiteral("mouse");
    if (i == QLatin1String("input-gaming")) return QStringLiteral("controle");
    if (i == QLatin1String("audio-headset") || i == QLatin1String("audio-headphones")) return QStringLiteral("fone");
    if (i.startsWith(QLatin1String("audio")) || i == QLatin1String("multimedia-player")) return QStringLiteral("som");
    return QStringLiteral("bt");
}
}

// Os cartões do Bluetooth (parear e receber), um de cada vez
class CartaoBt : public QObject
{
    Q_OBJECT
public:
    using QObject::QObject;
    using Fim = std::function<void(const QJsonObject &)>;          // vazio: a pessoa desistiu, ou o cartão não abriu
    int mostrar(const QString &modo, const QJsonObject &o, Fim f) { m_fila.append({++m_n, modo, o, std::move(f)}); if (m_fila.size() == 1) abrir(); return m_n; }
    bool aberto(int id) const { return std::any_of(m_fila.cbegin(), m_fila.cend(), [id](const Um &u) { return u.id == id; }); }
    void dizer(int id, const QJsonObject &o) { if (m_p && !m_fila.isEmpty() && m_fila.first().id == id) m_p->write(QJsonDocument(o).toJson(QJsonDocument::Compact) + '\n'); }
    // o pedido acabou sem a pessoa: o cartão some e ninguém responde
    void tirar(int id)
    {
        for (int i = 0; i < m_fila.size(); ++i) if (m_fila[i].id == id) { if (i || !m_p) { m_fila.removeAt(i); return; } m_fila[0].fim = {}; m_p->terminate(); return; }
    }
private:
    struct Um { int id; QString modo; QJsonObject o; Fim fim; };
    void abrir()
    {
        if (m_fila.isEmpty()) return;
        m_p = new QProcess(this); m_p->setProcessChannelMode(QProcess::ForwardedErrorChannel);
        connect(m_p, &QProcess::finished, this, [this] { acabou(QJsonDocument::fromJson(m_p->readAllStandardOutput()).object()); });
        connect(m_p, &QProcess::errorOccurred, this, [this](QProcess::ProcessError e) { if (e == QProcess::FailedToStart) acabou({}); });
        const Um &u = m_fila.first(); m_p->start(QStringLiteral("/usr/libexec/athena/athena-dialogo"), {u.modo});
        m_p->write(QJsonDocument(u.o).toJson(QJsonDocument::Compact) + '\n'); if (u.modo != QLatin1String("parear")) m_p->closeWriteChannel();       // (o de parear continua ouvindo)
    }
    void acabou(const QJsonObject &r) { m_p->deleteLater(); m_p = nullptr; const Um u = m_fila.takeFirst(); if (u.fim) u.fim(r); if (!m_p) abrir(); }
    QList<Um> m_fila; QProcess *m_p = nullptr; int m_n = 0;
};

class AgenteBt : public QObject, protected QDBusContext
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.bluez.Agent1")
public:
    AgenteBt(CartaoBt *c, QObject *pai) : QObject(pai), m_cartao(c)
    {
        auto bus = QDBusConnection::systemBus();
        if (!bus.registerObject(eu(), this, QDBusConnection::ExportScriptableSlots)) return;       // (outra barra já cuida disso)
        auto *v = new QDBusServiceWatcher(Bt::BZ(), bus, QDBusServiceWatcher::WatchForOwnerChange, this);
        connect(v, &QDBusServiceWatcher::serviceOwnerChanged, this, [this](const QString &, const QString &, const QString &novo) { m_dono = novo; limpar(); if (!novo.isEmpty()) registrar(); });
        bus.connect(Bt::BZ(), QString(), Bt::PR(), QStringLiteral("PropertiesChanged"), this, SLOT(mudou(QDBusMessage)));
        m_prazo.setSingleShot(true); connect(&m_prazo, &QTimer::timeout, this, &AgenteBt::tirarCodigo);
        auto m = QDBusMessage::createMethodCall(QStringLiteral("org.freedesktop.DBus"), QStringLiteral("/org/freedesktop/DBus"), QStringLiteral("org.freedesktop.DBus"), QStringLiteral("GetNameOwner")); m << Bt::BZ();
        Bt::chamar(this, m, [this](const QDBusMessage &r) { if (r.type() == QDBusMessage::ReplyMessage) { m_dono = r.arguments().value(0).toString(); registrar(); } });
    }
public Q_SLOTS:
    Q_SCRIPTABLE void Release() { doBlueZ(); }
    Q_SCRIPTABLE void Cancel() { if (doBlueZ()) limpar(); }
    // os dois lados mostram o mesmo número
    Q_SCRIPTABLE void RequestConfirmation(const QDBusObjectPath &a, uint codigo)
    {
        if (!doBlueZ()) return;
        perguntar(a.path(), {{QStringLiteral("que"), QStringLiteral("confere")}, {QStringLiteral("codigo"), seis(codigo)}}, [this, c = a.path()](const QDBusMessage &m, const QJsonObject &) { confiar(c); QDBusConnection::systemBus().send(m.createReply()); });
    }
    // o outro lado começou a parear e não tem como mostrar número
    Q_SCRIPTABLE void RequestAuthorization(const QDBusObjectPath &a)
    {
        if (!doBlueZ()) return;
        perguntar(a.path(), {{QStringLiteral("que"), QStringLiteral("aceita")}}, [this, c = a.path()](const QDBusMessage &m, const QJsonObject &) { confiar(c); QDBusConnection::systemBus().send(m.createReply()); });
    }
    // aparelho antigo, com código fixo
    Q_SCRIPTABLE QString RequestPinCode(const QDBusObjectPath &a)
    {
        if (!doBlueZ()) return {};
        perguntar(a.path(), {{QStringLiteral("que"), QStringLiteral("pin")}}, [this, c = a.path()](const QDBusMessage &m, const QJsonObject &r) { confiar(c); QDBusConnection::systemBus().send(m.createReply(r.value(QStringLiteral("valor")).toString())); });
        return {};
    }
    Q_SCRIPTABLE uint RequestPasskey(const QDBusObjectPath &a)
    {
        if (!doBlueZ()) return 0;
        perguntar(a.path(), {{QStringLiteral("que"), QStringLiteral("pin")}, {QStringLiteral("numero"), true}}, [this, c = a.path()](const QDBusMessage &m, const QJsonObject &r) { confiar(c); QDBusConnection::systemBus().send(m.createReply(QVariant::fromValue(r.value(QStringLiteral("valor")).toString().toUInt()))); });
        return 0;
    }
    // o código para digitar no teclado novo (o BlueZ não espera resposta; chama de novo a cada tecla)
    Q_SCRIPTABLE void DisplayPasskey(const QDBusObjectPath &a, uint codigo, ushort digitados) { if (doBlueZ()) mostrarCodigo(a.path(), seis(codigo), digitados, true); }
    Q_SCRIPTABLE void DisplayPinCode(const QDBusObjectPath &a, const QString &codigo) { if (doBlueZ()) mostrarCodigo(a.path(), codigo, 0, false); }
    // aparelho pareado, mas sem "Conectar sozinho": pode entrar?
    Q_SCRIPTABLE void AuthorizeService(const QDBusObjectPath &a, const QString &)
    {
        if (!doBlueZ()) return;
        const QString c = a.path(); setDelayedReply(true); const QDBusMessage m = message(); const int vez = m_vez;
        if (m_confiar.contains(c)) { Bt::por(this, c, Bt::AP(), QStringLiteral("Trusted"), true); QDBusConnection::systemBus().send(m.createReply()); return; }        // acabou de ser confirmado
        // (logo depois de parear pelas Configurações, a marca de confiança chega um instante depois do pedido)
        QTimer::singleShot(1200, this, [this, c, m, vez] { Bt::ler(this, Bt::BZ(), c, Bt::AP(), QDBusConnection::systemBus(), [this, c, m, vez](const QVariantMap &p) {
            if (vez != m_vez) return;       // o aparelho desistiu nesse meio-tempo
            if (p.value(QStringLiteral("Trusted")).toBool() || m_deixou.contains(c)) { QDBusConnection::systemBus().send(m.createReply()); return; }
            cartao(c, p, {{QStringLiteral("que"), QStringLiteral("conecta")}}, m, [this, c](const QDBusMessage &m, const QJsonObject &r) {
                if (r.value(QStringLiteral("sempre")).toBool()) Bt::por(this, c, Bt::AP(), QStringLiteral("Trusted"), true);
                m_deixou.insert(c); QDBusConnection::systemBus().send(m.createReply()); });          // cada serviço do aparelho pergunta: a resposta vale até ele desconectar
        }); });
    }
private Q_SLOTS:
    void mudou(const QDBusMessage &m)
    {
        if (m.arguments().value(0).toString() != Bt::AP()) return;
        const QVariantMap p = qdbus_cast<QVariantMap>(m.arguments().value(1)); const QString c = m.path();
        const bool pareou = p.value(QStringLiteral("Paired")).toBool(), saiu = p.contains(QStringLiteral("Connected")) && !p.value(QStringLiteral("Connected")).toBool();
        if (pareou && m_confiar.contains(c)) { Bt::por(this, c, Bt::AP(), QStringLiteral("Trusted"), true); QTimer::singleShot(30000, this, [this, c] { m_confiar.remove(c); }); }      // confirmou o código: daqui para a frente conecta sozinho
        if (saiu) { m_deixou.remove(c); m_confiar.remove(c); }
        if (c == m_mostrando && pareou) { m_cartao->dizer(m_codigoId, {{QStringLiteral("fim"), true}}); m_mostrando.clear(); m_prazo.stop(); } else if (c == m_mostrando && saiu) tirarCodigo();
    }
private:
    using Sim = std::function<void(const QDBusMessage &, const QJsonObject &)>;
    static QString eu() { return QStringLiteral("/org/athena/bluetooth"); }
    static QString seis(uint n) { return QStringLiteral("%1").arg(n, 6, 10, QLatin1Char('0')); }
    void registrar()
    {
        auto m = QDBusMessage::createMethodCall(Bt::BZ(), QStringLiteral("/org/bluez"), QStringLiteral("org.bluez.AgentManager1"), QStringLiteral("RegisterAgent")); m << QVariant::fromValue(QDBusObjectPath(eu())) << QStringLiteral("KeyboardDisplay");
        Bt::chamar(this, m, [this](const QDBusMessage &r) {
            if (r.type() == QDBusMessage::ErrorMessage && !r.errorName().endsWith(QLatin1String("AlreadyExists"))) { qWarning().noquote() << "athena-barra: bluetooth: agente:" << r.errorMessage(); return; }
            auto d = QDBusMessage::createMethodCall(Bt::BZ(), QStringLiteral("/org/bluez"), QStringLiteral("org.bluez.AgentManager1"), QStringLiteral("RequestDefaultAgent")); d << QVariant::fromValue(QDBusObjectPath(eu()));
            Bt::chamar(this, d, [](const QDBusMessage &r) { qInfo().noquote() << "athena-barra: bluetooth: agente" << (r.type() == QDBusMessage::ErrorMessage ? r.errorMessage() : QStringLiteral("pronto")); });
        });
    }
    bool doBlueZ() { if (!calledFromDBus()) return false; if (message().service() == m_dono) return true; sendErrorReply(QDBusError::AccessDenied, QStringLiteral("só o BlueZ")); return false; }
    static void recusar(const QDBusMessage &m) { QDBusConnection::systemBus().send(m.createErrorReply(QStringLiteral("org.bluez.Error.Rejected"), QStringLiteral("recusado"))); }
    void perguntar(const QString &c, const QJsonObject &o, Sim sim)
    {
        setDelayedReply(true); const QDBusMessage m = message(); const int vez = m_vez;
        Bt::ler(this, Bt::BZ(), c, Bt::AP(), QDBusConnection::systemBus(), [=, this](const QVariantMap &p) { if (vez != m_vez) return; cartao(c, p, o, m, sim); });
    }
    void cartao(const QString &c, const QVariantMap &p, QJsonObject o, const QDBusMessage &m, Sim sim)
    {
        o[QStringLiteral("nome")] = Bt::nome(p); o[QStringLiteral("tipo")] = Bt::tipo(p);
        qInfo().noquote() << "athena-barra: bluetooth: pergunta" << o.value(QStringLiteral("que")).toString() << Bt::tipo(p);
        m_ids << m_cartao->mostrar(QStringLiteral("parear"), o, [m, sim](const QJsonObject &r) { if (r.value(QStringLiteral("ok")).toBool()) sim(m, r); else recusar(m); });
    }
    // (só o Bluetooth clássico avisa a cada tecla; o de baixa energia, sem "Class", quase nunca: aí o cartão não promete que os números acendem)
    void mostrarCodigo(const QString &c, const QString &codigo, int digitados, bool acende)
    {
        if (c == m_mostrando && codigo == m_codigo) { m_cartao->dizer(m_codigoId, {{QStringLiteral("digitados"), digitados}}); m_prazo.start(90000); return; }
        tirarCodigo(); m_mostrando = c; m_codigo = codigo; m_prazo.start(90000);
        Bt::ler(this, Bt::BZ(), c, Bt::AP(), QDBusConnection::systemBus(), [=, this](const QVariantMap &p) {
            if (c != m_mostrando || codigo != m_codigo) return;
            qInfo().noquote() << "athena-barra: bluetooth: pergunta digite" << Bt::tipo(p);
            m_codigoId = m_cartao->mostrar(QStringLiteral("parear"), {{QStringLiteral("que"), QStringLiteral("digite")}, {QStringLiteral("codigo"), codigo}, {QStringLiteral("acende"), acende && p.contains(QStringLiteral("Class"))}, {QStringLiteral("nome"), Bt::nome(p)}, {QStringLiteral("tipo"), Bt::tipo(p)}}, [this, c](const QJsonObject &r) {
                if (r.value(QStringLiteral("ok")).toBool()) return;
                if (c == m_mostrando) { m_mostrando.clear(); m_prazo.stop(); }           // Cancelar: o pareamento para
                Bt::chamar(this, QDBusMessage::createMethodCall(Bt::BZ(), c, Bt::AP(), QStringLiteral("CancelPairing")), [this, c](const QDBusMessage &r) { if (r.type() == QDBusMessage::ErrorMessage) Bt::chamar(this, QDBusMessage::createMethodCall(Bt::BZ(), c, Bt::AP(), QStringLiteral("Disconnect"))); });
            });
            if (digitados) m_cartao->dizer(m_codigoId, {{QStringLiteral("digitados"), digitados}});
        });
    }
    void tirarCodigo() { if (m_mostrando.isEmpty()) return; m_mostrando.clear(); m_prazo.stop(); m_cartao->tirar(m_codigoId); }
    void limpar() { ++m_vez; for (int i : std::as_const(m_ids)) m_cartao->tirar(i); m_ids.clear(); tirarCodigo(); }
    void confiar(const QString &c) { m_confiar.insert(c); }
    CartaoBt *m_cartao; QString m_dono, m_mostrando, m_codigo; QList<int> m_ids; QSet<QString> m_confiar, m_deixou; QTimer m_prazo; int m_codigoId = 0, m_vez = 0;
};

class LembraBt : public QObject
{
    Q_OBJECT
public:
    explicit LembraBt(QObject *pai) : QObject(pai)
    {
        static bool ja = false; if (ja) return; ja = true;          // (uma barra por tela: só a primeira cuida disto)
        auto bus = QDBusConnection::systemBus(); const QString l = QStringLiteral("org.freedesktop.login1"), lc = QStringLiteral("/org/freedesktop/login1"), li = QStringLiteral("org.freedesktop.login1.Manager"), om = QStringLiteral("org.freedesktop.DBus.ObjectManager");
        auto *v = new QDBusServiceWatcher(Bt::BZ(), bus, QDBusServiceWatcher::WatchForOwnerChange, this);
        connect(v, &QDBusServiceWatcher::serviceOwnerChanged, this, [this](const QString &, const QString &, const QString &novo) { m_guardar.stop(); m_placas.clear(); m_aparelhos.clear(); if (!novo.isEmpty()) QTimer::singleShot(1000, this, &LembraBt::comecar); });
        bus.connect(Bt::BZ(), QString(), Bt::PR(), QStringLiteral("PropertiesChanged"), this, SLOT(mudou(QDBusMessage)));
        bus.connect(Bt::BZ(), QStringLiteral("/"), om, QStringLiteral("InterfacesAdded"), this, SLOT(chegou(QDBusMessage)));
        bus.connect(Bt::BZ(), QStringLiteral("/"), om, QStringLiteral("InterfacesRemoved"), this, SLOT(saiu(QDBusMessage)));
        bus.connect(l, lc, li, QStringLiteral("PrepareForSleep"), this, SLOT(dormir(bool)));
        bus.connect(l, lc, li, QStringLiteral("PrepareForShutdown"), this, SLOT(desligar(bool)));
        m_guardar.setSingleShot(true); m_guardar.setInterval(3000); connect(&m_guardar, &QTimer::timeout, this, &LembraBt::guardar);
        comecar();
    }
private Q_SLOTS:
    void dormir(bool vai)
    {
        if (vai) { if (m_guardar.isActive()) { m_guardar.stop(); guardar(); } m_quieto = true; return; }
        QTimer::singleShot(2500, this, [this] { m_quieto = false; comecar(); });
    }
    void desligar(bool vai) { if (vai && m_guardar.isActive()) { m_guardar.stop(); guardar(); } m_quieto = vai; }
    void mudou(const QDBusMessage &m)
    {
        const QString i = m.arguments().value(0).toString(); if (i != Bt::AP() && i != Bt::PLACA()) return;
        const QVariantMap p = qdbus_cast<QVariantMap>(m.arguments().value(1)); const QString c = m.path();
        // o BlueZ liga sozinho a placa que acabou de aparecer: se ela estava desligada, volta a desligar
        if (i == Bt::PLACA() && p.value(QStringLiteral("Powered")).toBool() && m_segura.contains(c) && !m_segura.take(c).hasExpired()) return Bt::por(this, c, Bt::PLACA(), QStringLiteral("Powered"), false);
        if (i == Bt::PLACA() && p.contains(QStringLiteral("Powered")) && m_placas.contains(c)) { m_placas[c][QStringLiteral("Powered")] = p.value(QStringLiteral("Powered")); marcar(); }
        if (i == Bt::AP() && m_aparelhos.contains(c)) { bool muda = false; for (const char *k : {"Connected", "Trusted", "Paired"}) if (p.contains(QLatin1String(k))) { m_aparelhos[c][QLatin1String(k)] = p.value(QLatin1String(k)); muda = true; } if (muda && p.contains(QStringLiteral("Connected"))) marcar(); }
    }
    void chegou(const QDBusMessage &m)
    {
        qDBusRegisterMetaType<PartesBt>(); const QString c = m.arguments().value(0).value<QDBusObjectPath>().path(); const PartesBt p = qdbus_cast<PartesBt>(m.arguments().value(1).value<QDBusArgument>());
        if (p.contains(Bt::AP())) m_aparelhos[c] = p.value(Bt::AP());
        if (p.contains(Bt::PLACA())) { m_placas[c] = p.value(Bt::PLACA()); QTimer::singleShot(1000, this, [this, c] { voltar(c); }); }
    }
    void saiu(const QDBusMessage &m) { const QString c = m.arguments().value(0).value<QDBusObjectPath>().path(); const QStringList l = m.arguments().value(1).toStringList(); if (l.contains(Bt::AP())) m_aparelhos.remove(c); if (l.contains(Bt::PLACA())) m_placas.remove(c); }
private:
    static KConfigGroup grupo(const char *g) { return KConfigGroup(KSharedConfig::openConfig(QStringLiteral("bluedevilglobalrc")), QLatin1String(g)); }        // o mesmo arquivo de antes: quem já usava não perde nada
    static bool preso()       // desligado por inteiro (modo avião, botão do computador): isso o próprio sistema lembra
    {
        for (const QString &n : QDir(QStringLiteral("/sys/class/rfkill")).entryList(QDir::Dirs | QDir::NoDotAndDotDot)) {
            const auto le = [&n](const char *o) { QFile f(QStringLiteral("/sys/class/rfkill/") + n + QLatin1Char('/') + QLatin1String(o)); return f.open(QIODevice::ReadOnly) ? f.readAll().trimmed() : QByteArray(); };
            if (le("type") == "bluetooth" && (le("soft") == "1" || le("hard") == "1")) return true;
        }
        return false;
    }
    void marcar() { if (!m_quieto) m_guardar.start(); }
    // 3 segundos depois da última mudança: se foi o Bluetooth inteiro que caiu (desligando o PC), isto nem chega a rodar
    void guardar()
    {
        if (m_quieto || m_placas.isEmpty()) return;
        const bool p = preso(); QStringList ligados; bool algum = false;
        for (const QVariantMap &a : std::as_const(m_placas)) { const bool l = a.value(QStringLiteral("Powered")).toBool(); algum |= l; if (!p) grupo("Adapters").writeEntry(a.value(QStringLiteral("Address")).toString() + QStringLiteral("_powered"), l); }
        for (const QVariantMap &a : std::as_const(m_aparelhos)) if (a.value(QStringLiteral("Connected")).toBool() && a.value(QStringLiteral("Paired")).toBool()) ligados << a.value(QStringLiteral("Address")).toString();
        if (algum) grupo("Devices").writeEntry("connectedDevices", ligados);         // desligou o Bluetooth: ao religar, os mesmos voltam
        KSharedConfig::openConfig(QStringLiteral("bluedevilglobalrc"))->sync();
    }
    void comecar()
    {
        Bt::objetos(this, [this](const ObjetosBt &o) {
            m_placas.clear(); m_aparelhos.clear();
            for (auto i = o.cbegin(); i != o.cend(); ++i) { if (i.value().contains(Bt::AP())) m_aparelhos[i.key().path()] = i.value().value(Bt::AP()); if (i.value().contains(Bt::PLACA())) m_placas[i.key().path()] = i.value().value(Bt::PLACA()); }
            for (const QString &c : m_placas.keys()) voltar(c);
        });
    }
    void voltar(const QString &placa)
    {
        if (!m_placas.contains(placa) || preso()) return;
        KSharedConfig::openConfig(QStringLiteral("bluedevilglobalrc"))->reparseConfiguration();
        const QVariantMap p = m_placas.value(placa); const bool ligada = p.value(QStringLiteral("Powered")).toBool(), era = grupo("Adapters").readEntry(p.value(QStringLiteral("Address")).toString() + QStringLiteral("_powered"), true);
        if (ligada != era) Bt::por(this, placa, Bt::PLACA(), QStringLiteral("Powered"), era);
        if (!era) { if (!ligada) m_segura.insert(placa, QDeadlineTimer(4000)); return; }
        const QStringList antes = grupo("Devices").readEntry("connectedDevices", QStringList());
        QTimer::singleShot(ligada ? 0 : 1500, this, [this, placa, antes] {
            for (auto i = m_aparelhos.cbegin(); i != m_aparelhos.cend(); ++i)          // só os que podem conectar sozinhos
                if (i.key().startsWith(placa + QLatin1Char('/')) && antes.contains(i.value().value(QStringLiteral("Address")).toString()) && i.value().value(QStringLiteral("Trusted")).toBool() && !i.value().value(QStringLiteral("Connected")).toBool())
                    Bt::chamar(this, QDBusMessage::createMethodCall(Bt::BZ(), i.key(), Bt::AP(), QStringLiteral("Connect")));
        });
    }
    QHash<QString, QVariantMap> m_placas, m_aparelhos; QHash<QString, QDeadlineTimer> m_segura; QTimer m_guardar; bool m_quieto = false;
};
