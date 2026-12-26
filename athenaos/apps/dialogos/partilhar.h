#pragma once
// Compartilhar a tela (ScreenCast), mexer no computador à distância (RemoteDesktop) e as perguntas de câmera e localização
// (Access). A pergunta é do athena-dialogo; quem segura a imagem e repassa o mouse é o athena-partilha, um por chamada.
// Enquanto alguém vê a tela, a barra sabe por org.athena.Partilha (a pílula vermelha e o "Parar").
#include "pedido.h"
#include <QDBusServiceWatcher>
#include <QDBusUnixFileDescriptor>

struct Fluxo { uint no = 0; QVariantMap dados; };                       // a(ua{sv})
struct Par { int a = 0, b = 0; };                                         // (ii)
struct Guardado { QString quem; uint versao = 0; QDBusVariant dados; };   // (suv)
Q_DECLARE_METATYPE(Fluxo) Q_DECLARE_METATYPE(QList<Fluxo>) Q_DECLARE_METATYPE(Par) Q_DECLARE_METATYPE(Guardado)
inline QDBusArgument &operator<<(QDBusArgument &a, const Fluxo &f) { a.beginStructure(); a << f.no << f.dados; a.endStructure(); return a; }
inline const QDBusArgument &operator>>(const QDBusArgument &a, Fluxo &f) { a.beginStructure(); a >> f.no >> f.dados; a.endStructure(); return a; }
inline QDBusArgument &operator<<(QDBusArgument &a, const Par &p) { a.beginStructure(); a << p.a << p.b; a.endStructure(); return a; }
inline const QDBusArgument &operator>>(const QDBusArgument &a, Par &p) { a.beginStructure(); a >> p.a >> p.b; a.endStructure(); return a; }
inline QDBusArgument &operator<<(QDBusArgument &a, const Guardado &g) { a.beginStructure(); a << g.quem << g.versao << g.dados; a.endStructure(); return a; }
inline const QDBusArgument &operator>>(const QDBusArgument &a, Guardado &g) { a.beginStructure(); a >> g.quem >> g.versao >> g.dados; a.endStructure(); return a; }

class Sessao;
// o que a barra vê
class Partilhas : public QObject
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.athena.Partilha")
public:
    using QObject::QObject;
    QHash<QString, Sessao *> todas;
    void contar();
public Q_SLOTS:
    Q_SCRIPTABLE QString Lista() const;
    Q_SCRIPTABLE void Parar(const QString &id);
Q_SIGNALS:
    Q_SCRIPTABLE void Mudou();
};
inline Partilhas *partilhas = nullptr;

class Sessao : public QObject
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.freedesktop.impl.portal.Session")
    Q_PROPERTY(uint version READ version CONSTANT)
public:
    uint version() const { return 1; }
    QString caminho, app; uint tipos = 1, cursor = 2, guardar = 0, aparelhos = 0; bool varios = false, fontes = false, controle = false, viva = false;
    QJsonObject antes, quem; QJsonArray escolha; QList<Fluxo> fluxos; QDateTime desde;
    Sessao(const QString &c, const QString &a, const QString &dono) : caminho(c), app(a), m_vigia(dono, QDBusConnection::sessionBus(), QDBusServiceWatcher::WatchForUnregistration)
    {
        ++emAndamento; descanso->stop();
        QDBusConnection::sessionBus().registerObject(c, this, QDBusConnection::ExportScriptableSlots | QDBusConnection::ExportScriptableSignals | QDBusConnection::ExportAllProperties);
        connect(&m_vigia, &QDBusServiceWatcher::serviceUnregistered, this, &Sessao::Close);        // quem pediu sumiu
        m_seg.setProcessChannelMode(QProcess::ForwardedErrorChannel);
        connect(&m_seg, &QProcess::readyReadStandardOutput, this, &Sessao::ler);
        connect(&m_seg, &QProcess::finished, this, [this] { if (m_pronta) { auto p = std::exchange(m_pronta, {}); p(false); } else if (viva) acabar(); });
        connect(&m_seg, &QProcess::errorOccurred, this, [this](QProcess::ProcessError e) { if (e == QProcess::FailedToStart && m_pronta) { auto p = std::exchange(m_pronta, {}); p(false); } });
        partilhas->todas.insert(c, this);
    }
    ~Sessao() override { if (--emAndamento == 0) descanso->start(); }
    // o athena-partilha começa a segurar o que foi escolhido
    void segurar(std::function<void(bool)> pronta)
    {
        QStringList a{QString::number(cursor)}; if (controle) a << QStringLiteral("controle");
        fluxos.clear();
        for (const QJsonValue &v : std::as_const(escolha)) {
            const QJsonObject f = v.toObject(); const QString t = f.value(QStringLiteral("tipo")).toString(); const auto n = [&](const char *k) { return f.value(QLatin1String(k)).toInt(); };
            const bool janela = t == QLatin1String("janela");
            a << (janela ? QStringLiteral("janela:") + f.value(QStringLiteral("uuid")).toString() : t == QLatin1String("tela") ? QStringLiteral("tela:") + f.value(QStringLiteral("nome")).toString()
                 : QStringLiteral("pedaco:%1,%2,%3,%4,%5").arg(n("x")).arg(n("y")).arg(n("w")).arg(n("h")).arg(f.value(QStringLiteral("escala")).toDouble(1)));
            QVariantMap d{{QStringLiteral("source_type"), janela ? 2u : 1u}, {QStringLiteral("size"), QVariant::fromValue(Par{n("w"), n("h")})}, {QStringLiteral("id"), QString::number(fluxos.size())}, {QStringLiteral("mapping_id"), QString::number(fluxos.size())}};
            if (!janela) d.insert(QStringLiteral("position"), QVariant::fromValue(Par{n("x"), n("y")}));
            fluxos << Fluxo{0, d};
        }
        m_pronta = std::move(pronta);
        m_seg.start(QStringLiteral("/usr/libexec/athena/athena-partilha"), a);
    }
    void comecou() { viva = true; desde = QDateTime::currentDateTime(); partilhas->contar(); }
    void dizer(const QString &l) { if (controle && viva && m_seg.state() == QProcess::Running) m_seg.write(l.toLatin1() + '\n'); }
    // o ponto dentro de um fluxo vira o ponto da mesa
    bool ponto(uint no, double &x, double &y) const { for (int i = 0; i < fluxos.size(); ++i) if (fluxos[i].no == no) { const QJsonObject f = escolha[i].toObject(); x += f.value(QStringLiteral("x")).toDouble(); y += f.value(QStringLiteral("y")).toDouble(); return true; } return false; }
    int eis = -1;
public Q_SLOTS:
    Q_SCRIPTABLE void Close() { limpar(); deleteLater(); }
Q_SIGNALS:
    Q_SCRIPTABLE void Closed();
public:
    // (mandado à mão: o Qt repassa um Q_EMIT depois, noutra linha, e o objeto já teria saído do barramento)
    void acabar() { QDBusConnection::sessionBus().send(QDBusMessage::createSignal(caminho, QStringLiteral("org.freedesktop.impl.portal.Session"), QStringLiteral("Closed"))); Close(); }
private:
    void limpar()
    {
        if (m_fim) return;
        m_fim = true; const bool era = viva; viva = false;
        if (auto p = std::exchange(m_pronta, {})) p(false);
        m_seg.disconnect(this); if (m_seg.state() != QProcess::NotRunning) { m_seg.closeWriteChannel(); m_seg.terminate(); m_seg.waitForFinished(400); }
        if (eis >= 0) { auto m = QDBusMessage::createMethodCall(QStringLiteral("org.kde.KWin"), QStringLiteral("/org/kde/KWin/EIS/RemoteDesktop"), QStringLiteral("org.kde.KWin.EIS.RemoteDesktop"), QStringLiteral("disconnect")); m << eis; QDBusConnection::sessionBus().call(m, QDBus::NoBlock); }
        QDBusConnection::sessionBus().unregisterObject(caminho); partilhas->todas.remove(caminho); if (era) partilhas->contar();
    }
    void ler()
    {
        while (m_seg.canReadLine()) {
            const QList<QByteArray> p = m_seg.readLine().trimmed().split(' ');
            if (p.value(0) == "fluxo") { const int i = p.value(1).toInt(); if (i >= 0 && i < fluxos.size()) fluxos[i].no = p.value(2).toUInt(); }
            else if (p.value(0) == "pronto") { if (auto f = std::exchange(m_pronta, {})) f(true); }
            else if (p.value(0) == "erro") qWarning("athena-portal: compartilhar: %s", p.mid(1).join(' ').constData());
        }
    }
    QDBusServiceWatcher m_vigia; QProcess m_seg; std::function<void(bool)> m_pronta; bool m_fim = false;
};

inline void Partilhas::contar()
{
    auto s = QDBusConnection::sessionBus(); bool alguma = false; for (const Sessao *x : std::as_const(todas)) alguma |= x->viva;
    if (alguma) s.registerService(QStringLiteral("org.athena.Partilha"));
    Q_EMIT Mudou();
    if (!alguma) s.unregisterService(QStringLiteral("org.athena.Partilha"));
}
inline QString Partilhas::Lista() const
{
    QJsonArray l;
    for (const Sessao *s : todas) if (s->viva) { QJsonObject j = s->quem; j[QStringLiteral("id")] = s->caminho; j[QStringLiteral("app")] = s->app; j[QStringLiteral("controle")] = s->controle; j[QStringLiteral("desde")] = double(s->desde.toMSecsSinceEpoch()); l << j; }
    return QString::fromUtf8(QJsonDocument(l).toJson(QJsonDocument::Compact));
}
inline void Partilhas::Parar(const QString &id) { if (Sessao *s = todas.value(id)) s->acabar(); }

inline void devolver(const QDBusMessage &m, uint r, const QVariantMap &v = {}) { QDBusConnection::sessionBus().send(m.createReply({QVariant::fromValue(r), QVariant::fromValue(v)})); }
inline uint criar(const QDBusObjectPath &sessao, const QString &app, const QDBusMessage &msg, QVariantMap &res)
{
    if (partilhas->todas.contains(sessao.path())) return 2;
    new Sessao(sessao.path(), app, msg.service()); res[QStringLiteral("session_id")] = sessao.path().section(QLatin1Char('/'), -1); return 0;
}
// o que o app guardou da outra vez (só vale se a pessoa deixou lembrar; quem confere é o athena-dialogo)
inline void lembranca(Sessao *s, const QVariantMap &o)
{
    if (o.contains(QStringLiteral("persist_mode"))) s->guardar = o.value(QStringLiteral("persist_mode")).toUInt();
    if (o.contains(QStringLiteral("restore_data"))) { const auto g = tirar<Guardado>(o.value(QStringLiteral("restore_data"))); if (g.quem == QLatin1String("athena") && g.versao == 1) s->antes = QJsonDocument::fromJson(g.dados.variant().toString().toUtf8()).object(); }
}
inline uint comecar(const QDBusObjectPath &pedido, const QDBusObjectPath &sessao, const QString &app, const QString &pai, const QDBusMessage &msg)
{
    Sessao *s = partilhas->todas.value(sessao.path()); if (!s || s->viva) return 2;
    msg.setDelayedReply(true);
    if (!s->aparelhos && !s->fontes) s->fontes = true;
    const QJsonObject j{{QStringLiteral("app"), app.isEmpty() ? s->app : app}, {QStringLiteral("pai"), pai}, {QStringLiteral("tipos"), int(s->tipos)}, {QStringLiteral("varios"), s->varios}, {QStringLiteral("fontes"), s->fontes}, {QStringLiteral("controle"), s->aparelhos != 0}, {QStringLiteral("guardar"), int(s->guardar)}, {QStringLiteral("antes"), s->antes}};
    const QPointer<Sessao> v(s);
    new Pedido(pedido.path(), QStringLiteral("compartilhar"), j, msg, [v, msg](uint r, const QVariantMap &, const QJsonObject &resp) {
        if (r != 0 || !v) return devolver(msg, r ? r : 2);
        v->escolha = resp.value(QStringLiteral("fontes")).toArray(); v->quem = resp.value(QStringLiteral("quem")).toObject(); v->controle = v->aparelhos != 0;
        const QString guarda = resp.contains(QStringLiteral("guardar")) ? QString::fromUtf8(QJsonDocument(resp.value(QStringLiteral("guardar")).toObject()).toJson(QJsonDocument::Compact)) : QString();
        v->segurar([v, msg, guarda](bool deu) {
            if (!deu || !v) { devolver(msg, 2); if (v) v->Close(); return; }
            QVariantMap res{{QStringLiteral("streams"), QVariant::fromValue(v->fluxos)}, {QStringLiteral("persist_mode"), guarda.isEmpty() ? 0u : v->guardar}};
            if (v->controle) { res[QStringLiteral("devices")] = v->aparelhos; res[QStringLiteral("clipboard_enabled")] = false; }
            if (!guarda.isEmpty() && v->guardar) res[QStringLiteral("restore_data")] = QVariant::fromValue(Guardado{QStringLiteral("athena"), 1, QDBusVariant(guarda)});
            v->comecou(); devolver(msg, 0, res);
        });
    });
    return 0;
}

class CompartilharTela : public QDBusAbstractAdaptor
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.freedesktop.impl.portal.ScreenCast")
    Q_PROPERTY(uint version READ version CONSTANT)
    Q_PROPERTY(uint AvailableSourceTypes READ tipos CONSTANT)
    Q_PROPERTY(uint AvailableCursorModes READ cursores CONSTANT)
public:
    explicit CompartilharTela(QObject *p) : QDBusAbstractAdaptor(p) {}
    uint version() const { return 5; }
    uint tipos() const { return 1 | 2; }          // tela, janela
    uint cursores() const { return 1 | 2 | 4; }   // sem o ponteiro, na imagem, à parte
public Q_SLOTS:
    uint CreateSession(const QDBusObjectPath &handle, const QDBusObjectPath &session_handle, const QString &app_id, const QVariantMap &options, const QDBusMessage &msg, QVariantMap &results) { Q_UNUSED(handle) Q_UNUSED(options) return criar(session_handle, app_id, msg, results); }
    uint SelectSources(const QDBusObjectPath &handle, const QDBusObjectPath &session_handle, const QString &app_id, const QVariantMap &options, QVariantMap &results)
    {
        Q_UNUSED(handle) Q_UNUSED(app_id) Q_UNUSED(results)
        Sessao *s = partilhas->todas.value(session_handle.path()); if (!s) return 2;
        s->fontes = true; s->tipos = options.value(QStringLiteral("types"), 1u).toUInt() & 3; if (!s->tipos) return 2;
        s->varios = options.value(QStringLiteral("multiple")).toBool();
        if (const uint c = options.value(QStringLiteral("cursor_mode"), 1u).toUInt(); c == 1 || c == 2 || c == 4) s->cursor = c;
        lembranca(s, options); return 0;
    }
    uint Start(const QDBusObjectPath &handle, const QDBusObjectPath &session_handle, const QString &app_id, const QString &parent_window, const QVariantMap &options, const QDBusMessage &msg, QVariantMap &results) { Q_UNUSED(options) Q_UNUSED(results) return comecar(handle, session_handle, app_id, parent_window, msg); }
};

class MexerDeLonge : public QDBusAbstractAdaptor
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.freedesktop.impl.portal.RemoteDesktop")
    Q_PROPERTY(uint version READ version CONSTANT)
    Q_PROPERTY(uint AvailableDeviceTypes READ aparelhos CONSTANT)
public:
    explicit MexerDeLonge(QObject *p) : QDBusAbstractAdaptor(p) {}
    uint version() const { return 2; }
    uint aparelhos() const { return 1 | 2 | 4; }  // teclado, mouse, toque
public Q_SLOTS:
    uint CreateSession(const QDBusObjectPath &handle, const QDBusObjectPath &session_handle, const QString &app_id, const QVariantMap &options, const QDBusMessage &msg, QVariantMap &results) { Q_UNUSED(handle) Q_UNUSED(options) const uint r = criar(session_handle, app_id, msg, results); if (Sessao *s = r ? nullptr : partilhas->todas.value(session_handle.path())) s->aparelhos = 7; return r; }
    uint SelectDevices(const QDBusObjectPath &handle, const QDBusObjectPath &session_handle, const QString &app_id, const QVariantMap &options, QVariantMap &results)
    {
        Q_UNUSED(handle) Q_UNUSED(app_id) Q_UNUSED(results)
        Sessao *s = partilhas->todas.value(session_handle.path()); if (!s) return 2;
        s->aparelhos = options.value(QStringLiteral("types"), 7u).toUInt() & 7; if (!s->aparelhos) return 2;
        lembranca(s, options); return 0;
    }
    uint Start(const QDBusObjectPath &handle, const QDBusObjectPath &session_handle, const QString &app_id, const QString &parent_window, const QVariantMap &options, const QDBusMessage &msg, QVariantMap &results) { Q_UNUSED(options) Q_UNUSED(results) return comecar(handle, session_handle, app_id, parent_window, msg); }
    void NotifyPointerMotion(const QDBusObjectPath &s, const QVariantMap &, double dx, double dy) { diz(s, 2, QStringLiteral("m %1 %2").arg(dx).arg(dy)); }
    void NotifyPointerMotionAbsolute(const QDBusObjectPath &s, const QVariantMap &, uint fluxo, double x, double y) { if (Sessao *k = ver(s, 2); k && k->ponto(fluxo, x, y)) k->dizer(QStringLiteral("a %1 %2").arg(x).arg(y)); }
    void NotifyPointerButton(const QDBusObjectPath &s, const QVariantMap &, int botao, uint estado) { diz(s, 2, QStringLiteral("b %1 %2").arg(botao).arg(estado)); }
    void NotifyPointerAxis(const QDBusObjectPath &s, const QVariantMap &, double dx, double dy) { diz(s, 2, QStringLiteral("s %1 %2").arg(dx).arg(dy)); }
    void NotifyPointerAxisDiscrete(const QDBusObjectPath &s, const QVariantMap &, uint eixo, int passos) { diz(s, 2, QStringLiteral("d %1 %2").arg(eixo).arg(passos)); }
    void NotifyKeyboardKeycode(const QDBusObjectPath &s, const QVariantMap &, int tecla, uint estado) { diz(s, 1, QStringLiteral("k %1 %2").arg(tecla).arg(estado)); }
    void NotifyKeyboardKeysym(const QDBusObjectPath &s, const QVariantMap &, int simbolo, uint estado) { diz(s, 1, QStringLiteral("y %1 %2").arg(simbolo).arg(estado)); }
    void NotifyTouchDown(const QDBusObjectPath &s, const QVariantMap &, uint fluxo, uint dedo, double x, double y) { if (Sessao *k = ver(s, 4); k && k->ponto(fluxo, x, y)) k->dizer(QStringLiteral("t 0 %1 %2 %3").arg(dedo).arg(x).arg(y)); }
    void NotifyTouchMotion(const QDBusObjectPath &s, const QVariantMap &, uint fluxo, uint dedo, double x, double y) { if (Sessao *k = ver(s, 4); k && k->ponto(fluxo, x, y)) k->dizer(QStringLiteral("t 1 %1 %2 %3").arg(dedo).arg(x).arg(y)); }
    void NotifyTouchUp(const QDBusObjectPath &s, const QVariantMap &, uint dedo) { diz(s, 4, QStringLiteral("t 2 %1").arg(dedo)); }
    // o jeito novo: o app fala direto com o KWin por um canal só dele, que fecha junto com a sessão
    QDBusUnixFileDescriptor ConnectToEIS(const QDBusObjectPath &s, const QString &app_id, const QVariantMap &, const QDBusMessage &msg)
    {
        Q_UNUSED(app_id)
        Sessao *k = ver(s, 7); if (!k) { msg.setDelayedReply(true); QDBusConnection::sessionBus().send(msg.createErrorReply(QDBusError::AccessDenied, QStringLiteral("sem permissão"))); return {}; }
        auto m = QDBusMessage::createMethodCall(QStringLiteral("org.kde.KWin"), QStringLiteral("/org/kde/KWin/EIS/RemoteDesktop"), QStringLiteral("org.kde.KWin.EIS.RemoteDesktop"), QStringLiteral("connectToEIS")); m << int(k->aparelhos);
        const QDBusMessage r = QDBusConnection::sessionBus().call(m, QDBus::Block, 3000);
        if (r.type() != QDBusMessage::ReplyMessage || r.arguments().size() < 2) { msg.setDelayedReply(true); QDBusConnection::sessionBus().send(msg.createErrorReply(QDBusError::Failed, r.errorMessage())); return {}; }
        k->eis = r.arguments().at(1).toInt(); return r.arguments().at(0).value<QDBusUnixFileDescriptor>();
    }
private:
    static Sessao *ver(const QDBusObjectPath &p, uint aparelho) { Sessao *s = partilhas->todas.value(p.path()); return s && s->viva && s->controle && (s->aparelhos & aparelho) ? s : nullptr; }
    static void diz(const QDBusObjectPath &p, uint aparelho, const QString &l) { if (Sessao *s = ver(p, aparelho)) s->dizer(l); }
};

class Perguntar : public QDBusAbstractAdaptor
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.freedesktop.impl.portal.Access")
public:
    explicit Perguntar(QObject *p) : QDBusAbstractAdaptor(p) {}
public Q_SLOTS:
    uint AccessDialog(const QDBusObjectPath &handle, const QString &app_id, const QString &parent_window, const QString &title, const QString &subtitle, const QString &body, const QVariantMap &options, const QDBusMessage &msg, QVariantMap &results)
    {
        Q_UNUSED(results)
        msg.setDelayedReply(true);
        const QJsonObject j{{QStringLiteral("app"), app_id}, {QStringLiteral("pai"), parent_window}, {QStringLiteral("titulo"), title}, {QStringLiteral("texto"), subtitle}, {QStringLiteral("resto"), body}, {QStringLiteral("icone"), options.value(QStringLiteral("icon")).toString()},
                            {QStringLiteral("sim"), options.value(QStringLiteral("grant_label")).toString()}, {QStringLiteral("nao"), options.value(QStringLiteral("deny_label")).toString()}};
        const auto escolhas = tirar<QList<Escolha>>(options.value(QStringLiteral("choices")));
        new Pedido(handle.path(), QStringLiteral("permitir"), j, msg, [msg, escolhas](uint r, const QVariantMap &, const QJsonObject &) {
            QVariantMap res; if (!escolhas.isEmpty()) { QList<Opcao> es; for (const Escolha &e : escolhas) es << Opcao{e.id, e.inicial}; res[QStringLiteral("choices")] = QVariant::fromValue(es); }
            devolver(msg, r, res);
        });
        return 0;
    }
};
