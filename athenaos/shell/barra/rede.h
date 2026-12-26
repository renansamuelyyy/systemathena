#pragma once
// O símbolo da rede na barra: mostra o que está acontecendo de verdade (antes era um Wi-Fi desenhado, sempre cheio).
// Tudo pelo NetworkManager (D-Bus do sistema), que avisa quando muda; nada fica perguntando de tempos em tempos.
// A força do sinal vem do ponto de acesso em uso. Só ouve os aparelhos de rede e esse ponto (não as redes dos vizinhos).
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusObjectPath>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusServiceWatcher>
#include <QDebug>
#include <QObject>
#include <QProcess>
#include <QSet>
#include <QTimer>
#include <QVariant>
#include <functional>

class Rede : public QObject
{
    Q_OBJECT
    // wifi (conectado) · procurando (ligado, sem rede) · conectando · desligado · cabo · aviao · nenhuma
    Q_PROPERTY(QString estado READ estado NOTIFY mudou)
    Q_PROPERTY(int barras READ barras NOTIFY mudou)          // 1 a 3, como na tela de bloqueio
    Q_PROPERTY(int forca READ forca NOTIFY mudou)            // 0 a 100
    Q_PROPERTY(bool internet READ internet NOTIFY mudou)     // falso: conectado, mas a internet não responde
    Q_PROPERTY(bool temWifi READ temWifi NOTIFY mudou)
    Q_PROPERTY(QString nome READ nome NOTIFY mudou)          // nome da rede Wi-Fi
public:
    explicit Rede(QObject *pai = nullptr) : QObject(pai)
    {
        m_vigia.setConnection(QDBusConnection::systemBus());
        m_vigia.setWatchMode(QDBusServiceWatcher::WatchForOwnerChange);
        m_vigia.addWatchedService(NM());
        connect(&m_vigia, &QDBusServiceWatcher::serviceOwnerChanged, this, [this] { m_atraso.start(); });
        ouvir(QStringLiteral("/org/freedesktop/NetworkManager"), true);
        m_atraso.setSingleShot(true);
        m_atraso.setInterval(80);          // conectar gera uma rajada de avisos: lê uma vez só
        connect(&m_atraso, &QTimer::timeout, this, &Rede::ler);
        ler();
    }
    QString estado() const { return m.estado; }
    int forca() const { return m.forca; }
    int barras() const { return m.forca <= 25 ? 1 : m.forca <= 60 ? 2 : 3; }
    bool internet() const { return m.internet; }
    bool temWifi() const { return m.temWifi; }
    QString nome() const { return m.nome; }
    void definirAviao(bool a) { if (a == m_aviao) return; m_aviao = a; m_atraso.start(); }     // Configurações › Wi-Fi › Modo avião

Q_SIGNALS:
    void mudou();
    void aviaoAcabou();      // o Wi-Fi foi ligado por outro lugar

private Q_SLOTS:
    void clicouAviso(uint qual, const QString &) { if (qual && qual == m_aviso) QProcess::startDetached(QStringLiteral("xdg-open"), {QStringLiteral("http://networkcheck.kde.org")}); }     // endereço sem cadeado de propósito: é ele que a rede troca pela página dela
    void propriedades(const QString &interface, const QVariantMap &novas, const QStringList &)
    {
        if (interface == NM() + QStringLiteral(".AccessPoint")) {
            const auto f = novas.constFind(QStringLiteral("Strength"));
            if (f == novas.constEnd() || m.estado != QLatin1String("wifi")) return;
            const int antes = barras(); m.forca = f->toInt();
            if (barras() != antes) Q_EMIT mudou();
            return;
        }
        static const QSet<QString> importa{QStringLiteral("State"), QStringLiteral("Devices"), QStringLiteral("Connectivity"), QStringLiteral("NetworkingEnabled"),
                                           QStringLiteral("WirelessEnabled"), QStringLiteral("WirelessHardwareEnabled"), QStringLiteral("PrimaryConnectionType"),
                                           QStringLiteral("ActiveAccessPoint")};
        for (auto i = novas.constBegin(); i != novas.constEnd(); ++i) if (importa.contains(i.key())) { m_atraso.start(); return; }
    }

private:
    struct Quadro { QString estado = QStringLiteral("nenhuma"), nome; int forca = 0; bool internet = true, temWifi = false; };
    struct Placa { QString caminho; uint tipo = 0, estado = 0; };
    static QString NM() { return QStringLiteral("org.freedesktop.NetworkManager"); }

    void ouvir(const QString &caminho, bool sim)
    {
        auto bus = QDBusConnection::systemBus();
        const QString i = QStringLiteral("org.freedesktop.DBus.Properties"), s = QStringLiteral("PropertiesChanged");
        if (sim) bus.connect(NM(), caminho, i, s, this, SLOT(propriedades(QString, QVariantMap, QStringList)));
        else bus.disconnect(NM(), caminho, i, s, this, SLOT(propriedades(QString, QVariantMap, QStringList)));
    }
    void tudo(const QString &caminho, const QString &interface, std::function<void(const QVariantMap &)> f)
    {
        QDBusMessage c = QDBusMessage::createMethodCall(NM(), caminho, QStringLiteral("org.freedesktop.DBus.Properties"), QStringLiteral("GetAll"));
        c << interface;
        auto *w = new QDBusPendingCallWatcher(QDBusConnection::systemBus().asyncCall(c, 5000), this);
        connect(w, &QDBusPendingCallWatcher::finished, this, [w, f, vez = m_vez, this] {
            w->deleteLater();
            const QDBusPendingReply<QVariantMap> r = *w;
            if (vez == m_vez) f(r.isError() ? QVariantMap() : r.value());     // (leitura antiga: já começou outra)
        });
    }
    void ler()
    {
        ++m_vez;
        tudo(QStringLiteral("/org/freedesktop/NetworkManager"), NM(), [this](const QVariantMap &g) {
            m_geral = g; m_placas.clear();
            if (g.isEmpty()) { ouvirPonto({}); mostrar({}); return; }           // sem NetworkManager
            const auto l = qdbus_cast<QList<QDBusObjectPath>>(g.value(QStringLiteral("Devices")));
            QSet<QString> agora;
            for (const QDBusObjectPath &p : l) agora.insert(p.path());
            for (const QString &p : std::as_const(m_ouvidas)) if (!agora.contains(p)) ouvir(p, false);
            for (const QString &p : std::as_const(agora)) if (!m_ouvidas.contains(p)) ouvir(p, true);
            m_ouvidas = agora;
            m_faltam = agora.size();
            if (!m_faltam) { juntar(); return; }
            for (const QString &p : std::as_const(agora))
                tudo(p, NM() + QStringLiteral(".Device"), [this, p](const QVariantMap &d) {
                    m_placas << Placa{p, d.value(QStringLiteral("DeviceType")).toUInt(), d.value(QStringLiteral("State")).toUInt()};
                    if (--m_faltam == 0) juntar();
                });
        });
    }
    // DeviceType: 1 cabo, 2 Wi-Fi · State: 20 indisponível, 30 desconectado, 40 a 90 conectando, 100 conectado
    void juntar()
    {
        Quadro q;
        const bool ligada = m_geral.value(QStringLiteral("NetworkingEnabled"), true).toBool();      // falso: modo avião (as placas ficam soltas)
        QString wifi; bool cabo = false, conectando = false, outra = false;
        for (const Placa &p : std::as_const(m_placas)) {
            if (p.tipo == 2 && (p.estado > 10 || !ligada)) { q.temWifi = true; if (p.estado == 100) wifi = p.caminho; else if (p.estado >= 40 && p.estado < 100) conectando = true; }
            if (p.tipo == 1 && p.estado == 100) cabo = true;
        }
        const QString principal = m_geral.value(QStringLiteral("PrimaryConnectionType")).toString();
        const bool radio = m_geral.value(QStringLiteral("WirelessEnabled")).toBool() && m_geral.value(QStringLiteral("WirelessHardwareEnabled")).toBool();
        if (radio && !m_radio && m_aviao) { m_aviao = false; Q_EMIT aviaoAcabou(); }
        m_radio = radio;
        // internet pelo celular (Bluetooth ou modem): conectado por outro caminho, mostra como rede
        outra = principal == QLatin1String("gsm") || principal == QLatin1String("bluetooth") || principal == QLatin1String("cdma");
        const uint c = m_geral.value(QStringLiteral("Connectivity")).toUInt();   // 0 não sabe, 1 nenhuma, 2 portal, 3 limitada, 4 completa
        const bool semInternet = c >= 1 && c <= 3;
        if (!ligada) q.estado = QStringLiteral("aviao");
        else if (!wifi.isEmpty() && principal != QLatin1String("802-3-ethernet")) {
            q.internet = !semInternet;
            tudo(wifi, NM() + QStringLiteral(".Device.Wireless"), [this, q](const QVariantMap &w) mutable {
                const QString ponto = qdbus_cast<QDBusObjectPath>(w.value(QStringLiteral("ActiveAccessPoint"))).path();
                if (ponto.size() < 2) { ouvirPonto({}); q.estado = QStringLiteral("wifi"); q.forca = 100; mostrar(q); return; }     // este PC é o ponto de acesso
                ouvirPonto(ponto);
                tudo(ponto, NM() + QStringLiteral(".AccessPoint"), [this, q](const QVariantMap &a) mutable {
                    q.estado = QStringLiteral("wifi"); q.forca = a.value(QStringLiteral("Strength"), 100).toInt();
                    q.nome = QString::fromUtf8(a.value(QStringLiteral("Ssid")).toByteArray());
                    mostrar(q);
                });
            });
            return;
        } else if (conectando && !cabo) q.estado = QStringLiteral("conectando");
        else if (cabo || outra) { q.estado = QStringLiteral("cabo"); q.internet = !semInternet; }
        else if (q.temWifi) q.estado = radio ? QStringLiteral("procurando") : m_aviao ? QStringLiteral("aviao") : QStringLiteral("desligado");
        else if (m_aviao && !radio) q.estado = QStringLiteral("aviao");
        ouvirPonto({});
        mostrar(q);
    }
    void ouvirPonto(const QString &p)
    {
        if (p == m_ponto) return;
        if (!m_ponto.isEmpty()) ouvir(m_ponto, false);
        m_ponto = p;
        if (!p.isEmpty()) ouvir(p, true);
    }
    void mostrar(const Quadro &q)
    {
        const bool igual = q.estado == m.estado && q.nome == m.nome && q.forca == m.forca && q.internet == m.internet && q.temWifi == m.temWifi;
        m = q;
        avisarPortal();
        if (igual) return;
        qInfo().noquote() << "athena-barra: rede" << m.estado << "forca" << m.forca << "barras" << barras() << "internet" << m.internet << "temWifi" << m.temWifi;
        Q_EMIT mudou();
    }
    // rede de hotel, aeroporto, faculdade: conectou, mas a internet só abre depois de entrar numa página. O aviso leva até ela
    void avisarPortal()
    {
        const bool agora = m_geral.value(QStringLiteral("Connectivity")).toUInt() == 2 && (m.estado == QLatin1String("wifi") || m.estado == QLatin1String("cabo"));
        if (agora == m_portal) return;
        m_portal = agora; auto bus = QDBusConnection::sessionBus(); const QString s = QStringLiteral("org.freedesktop.Notifications"), c = QStringLiteral("/org/freedesktop/Notifications");
        if (!agora) { if (m_aviso) { auto f = QDBusMessage::createMethodCall(s, c, s, QStringLiteral("CloseNotification")); f << m_aviso; bus.call(f, QDBus::NoBlock); m_aviso = 0; } return; }
        bus.connect(s, c, s, QStringLiteral("ActionInvoked"), this, SLOT(clicouAviso(uint, QString)));
        auto n = QDBusMessage::createMethodCall(s, c, s, QStringLiteral("Notify"));
        n << QStringLiteral("Rede") << m_aviso << QStringLiteral("athena-configuracoes") << (m.nome.isEmpty() ? QStringLiteral("Esta rede pede um login") : m.nome + QStringLiteral(" pede um login")) << QStringLiteral("A internet abre depois que você entrar na página da rede")
          << QStringList{QStringLiteral("default"), QStringLiteral("Entrar"), QStringLiteral("entrar"), QStringLiteral("Entrar")} << QVariantMap{{QStringLiteral("urgency"), QVariant::fromValue(uchar(1))}} << 0;
        auto *w = new QDBusPendingCallWatcher(bus.asyncCall(n), this);
        connect(w, &QDBusPendingCallWatcher::finished, this, [this, w] { w->deleteLater(); const QDBusPendingReply<uint> r = *w; if (!r.isError()) m_aviso = r.value(); });
    }
    bool m_portal = false; uint m_aviso = 0;
    Quadro m; QVariantMap m_geral; QList<Placa> m_placas; QSet<QString> m_ouvidas; QString m_ponto;
    QDBusServiceWatcher m_vigia; QTimer m_atraso; int m_faltam = 0, m_vez = 0; bool m_aviao = false, m_radio = false;
};
