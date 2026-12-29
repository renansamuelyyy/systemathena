#include "registro.h"
#include <KConfigGroup>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRegularExpression>
#include <QSaveFile>
#include <QStandardPaths>
#include <QUrl>

namespace
{
const QStringList NAVEGADORES = {QStringLiteral("firefox"), QStringLiteral("firefox-esr"), QStringLiteral("org.mozilla.firefox"),
                                 QStringLiteral("chromium"), QStringLiteral("org.chromium.chromium"), QStringLiteral("google-chrome"),
                                 QStringLiteral("brave-browser"), QStringLiteral("com.brave.browser"), QStringLiteral("microsoft-edge"),
                                 QStringLiteral("vivaldi-stable"), QStringLiteral("org.kde.falkon"), QStringLiteral("torbrowser"),
                                 QStringLiteral("librewolf"), QStringLiteral("io.gitlab.librewolf-community")};

// nomes conhecidos dos sites; os outros viram o nome do domínio com a inicial maiúscula
QString nomeDoSite(const QString &host)
{
    static const QList<QPair<QString, QString>> conhecidos = {
        {QStringLiteral("instagram.com"), QStringLiteral("Instagram")}, {QStringLiteral("whatsapp.com"), QStringLiteral("WhatsApp")},
        {QStringLiteral("youtube.com"), QStringLiteral("YouTube")}, {QStringLiteral("mail.google.com"), QStringLiteral("Gmail")},
        {QStringLiteral("calendar.google.com"), QStringLiteral("Google Agenda")}, {QStringLiteral("meet.google.com"), QStringLiteral("Google Meet")},
        {QStringLiteral("x.com"), QStringLiteral("X")}, {QStringLiteral("twitter.com"), QStringLiteral("X")},
        {QStringLiteral("facebook.com"), QStringLiteral("Facebook")}, {QStringLiteral("messenger.com"), QStringLiteral("Messenger")},
        {QStringLiteral("discord.com"), QStringLiteral("Discord")}, {QStringLiteral("telegram.org"), QStringLiteral("Telegram")},
        {QStringLiteral("tiktok.com"), QStringLiteral("TikTok")}, {QStringLiteral("linkedin.com"), QStringLiteral("LinkedIn")},
        {QStringLiteral("outlook.live.com"), QStringLiteral("Outlook")}, {QStringLiteral("outlook.office.com"), QStringLiteral("Outlook")},
        {QStringLiteral("spotify.com"), QStringLiteral("Spotify")}, {QStringLiteral("twitch.tv"), QStringLiteral("Twitch")},
        {QStringLiteral("reddit.com"), QStringLiteral("Reddit")}, {QStringLiteral("github.com"), QStringLiteral("GitHub")},
        {QStringLiteral("netflix.com"), QStringLiteral("Netflix")}, {QStringLiteral("slack.com"), QStringLiteral("Slack")},
        {QStringLiteral("teams.microsoft.com"), QStringLiteral("Teams")}, {QStringLiteral("chatgpt.com"), QStringLiteral("ChatGPT")},
        {QStringLiteral("claude.ai"), QStringLiteral("Claude")}};
    for (const auto &[d, n] : conhecidos)
        if (host == d || host.endsWith(QLatin1Char('.') + d)) return n;
    QStringList partes = host.split(QLatin1Char('.'), Qt::SkipEmptyParts);
    // "algo.com.br" → "algo"; "app.algo.com" → "algo"
    while (partes.size() > 1 && (partes.last().size() <= 3 || partes.last() == QLatin1String("info"))) partes.removeLast();
    QString n = partes.isEmpty() ? host : partes.last();
    if (!n.isEmpty()) n[0] = n[0].toUpper();
    return n;
}

QString semMarcacao(QString t)
{
    t.replace(QRegularExpression(QStringLiteral("<br\\s*/?>"), QRegularExpression::CaseInsensitiveOption), QStringLiteral("\n"));
    t.remove(QRegularExpression(QStringLiteral("<[^>]*>")));
    t.replace(QLatin1String("&amp;"), QLatin1String("&")).replace(QLatin1String("&lt;"), QLatin1String("<"))
     .replace(QLatin1String("&gt;"), QLatin1String(">")).replace(QLatin1String("&quot;"), QLatin1String("\"")).replace(QLatin1String("&#39;"), QLatin1String("'"));
    return t.trimmed();
}

QString hostDe(QString origem)
{
    origem = origem.trimmed();
    if (origem.isEmpty()) return {};
    QUrl u = QUrl::fromUserInput(origem);
    QString h = u.host().isEmpty() ? origem : u.host();
    h = h.toLower();
    if (h.startsWith(QLatin1String("www."))) h = h.mid(4);
    if (h.startsWith(QLatin1String("web.")) && h.contains(QLatin1String("whatsapp"))) h = h.mid(4);
    return h;
}
}

Registro::Registro(QObject *pai)
    : QObject(pai)
    , m_cfg(KSharedConfig::openConfig(QStringLiteral("athena-avisosrc"), KConfig::SimpleConfig))
{
    auto ler = [this] {
        m_cfg->reparseConfiguration();
        m_apps = QJsonDocument::fromJson(m_cfg->group(QStringLiteral("Apps")).readEntry("Lista", QString()).toUtf8()).object().toVariantMap();
    };
    ler();
    m_vigia = KConfigWatcher::create(m_cfg);
    connect(m_vigia.data(), &KConfigWatcher::configChanged, this, ler);
}

QString Registro::caminhoHistorico()
{
    return QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + QStringLiteral("/athena/avisos.jsonl");
}

QVariantMap Registro::classificar(const QVariantMap &a) const
{
    const QString app = a.value(QStringLiteral("app")).toString().trimmed();
    const QString entrada = a.value(QStringLiteral("entrada")).toString().trimmed();
    const QString rc = a.value(QStringLiteral("rc")).toString().trimmed();
    const QString origem = a.value(QStringLiteral("origem")).toString().trimmed();
    QString titulo = semMarcacao(a.value(QStringLiteral("titulo")).toString());
    QString texto = semMarcacao(a.value(QStringLiteral("texto")).toString());
    QString icone = a.value(QStringLiteral("icone")).toString();
    const QString e = entrada.toLower();

    QVariantMap r;
    // os avisos de bateria chegam com o nome do serviço do KDE ("Gerenciamento de energia")
    if (rc == QLatin1String("powerdevil") || e.contains(QLatin1String("powerdevil")) || app == QLatin1String("Gerenciamento de energia") || app == QLatin1String("Power Management"))
        return {{QStringLiteral("cat"), QStringLiteral("app")}, {QStringLiteral("chave"), QStringLiteral("app:bateria")}, {QStringLiteral("nome"), QStringLiteral("Bateria")}, {QStringLiteral("icone"), icone.isEmpty() ? QStringLiteral("battery-low") : icone},
                {QStringLiteral("titulo"), titulo}, {QStringLiteral("texto"), texto}, {QStringLiteral("entrada"), QString()}, {QStringLiteral("abre"), QStringLiteral("energia")}};
    // celular (KDE Connect): o título é o app do celular; o texto vem "Quem: mensagem"
    if (e.contains(QLatin1String("kdeconnect")) || rc == QLatin1String("kdeconnect")) {
        const QString nome = titulo.isEmpty() ? QStringLiteral("Celular") : titulo;
        QString t, x = texto;
        const int dp = texto.indexOf(QLatin1String(": "));
        if (dp > 0 && dp < 60) { t = texto.left(dp); x = texto.mid(dp + 2); }
        r = {{QStringLiteral("cat"), QStringLiteral("celular")}, {QStringLiteral("chave"), QStringLiteral("celular:") + nome.toLower()},
             {QStringLiteral("nome"), nome}, {QStringLiteral("icone"), QString()}, {QStringLiteral("titulo"), t.isEmpty() ? x : t},
             {QStringLiteral("texto"), t.isEmpty() ? QString() : x}, {QStringLiteral("dispositivo"), origem}};
        return r;
    }
    // site aberto no navegador: o navegador diz de onde veio (x-kde-origin-name) ou põe o endereço no texto
    // (o navegador nem sempre manda o desktop-entry: confere também o nome e o ícone)
    const QString quem = e + QLatin1Char(' ') + app.toLower() + QLatin1Char(' ') + icone.toLower();
    bool navegador = NAVEGADORES.contains(e);
    for (const char *n : {"firefox", "chrom", "brave", "vivaldi", "librewolf", "falkon", "microsoft-edge", "torbrowser"})
        navegador = navegador || quem.contains(QLatin1String(n));
    if (navegador) {
        QString host = hostDe(origem);
        if (host.isEmpty()) {
            static const QRegularExpression link(QStringLiteral("^\\s*<a href=\"([^\"]+)\">[^<]*</a>\\s*"));
            const auto m = link.match(a.value(QStringLiteral("texto")).toString());
            if (m.hasMatch()) host = hostDe(m.captured(1));
        }
        if (!host.isEmpty()) {
            // alguns navegadores repetem o endereço na primeira linha do texto
            QStringList linhas = texto.split(QLatin1Char('\n'));
            if (!linhas.isEmpty() && hostDe(linhas.first()) == host) { linhas.removeFirst(); texto = linhas.join(QLatin1Char('\n')).trimmed(); }
            r = {{QStringLiteral("cat"), QStringLiteral("site")}, {QStringLiteral("chave"), QStringLiteral("site:") + host},
                 {QStringLiteral("nome"), nomeDoSite(host)}, {QStringLiteral("icone"), QString()},
                 {QStringLiteral("titulo"), titulo}, {QStringLiteral("texto"), texto}, {QStringLiteral("navegador"), entrada}};
            return r;
        }
    }
    // a chave é o nome do app: o mesmo app às vezes manda o desktop-entry e às vezes não
    const QString id = !app.isEmpty() ? app.toLower() : (!entrada.isEmpty() ? entrada : rc);
    r = {{QStringLiteral("cat"), QStringLiteral("app")}, {QStringLiteral("chave"), QStringLiteral("app:") + id},
         {QStringLiteral("nome"), app.isEmpty() ? id : app}, {QStringLiteral("icone"), icone.isEmpty() ? entrada : icone},
         {QStringLiteral("titulo"), titulo}, {QStringLiteral("texto"), texto}, {QStringLiteral("entrada"), entrada}};
    return r;
}

void Registro::registrar(const QVariantMap &aviso)
{
    QVariantMap c = classificar(aviso);
    if (c.value(QStringLiteral("titulo")).toString().isEmpty() && c.value(QStringLiteral("texto")).toString().isEmpty()) return;
    const qint64 t = QDateTime::currentMSecsSinceEpoch();
    m_seq = t == m_ultimo ? m_seq + 1 : 0;
    m_ultimo = t;
    c.insert(QStringLiteral("id"), QStringLiteral("%1-%2").arg(t).arg(m_seq));
    c.insert(QStringLiteral("t"), double(t));
    // arquivos de que o aviso fala (recebidos, baixados, capturados): clicar no Mensagens leva até eles
    QStringList arqs; for (const QVariant &u : aviso.value(QStringLiteral("arquivos")).toList()) if (const QUrl q(u.toString()); q.isLocalFile()) arqs << q.toLocalFile();
    if (!arqs.isEmpty()) c.insert(QStringLiteral("arquivos"), arqs.mid(0, 50));
    const int urg = aviso.value(QStringLiteral("urgencia"), 1).toInt();
    if (urg != 1) c.insert(QStringLiteral("urgencia"), urg);

    const QString caminho = caminhoHistorico();
    QDir().mkpath(QFileInfo(caminho).absolutePath());
    // o histórico guarda até 3000 avisos de 60 dias: passou de 2 MB, reescreve só com os recentes
    QFile f(caminho);
    if (f.size() > 2 * 1024 * 1024) {
        QList<QByteArray> linhas;
        if (f.open(QIODevice::ReadOnly)) { linhas = f.readAll().split('\n'); f.close(); }
        const qint64 limite = t - 60LL * 24 * 3600 * 1000;
        QList<QByteArray> ficam;
        for (const QByteArray &l : std::as_const(linhas)) {
            if (l.isEmpty()) continue;
            if (QJsonDocument::fromJson(l).object().value(QStringLiteral("t")).toDouble() >= limite) ficam.append(l);
        }
        if (ficam.size() > 3000) ficam = ficam.mid(ficam.size() - 3000);
        QSaveFile s(caminho);
        if (s.open(QIODevice::WriteOnly)) { for (const QByteArray &l : std::as_const(ficam)) { s.write(l); s.write("\n"); } s.commit(); }
    }
    if (f.open(QIODevice::Append)) {
        f.write(QJsonDocument(QJsonObject::fromVariantMap(c)).toJson(QJsonDocument::Compact));
        f.write("\n");
    }
}

QVariantMap Registro::escolhas(const QString &chave) const { return m_apps.value(chave).toMap(); }

bool Registro::calado(const QString &chave) const
{
    const QVariantMap e = escolhas(chave);
    if (e.value(QStringLiteral("desligado")).toBool()) return true;
    return e.value(QStringLiteral("pausadoAte")).toDouble() > QDateTime::currentMSecsSinceEpoch();
}

bool Registro::naTelaDeDescanso(const QString &chave) const
{
    const QVariantMap e = escolhas(chave);
    return !e.value(QStringLiteral("semTela")).toBool() && !calado(chave);
}

bool Registro::reservar(QObject *quem)
{
    if (!m_dono) m_dono = quem;
    return m_dono == quem;
}
