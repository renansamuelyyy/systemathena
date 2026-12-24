#include "senha.h"
#include "nomes.h"
#include <QDir>
#include <QFileInfo>
#include <QCoreApplication>
#include <QKeyEvent>
#include <QTimer>
#include <QSet>
#include <QUrl>
#undef signals
#define POLKIT_AGENT_I_KNOW_API_IS_SUBJECT_TO_CHANGE
#include <polkitagent/polkitagent.h>
#include <pwd.h>
#include <unistd.h>

static void aoPedir(PolkitAgentSession *, gchar *t, gboolean eco, gpointer d) { static_cast<Senha *>(d)->perguntou(QString::fromUtf8(t), eco); }
static void aoErro(PolkitAgentSession *, gchar *t, gpointer d) { static_cast<Senha *>(d)->aviso(QString::fromUtf8(t)); }
static void aoInfo(PolkitAgentSession *, gchar *t, gpointer d) { static_cast<Senha *>(d)->aviso(QString::fromUtf8(t)); }
static void aoFim(PolkitAgentSession *, gboolean certo, gpointer d) { static_cast<Senha *>(d)->terminou(certo); }

Senha::Senha(const QVariantMap &pedido, QObject *pai) : QObject(pai), m_pedido(pedido)
{
    // quem vai digitar: a própria pessoa, se ela puder; senão o primeiro administrador
    const QVariantList u = pedido.value(QStringLiteral("usuarios")).toList();
    for (int i = 0; i < u.size(); ++i) if (u[i].toUInt() == getuid()) m_usuario = i;
    QTimer::singleShot(0, this, &Senha::comecar);
    qApp->installEventFilter(this);
}
bool Senha::eventFilter(QObject *o, QEvent *e)
{
    if (e->type() == QEvent::KeyPress) {
        const auto *k = static_cast<QKeyEvent *>(e); const QString t = k->text();
        if (k->key() == Qt::Key_CapsLock && m_caps) { m_caps = false; Q_EMIT mudou(); }
        else if (t.size() == 1 && t[0].isLetter() && t[0].isUpper() != t[0].isLower()) { const bool c = t[0].isUpper() != bool(k->modifiers() & Qt::ShiftModifier); if (c != m_caps) { m_caps = c; Q_EMIT mudou(); } }
    }
    return QObject::eventFilter(o, e);
}
Senha::~Senha() { soltar(); }
void Senha::soltar()
{
    if (!m_sessao) return;
    g_signal_handlers_disconnect_by_data(m_sessao, this);
    polkit_agent_session_cancel(m_sessao);
    g_object_unref(m_sessao);
    m_sessao = nullptr;
}
void Senha::comecar()
{
    soltar();
    const QVariantList u = m_pedido.value(QStringLiteral("usuarios")).toList();
    PolkitIdentity *id = polkit_unix_user_new(gint(u.value(m_usuario, getuid()).toUInt()));
    m_sessao = polkit_agent_session_new(id, m_pedido.value(QStringLiteral("cookie")).toString().toUtf8().constData());
    g_object_unref(id);
    g_signal_connect(m_sessao, "request", G_CALLBACK(aoPedir), this);
    g_signal_connect(m_sessao, "show-error", G_CALLBACK(aoErro), this);
    g_signal_connect(m_sessao, "show-info", G_CALLBACK(aoInfo), this);
    g_signal_connect(m_sessao, "completed", G_CALLBACK(aoFim), this);
    m_esperando = false;
    polkit_agent_session_initiate(m_sessao);
}
void Senha::trocarUsuario(int i) { m_usuario = i; m_erro.clear(); m_guardada.clear(); m_conferindo = false; Q_EMIT mudou(); comecar(); }
void Senha::perguntou(const QString &t, bool eco)
{
    const QString p = t.trimmed();
    const bool senha = p.isEmpty() || p.startsWith(QLatin1String("Password"), Qt::CaseInsensitive) || p.startsWith(QLatin1String("Senha"), Qt::CaseInsensitive);
    m_pergunta = senha ? QString() : p; m_visivel = eco; m_esperando = true;
    if (!m_guardada.isNull() && senha) { const QString g = m_guardada; m_guardada = QString(); m_esperando = false; polkit_agent_session_response(m_sessao, g.toUtf8().constData()); }     // já digitada antes de o sistema perguntar
    Q_EMIT mudou();
}
void Senha::aviso(const QString &t) { if (!t.trimmed().isEmpty()) { m_erro = t.trimmed(); Q_EMIT mudou(); } }
void Senha::responder(const QString &s)
{
    if (m_conferindo) return;
    m_erro.clear(); m_conferindo = true;
    if (m_esperando && m_sessao) { m_esperando = false; polkit_agent_session_response(m_sessao, s.toUtf8().constData()); }
    else m_guardada = s.isNull() ? QStringLiteral("") : s;
    Q_EMIT mudou();
}
void Senha::terminou(bool certo)
{
    if (m_sessao) { g_signal_handlers_disconnect_by_data(m_sessao, this); g_object_unref(m_sessao); m_sessao = nullptr; }
    if (certo) { Q_EMIT certa(); return; }
    m_conferindo = false; m_erro = QStringLiteral("Senha errada. Tente de novo"); m_pergunta.clear();
    Q_EMIT mudou(); Q_EMIT errada();
    comecar();
}
QString Senha::foto() const
{
    const QVariantList u = m_pedido.value(QStringLiteral("usuarios")).toList();
    const passwd *p = getpwuid(u.value(m_usuario, getuid()).toUInt());
    if (!p) return {};
    for (const QString &f : {QStringLiteral("/var/lib/AccountsService/icons/") + QString::fromLocal8Bit(p->pw_name), QString::fromLocal8Bit(p->pw_dir) + QStringLiteral("/.face.icon"), QString::fromLocal8Bit(p->pw_dir) + QStringLiteral("/.face")})
        if (QFileInfo(f).isReadable() && QFileInfo(f).size() > 0) return QUrl::fromLocalFile(f).toString();
    return {};
}
QVariantMap Senha::quem() const
{
    const QString a = m_pedido.value(QStringLiteral("acao")).toString(), msg = m_pedido.value(QStringLiteral("mensagem")).toString();
    const QVariantMap det = m_pedido.value(QStringLiteral("detalhes")).toMap();
    KService::Ptr s;
    for (const char *k : {"polkit.subject-pid", "polkit.caller-pid"}) if (!s) if (const qint64 pid = det.value(QLatin1String(k)).toLongLong()) s = Nomes::doProcesso(pid);
    // o que está sendo pedido, em palavras comuns; o que não está na lista mostra a explicação do próprio sistema
    struct Fala { const char *acao, *quer, *app; };
    static const Fala falas[] = {
        {"org.freedesktop.Flatpak.app-install", "instalar um app", "org.kde.discover"}, {"org.freedesktop.Flatpak.runtime-install", "instalar um app", "org.kde.discover"}, {"org.freedesktop.Flatpak.app-uninstall", "remover um app", "org.kde.discover"}, {"org.freedesktop.Flatpak.runtime-uninstall", "remover um app", "org.kde.discover"},
        {"org.freedesktop.Flatpak.app-update", "atualizar os apps", "org.kde.discover"}, {"org.freedesktop.Flatpak.", "mudar os apps instalados", "org.kde.discover"},
        {"org.freedesktop.packagekit.package-install", "instalar um app", "org.kde.discover"}, {"org.freedesktop.packagekit.package-remove", "remover um app", "org.kde.discover"}, {"org.freedesktop.packagekit.system-update", "atualizar o sistema", "org.kde.discover"}, {"org.freedesktop.packagekit.", "mudar os apps instalados", "org.kde.discover"},
        {"org.freedesktop.fwupd.", "atualizar uma peça do computador", "org.kde.discover"}, {"org.freedesktop.udisks2.filesystem-mount", "abrir um disco", "athena-unidades"}, {"org.freedesktop.udisks2.encrypted-unlock", "destrancar um disco", "athena-unidades"}, {"org.freedesktop.udisks2.", "mudar um disco", "athena-unidades"},
        {"org.freedesktop.NetworkManager.", "mudar a rede", "athena-configuracoes"}, {"org.freedesktop.timedate1.", "mudar a data e a hora", "athena-configuracoes"}, {"org.freedesktop.hostname1.", "mudar o nome do computador", "athena-configuracoes"}, {"org.freedesktop.locale1.", "mudar o idioma ou o teclado", "athena-configuracoes"},
        {"org.freedesktop.accounts.", "mudar uma conta", "athena-configuracoes"}, {"org.opensuse.cupspkhelper.", "mudar uma impressora", "athena-configuracoes"}, {"org.freedesktop.systemd1.", "ligar ou desligar um serviço do sistema", "athena-configuracoes"}, {"org.freedesktop.login1.", "desligar ou suspender o computador", "athena-configuracoes"},
        {"org.kde.kpmcore.", "mudar as partições de um disco", "org.kde.partitionmanager"}, {"org.athena.programas", "instalar ou remover um programa", "athena-arquivos"}, {"org.athena.camera", "ligar ou desligar a câmera", "athena-configuracoes"}, {"org.athena.", "mudar o sistema", "athena-configuracoes"},
    };
    // o app que vai entrar ou sair, pelo endereço dele no Flathub: "com.valvesoftware.Steam" → "Steam", "com.spotify.Client" → "Spotify"
    QString alvo = det.value(QStringLiteral("id")).toString();
    if (alvo.isEmpty() && det.value(QStringLiteral("ref")).toString().startsWith(QLatin1String("app/"))) alvo = det.value(QStringLiteral("ref")).toString().section(QLatin1Char('/'), 1, 1);
    if (!alvo.isEmpty()) {
        if (const KService::Ptr a = Nomes::servico(alvo)) alvo = a->name();
        else {
            QStringList p = alvo.split(QLatin1Char('.'));
            static const QSet<QString> gerais{QStringLiteral("client"), QStringLiteral("desktop"), QStringLiteral("app"), QStringLiteral("application"), QStringLiteral("linux"), QStringLiteral("launcher")};
            while (p.size() > 2 && gerais.contains(p.last().toLower())) p.removeLast();
            alvo = p.last(); alvo.replace(QLatin1Char('_'), QLatin1Char(' ')); if (!alvo.isEmpty()) alvo[0] = alvo[0].toUpper();
        }
    }
    QString quer, padrao;
    for (const Fala &f : falas) if (a.startsWith(QLatin1String(f.acao))) { quer = QString::fromUtf8(f.quer); padrao = QString::fromLatin1(f.app); break; }
    if (!s && !padrao.isEmpty()) s = Nomes::servico(padrao);
    QString cmd = det.value(QStringLiteral("command_line"), det.value(QStringLiteral("program"))).toString();
    if (cmd.isEmpty() && a == QLatin1String("org.freedesktop.policykit.exec")) {      // o polkit só manda o comando dentro da frase: `/usr/bin/x …'
        const int i = msg.indexOf(QLatin1Char('`')), f = msg.lastIndexOf(QLatin1Char('\''));
        if (i >= 0 && f > i) cmd = msg.mid(i + 1, f - i - 1);
    }
    QString texto = QStringLiteral("Digite a sua senha para permitir. Ela não sai deste computador");
    QString titulo;
    if (!alvo.isEmpty() && quer.endsWith(QLatin1String(" um app"))) quer = quer.chopped(6) + Nomes::artigo(alvo, false);
    if (!quer.isEmpty()) titulo = (s ? Nomes::artigo(s->name()) : QStringLiteral("O sistema")) + QStringLiteral(" quer ") + quer;
    else {
        titulo = (s ? Nomes::artigo(s->name()) : QStringLiteral("Um programa")) + QStringLiteral(" quer mexer no sistema");
        if (!msg.isEmpty() && cmd.isEmpty()) texto = msg + (msg.endsWith(QLatin1Char('.')) ? QStringLiteral(" ") : QStringLiteral(". ")) + texto;
    }
    return {{QStringLiteral("titulo"), titulo}, {QStringLiteral("texto"), texto}, {QStringLiteral("comando"), cmd}, {QStringLiteral("icone"), s ? s->icon() : QStringLiteral("athena-configuracoes")}};
}
