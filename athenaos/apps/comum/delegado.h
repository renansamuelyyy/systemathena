#pragma once
#include "tamanho.h"
// As perguntas que o KIO faz (já existe, apagar de vez, deu erro, abrir com qual app) nas janelas da Athena
// (athena-dialogo) no lugar das do KDE. Uma chamada, Delegado::instalar(), vale para o programa inteiro.
#include <KConfigGroup>
#include <KFileUtils>
#include <KIO/AskUserActionInterface>
#include <KIO/CopyJob>
#include <KIO/Global>
#include <KIO/JobUiDelegate>
#include <KIO/JobUiDelegateFactory>
#include <KIO/ListJob>
#include <KIO/OpenWithHandlerInterface>
#include <KJob>
#include <KService>
#include <KSharedConfig>
#include <KWaylandExtras>
#include <QFile>
#include <QFileInfo>
#include <QGuiApplication>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLocale>
#include <QMimeDatabase>
#include <QPointer>
#include <QProcess>
#include <QRegularExpression>
#include <QStorageInfo>
#include <QTimer>
#include <QUrl>
#include <QWindow>
#include <QElapsedTimer>
#include <QKeyEvent>
#include <functional>
#include <signal.h>

namespace Delegado
{
// Uma pergunta aberta segura as janelas do programa:
//   "Apagar de vez?" (largável): uma por vez, e um clique em qualquer janela desiste dela, como o Cancelar;
//   "Já existe" e os avisos do meio de uma cópia: o clique faz o aviso tremer e vir para a frente (desistir da cópia inteira num clique torto seria pior).
class Pergunta : public QObject
{
public:
    static Pergunta *eu() { static QPointer<Pergunta> p; if (!p) p = new Pergunta(qApp); return p; }
    void vigiar(QProcess *p, bool largavel) { if (largavel) largar(); m_p = p; m_largavel = largavel; m_desde.start(); if (!m_ligado) { qApp->installEventFilter(this); m_ligado = true; } }
    void largar() { if (m_p && m_p->state() != QProcess::NotRunning) m_p->terminate(); m_p = nullptr; }
    bool eventFilter(QObject *o, QEvent *e) override
    {
        if (!m_p || m_p->state() == QProcess::NotRunning || !o->isWindowType()) return false;
        const bool tecla = e->type() == QEvent::KeyPress || e->type() == QEvent::ShortcutOverride;        // (o Ctrl+V de novo empilhava outra pergunta)
        if (!tecla && e->type() != QEvent::MouseButtonPress && e->type() != QEvent::TouchBegin && e->type() != QEvent::Close) return false;
        if (tecla) {
            const int k = static_cast<QKeyEvent *>(e)->key(); if (QCoreApplication::applicationName() == QLatin1String("plasmashell")) return false;
            if (k == Qt::Key_Control || k == Qt::Key_Shift || k == Qt::Key_Alt || k == Qt::Key_Meta || k == Qt::Key_AltGr) return false;
            e->accept(); if (e->type() == QEvent::ShortcutOverride || static_cast<QKeyEvent *>(e)->isAutoRepeat()) return true;
        }
        const bool fechando = e->type() == QEvent::Close, mesa = QCoreApplication::applicationName() == QLatin1String("plasmashell");
        if (!fechando && !mesa && m_desde.elapsed() < 700) return true;          // o segundo clique de quem pediu: a pergunta ainda está aparecendo
        if (m_largavel) { largar(); return !fechando && !mesa; }
        if (mesa) return false;
        ::kill(pid_t(m_p->processId()), SIGUSR1); if (fechando) e->ignore(); return true;
    }
private:
    explicit Pergunta(QObject *pai) : QObject(pai) {}
    QPointer<QProcess> m_p; QElapsedTimer m_desde; bool m_ligado = false, m_largavel = true;
};
// abre um athena-dialogo e entrega a resposta; presa à janela da frente do próprio programa, se houver uma
inline void perguntar(QObject *dono, const QString &modo, QJsonObject pedido, const std::function<void(const QJsonObject &)> &feito, bool largavel = false)
{
    if (largavel) Pergunta::eu()->largar();
    const auto abrir = [dono = QPointer<QObject>(dono), modo, feito, largavel](const QJsonObject &j) {
        if (!dono) return;
        auto *p = new QProcess(dono);
        p->setProcessChannelMode(QProcess::ForwardedErrorChannel);
        QObject::connect(p, &QProcess::finished, dono, [p, feito] { const QJsonObject r = QJsonDocument::fromJson(p->readAllStandardOutput()).object(); p->deleteLater(); feito(r); });
        QObject::connect(p, &QProcess::errorOccurred, dono, [p, feito](QProcess::ProcessError e) { if (e == QProcess::FailedToStart) { p->deleteLater(); feito({}); } });
        p->start(QStringLiteral("/usr/libexec/athena/athena-dialogo"), {modo});
        p->write(QJsonDocument(j).toJson(QJsonDocument::Compact)); p->closeWriteChannel();
        if (largavel || modo == QLatin1String("existe") || modo == QLatin1String("pergunta")) Pergunta::eu()->vigiar(p, largavel);
    };
    QWindow *w = QGuiApplication::focusWindow();
    while (w && w->transientParent()) w = w->transientParent();
    if (!w || QGuiApplication::platformName() != QLatin1String("wayland") || QCoreApplication::applicationName() == QLatin1String("plasmashell")) { abrir(pedido); return; }
    auto *t = new QTimer(dono); t->setSingleShot(true);
    QObject::connect(KWaylandExtras::self(), &KWaylandExtras::windowExported, t, [t, w, pedido, abrir](QWindow *x, const QString &h) mutable { if (x != w || !t->isActive()) return; t->stop(); t->deleteLater(); pedido[QStringLiteral("pai")] = QStringLiteral("wayland:") + h; abrir(pedido); });
    QObject::connect(t, &QTimer::timeout, t, [t, pedido, abrir] { t->deleteLater(); abrir(pedido); });
    t->start(400);
    KWaylandExtras::exportWindow(w);
}
inline QJsonObject botao(const char *id, const QString &texto, const char *tipo = "claro", bool foco = false) { return {{QStringLiteral("id"), QLatin1String(id)}, {QStringLiteral("texto"), texto}, {QStringLiteral("tipo"), QLatin1String(tipo)}, {QStringLiteral("foco"), foco}}; }
inline QString limpo(QString t) { return t.remove(QLatin1Char('&')); }

class Perguntas : public KIO::AskUserActionInterface
{
public:
    explicit Perguntas(QObject *p = nullptr) : KIO::AskUserActionInterface(p) {}
    void askUserRename(KJob *job, const QString &, const QUrl &src, const QUrl &dest, KIO::RenameDialog_Options op, KIO::filesize_t tam, KIO::filesize_t, const QDateTime &, const QDateTime &, const QDateTime &quando, const QDateTime &) override
    {
        QString extra;
        if (!src.isLocalFile()) { if (tam != KIO::filesize_t(-1)) extra = Tamanho::disco(double(tam)); if (quando.isValid()) extra += (extra.isEmpty() ? QString() : QStringLiteral(", ")) + QLocale().toString(quando.date(), QLocale::ShortFormat); }
        const bool pastas = (op & KIO::RenameDialog_SourceIsDirectory) && (op & KIO::RenameDialog_DestIsDirectory);
        const bool trocar = (op & KIO::RenameDialog_Overwrite) && !(op & KIO::RenameDialog_OverwriteItself);
        const QJsonObject j{{QStringLiteral("origem"), src.isLocalFile() ? src.toLocalFile() : QString()}, {QStringLiteral("destino"), dest.isLocalFile() ? dest.toLocalFile() : dest.path()}, {QStringLiteral("varios"), bool(op & KIO::RenameDialog_MultipleItems)},
                            {QStringLiteral("mesmo"), !trocar}, {QStringLiteral("pasta"), pastas}, {QStringLiteral("origemTexto"), extra}, {QStringLiteral("icone"), pastas ? QStringLiteral("folder") : QMimeDatabase().mimeTypeForFile(src.fileName(), QMimeDatabase::MatchExtension).iconName()}};
        perguntar(this, QStringLiteral("existe"), j, [this, dest, job = QPointer<KJob>(job)](const QJsonObject &r) {
            const QString f = r.value(QStringLiteral("fazer")).toString(); const bool todos = r.value(QStringLiteral("todos")).toBool();
            KIO::RenameDialog_Result res = KIO::Result_Cancel; QUrl novo;
            if (f == QLatin1String("pular")) res = todos ? KIO::Result_AutoSkip : KIO::Result_Skip;
            else if (f == QLatin1String("trocar")) res = todos ? KIO::Result_OverwriteAll : KIO::Result_Overwrite;
            else if (f == QLatin1String("dois")) {
                const QString n = r.value(QStringLiteral("nome")).toString();
                if (todos || n.isEmpty() || !dest.isLocalFile()) res = KIO::Result_AutoRename;
                else { res = KIO::Result_Rename; novo = dest.adjusted(QUrl::RemoveFilename); novo.setPath(novo.path() + n); }
                if (res == KIO::Result_AutoRename) { novo = dest.adjusted(QUrl::RemoveFilename); novo.setPath(novo.path() + KFileUtils::suggestName(dest.adjusted(QUrl::RemoveFilename), dest.fileName())); }
            }
            Q_EMIT askUserRenameResult(res, novo, job);
        });
    }
    void askUserSkip(KJob *job, KIO::SkipDialog_Options op, const QString &erro) override
    {
        QJsonArray b; b << botao("cancelar", QStringLiteral("Cancelar"));
        const bool varios = op & KIO::SkipDialog_MultipleItems;
        if (varios) b << botao("pular", QStringLiteral("Pular"));
        if (!(op & KIO::SkipDialog_Hide_Retry)) b << botao("denovo", QStringLiteral("Tentar de novo"), "azul", true);
        QJsonObject j{{QStringLiteral("titulo"), QStringLiteral("Um item não pôde ser copiado")}, {QStringLiteral("texto"), limpo(erro)}, {QStringLiteral("icone"), QStringLiteral("dialog-warning")}, {QStringLiteral("botoes"), b}};
        if (varios) j[QStringLiteral("marca")] = QStringLiteral("Pular os outros que derem o mesmo erro");
        perguntar(this, QStringLiteral("pergunta"), j, [this, job = QPointer<KJob>(job)](const QJsonObject &r) {
            const QString f = r.value(QStringLiteral("fazer")).toString();
            Q_EMIT askUserSkipResult(f == QLatin1String("denovo") ? KIO::Result_Retry : f == QLatin1String("pular") ? (r.value(QStringLiteral("marca")).toBool() ? KIO::Result_AutoSkip : KIO::Result_Skip) : KIO::Result_Cancel, job);
        });
    }
    void askUserDelete(const QList<QUrl> &urls, DeletionType tipo, ConfirmationType conf, QWidget *pai) override
    {
        auto cfg = KSharedConfig::openConfig(QStringLiteral("kiorc")); cfg->reparseConfiguration();
        const char *chave = tipo == Trash ? "ConfirmTrash" : tipo == EmptyTrash ? "ConfirmEmptyTrash" : "ConfirmDelete";
        if (conf == DefaultConfirmation && !cfg->group(QStringLiteral("Confirmations")).readEntry(chave, tipo != Trash)) { Q_EMIT askUserDeleteResult(true, urls, tipo, pai); return; }
        // (na Lixeira o arquivo tem um número na frente do nome, que é do sistema e não da pessoa)
        const auto nome = [](const QUrl &u) { QString n = u.fileName(); if (u.scheme() == QLatin1String("trash")) n.remove(QRegularExpression(QStringLiteral("^\\d+-"))); return n; };
        const QString um = urls.size() == 1 ? QStringLiteral("“%1”").arg(nome(urls.first())) : QStringLiteral("%1 itens").arg(urls.size());
        QString titulo, texto, sim = QStringLiteral("Apagar");
        switch (tipo) {
        case EmptyTrash: titulo = QStringLiteral("Esvaziar a Lixeira?"); texto = QStringLiteral("Tudo que está nela é apagado de vez. Não dá para desfazer"); sim = QStringLiteral("Esvaziar"); break;
        case Trash: titulo = QStringLiteral("Mover %1 para a Lixeira?").arg(um); texto = QStringLiteral("Dá para trazer de volta depois"); sim = QStringLiteral("Mover"); break;
        case DeleteInsteadOfTrash: titulo = QStringLiteral("Apagar %1 de vez?").arg(um); texto = QStringLiteral("Aqui não dá para mover para a Lixeira. Não dá para desfazer"); break;
        default: titulo = QStringLiteral("Apagar %1 de vez?").arg(um); texto = QStringLiteral("Não dá para desfazer"); break;
        }
        QJsonObject j{{QStringLiteral("titulo"), titulo}, {QStringLiteral("texto"), texto}, {QStringLiteral("icone"), tipo == EmptyTrash || tipo == Trash ? QStringLiteral("user-trash-full") : QStringLiteral("dialog-warning")}, {QStringLiteral("botoes"), QJsonArray{botao("cancelar", QStringLiteral("Cancelar"), "claro", true), botao("sim", sim, tipo == Trash ? "azul" : "vermelho")}}};
        if (urls.size() > 1) { QJsonArray it; for (const QUrl &u : urls) it << (u.isLocalFile() ? u.toLocalFile() : nome(u)); j[QStringLiteral("itens")] = it; }
        if (conf == DefaultConfirmation) j[QStringLiteral("marca")] = QStringLiteral("Não perguntar de novo");
        perguntar(this, QStringLiteral("pergunta"), j, [this, urls, tipo, pai, cfg, chave](const QJsonObject &r) {
            const bool sim = r.value(QStringLiteral("fazer")).toString() == QLatin1String("sim");
            if (sim && r.value(QStringLiteral("marca")).toBool()) { KConfigGroup g(cfg, QStringLiteral("Confirmations")); g.writeEntry(chave, false); g.sync(); }
            Q_EMIT askUserDeleteResult(sim, urls, tipo, pai);
        }, true);
    }
    void requestUserMessageBox(MessageDialogType tipo, const QString &texto, const QString &titulo, const QString &um, const QString &dois, const QString &, const QString &, const QString &naoPerguntar, const QString &detalhes, QWidget *) override
    {
        auto cfg = KSharedConfig::openConfig(QStringLiteral("kioslaverc"));
        if (!naoPerguntar.isEmpty()) if (const int r = cfg->group(QStringLiteral("Notification Messages")).readEntry(naoPerguntar + QStringLiteral("-resposta"), 0)) { Q_EMIT messageBoxResult(r); return; }
        QJsonArray b;
        const bool aviso = tipo == Information || tipo == Error;
        if (aviso) b << botao("1", QStringLiteral("Entendi"), "azul", true);
        else if (tipo == WarningContinueCancel) b << botao("cancelar", QStringLiteral("Cancelar")) << botao("5", um.isEmpty() ? QStringLiteral("Continuar") : limpo(um), "azul", true);
        else { if (tipo == QuestionTwoActionsCancel || tipo == WarningTwoActionsCancel) b << botao("cancelar", QStringLiteral("Cancelar")); b << botao("4", dois.isEmpty() ? QStringLiteral("Não") : limpo(dois)) << botao("3", um.isEmpty() ? QStringLiteral("Sim") : limpo(um), "azul", true); }
        QJsonObject j{{QStringLiteral("titulo"), titulo.isEmpty() ? (tipo == Error ? QStringLiteral("Não deu certo") : QStringLiteral("Aviso")) : titulo}, {QStringLiteral("texto"), detalhes.isEmpty() ? texto : texto + QStringLiteral("\n") + detalhes}, {QStringLiteral("icone"), tipo == Information ? QStringLiteral("dialog-information") : QStringLiteral("dialog-warning")}, {QStringLiteral("botoes"), b}};
        if (!naoPerguntar.isEmpty()) j[QStringLiteral("marca")] = QStringLiteral("Não perguntar de novo");
        perguntar(this, QStringLiteral("pergunta"), j, [this, cfg, naoPerguntar](const QJsonObject &r) {
            const int v = r.value(QStringLiteral("fazer")).toString().toInt();
            if (v && r.value(QStringLiteral("marca")).toBool()) { KConfigGroup g(cfg, QStringLiteral("Notification Messages")); g.writeEntry(naoPerguntar + QStringLiteral("-resposta"), v); g.sync(); }
            Q_EMIT messageBoxResult(v ? v : 2);
        });
    }
    void askIgnoreSslErrors(const QVariantMap &d, QWidget *) override
    {
        const QString onde = d.value(QStringLiteral("hostname")).toString();
        perguntar(this, QStringLiteral("pergunta"), {{QStringLiteral("titulo"), QStringLiteral("A conexão com %1 não é segura").arg(onde.isEmpty() ? QStringLiteral("esse endereço") : onde)}, {QStringLiteral("texto"), QStringLiteral("O certificado do site não confere. Alguém pode estar no meio do caminho lendo o que passa")}, {QStringLiteral("icone"), QStringLiteral("dialog-warning")},
                  {QStringLiteral("botoes"), QJsonArray{botao("continuar", QStringLiteral("Continuar assim mesmo")), botao("cancelar", QStringLiteral("Cancelar"), "azul", true)}}}, [this](const QJsonObject &r) { Q_EMIT askIgnoreSslErrorsResult(r.value(QStringLiteral("fazer")).toString() == QLatin1String("continuar") ? 1 : 0); });
    }
};

class AbrirCom : public KIO::OpenWithHandlerInterface
{
public:
    explicit AbrirCom(QObject *p = nullptr) : KIO::OpenWithHandlerInterface(p) {}
    void promptUserForApplication(KJob *, const QList<QUrl> &urls, const QString &mime) override
    {
        QString m = mime;
        if (m.isEmpty() && urls.size() == 1 && urls.first().isLocalFile()) m = QMimeDatabase().mimeTypeForUrl(urls.first()).name();
        const QUrl u = urls.value(0);
        const QJsonObject j{{QStringLiteral("arquivo"), urls.size() > 1 ? QStringLiteral("%1 arquivos").arg(urls.size()) : u.isLocalFile() ? u.toLocalFile() : u.fileName()}, {QStringLiteral("mime"), m}, {QStringLiteral("uri"), u.toDisplayString()}};
        perguntar(this, QStringLiteral("abrircom"), j, [this](const QJsonObject &r) {
            const KService::Ptr s = r.value(QStringLiteral("ok")).toBool() ? KService::serviceByDesktopName(r.value(QStringLiteral("app")).toString()) : KService::Ptr();
            if (s) Q_EMIT serviceSelected(s); else Q_EMIT canceled();
        });
    }
};

// "não cabe": diz quanto precisa, quanto há e a saída (no modo ao vivo sem guardar, o disco é a memória do PC)
inline QString semEspaco(KJob *job)
{
    const auto *c = qobject_cast<KIO::CopyJob *>(job); const QUrl d = c ? c->destUrl() : QUrl(); if (!d.isLocalFile()) return {};
    QString pasta = d.toLocalFile(); while (!QFileInfo::exists(pasta) && pasta.contains(QLatin1Char('/'))) pasta = pasta.section(QLatin1Char('/'), 0, -2);
    const QStorageInfo disco(pasta); const auto t = [](qint64 b) { return Tamanho::disco(double(b)); };
    const qint64 precisa = job->totalAmount(KJob::Bytes), ha = disco.bytesAvailable();
    QString r = precisa > ha ? QStringLiteral("Precisa de %1 e há %2 livres. ").arg(t(precisa), t(ha)) : QStringLiteral("O espaço livre acabou. ");
    QFile m(QStringLiteral("/proc/mounts")); const bool vivo = QFileInfo::exists(QStringLiteral("/etc/athena/ao-vivo")) && disco.rootPath() == QLatin1String("/") && m.open(QIODevice::ReadOnly) && !m.readAll().contains(" /run/live/persistence");
    return r + (vivo ? QStringLiteral("No modo ao vivo tudo fica na memória do PC: para arquivos grandes, use outro disco, guarde no pendrive ou instale a Athena") : QStringLiteral("Libere espaço ou escolha outro disco"));
}
// o KIO escreve o endereço inteiro (file:///home/…): para a pessoa basta o nome
inline QString semEnderecos(QString t)
{
    static const QRegularExpression re(QStringLiteral("file://(/[^\\s<>\"]*[^\\s<>\".,;:])"));
    for (QRegularExpressionMatch m; (m = re.match(t)).hasMatch();) { const QString n = QUrl::fromPercentEncoding(m.captured(1).toUtf8()).section(QLatin1Char('/'), -1); t.replace(m.capturedStart(), m.capturedLength(), n.isEmpty() ? QStringLiteral("a pasta") : n); }
    return t;
}

// o motivo dito em português de gente, sem os nomes de dentro do KIO ("KIO worker", "protocolo"); vazio: o texto dele serve
inline QString motivo(int c)
{
    switch (c) {
    case KIO::ERR_CANNOT_CREATE_WORKER: case KIO::ERR_UNSUPPORTED_PROTOCOL: case KIO::ERR_UNSUPPORTED_ACTION: case KIO::ERR_MALFORMED_URL: case KIO::ERR_WORKER_DIED: case KIO::ERR_WORKER_DEFINED: return QStringLiteral("Este lugar não abre neste computador");
    case KIO::ERR_DOES_NOT_EXIST: return QStringLiteral("Isto não existe mais, ou mudou de lugar");
    case KIO::ERR_ACCESS_DENIED: case KIO::ERR_CANNOT_ENTER_DIRECTORY: case KIO::ERR_CANNOT_OPEN_FOR_READING: return QStringLiteral("Você não tem permissão para ver isto");
    case KIO::ERR_WRITE_ACCESS_DENIED: case KIO::ERR_CANNOT_OPEN_FOR_WRITING: case KIO::ERR_CANNOT_MKDIR: case KIO::ERR_CANNOT_DELETE: case KIO::ERR_CANNOT_RENAME: return QStringLiteral("Você não tem permissão para mudar isto");
    case KIO::ERR_CANNOT_CONNECT: case KIO::ERR_UNKNOWN_HOST: case KIO::ERR_CONNECTION_BROKEN: case KIO::ERR_SERVER_TIMEOUT: return QStringLiteral("Sem resposta. Veja a internet e se o outro aparelho está ligado");
    case KIO::ERR_CANNOT_AUTHENTICATE: case KIO::ERR_CANNOT_LOGIN: return QStringLiteral("O usuário ou a senha não foram aceitos");
    case KIO::ERR_CANNOT_READ: return QStringLiteral("Não deu para ler. O arquivo ou o disco pode estar com defeito");
    case KIO::ERR_CANNOT_WRITE: return QStringLiteral("Não deu para gravar. Veja se o disco ainda está ligado");
    default: return {};
    }
}

class Delegada : public KIO::JobUiDelegate
{
public:
    Delegada(KJobUiDelegate::Flags f, QWidget *w) : KIO::JobUiDelegate(f, w, {new Perguntas, new AbrirCom}) {}
    void showErrorMessage() override
    {
        if (!job() || job()->error() == KJob::KilledJobError || job()->error() == KIO::ERR_USER_CANCELED) return;
        if (job()->error() == KIO::ERR_DISK_FULL) if (const QString t = semEspaco(job()); !t.isEmpty()) return mostrar(QStringLiteral("Não cabe aqui"), t);
        if (qobject_cast<KIO::ListJob *>(job())) return;       // a pasta já diz na própria tela por que não abriu
        const QString m = motivo(job()->error());
        mostrar(QStringLiteral("Não deu certo"), m.isEmpty() ? semEnderecos(job()->errorString()) : m);
    }
    static void mostrar(const QString &titulo, const QString &texto)
    {   // o trabalho já terminou (e leva este objeto junto): a janela é do programa
        perguntar(qApp, QStringLiteral("pergunta"), {{QStringLiteral("titulo"), titulo}, {QStringLiteral("texto"), limpo(texto)}, {QStringLiteral("icone"), QStringLiteral("dialog-warning")}}, [](const QJsonObject &) {});
    }
};
class Fabrica : public KIO::JobUiDelegateFactory
{
public:
    KJobUiDelegate *createDelegate() const override { return new Delegada(KJobUiDelegate::AutoHandlingDisabled, nullptr); }
    KJobUiDelegate *createDelegate(KJobUiDelegate::Flags f, QWidget *w) const override { return new Delegada(f, w); }
};
inline void instalar() { static Fabrica f; KIO::setDefaultJobUiDelegateFactory(&f); }
}
