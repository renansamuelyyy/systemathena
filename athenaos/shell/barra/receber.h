#pragma once
// Receber arquivos por Bluetooth (desenho 18). Quem conversa com o outro aparelho é o obexd; ele pergunta ao "agente" da sessão
// se pode e onde guardar. Antes era o módulo do KDE (kded bluedevil). A pergunta é o cartão do athena-dialogo, o andamento é um
// trabalho comum (cartão em Avisos.qml) e no fim sai o aviso "Foto recebida". O arquivo chega numa pasta à parte e só vai para
// Downloads quando está inteiro; nunca por cima de outro.
#include "parear.h"
#include <KFileUtils>
#include <KIO/CopyJob>
#include <KIO/JobTracker>
#include <KJob>
#include <KJobTrackerInterface>
#include <QElapsedTimer>
#include <QFileInfo>
#include <QLocale>
#include <QMimeDatabase>
#include <QRegularExpression>
#include <QStandardPaths>
#include <QStorageInfo>
#include <QUrl>

// um arquivo chegando
class ChegadaBt : public KJob
{
    Q_OBJECT
public:
    explicit ChegadaBt(QObject *pai) : KJob(pai)
    {
        setCapabilities(Killable); setAutoDelete(false);
        setProperty("desktopFileName", QStringLiteral("athena-bluetooth")); setProperty("immediateProgressReporting", true);
    }
    void start() override {}
    QString transfere, sessao, endereco, quem, nome, parte, destino; qulonglong tamanho = 0; bool aceito = false, guardando = false;
    void anuncia()
    {
        setTotalAmount(Bytes, tamanho); setTotalAmount(Files, 1); m_relogio.start();
        Q_EMIT description(this, QStringLiteral("Recebendo %1").arg(nome), {QStringLiteral("De"), quem}, {QStringLiteral("Para"), destino});
    }
    void andou(qulonglong n)
    {
        setProcessedAmount(Bytes, n);
        if (m_relogio.elapsed() < 1000) return;
        const double v = double(n - qMin(n, m_antes)) * 1000 / double(m_relogio.restart()); m_antes = n; m_veloz = m_veloz > 0 ? m_veloz * .6 + v * .4 : v; emitSpeed(ulong(m_veloz));
    }
    void fim(const QString &erro = {}) { if (!erro.isEmpty()) { setError(UserDefinedError); setErrorText(erro); } emitResult(); }
Q_SIGNALS:
    void parar();
protected:
    bool doKill() override { Q_EMIT parar(); return true; }
private:
    QElapsedTimer m_relogio; qulonglong m_antes = 0; double m_veloz = 0;
};

class RecebeBt : public QObject, protected QDBusContext
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.bluez.obex.Agent1")
public:
    RecebeBt(CartaoBt *c, QObject *pai) : QObject(pai), m_cartao(c)
    {
        auto bus = QDBusConnection::sessionBus();
        if (!bus.registerObject(eu(), this, QDBusConnection::ExportScriptableSlots)) return;
        auto *v = new QDBusServiceWatcher(OB(), bus, QDBusServiceWatcher::WatchForOwnerChange, this);
        connect(v, &QDBusServiceWatcher::serviceOwnerChanged, this, [this](const QString &, const QString &, const QString &novo) {
            m_dono = novo; const auto l = m_chegando; for (ChegadaBt *t : l) falhou(t, QStringLiteral("O Bluetooth foi desligado no meio")); if (!novo.isEmpty()) registrar(); });
        bus.connect(AV(), QStringLiteral("/org/freedesktop/Notifications"), AV(), QStringLiteral("ActionInvoked"), this, SLOT(clicou(uint,QString)));
        // (sem chamar o obexd: ele só sobe em computador que tem Bluetooth)
        auto m = QDBusMessage::createMethodCall(QStringLiteral("org.freedesktop.DBus"), QStringLiteral("/org/freedesktop/DBus"), QStringLiteral("org.freedesktop.DBus"), QStringLiteral("GetNameOwner")); m << OB();
        Bt::chamar(this, m, [this](const QDBusMessage &r) { if (r.type() == QDBusMessage::ReplyMessage) { m_dono = r.arguments().value(0).toString(); registrar(); } }, bus);
        m_espera.setSingleShot(true); connect(&m_espera, &QTimer::timeout, this, &RecebeBt::avisar);
        QDir d(cantinho()); for (const QString &f : d.entryList({QStringLiteral("athena-*.parte")}, QDir::Files)) d.remove(f);        // sobras de um recebimento cortado (o PC desligou no meio)
    }
public Q_SLOTS:
    Q_SCRIPTABLE void Release() {}
    Q_SCRIPTABLE void Cancel()
    {
        if (!doObex()) return;
        const auto l = m_chegando; for (ChegadaBt *t : l) if (!t->aceito) { m_cartao->tirar(m_id); m_chegando.removeOne(t); t->deleteLater(); }       // o outro lado desistiu, ou passou 1 minuto
    }
    Q_SCRIPTABLE QString AuthorizePush(const QDBusObjectPath &transfere)
    {
        if (!doObex()) return {};
        // depois de "Parar", o que ainda vem na mesma conversa é o resto do arquivo cortado (ou os próximos da leva): recusa na hora
        if (!m_parada.isEmpty() && transfere.path().startsWith(m_parada)) { sendErrorReply(QStringLiteral("org.bluez.obex.Error.Rejected"), QStringLiteral("parado")); return {}; }
        setDelayedReply(true); const QDBusMessage m = message();
        auto *t = new ChegadaBt(this); t->transfere = transfere.path(); m_chegando << t;
        connect(t, &ChegadaBt::parar, this, [this, t] { m_parada = t->transfere.section(QLatin1Char('/'), 0, -2) + QLatin1Char('/'); bus().send(QDBusMessage::createMethodCall(OB(), t->transfere, TR(), QStringLiteral("Cancel"))); largar(t); });
        Bt::ler(this, OB(), t->transfere, TR(), bus(), [this, t, m](const QVariantMap &p) {
            if (!m_chegando.contains(t)) return;
            if (p.value(QStringLiteral("Name")).toString().isEmpty()) { recusar(t, m); return; }         // sem nome não é um arquivo novo: é sobra de um envio cortado
            t->nome = limpo(p.value(QStringLiteral("Name")).toString()); t->tamanho = p.value(QStringLiteral("Size")).toULongLong(); t->sessao = qdbus_cast<QDBusObjectPath>(p.value(QStringLiteral("Session"))).path();
            Bt::ler(this, OB(), t->sessao, OB() + QStringLiteral(".Session1"), bus(), [this, t, m](const QVariantMap &s) {
                t->endereco = s.value(QStringLiteral("Destination")).toString().toUpper(); const QString minha = s.value(QStringLiteral("Source")).toString();
                Bt::objetos(this, [this, t, m, minha](const ObjetosBt &o) {
                    if (!m_chegando.contains(t)) return;
                    QString placa; QVariantMap a; for (auto i = o.cbegin(); i != o.cend(); ++i) if (i.value().value(Bt::PLACA()).value(QStringLiteral("Address")).toString().compare(minha, Qt::CaseInsensitive) == 0) placa = i.key().path();
                    for (auto i = o.cbegin(); i != o.cend(); ++i) if (i.value().value(Bt::AP()).value(QStringLiteral("Address")).toString().compare(t->endereco, Qt::CaseInsensitive) == 0 && (a.isEmpty() || i.key().path().startsWith(placa + QLatin1Char('/')))) a = i.value().value(Bt::AP());
                    decidir(t, m, a);
                });
            });
        });
        return {};
    }
private Q_SLOTS:
    void transferencia(const QDBusMessage &m)
    {
        ChegadaBt *t = nullptr; for (ChegadaBt *x : std::as_const(m_chegando)) if (x->transfere == m.path() && x->aceito) t = x;
        if (!t || m.arguments().value(0).toString() != TR()) return;
        const QVariantMap p = qdbus_cast<QVariantMap>(m.arguments().value(1)); const QString e = p.value(QStringLiteral("Status")).toString();
        if (p.contains(QStringLiteral("Transferred"))) t->andou(p.value(QStringLiteral("Transferred")).toULongLong());
        if (t->guardando) return;
        if (e == QLatin1String("complete")) guardar(t); else if (e == QLatin1String("error")) falhou(t, QStringLiteral("A conexão com o aparelho caiu no meio"));
    }
    void clicou(uint id, const QString &o)
    {
        if (!m_avisos.contains(id)) return;
        const QStringList l = m_avisos.value(id); if (o != QLatin1String("mostrar") && o != QLatin1String("default")) return;
        if (o == QLatin1String("default") && l.size() == 1 && QFileInfo(l.first()).isFile()) { QProcess::startDetached(QStringLiteral("xdg-open"), l); return; }
        QStringList u; for (const QString &f : l) if (QFileInfo::exists(f)) u << QUrl::fromLocalFile(f).toString(QUrl::FullyEncoded); if (u.isEmpty()) return;
        auto m = QDBusMessage::createMethodCall(QStringLiteral("org.freedesktop.FileManager1"), QStringLiteral("/org/freedesktop/FileManager1"), QStringLiteral("org.freedesktop.FileManager1"), QStringLiteral("ShowItems")); m << u << QString(); bus().asyncCall(m);
    }
private:
    static QDBusConnection bus() { return QDBusConnection::sessionBus(); }
    static QString OB() { return QStringLiteral("org.bluez.obex"); }
    static QString TR() { return QStringLiteral("org.bluez.obex.Transfer1"); }
    static QString AV() { return QStringLiteral("org.freedesktop.Notifications"); }
    static QString eu() { return QStringLiteral("/org/athena/recebe"); }
    static QString cantinho() { return QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation) + QStringLiteral("/obexd"); }
    // o nome vem do outro aparelho: sem pastas, sem ponto na frente e sem letras invisíveis (as que viram o texto ao contrário escondem a extensão)
    static QString limpo(QString n)
    {
        static const QRegularExpression ruim(QStringLiteral("[\\x{00}-\\x{1f}\\x{7f}-\\x{9f}\\x{200b}-\\x{200f}\\x{202a}-\\x{202e}\\x{2066}-\\x{2069}\\x{feff}]"), QRegularExpression::UseUnicodePropertiesOption);
        n.remove(ruim); n = n.section(QLatin1Char('/'), -1).section(QLatin1Char('\\'), -1).trimmed(); while (n.startsWith(QLatin1Char('.'))) n.remove(0, 1);
        while (n.toUtf8().size() > 200) { const int p = int(n.lastIndexOf(QLatin1Char('.'))); n.remove(p > 20 && n.size() - p < 12 ? p - 1 : n.size() - 1, 1); }
        return n.isEmpty() ? QStringLiteral("Arquivo recebido") : n;
    }
    struct Tipo { QString um, titulo; };       // "uma foto", "Foto recebida"
    static Tipo tipo(const QString &nome)
    {
        const QString m = QMimeDatabase().mimeTypeForFile(nome, QMimeDatabase::MatchExtension).name();
        if (m.startsWith(QLatin1String("image/"))) return {QStringLiteral("uma foto"), QStringLiteral("Foto recebida")};
        if (m.startsWith(QLatin1String("video/"))) return {QStringLiteral("um vídeo"), QStringLiteral("Vídeo recebido")};
        if (m.startsWith(QLatin1String("audio/"))) return {QStringLiteral("um áudio"), QStringLiteral("Áudio recebido")};
        if (m == QLatin1String("text/vcard")) return {QStringLiteral("um contato"), QStringLiteral("Contato recebido")};
        return {QStringLiteral("um arquivo"), QStringLiteral("Arquivo recebido")};
    }
    static QString medida(qulonglong b) { const char *u[] = {"B", "KB", "MB", "GB", "TB"}; double n = double(b); int i = 0; while (n >= 1000 && i < 4) { n /= 1000; ++i; } return QLocale(QLocale::Portuguese, QLocale::Brazil).toString(n, 'f', i > 1 && n < 100 ? 1 : 0).replace(QLatin1String(",0"), QString()) + QLatin1Char(' ') + QLatin1String(u[i]); }
    static KSharedConfig::Ptr ajustes() { auto c = KSharedConfig::openConfig(QStringLiteral("bluedevilreceiverrc"), KConfig::NoGlobals); c->reparseConfiguration(); return c; }
    static QString pasta()
    {
        const QUrl u = ajustes()->group(QStringLiteral("General")).readEntry("saveUrl", QUrl()); QString p = u.isLocalFile() ? QDir::cleanPath(u.toLocalFile()) : QString();
        if (p.isEmpty() || !QFileInfo(p).isDir() || !QFileInfo(p).isWritable()) p = QStandardPaths::writableLocation(QStandardPaths::DownloadLocation);       // (a pasta escolhida pode estar num pendrive que saiu)
        QDir().mkpath(p); return p;
    }
    static QString nomeDaPasta(const QString &p) { return QDir(p) == QDir::home() ? QStringLiteral("sua pasta pessoal") : QFileInfo(p).fileName(); }
    static KConfigGroup sempre() { auto c = KSharedConfig::openConfig(QStringLiteral("athenarc")); c->reparseConfiguration(); return c->group(QStringLiteral("Bluetooth")); }
    bool doObex() { if (!calledFromDBus()) return false; if (message().service() == m_dono) return true; sendErrorReply(QDBusError::AccessDenied, QStringLiteral("só o obexd")); return false; }
    void registrar()
    {
        auto m = QDBusMessage::createMethodCall(OB(), QStringLiteral("/org/bluez/obex"), QStringLiteral("org.bluez.obex.AgentManager1"), QStringLiteral("RegisterAgent")); m << QVariant::fromValue(QDBusObjectPath(eu()));
        Bt::chamar(this, m, [](const QDBusMessage &r) { qInfo().noquote() << "athena-barra: bluetooth: receber" << (r.type() == QDBusMessage::ErrorMessage ? r.errorMessage() : QStringLiteral("pronto")); }, bus());
        bus().connect(OB(), QString(), Bt::PR(), QStringLiteral("PropertiesChanged"), this, SLOT(transferencia(QDBusMessage)));
    }
    void decidir(ChegadaBt *t, const QDBusMessage &m, const QVariantMap &a)
    {
        const bool meu = a.value(QStringLiteral("Paired")).toBool(); const QString p = pasta(); t->quem = Bt::nome(a); if (t->quem.isEmpty()) t->quem = QStringLiteral("Outro aparelho");
        const qulonglong livre = qulonglong(qMax<qint64>(0, qMin(QStorageInfo(p).bytesAvailable(), QStorageInfo(QDir::homePath()).bytesAvailable()))), sobra = 100ull * 1000 * 1000; const bool cabe = t->tamanho + sobra <= livre;
        const bool sozinho = cabe && ((m_ultimo.contains(t->endereco) && !m_ultimo[t->endereco].hasExpired())                                   // o próximo da mesma leva
            || (meu && ajustes()->group(QStringLiteral("General")).readEntry("autoAccept", 0) > 0) || (meu && sempre().readEntry("ReceberSempre", QStringList()).contains(t->endereco)));
        qInfo().noquote() << "athena-barra: bluetooth: arquivo" << medida(t->tamanho) << (sozinho ? "aceito sozinho" : cabe ? "pergunta" : "não cabe");
        if (sozinho && m_leva.quem == t->endereco) { m_espera.stop(); soltar(); } else avisar();
        if (sozinho) return aceitar(t, m, p);
        m_id = m_cartao->mostrar(QStringLiteral("receber"), {{QStringLiteral("nome"), Bt::nome(a)}, {QStringLiteral("tipo"), Bt::tipo(a)}, {QStringLiteral("oque"), tipo(t->nome).um}, {QStringLiteral("arquivo"), t->nome}, {QStringLiteral("tamanho"), t->tamanho ? medida(t->tamanho) : QString()},
            {QStringLiteral("pasta"), nomeDaPasta(p)}, {QStringLiteral("conhecido"), meu}, {QStringLiteral("cabe"), cabe}, {QStringLiteral("livre"), medida(livre)}}, [this, t, m, p](const QJsonObject &r) {
            if (!m_chegando.contains(t)) return;
            if (!r.value(QStringLiteral("ok")).toBool()) return recusar(t, m);
            if (r.value(QStringLiteral("sempre")).toBool()) { KConfigGroup g = sempre(); QStringList l = g.readEntry("ReceberSempre", QStringList()); if (!l.contains(t->endereco)) { l << t->endereco; g.writeEntry("ReceberSempre", l); g.sync(); } }
            aceitar(t, m, p);
        });
    }
    void recusar(ChegadaBt *t, const QDBusMessage &m) { bus().send(m.createErrorReply(QStringLiteral("org.bluez.obex.Error.Rejected"), QStringLiteral("recusado"))); m_chegando.removeOne(t); t->deleteLater(); }
    void aceitar(ChegadaBt *t, const QDBusMessage &m, const QString &p)
    {
        QDir().mkpath(cantinho()); do t->parte = cantinho() + QStringLiteral("/athena-%1.parte").arg(++m_n); while (QFileInfo::exists(t->parte));
        t->destino = p; t->aceito = true; if (auto *r = KIO::getJobTracker()) r->registerJob(t); t->anuncia();
        bus().send(m.createReply(t->parte));
    }
    void guardar(ChegadaBt *t)
    {
        t->guardando = true; QFile::setPermissions(t->parte, QFile::ReadOwner | QFile::WriteOwner | QFile::ReadGroup | QFile::ReadOther);
        if (!QFileInfo(t->destino).isDir()) t->destino = pasta();
        const QUrl dir = QUrl::fromLocalFile(t->destino); QString n = t->nome; if (QFileInfo::exists(t->destino + QLatin1Char('/') + n)) n = KFileUtils::suggestName(dir, n);
        const QString f = t->destino + QLatin1Char('/') + n; auto *j = KIO::moveAs(QUrl::fromLocalFile(t->parte), QUrl::fromLocalFile(f), KIO::HideProgressInfo); j->setUiDelegate(nullptr);
        connect(j, &KJob::result, this, [this, t, f](KJob *j) {
            if (j->error()) return falhou(t, QStringLiteral("Não deu para guardar em %1").arg(nomeDaPasta(t->destino)));
            m_ultimo[t->endereco] = QDeadlineTimer(4000); m_chegando.removeOne(t); const Tipo k = tipo(t->nome);
            if (m_leva.arquivos.isEmpty()) m_leva = {t->endereco, k.titulo, t->destino, {}, nullptr}; else if (m_leva.titulo != k.titulo) m_leva.titulo = QStringLiteral("Arquivo recebido");
            m_leva.arquivos << f; m_leva.ultimo = t; m_espera.start(1200);        // o cartão fica cheio até o aviso tomar o lugar dele, ou até começar o próximo
        });
    }
    void falhou(ChegadaBt *t, const QString &erro)
    {
        if (!m_chegando.removeOne(t)) return;
        avisar();       // os que chegaram antes deste
        if (!t->parte.isEmpty()) QFile::remove(t->parte);
        if (t->parte.isEmpty()) m_cartao->tirar(m_id); else { t->fim(erro); m_ultimo.remove(t->endereco); }
        t->deleteLater();
    }
    void largar(ChegadaBt *t) { m_chegando.removeOne(t); avisar(); m_ultimo.remove(t->endereco); QTimer::singleShot(800, this, [p = t->parte] { QFile::remove(p); }); t->deleteLater(); }       // "Parar"
    void soltar() { if (ChegadaBt *t = m_leva.ultimo) { m_leva.ultimo = nullptr; t->fim(); t->deleteLater(); } }
    // vários seguidos do mesmo aparelho são um aviso só: "4 fotos recebidas"
    void avisar()
    {
        m_espera.stop(); soltar(); const Leva l = m_leva; m_leva = {}; const int n = int(l.arquivos.size()); if (!n) return;
        QString titulo = l.titulo, texto = QStringLiteral("%1 está em %2").arg(QFileInfo(l.arquivos.first()).fileName(), nomeDaPasta(l.pasta));
        if (n > 1) { QStringList p = titulo.toLower().split(QLatin1Char(' ')); titulo = QString::number(n); for (const QString &x : p) titulo += QLatin1Char(' ') + x + QLatin1Char('s'); texto = QStringLiteral("Estão em %1").arg(nomeDaPasta(l.pasta)); }
        auto m = QDBusMessage::createMethodCall(AV(), QStringLiteral("/org/freedesktop/Notifications"), AV(), QStringLiteral("Notify"));
        m << QStringLiteral("Bluetooth") << uint(0) << QStringLiteral("athena-bluetooth") << titulo << texto.toHtmlEscaped() << QStringList{QStringLiteral("default"), QStringLiteral("Abrir"), QStringLiteral("mostrar"), QStringLiteral("Mostrar")} << QVariantMap{{QStringLiteral("desktop-entry"), QStringLiteral("athena-bluetooth")}, {QStringLiteral("x-kde-urls"), [&l] { QStringList u; for (const QString &a : l.arquivos) u << QUrl::fromLocalFile(a).toString(QUrl::FullyEncoded); return u; }()}} << 9000;
        Bt::chamar(this, m, [this, l](const QDBusMessage &r) { if (const uint id = r.arguments().value(0).toUInt()) m_avisos.insert(id, l.arquivos); }, bus());
    }
    struct Leva { QString quem, titulo, pasta; QStringList arquivos; ChegadaBt *ultimo = nullptr; };
    CartaoBt *m_cartao; QString m_dono, m_parada; QList<ChegadaBt *> m_chegando; QHash<QString, QDeadlineTimer> m_ultimo; QHash<uint, QStringList> m_avisos; Leva m_leva; QTimer m_espera; int m_id = 0, m_n = 0;
};
