#include "contas.h"
#include <KConfig>
#include <KConfigGroup>
#include <KIO/AuthInfo>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDataStream>
#include <QDesktopServices>
#include <QJsonDocument>
#include <QJsonObject>
#include <QNetworkReply>
#include <QProcess>
#include <QRegularExpression>
#include <QUrlQuery>

namespace {
const QByteArray QUEM = "Athena OS";                       // é o nome que aparece na lista de aparelhos do Nextcloud
KConfigGroup todas(KConfig &c) { return c.group(QStringLiteral("Contas")); }
QNetworkRequest pedido(const QUrl &u) { QNetworkRequest r(u); r.setHeader(QNetworkRequest::UserAgentHeader, QUEM); r.setTransferTimeout(20000); r.setAttribute(QNetworkRequest::RedirectPolicyAttribute, QNetworkRequest::NoLessSafeRedirectPolicy); return r; }
QUrl junto(QUrl base, const QString &resto) { base.setPath(base.path().replace(QRegularExpression(QStringLiteral("/+$")), QString()) + resto); return base; }
QDBusMessage chamar(const QString &s, const QString &c, const QString &i, const QString &m, const QVariantList &a) { auto q = QDBusMessage::createMethodCall(s, c, i, m); q.setArguments(a); return QDBusConnection::sessionBus().call(q, QDBus::Block, 15000); }
// a permissão vai para o cofre do sistema pelo mesmo serviço que o Arquivos consulta na hora de abrir a pasta
void noCofre(const QUrl &dav, const QString &usuario, const QString &senha)
{
    KIO::AuthInfo i; i.url = dav; i.username = usuario; i.password = senha; i.realmValue = QStringLiteral("Nextcloud"); i.keepPassword = true; i.setModified(true);
    QByteArray d; { QDataStream s(&d, QIODevice::WriteOnly); s << i; }
    const auto r = chamar(QStringLiteral("org.kde.kpasswdserver6"), QStringLiteral("/modules/kpasswdserver"), QStringLiteral("org.kde.KPasswdServer"), QStringLiteral("addAuthInfo"), {d, qlonglong(0)}); if (r.type() == QDBusMessage::ErrorMessage) qWarning("contas: %s", qPrintable(r.errorMessage()));
}
QDBusMessage carteira(const QString &metodo, const QVariantList &a) { return chamar(QStringLiteral("org.kde.kwalletd6"), QStringLiteral("/modules/kwalletd6"), QStringLiteral("org.kde.KWallet"), metodo, a); }
}

Contas::Contas(QObject *pai) : QObject(pai)
{
    m_volta.setInterval(2000); connect(&m_volta, &QTimer::timeout, this, &Contas::perguntar);
}
QVariantList Contas::lista() const
{
    KConfig c(QStringLiteral("athenarc"), KConfig::NoGlobals); const KConfigGroup g = todas(c); QVariantList l;
    for (const QString &id : g.groupList()) { const KConfigGroup x = g.group(id); if (x.readEntry("Tipo", QString()) != QLatin1String("nextcloud")) continue; l << QVariantMap{{QStringLiteral("id"), id}, {QStringLiteral("nome"), x.readEntry("Nome", id)}, {QStringLiteral("texto"), QUrl(x.readEntry("Servidor", QString())).host()}, {QStringLiteral("arquivos"), x.readEntry("NoArquivos", true)}, {QStringLiteral("url"), x.readEntry("Url", QString())}}; }
    return l;
}
void Contas::entrar(const QString &t)
{
    desistir(); QString s = t.trimmed(); const bool semS = s.startsWith(QLatin1String("http://")); if (!s.contains(QLatin1String("://"))) s.prepend(QStringLiteral("https://"));
    s.remove(QRegularExpression(QStringLiteral("/(index\\.php|apps|login|remote\\.php)(/.*)?$"))); QUrl u(s, QUrl::TolerantMode);
    if (!u.isValid() || u.host().isEmpty()) { Q_EMIT entrou(QStringLiteral("Escreva o endereço do seu Nextcloud, como nuvem.exemplo.com")); return; }
    pedirLogin(u, semS);
}
void Contas::pedirLogin(const QUrl &base, bool semS)
{
    auto *r = m_rede.post([&] { auto q = pedido(junto(base, QStringLiteral("/index.php/login/v2"))); q.setHeader(QNetworkRequest::ContentTypeHeader, QStringLiteral("application/x-www-form-urlencoded")); return q; }(), QByteArray());
    connect(r, &QNetworkReply::finished, this, [this, r, base, semS] {
        r->deleteLater(); const QJsonObject o = QJsonDocument::fromJson(r->readAll()).object(), p = o.value(QStringLiteral("poll")).toObject(); const QUrl login(o.value(QStringLiteral("login")).toString()), volta(p.value(QStringLiteral("endpoint")).toString());
        // só abre página do próprio servidor, e só com https (ou sem, se foi a pessoa que escreveu http://)
        const auto serve = [&](const QUrl &x) { return x.host() == base.host() && (x.scheme() == QLatin1String("https") || (semS && x.scheme() == QLatin1String("http"))); };
        if (r->error() != QNetworkReply::NoError || !serve(login) || !serve(volta)) {
            qWarning("contas: %s", qPrintable(r->errorString()));
            Q_EMIT entrou(r->error() == QNetworkReply::HostNotFoundError ? QStringLiteral("Não achei esse endereço. Confira se está escrito certo") : r->error() == QNetworkReply::SslHandshakeFailedError ? QStringLiteral("A conexão com esse servidor não é segura: o certificado dele não confere") : r->error() == QNetworkReply::NoError || r->error() == QNetworkReply::ContentNotFoundError ? QStringLiteral("Esse endereço não é de um Nextcloud") : QStringLiteral("O servidor não respondeu. Veja se há internet e tente de novo")); return;
        }
        m_ficha = p.value(QStringLiteral("token")).toString().toUtf8(); m_onde = volta; m_vezes = 0;
        QDesktopServices::openUrl(login); m_volta.start(); Q_EMIT esperandoMudou(); Q_EMIT abriu();
    });
}
void Contas::perguntar()
{
    if (++m_vezes > 600) { desistir(); Q_EMIT entrou(QStringLiteral("A página ficou aberta tempo demais. Tente de novo")); return; }        // o Nextcloud vale 20 min
    auto q = pedido(m_onde); q.setHeader(QNetworkRequest::ContentTypeHeader, QStringLiteral("application/x-www-form-urlencoded"));
    auto *r = m_rede.post(q, "token=" + QUrl::toPercentEncoding(QString::fromUtf8(m_ficha)));
    connect(r, &QNetworkReply::finished, this, [this, r] {
        r->deleteLater(); if (r->error() != QNetworkReply::NoError || !m_volta.isActive()) return;                      // 404 até a pessoa autorizar
        const QJsonObject o = QJsonDocument::fromJson(r->readAll()).object(); const QString senha = o.value(QStringLiteral("appPassword")).toString(); if (senha.isEmpty()) return;
        m_volta.stop(); m_ficha.clear(); Q_EMIT esperandoMudou(); guardar(QUrl(o.value(QStringLiteral("server")).toString()), o.value(QStringLiteral("loginName")).toString(), senha);
    });
}
void Contas::desistir() { if (!m_volta.isActive()) return; m_volta.stop(); m_ficha.clear(); Q_EMIT esperandoMudou(); }
void Contas::guardar(const QUrl &sv, const QString &login, const QString &senha)
{
    if (sv.host() != m_onde.host()) { Q_EMIT entrou(QStringLiteral("O servidor respondeu com outro endereço")); return; }
    QUrl u = junto(sv, QStringLiteral("/ocs/v1.php/cloud/user")); u.setQuery(QStringLiteral("format=json")); auto q = pedido(u); q.setRawHeader("OCS-APIRequest", "true"); q.setRawHeader("Authorization", "Basic " + (login + QLatin1Char(':') + senha).toUtf8().toBase64());
    auto *r = m_rede.get(q);
    connect(r, &QNetworkReply::finished, this, [this, r, sv, login, senha] {
        r->deleteLater(); const QJsonObject d = QJsonDocument::fromJson(r->readAll()).object().value(QStringLiteral("ocs")).toObject().value(QStringLiteral("data")).toObject(); const QString id = d.value(QStringLiteral("id")).toString(login), email = d.value(QStringLiteral("email")).toString();
        QUrl dav = junto(sv, QStringLiteral("/remote.php/dav/files/") + id + QLatin1Char('/')); dav.setScheme(sv.scheme() == QLatin1String("https") ? QStringLiteral("webdavs") : QStringLiteral("webdav")); dav.setUserName(login);
        noCofre(dav, login, senha);
        KConfig c(QStringLiteral("athenarc"), KConfig::NoGlobals); const QString chave = id + QLatin1Char('@') + sv.host(); KConfigGroup g = todas(c).group(chave);
        g.writeEntry("Tipo", "nextcloud"); g.writeEntry("Servidor", sv.toString()); g.writeEntry("Usuario", login); g.writeEntry("Nome", email.isEmpty() ? chave : email); g.writeEntry("Url", dav.toString(QUrl::FullyEncoded)); g.writeEntry("NoArquivos", true); c.sync();
        Q_EMIT mudou(); Q_EMIT entrou({});
    });
}
void Contas::noArquivos(const QString &id, bool sim) { KConfig c(QStringLiteral("athenarc"), KConfig::NoGlobals); todas(c).group(id).writeEntry("NoArquivos", sim); c.sync(); Q_EMIT mudou(); }
void Contas::abrir(const QString &id) { KConfig c(QStringLiteral("athenarc"), KConfig::NoGlobals); QProcess::startDetached(QStringLiteral("athena-arquivos"), {todas(c).group(id).readEntry("Url", QString())}); }
void Contas::sair(const QString &id)
{
    KConfig c(QStringLiteral("athenarc"), KConfig::NoGlobals); KConfigGroup g = todas(c).group(id); const QUrl dav(g.readEntry("Url", QString())), sv(g.readEntry("Servidor", QString())); const QString login = g.readEntry("Usuario", QString());
    // devolve a permissão: o servidor apaga a "senha de app", e ela sai do cofre daqui
    const QString app = QStringLiteral("athena-configuracoes"), pasta = QStringLiteral("Passwords"), k = dav.scheme() + QLatin1Char('-') + login + QLatin1Char('@') + dav.host() + QLatin1Char(':') + QString::number(dav.port()) + QStringLiteral("-Nextcloud");
    if (const int h = carteira(QStringLiteral("open"), {QStringLiteral("kdewallet"), qlonglong(0), app}).arguments().value(0, -1).toInt(); h >= 0) {
        const QByteArray b = carteira(QStringLiteral("readMap"), {h, pasta, k, app}).arguments().value(0).toByteArray(); QMap<QString, QString> m; if (!b.isEmpty()) { QDataStream s(b); s >> m; }
        if (const QString senha = m.value(QStringLiteral("password")); !senha.isEmpty()) { auto q = pedido(junto(sv, QStringLiteral("/ocs/v2.php/core/apppassword"))); q.setRawHeader("OCS-APIRequest", "true"); q.setRawHeader("Authorization", "Basic " + (login + QLatin1Char(':') + senha).toUtf8().toBase64()); auto *r = m_rede.deleteResource(q); connect(r, &QNetworkReply::finished, r, &QObject::deleteLater); }
        carteira(QStringLiteral("removeEntry"), {h, pasta, k, app});
    }
    chamar(QStringLiteral("org.kde.kpasswdserver6"), QStringLiteral("/modules/kpasswdserver"), QStringLiteral("org.kde.KPasswdServer"), QStringLiteral("removeAuthInfo"), {dav.host(), dav.scheme(), login});
    g.deleteGroup(); c.sync(); Q_EMIT mudou();
}
