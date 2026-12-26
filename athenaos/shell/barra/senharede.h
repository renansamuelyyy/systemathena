#pragma once
// Senha de rede que falta ou que o roteador não aceitou (desenho "Senha do Wi-Fi errada"). O NetworkManager pergunta ao
// "agente" da sessão; antes era uma janela do KDE. Com a lista do Wi-Fi aberta a pergunta sai na própria rede; fora dela,
// na janela "Casa da Luisa não aceitou a senha" (athena-dialogo wifi). A senha nova volta direto para o NetworkManager, que
// guarda no arquivo dele (só o administrador lê): o Wi-Fi conecta antes mesmo de alguém entrar na conta.
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusContext>
#include <QDBusMessage>
#include <QDBusMetaType>
#include <QDBusObjectPath>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusServiceWatcher>
#include <QDataStream>
#include <QDebug>
#include <QJsonDocument>
#include <QJsonObject>
#include <QProcess>
#include <QTimer>
#include <array>
#include <functional>
#include "../../apps/comum/entrar_trabalho.h"
#include "../../apps/comum/entrar_wifi.h"

using Ajustes = QMap<QString, QVariantMap>;       // a{sa{sv}}, os ajustes de uma conexão
using Textos = QMap<QString, QString>;            // a{ss}

class SenhaRede : public QObject, protected QDBusContext
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.freedesktop.NetworkManager.SecretAgent")
    Q_PROPERTY(QString nome READ nome NOTIFY mudou)              // a rede que está perguntando na lista (vazio: nenhuma)
    Q_PROPERTY(bool errada READ errada NOTIFY mudou)
    Q_PROPERTY(bool lista MEMBER m_lista WRITE definirLista)      // a lista do Wi-Fi está aberta
public:
    explicit SenhaRede(QObject *pai) : QObject(pai)
    {
        qDBusRegisterMetaType<Ajustes>(); qDBusRegisterMetaType<Textos>();
        auto bus = QDBusConnection::systemBus();
        bus.registerObject(QStringLiteral("/org/freedesktop/NetworkManager/SecretAgent"), this, QDBusConnection::ExportScriptableSlots);
        m_vigia.setConnection(bus); m_vigia.setWatchMode(QDBusServiceWatcher::WatchForOwnerChange); m_vigia.addWatchedService(NM());
        connect(&m_vigia, &QDBusServiceWatcher::serviceOwnerChanged, this, [this](const QString &, const QString &, const QString &novo) { m_dono = novo; m_fila.clear(); acabou(); if (!novo.isEmpty()) registrar(); });
        connect(&m_janela, &QProcess::finished, this, &SenhaRede::janelaRespondeu);
        connect(&m_janela, &QProcess::errorOccurred, this, [this](QProcess::ProcessError e) { if (e == QProcess::FailedToStart) negar(QStringLiteral("NoSecrets")); });
        m_janela.setProcessChannelMode(QProcess::ForwardedErrorChannel);
        registrar();
    }
    QString nome() const { return m_naLista && !m_fila.isEmpty() ? m_fila.first().nome : QString(); }
    bool errada() const { return !m_fila.isEmpty() && m_fila.first().nova; }
    void definirLista(bool a) { if (a == m_lista) return; m_lista = a; if (!a && m_naLista) QTimer::singleShot(0, this, [this] { if (!m_lista && m_naLista) cancelar(); }); }      // fechou a lista com a pergunta na tela: desistiu
    Q_INVOKABLE void responder(const QString &senha) { if (!m_fila.isEmpty()) entregar(senha); }
    Q_INVOKABLE void cancelar() { if (!m_fila.isEmpty()) { const Pergunta p = m_fila.first(); negar(QStringLiteral("UserCanceled")); if (p.nuncaEntrou) apagar(p.caminho); } }

    Q_INVOKABLE void entrar(const QString &placa, const QString &antena, const QString &nome, const QString &senha, bool wep) { EntrarWifi::entrar(this, placa, antena, nome, senha, wep); }      // rede nova, com a senha digitada na lista
    Q_INVOKABLE void trabalho(const QString &placa, const QString &antena, const QString &nome) { EntrarTrabalho::entrar(this, placa, antena, nome); }           // rede de escola ou trabalho: usuário e senha, em janela própria

public Q_SLOTS:
    Q_SCRIPTABLE Ajustes GetSecrets(const Ajustes &connection, const QDBusObjectPath &connection_path, const QString &setting_name, const QStringList &hints, uint flags)
    {
        if (!doNM()) return {};
        Pergunta p; p.caminho = connection_path.path(); p.parte = setting_name; p.dicas = hints; p.msg = message(); p.nova = flags & 2; p.pode = flags & 1;
        const QVariantMap c = connection.value(QStringLiteral("connection")); p.uuid = c.value(QStringLiteral("uuid")).toString(); p.nome = c.value(QStringLiteral("id")).toString(); p.nuncaEntrou = c.value(QStringLiteral("timestamp")).toULongLong() == 0;
        p.tipo = c.value(QStringLiteral("type")).toString(); const QByteArray ssid = connection.value(QStringLiteral("802-11-wireless")).value(QStringLiteral("ssid")).toByteArray(); if (!ssid.isEmpty()) p.nome = QString::fromUtf8(ssid);
        const QVariantMap s = connection.value(QStringLiteral("802-11-wireless-security")); p.curta = s.value(QStringLiteral("key-mgmt")).toString() == QLatin1String("none") ? 5 : setting_name == QLatin1String("802-11-wireless-security") ? 8 : 1; if (p.curta == 5) p.indice = s.value(QStringLiteral("wep-tx-keyidx")).toInt();
        // Wi-Fi de escola ou trabalho: a janela mostra também o usuário e as opções, que podem ser o que está errado
        if (p.parte == QLatin1String("802-1x") && !ssid.isEmpty()) p.trabalho = connection;
        setDelayedReply(true);
        if (p.nova) { perguntar(p); return {}; }
        // acabou de ser digitada em outro lugar (Configurações, a lista): o NetworkManager já pode usar
        if (const QVariantMap g = m_recentes.value(p.caminho).value(setting_name); !g.isEmpty()) { QDBusConnection::systemBus().send(p.msg.createReply(QVariant::fromValue(Ajustes{{setting_name, g}}))); return {}; }
        // guardada no cofre do KDE por uma versão antiga do sistema? usa, e passa a guardar no NetworkManager
        doCofre(p.uuid + QLatin1Char(';') + setting_name, [this, p](const Textos &t) {
            if (t.isEmpty()) return perguntar(p);
            QVariantMap v; for (auto i = t.cbegin(); i != t.cend(); ++i) if (!i.value().isEmpty()) v.insert(i.key(), i.value());
            if (v.isEmpty()) return perguntar(p);
            if (p.parte == QLatin1String("vpn")) { Textos s; for (auto i = v.cbegin(); i != v.cend(); ++i) s.insert(i.key(), i.value().toString()); v = {{QStringLiteral("secrets"), QVariant::fromValue(s)}}; }
            QDBusConnection::systemBus().send(p.msg.createReply(QVariant::fromValue(Ajustes{{p.parte, v}})));
        });
        return {};
    }
    Q_SCRIPTABLE void CancelGetSecrets(const QDBusObjectPath &connection_path, const QString &setting_name)
    {
        if (!doNM()) return;
        for (int i = 0; i < m_fila.size(); ++i) if (m_fila[i].caminho == connection_path.path() && m_fila[i].parte == setting_name) { if (i == 0) return negar(QStringLiteral("AgentCanceled")); responderErro(m_fila.takeAt(i), QStringLiteral("AgentCanceled")); --i; }
    }
    // outro programa criou a conexão pedindo que a sessão guarde a senha: fica com o próprio NetworkManager
    Q_SCRIPTABLE void SaveSecrets(const Ajustes &connection, const QDBusObjectPath &connection_path)
    {
        if (!doNM()) return;
        // o que veio com senha: parte dos ajustes, nome da senha, nome da marca que diz quem guarda
        struct S { QString parte, chave, marca, valor; }; QList<S> l; const QString seg = QStringLiteral("802-11-wireless-security"), emp = QStringLiteral("802-1x");
        for (const auto &[parte, chave, marca] : {std::array<QString, 3>{seg, QStringLiteral("psk"), QStringLiteral("psk-flags")}, {seg, QStringLiteral("wep-key0"), QStringLiteral("wep-key-flags")}, {emp, QStringLiteral("password"), QStringLiteral("password-flags")}, {emp, QStringLiteral("private-key-password"), QStringLiteral("private-key-password-flags")}})
            if (const QString v = connection.value(parte).value(chave).toString(); !v.isEmpty()) l << S{parte, chave, marca, v};
        if (l.isEmpty()) return;
        const QString onde = connection_path.path(); Ajustes novas; for (const S &x : l) novas[x.parte].insert(x.chave, x.valor);
        m_recentes.insert(onde, novas); QTimer::singleShot(180000, this, [this, onde] { m_recentes.remove(onde); }); auto m = QDBusMessage::createMethodCall(NM(), onde, NM() + QStringLiteral(".Settings.Connection"), QStringLiteral("GetSettings"));
        chamar(m, [onde, l](const QDBusMessage &r) {
            if (r.type() != QDBusMessage::ReplyMessage || r.arguments().isEmpty()) return;
            Ajustes a = qdbus_cast<Ajustes>(r.arguments().at(0).value<QDBusArgument>()); bool muda = false;
            for (const S &s : l) { muda |= a[s.parte].value(s.marca).toUInt() != 0; a[s.parte].remove(s.marca); a[s.parte].insert(s.chave, s.valor); }
            if (!muda) return;
            for (const char *ip : {"ipv4", "ipv6"}) for (const char *velho : {"addresses", "routes", "dns"}) a[QLatin1String(ip)].remove(QLatin1String(velho));       // as formas antigas, repetidas em address-data
            auto u = QDBusMessage::createMethodCall(NM(), onde, NM() + QStringLiteral(".Settings.Connection"), QStringLiteral("Update")); u << QVariant::fromValue(a);
            QDBusConnection::systemBus().asyncCall(u);
        });
    }
    Q_SCRIPTABLE void DeleteSecrets(const Ajustes &, const QDBusObjectPath &) {}
Q_SIGNALS:
    void mudou();

private:
    struct Pergunta { QString caminho, uuid, nome, tipo, parte; QStringList dicas; QDBusMessage msg; Ajustes trabalho; bool nova = false, pode = false, nuncaEntrou = false; int curta = 8, indice = 0; };
    static QString NM() { return QStringLiteral("org.freedesktop.NetworkManager"); }
    void chamar(const QDBusMessage &m, std::function<void(const QDBusMessage &)> f, const QDBusConnection &b = QDBusConnection::systemBus())
    {
        auto *w = new QDBusPendingCallWatcher(b.asyncCall(m, 6000), this);
        connect(w, &QDBusPendingCallWatcher::finished, this, [w, f] { w->deleteLater(); if (f) f(w->reply()); });
    }
    void registrar()
    {
        auto dono = QDBusMessage::createMethodCall(QStringLiteral("org.freedesktop.DBus"), QStringLiteral("/org/freedesktop/DBus"), QStringLiteral("org.freedesktop.DBus"), QStringLiteral("GetNameOwner")); dono << NM();
        chamar(dono, [this](const QDBusMessage &r) {
            if (r.type() != QDBusMessage::ReplyMessage) return;
            m_dono = r.arguments().value(0).toString();
            auto m = QDBusMessage::createMethodCall(NM(), QStringLiteral("/org/freedesktop/NetworkManager/AgentManager"), NM() + QStringLiteral(".AgentManager"), QStringLiteral("RegisterWithCapabilities")); m << QStringLiteral("org.athena.redes") << uint(0);
            chamar(m, [](const QDBusMessage &r) { if (r.type() == QDBusMessage::ErrorMessage) qWarning().noquote() << "athena-barra: senhas das redes:" << r.errorMessage(); });
        });
    }
    bool doNM() { if (calledFromDBus() && message().service() == m_dono) return true; if (calledFromDBus()) sendErrorReply(QDBusError::AccessDenied, QStringLiteral("só o NetworkManager")); return false; }
    static void responderErro(const Pergunta &p, const QString &qual) { QDBusConnection::systemBus().send(p.msg.createErrorReply(NM() + QStringLiteral(".SecretAgent.") + qual, qual)); }

    void perguntar(const Pergunta &p)
    {
        if (!p.pode) return responderErro(p, QStringLiteral("NoSecrets"));
        m_fila << p; if (m_fila.size() == 1) mostrar();
    }
    void mostrar()
    {
        if (m_fila.isEmpty()) return;
        const Pergunta &p = m_fila.first(); m_naLista = m_lista && p.tipo == QLatin1String("802-11-wireless") && p.parte == QLatin1String("802-11-wireless-security");
        qInfo().noquote() << "athena-barra: senha de rede:" << (p.nova ? "não aceita" : "falta") << (m_naLista ? "na lista" : "em janela");
        if (!p.trabalho.isEmpty()) {
            QJsonObject o = EntrarTrabalho::daConexao(p.trabalho, p.nome); o[QStringLiteral("nova")] = p.nova;
            m_janela.start(QStringLiteral("/usr/libexec/athena/athena-dialogo"), {QStringLiteral("trabalho")}); m_janela.write(QJsonDocument(o).toJson(QJsonDocument::Compact)); m_janela.closeWriteChannel();
        } else if (!m_naLista) {
            const QString tipo = p.tipo == QLatin1String("802-11-wireless") ? QStringLiteral("wifi") : p.parte == QLatin1String("gsm") ? QStringLiteral("chip") : p.tipo == QLatin1String("vpn") || p.tipo == QLatin1String("wireguard") ? QStringLiteral("vpn") : QStringLiteral("rede");
            m_janela.start(QStringLiteral("/usr/libexec/athena/athena-dialogo"), {QStringLiteral("wifi")});
            m_janela.write(QJsonDocument(QJsonObject{{QStringLiteral("nome"), p.nome}, {QStringLiteral("tipo"), tipo}, {QStringLiteral("nova"), p.nova}, {QStringLiteral("nuncaEntrou"), p.nuncaEntrou}, {QStringLiteral("minimo"), p.curta}}).toJson(QJsonDocument::Compact)); m_janela.closeWriteChannel();
        }
        Q_EMIT mudou();
    }
    void acabou() { m_naLista = false; if (m_janela.state() != QProcess::NotRunning) { m_fecho = true; m_janela.terminate(); if (!m_janela.waitForFinished(500)) m_janela.kill(); m_fecho = false; } Q_EMIT mudou(); if (!m_fila.isEmpty()) QTimer::singleShot(0, this, &SenhaRede::mostrar); }
    void negar(const QString &erro) { if (m_fila.isEmpty()) return; responderErro(m_fila.takeFirst(), erro); acabou(); }
    void entregar(const QString &senha)
    {
        const Pergunta p = m_fila.takeFirst(); QString chave; for (const QString &d : p.dicas) if (!d.startsWith(QLatin1String("x-vpn-message:"))) { chave = d; break; }
        QVariantMap v;
        if (p.parte == QLatin1String("vpn")) v = {{QStringLiteral("secrets"), QVariant::fromValue(Textos{{chave.isEmpty() ? QStringLiteral("password") : chave, senha}})}};
        else v = {{!chave.isEmpty() ? chave : p.parte == QLatin1String("802-11-wireless-security") ? (p.curta == 5 ? QStringLiteral("wep-key%1").arg(p.indice) : QStringLiteral("psk")) : p.parte == QLatin1String("gsm") ? QStringLiteral("pin") : QStringLiteral("password"), senha}};
        QDBusConnection::systemBus().send(p.msg.createReply(QVariant::fromValue(Ajustes{{p.parte, v}})));
        if (p.parte != QLatin1String("vpn") && p.parte != QLatin1String("gsm")) { const int vez = ++m_vez; m_certeza[p.caminho] = vez; QTimer::singleShot(7000, this, [this, p, v, vez] { if (m_certeza.value(p.caminho) == vez) conferir(p.caminho, p.parte, v); }); }
        acabou();
    }
    // a senha que serviu tem que estar guardada no NetworkManager (visto uma vez: conectou e a senha não ficou; ao religar o PC, pediria de novo)
    void conferir(const QString &c, const QString &parte, const QVariantMap &v)
    {
        m_certeza.remove(c); for (const Pergunta &p : std::as_const(m_fila)) if (p.caminho == c) return;       // não serviu: já está perguntando outra vez
        const QString se = NM() + QStringLiteral(".Settings.Connection"); auto m = QDBusMessage::createMethodCall(NM(), c, se, QStringLiteral("GetSecrets")); m << parte;
        chamar(m, [this, c, parte, v, se](const QDBusMessage &r) {
            const Ajustes g = r.type() == QDBusMessage::ReplyMessage && !r.arguments().isEmpty() ? qdbus_cast<Ajustes>(r.arguments().at(0).value<QDBusArgument>()) : Ajustes{};
            bool falta = false; for (auto i = v.cbegin(); i != v.cend(); ++i) falta |= g.value(parte).value(i.key()).toString() != i.value().toString();
            if (!falta) return;
            chamar(QDBusMessage::createMethodCall(NM(), c, se, QStringLiteral("GetSettings")), [this, c, parte, v, se](const QDBusMessage &r) {
                if (r.type() != QDBusMessage::ReplyMessage || r.arguments().isEmpty()) return;
                Ajustes a = qdbus_cast<Ajustes>(r.arguments().at(0).value<QDBusArgument>()); for (auto i = v.cbegin(); i != v.cend(); ++i) a[parte].insert(i.key(), i.value());
                for (const char *ip : {"ipv4", "ipv6"}) for (const char *velho : {"addresses", "routes", "dns"}) a[QLatin1String(ip)].remove(QLatin1String(velho));
                auto u = QDBusMessage::createMethodCall(NM(), c, se, QStringLiteral("Update")); u << QVariant::fromValue(a);
                chamar(u, [](const QDBusMessage &r) { qInfo().noquote() << "athena-barra: senha de rede: faltava guardar," << (r.type() == QDBusMessage::ErrorMessage ? r.errorMessage() : QStringLiteral("guardada")); });
            });
        });
    }
    // escola ou trabalho: guarda tudo o que a pessoa mudou (usuário, certificado…) e tenta de novo
    void refazer(const QJsonObject &r)
    {
        const Pergunta p = m_fila.first(); negar(QStringLiteral("UserCanceled")); const QString se = NM() + QStringLiteral(".Settings.Connection");
        chamar(QDBusMessage::createMethodCall(NM(), p.caminho, se, QStringLiteral("GetSettings")), [this, p, r, se](const QDBusMessage &q) {
            if (q.type() != QDBusMessage::ReplyMessage || q.arguments().isEmpty()) return;
            Ajustes a = qdbus_cast<Ajustes>(q.arguments().at(0).value<QDBusArgument>()); a[EntrarTrabalho::EMP()] = EntrarTrabalho::ajustes(r, p.nome);
            for (const char *ip : {"ipv4", "ipv6"}) for (const char *velho : {"addresses", "routes", "dns"}) a[QLatin1String(ip)].remove(QLatin1String(velho));
            auto u = QDBusMessage::createMethodCall(NM(), p.caminho, se, QStringLiteral("Update")); u << QVariant::fromValue(a);
            chamar(u, [this, p](const QDBusMessage &q) {
                if (q.type() == QDBusMessage::ErrorMessage) qWarning().noquote() << "athena-barra: rede do trabalho:" << q.errorMessage();
                auto l = QDBusMessage::createMethodCall(NM(), QStringLiteral("/org/freedesktop/NetworkManager"), NM(), QStringLiteral("ActivateConnection")); const auto nada = QVariant::fromValue(QDBusObjectPath(QStringLiteral("/"))); l << QVariant::fromValue(QDBusObjectPath(p.caminho)) << nada << nada; chamar(l, {});
            });
        });
    }
    void apagar(const QString &c) { if (c.size() > 1) QDBusConnection::systemBus().asyncCall(QDBusMessage::createMethodCall(NM(), c, NM() + QStringLiteral(".Settings.Connection"), QStringLiteral("Delete"))); }
    void janelaRespondeu()
    {
        const QJsonObject r = QJsonDocument::fromJson(m_janela.readAllStandardOutput()).object(); if (m_fecho || m_fila.isEmpty()) return;
        if (r.value(QStringLiteral("ok")).toBool() && !m_fila.first().trabalho.isEmpty()) return refazer(r);
        if (r.value(QStringLiteral("ok")).toBool()) return entregar(r.value(QStringLiteral("senha")).toString());
        const bool esquece = r.value(QStringLiteral("fazer")).toString() == QLatin1String("esquecer"); const QString c = m_fila.first().caminho; if (!esquece) return cancelar();
        negar(QStringLiteral("UserCanceled")); apagar(c);
    }
    // o cofre (kwalletd): pasta "Network Management", um mapa por conexão
    void doCofre(const QString &chave, std::function<void(const Textos &)> f)
    {
        const auto m = [](const char *metodo) { return QDBusMessage::createMethodCall(QStringLiteral("org.kde.kwalletd6"), QStringLiteral("/modules/kwalletd6"), QStringLiteral("org.kde.KWallet"), QLatin1String(metodo)); };
        const auto bus = QDBusConnection::sessionBus(); const QString eu = QStringLiteral("Athena"), pasta = QStringLiteral("Network Management");
        auto abre = m("open"); abre << QStringLiteral("kdewallet") << qlonglong(0) << eu;
        chamar(abre, [=, this](const QDBusMessage &r) {
            const int h = r.type() == QDBusMessage::ReplyMessage ? r.arguments().value(0).toInt() : -1; if (h < 0) return f({});
            auto le = m("readMap"); le << h << pasta << chave << eu;
            chamar(le, [=](const QDBusMessage &r) { Textos t; const QByteArray b = r.type() == QDBusMessage::ReplyMessage ? r.arguments().value(0).toByteArray() : QByteArray(); if (!b.isEmpty()) { QDataStream s(b); s >> t; } f(t); }, bus);
        }, bus);
    }
    QDBusServiceWatcher m_vigia; QString m_dono; QList<Pergunta> m_fila; QHash<QString, Ajustes> m_recentes; QHash<QString, int> m_certeza; int m_vez = 0; QProcess m_janela; bool m_lista = false, m_naLista = false, m_fecho = false;
};
