#pragma once
// Wi-Fi de escola ou trabalho (802.1X: cada pessoa com o seu usuário). A janela é a "Entrar na eduroam" (athena-dialogo trabalho);
// aqui o que ela responde vira os ajustes do NetworkManager, e o contrário. A senha vai direto para o NetworkManager, que guarda
// no arquivo dele (só o administrador lê). O certificado escolhido é copiado para uma pasta da Athena: apagar o de Downloads não
// derruba o Wi-Fi.
#include "entrar_wifi.h"
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonDocument>
#include <QJsonObject>
#include <QProcess>
#include <QRegularExpression>
#include <QStandardPaths>
#include <QUrl>

namespace EntrarTrabalho {
using EntrarWifi::Partes;
inline QString SEG() { return QStringLiteral("802-11-wireless-security"); }
inline QString EMP() { return QStringLiteral("802-1x"); }
inline QByteArray endereco(const QString &c) { return c.isEmpty() ? QByteArray() : QByteArray("file://") + QFile::encodeName(c) + '\0'; }
inline QString caminho(const QVariant &v) { QByteArray b = v.toByteArray(); while (b.endsWith('\0')) b.chop(1); return b.startsWith("file://") ? QFile::decodeName(b.mid(7)) : QString(); }
inline QString guardar(const QString &de, const QString &rede, const char *qual)
{
    const QString d = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + QStringLiteral("/athena/certificados"); if (de.isEmpty() || de.startsWith(d + QLatin1Char('/'))) return de;
    QDir().mkpath(d); QFile::setPermissions(d, QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner);
    const QString para = d + QLatin1Char('/') + QString(rede).replace(QRegularExpression(QStringLiteral("[^\\w.-]+"), QRegularExpression::UseUnicodePropertiesOption), QStringLiteral("_")) + QLatin1Char('-') + QLatin1String(qual) + QLatin1Char('.') + QFileInfo(de).suffix().toLower();
    QFile a(de), b(para); if (!a.open(QIODevice::ReadOnly) || !b.open(QIODevice::WriteOnly | QIODevice::Truncate)) return de;
    b.setPermissions(QFile::ReadOwner | QFile::WriteOwner); b.write(a.readAll()); return para;
}
// o que a janela respondeu → a parte 802-1x da conexão
inline QVariantMap ajustes(const QJsonObject &r, const QString &rede)
{
    const auto t = [&r](const char *k) { return r.value(QLatin1String(k)).toString(); }; const QString m = t("metodo"), ca = guardar(t("ca"), rede, "escola"), meu = guardar(t("meu"), rede, "meu");
    QVariantMap v{{QStringLiteral("eap"), QStringList{m.isEmpty() ? QStringLiteral("peap") : m}}, {QStringLiteral("identity"), t("usuario")}};
    const auto por = [&v](const char *k, const QVariant &x) { if (!x.toByteArray().isEmpty()) v.insert(QLatin1String(k), x); };
    if (m == QLatin1String("tls")) { por("client-cert", endereco(meu)); por("private-key", endereco(meu)); v.insert(QStringLiteral("private-key-password"), t("senha")); } else v.insert(QStringLiteral("password"), t("senha"));
    por("phase2-auth", t("fase2")); por("anonymous-identity", t("anonimo")); por("ca-cert", endereco(ca)); por("domain-suffix-match", t("servidor"));
    if (ca.isEmpty() && !t("servidor").isEmpty()) v.insert(QStringLiteral("system-ca-certs"), true);        // só o nome do servidor: confere pelos certificados do sistema
    return v;
}
// a conexão guardada → o que a janela mostra (sem a senha)
inline QJsonObject daConexao(const Partes &c, const QString &nome)
{
    const QVariantMap v = c.value(EMP()); const auto t = [&v](const char *k) { return v.value(QLatin1String(k)).toString(); };
    return {{QStringLiteral("nome"), nome}, {QStringLiteral("usuario"), t("identity")}, {QStringLiteral("metodo"), v.value(QStringLiteral("eap")).toStringList().value(0)}, {QStringLiteral("fase2"), t("phase2-auth").isEmpty() ? t("phase2-autheap") : t("phase2-auth")},
            {QStringLiteral("ca"), caminho(v.value(QStringLiteral("ca-cert")))}, {QStringLiteral("meu"), caminho(v.value(QStringLiteral("private-key")))}, {QStringLiteral("servidor"), t("domain-suffix-match")}, {QStringLiteral("anonimo"), t("anonymous-identity")}};
}
// rede nova: pergunta e entra. Se o NetworkManager não aceitar os ajustes (certificado que não serve), pergunta de novo com o motivo
inline void entrar(QObject *dono, const QString &placa, const QString &antena, const QString &nome, bool escondida = false, QJsonObject pedido = {})
{
    static bool aberta = false; if (aberta) return; aberta = true;
    qDBusRegisterMetaType<Partes>(); pedido[QStringLiteral("nome")] = nome;
    auto *p = new QProcess(dono); p->setProcessChannelMode(QProcess::ForwardedErrorChannel);
    QObject::connect(p, &QProcess::errorOccurred, dono, [p](QProcess::ProcessError e) { if (e == QProcess::FailedToStart) { aberta = false; p->deleteLater(); } });
    QObject::connect(p, &QProcess::finished, dono, [=] {
        aberta = false; p->deleteLater(); QJsonObject r = QJsonDocument::fromJson(p->readAllStandardOutput()).object(); if (!r.value(QStringLiteral("ok")).toBool()) return;
        Partes c{{QStringLiteral("connection"), {{QStringLiteral("id"), nome}, {QStringLiteral("type"), QStringLiteral("802-11-wireless")}}}, {SEG(), {{QStringLiteral("key-mgmt"), QStringLiteral("wpa-eap")}}}, {EMP(), ajustes(r, nome)}};
        if (escondida) c.insert(QStringLiteral("802-11-wireless"), {{QStringLiteral("ssid"), nome.toUtf8()}, {QStringLiteral("hidden"), true}});
        auto m = QDBusMessage::createMethodCall(QStringLiteral("org.freedesktop.NetworkManager"), QStringLiteral("/org/freedesktop/NetworkManager"), QStringLiteral("org.freedesktop.NetworkManager"), QStringLiteral("AddAndActivateConnection"));
        m << QVariant::fromValue(c) << QVariant::fromValue(QDBusObjectPath(placa)) << QVariant::fromValue(QDBusObjectPath(antena.isEmpty() ? QStringLiteral("/") : antena));
        auto *w = new QDBusPendingCallWatcher(QDBusConnection::systemBus().asyncCall(m, 30000), dono);
        QObject::connect(w, &QDBusPendingCallWatcher::finished, dono, [=] {
            w->deleteLater(); const QDBusMessage q = w->reply(); if (q.type() != QDBusMessage::ErrorMessage) return;
            qWarning("wifi: %s", qPrintable(q.errorMessage())); QJsonObject de = r; de.remove(QStringLiteral("senha")); de.remove(QStringLiteral("ok"));
            de[QStringLiteral("erro")] = r.value(QStringLiteral("metodo")).toString() == QLatin1String("tls") ? QStringLiteral("Esse certificado não abriu. Confira o arquivo e a senha dele") : !r.value(QStringLiteral("ca")).toString().isEmpty() ? QStringLiteral("O certificado da escola não serviu. Confira o arquivo") : QStringLiteral("O computador não conseguiu usar esses dados. Chegue mais perto e tente de novo");
            entrar(dono, placa, antena, nome, escondida, de);
        });
    });
    p->start(QStringLiteral("/usr/libexec/athena/athena-dialogo"), {QStringLiteral("trabalho")}); p->write(QJsonDocument(pedido).toJson(QJsonDocument::Compact)); p->closeWriteChannel();
}
}
