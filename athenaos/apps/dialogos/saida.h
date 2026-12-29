#pragma once
// Tela de desligar: responde no lugar da do KDE (org.kde.LogoutPrompt). Quem fecha os apps e desliga é o mesmo de sempre
// (org.kde.Shutdown, que pergunta antes de fechar o que não foi salvo).
#include "../comum/so_aqui.h"
#include "../comum/tamanho.h"
#include <QCoreApplication>
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusMessage>
#include <QDBusReply>
#include <QJsonDocument>
#include <QObject>
#include <QProcess>
#include <QTimer>
#include <thread>

class Saida : public QObject
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.kde.LogoutPrompt")
    Q_PROPERTY(QString qual READ qual NOTIFY mudou)            // o que veio pedido: tudo | desligar | reiniciar | sair
    // no pendrive que não guarda, com algo a perder: "14 arquivos novos (212 MB) e 2 apps" (vazio = nada, ou não é o caso)
    Q_PROPERTY(QString some READ some NOTIFY someMudou)
    Q_PROPERTY(bool contando READ contando NOTIFY someMudou)
    Q_PROPERTY(bool podeSuspender READ podeSuspender CONSTANT)
public:
    explicit Saida(QObject *p = nullptr) : QObject(p) {}
    bool registrar()
    {
        auto s = QDBusConnection::sessionBus();
        return s.registerObject(QStringLiteral("/LogoutPrompt"), this, QDBusConnection::ExportScriptableSlots) && s.registerService(QStringLiteral("org.kde.LogoutPrompt"));
    }
    // ao fechar solta o nome na hora: se pedirem a tela de novo logo em seguida, outra abre sem esperar esta terminar de sair
    Q_INVOKABLE void soltar() { QDBusConnection::sessionBus().unregisterService(QStringLiteral("org.kde.LogoutPrompt")); }
    QString qual() const { return m_qual; }
    bool podeSuspender() const
    {
        const QDBusReply<QString> r = QDBusConnection::systemBus().call(QDBusMessage::createMethodCall(QStringLiteral("org.freedesktop.login1"), QStringLiteral("/org/freedesktop/login1"), QStringLiteral("org.freedesktop.login1.Manager"), QStringLiteral("CanSuspend")), QDBus::Block, 1500);
        return r.isValid() && (r.value() == QLatin1String("yes") || r.value() == QLatin1String("challenge"));
    }
    // quem sabe das janelas abertas é a barra (org.athena.Barra); se ela não responder, a tela funciona igual, só sem o aviso
    Q_INVOKABLE void vigiar()
    {
        auto s = QDBusConnection::sessionBus();
        s.connect(QStringLiteral("org.athena.Barra"), QStringLiteral("/org/athena/Barra"), QStringLiteral("org.athena.Barra"), QStringLiteral("SemSalvar"), this, SLOT(chegou(QString)));
        chamar(QStringLiteral("VigiarSemSalvar"), {});
    }
    Q_INVOKABLE void ativar(const QString &chave) { chamar(QStringLiteral("AtivarJanela"), {chave}); }
    Q_INVOKABLE void fazer(const QString &o)
    {
        if (o == QLatin1String("suspender")) QDBusConnection::systemBus().call(QDBusMessage::createMethodCall(QStringLiteral("org.freedesktop.login1"), QStringLiteral("/org/freedesktop/login1"), QStringLiteral("org.freedesktop.login1.Manager"), QStringLiteral("Suspend")) << true, QDBus::NoBlock);
        else QDBusConnection::sessionBus().call(QDBusMessage::createMethodCall(QStringLiteral("org.kde.Shutdown"), QStringLiteral("/Shutdown"), QStringLiteral("org.kde.Shutdown"),
                 o == QLatin1String("desligar") ? QStringLiteral("logoutAndShutdown") : o == QLatin1String("reiniciar") ? QStringLiteral("logoutAndReboot") : QStringLiteral("logout")), QDBus::NoBlock);
        QTimer::singleShot(150, qApp, [] { QCoreApplication::exit(0); });
    }
    QString some() const { return m_some; }
    bool contando() const { return m_contando; }
    Q_INVOKABLE void contar()
    {
        if (m_contando || !SoAqui::vivoSemGuardar()) return;
        m_contando = true; Q_EMIT someMudou();
        std::thread([this] {
            const SoAqui::Conta c = SoAqui::contar(); QStringList p;
            if (c.arquivos) p << (c.arquivos == 1 ? QStringLiteral("1 arquivo novo") : QStringLiteral("%1 arquivos novos").arg(c.arquivos)) + QStringLiteral(" (%1)").arg(Tamanho::disco(double(c.bytes)));
            if (c.apps) p << (c.apps == 1 ? QStringLiteral("1 app") : QStringLiteral("%1 apps").arg(c.apps));
            QMetaObject::invokeMethod(this, [this, t = p.join(QStringLiteral(" e "))] { m_some = t; m_contando = false; Q_EMIT someMudou(); }, Qt::QueuedConnection);
        }).detach();
    }
    // escolher um disco e copiar tudo o que é da pessoa (quem copia, com o andamento e as perguntas, é o Arquivos)
    Q_INVOKABLE void copiarTudo() { QProcess::startDetached(QStringLiteral("athena-arquivos"), {QStringLiteral("--copiar-tudo")}); }
    Q_INVOKABLE void fazerGuardar() { QProcess::startDetached(QStringLiteral("athena-instalador"), {QStringLiteral("--pendrive")}); }
    // Ctrl+S no app da frente (o mesmo caminho do Meta+V), para o "Salvar agora"
    Q_INVOKABLE void mandarSalvar() { QProcess::startDetached(QStringLiteral("/usr/libexec/athena/athena-colar"), {QStringLiteral("250"), QStringLiteral("s")}); }
public Q_SLOTS:
    Q_SCRIPTABLE void promptAll() { pedir(QStringLiteral("tudo")); }
    Q_SCRIPTABLE void promptShutDown() { pedir(QStringLiteral("desligar")); }
    Q_SCRIPTABLE void promptReboot() { pedir(QStringLiteral("reiniciar")); }
    Q_SCRIPTABLE void promptLogout() { pedir(QStringLiteral("sair")); }
private Q_SLOTS:
    void chegou(const QString &lista) { Q_EMIT semSalvar(QJsonDocument::fromJson(lista.toUtf8()).toVariant().toList()); }
Q_SIGNALS:
    void semSalvar(const QVariantList &lista);
    void someMudou();
    void mudou();
    void abrir();
private:
    static void chamar(const QString &m, const QVariantList &a) { auto c = QDBusMessage::createMethodCall(QStringLiteral("org.athena.Barra"), QStringLiteral("/org/athena/Barra"), QStringLiteral("org.athena.Barra"), m); c.setArguments(a); c.setAutoStartService(false); QDBusConnection::sessionBus().call(c, QDBus::NoBlock); }
    void pedir(const QString &q)
    {
        if (QDBusConnection::sessionBus().interface()->isServiceRegistered(QStringLiteral("org.kde.Shutdown"))) { QCoreApplication::exit(0); return; }   // já está desligando
        m_qual = q; Q_EMIT mudou(); Q_EMIT abrir();
    }
    QString m_qual, m_some; bool m_contando = false;
};
