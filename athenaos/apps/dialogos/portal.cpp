// Portal da Athena: atende os pedidos "abrir arquivo", "salvar" e "abrir com" que qualquer app faz pelo padrão do Linux
// (Firefox, Discord, os da Loja e, com PLASMA_INTEGRATION_USE_PORTAL=1, os do próprio sistema). Cada pedido abre um
// athena-dialogo; este programa só repassa, espera a resposta e sai sozinho depois de meio minuto sem pedidos.
#include "etiquetas.h"
#include <QCoreApplication>
#include <QDBusAbstractAdaptor>
#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusContext>
#include <QDBusMessage>
#include <QDBusMetaType>
#include <QDBusObjectPath>
#include <QDateTime>
#include <QDir>
#include <QFileInfo>
#include <QHash>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QProcess>
#include <QTimer>
#include <QUrl>
#include <functional>
#include <memory>

// filtros do portal: a(sa(us)) = [(nome, [(0 = "*.jpg" | 1 = "image/jpeg", padrão)])]
struct Regra { uint tipo = 0; QString padrao; };
struct Filtro { QString nome; QList<Regra> regras; };
// escolhas extras do app: a(ssa(ss)s) = [(id, rótulo, [(id, rótulo)], inicial)]
struct Opcao { QString id, rotulo; };
struct Escolha { QString id, rotulo; QList<Opcao> opcoes; QString inicial; };
Q_DECLARE_METATYPE(Regra) Q_DECLARE_METATYPE(Filtro) Q_DECLARE_METATYPE(Opcao) Q_DECLARE_METATYPE(Escolha)
Q_DECLARE_METATYPE(QList<Opcao>) Q_DECLARE_METATYPE(QList<Filtro>) Q_DECLARE_METATYPE(QList<Escolha>) Q_DECLARE_METATYPE(QList<Regra>)
QDBusArgument &operator<<(QDBusArgument &a, const Regra &r) { a.beginStructure(); a << r.tipo << r.padrao; a.endStructure(); return a; }
const QDBusArgument &operator>>(const QDBusArgument &a, Regra &r) { a.beginStructure(); a >> r.tipo >> r.padrao; a.endStructure(); return a; }
QDBusArgument &operator<<(QDBusArgument &a, const Filtro &f) { a.beginStructure(); a << f.nome << f.regras; a.endStructure(); return a; }
const QDBusArgument &operator>>(const QDBusArgument &a, Filtro &f) { a.beginStructure(); a >> f.nome >> f.regras; a.endStructure(); return a; }
QDBusArgument &operator<<(QDBusArgument &a, const Opcao &o) { a.beginStructure(); a << o.id << o.rotulo; a.endStructure(); return a; }
const QDBusArgument &operator>>(const QDBusArgument &a, Opcao &o) { a.beginStructure(); a >> o.id >> o.rotulo; a.endStructure(); return a; }
QDBusArgument &operator<<(QDBusArgument &a, const Escolha &e) { a.beginStructure(); a << e.id << e.rotulo << e.opcoes << e.inicial; a.endStructure(); return a; }
const QDBusArgument &operator>>(const QDBusArgument &a, Escolha &e) { a.beginStructure(); a >> e.id >> e.rotulo >> e.opcoes >> e.inicial; a.endStructure(); return a; }

template<typename T> T tirar(const QVariant &v) { return v.canConvert<QDBusArgument>() ? qdbus_cast<T>(v.value<QDBusArgument>()) : v.value<T>(); }
static QString caminho(const QVariant &v) { QByteArray b = v.toByteArray(); if (b.isEmpty() && v.canConvert<QDBusArgument>()) b = qdbus_cast<QByteArray>(v.value<QDBusArgument>()); while (b.endsWith('\0')) b.chop(1); return QString::fromUtf8(b); }
static QStringList caminhos(const QVariant &v) { QStringList r; for (QByteArray b : tirar<QList<QByteArray>>(v)) { while (b.endsWith('\0')) b.chop(1); r << QString::fromUtf8(b); } return r; }

class Pedido;
static QTimer *descanso; static int emAndamento = 0;

// cada pedido é um objeto no endereço que o app deu: se o app desistir, ele chama Close e a janela some
class Pedido : public QObject
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.freedesktop.impl.portal.Request")
public:
    using Fim = std::function<void(uint, const QVariantMap &, const QJsonObject &)>;
    Pedido(const QString &onde, const QString &modo, const QJsonObject &dados, const QDBusMessage &msg, Fim fim) : m_onde(onde), m_msg(msg), m_fim(std::move(fim))
    {
        ++emAndamento; descanso->stop();
        QDBusConnection::sessionBus().registerObject(onde, this, QDBusConnection::ExportScriptableSlots);
        m_proc.setProcessChannelMode(QProcess::ForwardedErrorChannel);
        connect(&m_proc, &QProcess::finished, this, [this] { const QJsonObject r = QJsonDocument::fromJson(m_proc.readAllStandardOutput()).object(); responder(r); });
        connect(&m_proc, &QProcess::errorOccurred, this, [this](QProcess::ProcessError e) { if (e == QProcess::FailedToStart) responder({}); });
        m_proc.start(QStringLiteral("/usr/libexec/athena/athena-dialogo"), {modo});
        m_proc.write(QJsonDocument(dados).toJson(QJsonDocument::Compact)); m_proc.closeWriteChannel();
    }
    ~Pedido() override { if (--emAndamento == 0) descanso->start(); }
public Q_SLOTS:
    Q_SCRIPTABLE void Close() { m_proc.disconnect(this); m_proc.terminate(); responder({}); }
private:
    void responder(const QJsonObject &r)
    {
        if (m_feito) return;
        m_feito = true;
        QDBusConnection::sessionBus().unregisterObject(m_onde);
        m_fim(r.value(QStringLiteral("ok")).toBool() ? 0 : 1, {}, r);
        deleteLater();
    }
    QString m_onde; QDBusMessage m_msg; Fim m_fim; QProcess m_proc; bool m_feito = false;
};

// etiqueta escolhida no Salvar: o app grava o arquivo depois da resposta. Espera ele aparecer e ficar quieto (2 minutos no máximo)
static void etiquetar(const QString &arquivo, const QStringList &etiquetas)
{
    if (etiquetas.isEmpty()) return;
    ++emAndamento; descanso->stop();
    auto *t = new QTimer(qApp);
    const auto inicio = QDateTime::currentDateTime();
    auto antes = std::make_shared<QDateTime>(QFileInfo(arquivo).lastModified());
    auto quieto = std::make_shared<int>(0);
    const bool ja = QFileInfo::exists(arquivo); const QDateTime velho = *antes;
    QObject::connect(t, &QTimer::timeout, qApp, [=] {
        const QFileInfo f(arquivo);
        if (f.exists() && (!ja || f.lastModified() != velho)) {
            if (f.lastModified() == *antes) ++*quieto; else *quieto = 0;
            *antes = f.lastModified();
            if (*quieto == 2 || *quieto == 12) Etiquetas::definir(arquivo, etiquetas);     // de novo 5 s depois: alguns apps trocam o arquivo inteiro
        }
        if (*quieto > 12 || inicio.secsTo(QDateTime::currentDateTime()) > 120) { t->deleteLater(); if (--emAndamento == 0) descanso->start(); }
    });
    t->start(500);
}

// alguns apps mandam o nome do filtro em inglês
static QString emPortugues(const QString &n)
{
    static const QHash<QString, QString> t{{QStringLiteral("all files"), QStringLiteral("Todos os arquivos")}, {QStringLiteral("all supported files"), QStringLiteral("Todos os que abrem aqui")}, {QStringLiteral("images"), QStringLiteral("Imagens")}, {QStringLiteral("image files"), QStringLiteral("Imagens")}, {QStringLiteral("videos"), QStringLiteral("Vídeos")}, {QStringLiteral("video files"), QStringLiteral("Vídeos")},
                                           {QStringLiteral("audio files"), QStringLiteral("Músicas")}, {QStringLiteral("text files"), QStringLiteral("Textos")}, {QStringLiteral("documents"), QStringLiteral("Documentos")}, {QStringLiteral("custom files"), QStringLiteral("Os que servem aqui")}, {QStringLiteral("pdf files"), QStringLiteral("PDF")}};
    return t.value(n.toLower().trimmed(), n);
}

static QJsonObject comum(const QString &app, const QString &pai, const QVariantMap &o)
{
    QJsonObject j{{QStringLiteral("app"), app}, {QStringLiteral("pai"), pai}};
    if (o.contains(QStringLiteral("accept_label"))) j[QStringLiteral("aceitar")] = o.value(QStringLiteral("accept_label")).toString();
    QJsonArray fs; const auto filtros = tirar<QList<Filtro>>(o.value(QStringLiteral("filters"))); int atual = 0;
    const Filtro cf = o.contains(QStringLiteral("current_filter")) ? tirar<Filtro>(o.value(QStringLiteral("current_filter"))) : Filtro();
    QList<Filtro> todos = filtros; if (todos.isEmpty() && !cf.regras.isEmpty()) todos << cf;
    for (int i = 0; i < todos.size(); ++i) {
        QJsonArray p; for (const Regra &r : todos[i].regras) p << r.padrao;
        fs << QJsonObject{{QStringLiteral("nome"), emPortugues(todos[i].nome)}, {QStringLiteral("padroes"), p}};
        if (!cf.nome.isEmpty() && todos[i].nome == cf.nome) atual = i;
    }
    j[QStringLiteral("filtros")] = fs; j[QStringLiteral("filtroAtual")] = atual;
    QJsonArray es;
    for (const Escolha &e : tirar<QList<Escolha>>(o.value(QStringLiteral("choices")))) {
        QJsonArray op; for (const Opcao &x : e.opcoes) op << QJsonObject{{QStringLiteral("id"), x.id}, {QStringLiteral("rotulo"), x.rotulo}};
        es << QJsonObject{{QStringLiteral("id"), e.id}, {QStringLiteral("rotulo"), e.rotulo}, {QStringLiteral("opcoes"), op}, {QStringLiteral("inicial"), e.inicial}};
    }
    j[QStringLiteral("escolhas")] = es;
    if (o.contains(QStringLiteral("current_folder"))) j[QStringLiteral("pasta")] = caminho(o.value(QStringLiteral("current_folder")));
    return j;
}

class EscolherArquivo : public QDBusAbstractAdaptor
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.freedesktop.impl.portal.FileChooser")
public:
    explicit EscolherArquivo(QObject *p) : QDBusAbstractAdaptor(p) {}
public Q_SLOTS:
    uint OpenFile(const QDBusObjectPath &handle, const QString &app_id, const QString &parent_window, const QString &title, const QVariantMap &options, const QDBusMessage &msg, QVariantMap &results)
    {
        Q_UNUSED(results)
        QJsonObject j = comum(app_id, parent_window, options);
        j[QStringLiteral("titulo")] = title;
        j[QStringLiteral("varios")] = options.value(QStringLiteral("multiple")).toBool();
        j[QStringLiteral("soPasta")] = options.value(QStringLiteral("directory")).toBool();
        return pedir(handle, QStringLiteral("abrir"), j, options, msg);
    }
    uint SaveFile(const QDBusObjectPath &handle, const QString &app_id, const QString &parent_window, const QString &title, const QVariantMap &options, const QDBusMessage &msg, QVariantMap &results)
    {
        Q_UNUSED(results)
        QJsonObject j = comum(app_id, parent_window, options);
        j[QStringLiteral("titulo")] = title;
        j[QStringLiteral("nome")] = options.value(QStringLiteral("current_name")).toString();
        if (options.contains(QStringLiteral("current_file"))) { const QFileInfo f(caminho(options.value(QStringLiteral("current_file")))); if (!f.fileName().isEmpty()) { j[QStringLiteral("nome")] = f.fileName(); j[QStringLiteral("pasta")] = f.absolutePath(); } }
        return pedir(handle, QStringLiteral("salvar"), j, options, msg);
    }
    uint SaveFiles(const QDBusObjectPath &handle, const QString &app_id, const QString &parent_window, const QString &title, const QVariantMap &options, const QDBusMessage &msg, QVariantMap &results)
    {
        Q_UNUSED(results)
        QJsonObject j = comum(app_id, parent_window, options);
        j[QStringLiteral("titulo")] = title; j[QStringLiteral("soPasta")] = true;
        const QStringList arquivos = caminhos(options.value(QStringLiteral("files")));
        j[QStringLiteral("salvarVarios")] = int(arquivos.size());
        if (!j.contains(QStringLiteral("aceitar"))) j[QStringLiteral("aceitar")] = QStringLiteral("Salvar aqui");
        return pedir(handle, QStringLiteral("abrir"), j, options, msg, arquivos);
    }
private:
    uint pedir(const QDBusObjectPath &h, const QString &modo, const QJsonObject &j, const QVariantMap &o, const QDBusMessage &msg, const QStringList &varios = {})
    {
        msg.setDelayedReply(true);
        new Pedido(h.path(), modo, j, msg, [o, msg, varios, modo](uint r, const QVariantMap &, const QJsonObject &resp) {
            QVariantMap res;
            if (r == 0) {
                QStringList u;
                const QJsonArray cs = resp.value(QStringLiteral("arquivos")).toArray();
                if (!varios.isEmpty() && !cs.isEmpty()) {
                    const QString pasta = cs.first().toString();
                    for (const QString &a : varios) {       // nome repetido na pasta: "foto 2.jpg"
                        QString n = pasta + QLatin1Char('/') + QFileInfo(a).fileName();
                        for (int i = 2; QFileInfo::exists(n) || u.contains(QUrl::fromLocalFile(n).toString(QUrl::FullyEncoded)); ++i) { const QFileInfo f(a); n = QStringLiteral("%1/%2 %3%4").arg(pasta, f.completeBaseName()).arg(i).arg(f.suffix().isEmpty() ? QString() : QLatin1Char('.') + f.suffix()); }
                        u << QUrl::fromLocalFile(n).toString(QUrl::FullyEncoded);
                    }
                } else for (const QJsonValue &c : cs) u << QUrl::fromLocalFile(c.toString()).toString(QUrl::FullyEncoded);
                res[QStringLiteral("uris")] = u;
                res[QStringLiteral("writable")] = true;
                QList<Opcao> es; const QJsonObject e = resp.value(QStringLiteral("escolhas")).toObject();
                for (auto it = e.begin(); it != e.end(); ++it) es << Opcao{it.key(), it.value().toString()};
                if (!es.isEmpty()) res[QStringLiteral("choices")] = QVariant::fromValue(es);
                const auto fs = tirar<QList<Filtro>>(o.value(QStringLiteral("filters"))); const int f = resp.value(QStringLiteral("filtro")).toInt(-1);
                if (f >= 0 && f < fs.size()) res[QStringLiteral("current_filter")] = QVariant::fromValue(fs[f]);
                if (modo == QLatin1String("salvar") && !cs.isEmpty()) { QStringList et; for (const QJsonValue &v : resp.value(QStringLiteral("etiquetas")).toArray()) et << v.toString(); etiquetar(cs.first().toString(), et); }
            }
            QDBusConnection::sessionBus().send(msg.createReply({QVariant::fromValue(r), QVariant::fromValue(res)}));
        });
        return 0;
    }
};

class EscolherApp : public QDBusAbstractAdaptor
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.freedesktop.impl.portal.AppChooser")
    Q_PROPERTY(uint version READ version CONSTANT)
public:
    explicit EscolherApp(QObject *p) : QDBusAbstractAdaptor(p) {}
    uint version() const { return 2; }
public Q_SLOTS:
    uint ChooseApplication(const QDBusObjectPath &handle, const QString &app_id, const QString &parent_window, const QStringList &choices, const QVariantMap &options, const QDBusMessage &msg, QVariantMap &results)
    {
        Q_UNUSED(results)
        msg.setDelayedReply(true);
        QJsonObject j{{QStringLiteral("app"), app_id}, {QStringLiteral("pai"), parent_window}, {QStringLiteral("apps"), QJsonArray::fromStringList(choices)},
                      {QStringLiteral("ultimo"), options.value(QStringLiteral("last_choice")).toString()}, {QStringLiteral("mime"), options.value(QStringLiteral("content_type")).toString()},
                      {QStringLiteral("arquivo"), options.value(QStringLiteral("filename")).toString()}, {QStringLiteral("uri"), options.value(QStringLiteral("uri")).toString()}};
        new Pedido(handle.path(), QStringLiteral("abrircom"), j, msg, [msg, options](uint r, const QVariantMap &, const QJsonObject &resp) {
            QVariantMap res;
            if (r == 0) { res[QStringLiteral("choice")] = resp.value(QStringLiteral("app")).toString(); if (options.contains(QStringLiteral("activation_token"))) res[QStringLiteral("activation_token")] = options.value(QStringLiteral("activation_token")).toString(); }
            QDBusConnection::sessionBus().send(msg.createReply({QVariant::fromValue(r), QVariant::fromValue(res)}));
        });
        return 0;
    }
    void UpdateChoices(const QDBusObjectPath &, const QStringList &) {}     // a janela já mostra todos os apps do tipo
};

int main(int argc, char **argv)
{
    QCoreApplication app(argc, argv);
    QTimer t; t.setSingleShot(true); t.setInterval(30000); descanso = &t;
    QObject::connect(&t, &QTimer::timeout, &app, &QCoreApplication::quit);
    qDBusRegisterMetaType<Regra>(); qDBusRegisterMetaType<QList<Regra>>(); qDBusRegisterMetaType<Filtro>(); qDBusRegisterMetaType<QList<Filtro>>();
    qDBusRegisterMetaType<Opcao>(); qDBusRegisterMetaType<QList<Opcao>>(); qDBusRegisterMetaType<Escolha>(); qDBusRegisterMetaType<QList<Escolha>>(); qDBusRegisterMetaType<QList<QByteArray>>();
    QObject raiz; new EscolherArquivo(&raiz); new EscolherApp(&raiz);
    auto s = QDBusConnection::sessionBus();
    if (!s.registerObject(QStringLiteral("/org/freedesktop/portal/desktop"), &raiz, QDBusConnection::ExportAdaptors) || !s.registerService(QStringLiteral("org.freedesktop.impl.portal.desktop.athena"))) return 1;
    t.start();
    return app.exec();
}
#include "portal.moc"
