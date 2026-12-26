#include "conta.h"
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDir>
#include <QFile>
#include <QSet>
#include <cmath>
#include <pwd.h>
#include <unistd.h>

bool Conta::temSenha() const
{
    QProcess p; p.start(QStringLiteral("passwd"), {QStringLiteral("-S")}); p.waitForFinished(3000);
    return QString::fromUtf8(p.readAllStandardOutput()).section(QLatin1Char(' '), 1, 1) != QLatin1String("NP");
}
bool Conta::discoTrancado() const
{
    for (const QString &d : QDir(QStringLiteral("/sys/block")).entryList({QStringLiteral("dm-*")}, QDir::Dirs)) { QFile f(QStringLiteral("/sys/block/") + d + QStringLiteral("/dm/uuid")); if (f.open(QIODevice::ReadOnly) && f.readAll().startsWith("CRYPT-LUKS")) return true; }
    return false;
}
// conta quantas tentativas alguém precisaria: tamanho, variedade, sem dar crédito para repetição, sequência, nome da conta e senhas muito usadas
int Conta::forca(const QString &s) const
{
    if (s.isEmpty()) return 0;
    static const QSet<QString> comuns{QStringLiteral("123456"), QStringLiteral("senha"), QStringLiteral("password"), QStringLiteral("qwerty"), QStringLiteral("brasil"), QStringLiteral("admin"), QStringLiteral("athena"), QStringLiteral("abc123"), QStringLiteral("iloveyou"), QStringLiteral("teamo"), QStringLiteral("flamengo"), QStringLiteral("corinthians"), QStringLiteral("palmeiras"), QStringLiteral("saopaulo"), QStringLiteral("jesus"), QStringLiteral("familia"), QStringLiteral("linda"), QStringLiteral("gabriel"), QStringLiteral("dragon"), QStringLiteral("monkey"), QStringLiteral("letmein"), QStringLiteral("asdfgh"), QStringLiteral("zxcvbn")};
    QString b = s.toLower(); const passwd *u = getpwuid(getuid());
    QStringList tirar(comuns.cbegin(), comuns.cend()); if (u) { tirar << QString::fromLocal8Bit(u->pw_name).toLower(); for (const QString &n : QString::fromUtf8(u->pw_gecos).section(QLatin1Char(','), 0, 0).toLower().split(QLatin1Char(' '))) if (n.size() > 2) tirar << n; }
    double extra = 0; for (const QString &t : std::as_const(tirar)) if (b.contains(t)) { b.replace(t, QString(QChar(1))); extra += 6; }
    static const QString filas[] = {QStringLiteral("abcdefghijklmnopqrstuvwxyz"), QStringLiteral("01234567890"), QStringLiteral("qwertyuiop"), QStringLiteral("asdfghjklç"), QStringLiteral("zxcvbnm")};
    double valem = 0; for (int i = 0; i < b.size(); ++i) { bool barato = i > 0 && b[i] == b[i - 1]; if (i > 0) for (const QString &f : filas) { const auto p = f.indexOf(b[i - 1]); if (p >= 0 && ((p + 1 < f.size() && f[p + 1] == b[i]) || (p > 0 && f[p - 1] == b[i]))) barato = true; } valem += barato ? .25 : 1; }
    int tipos = 0; bool mi = false, ma = false, nu = false, si = false; for (const QChar c : s) { if (c.isDigit()) nu = true; else if (c.isUpper()) ma = true; else if (c.isLetter()) mi = true; else si = true; } tipos = (mi ? 26 : 0) + (ma ? 26 : 0) + (nu ? 10 : 0) + (si ? 30 : 0);
    const double bits = valem * std::log2(std::max(tipos, 2)) * .85 + extra;
    return bits < 22 ? 1 : bits < 36 ? 2 : bits < 50 ? 3 : bits < 75 ? 4 : 5;
}
void Conta::mudar(const QString &agora, const QString &nova)
{
    if (m_indo) return; m_indo = true; const bool tinha = temSenha();
    auto *p = new QProcess(this); auto e = QProcessEnvironment::systemEnvironment(); e.insert(QStringLiteral("LC_ALL"), QStringLiteral("C.UTF-8")); p->setProcessEnvironment(e); p->setProcessChannelMode(QProcess::MergedChannels);
    connect(p, &QProcess::errorOccurred, this, [this, p](QProcess::ProcessError q) { if (q != QProcess::FailedToStart) return; p->deleteLater(); m_indo = false; Q_EMIT mudou(QStringLiteral("nova"), QStringLiteral("O sistema não conseguiu mudar a senha")); });
    connect(p, &QProcess::finished, this, [this, p](int c, QProcess::ExitStatus s) {
        const QString t = QString::fromUtf8(p->readAll()); p->deleteLater(); m_indo = false;
        if (s == QProcess::NormalExit && c == 0) {
            // na Athena do pendrive, daqui para a frente a tela de bloqueio e a Loja passam a pedir a senha
            if (QFile::exists(QStringLiteral("/etc/athena/ao-vivo"))) { auto m = QDBusMessage::createMethodCall(QStringLiteral("org.athena.Seguranca"), QStringLiteral("/org/athena/Seguranca"), QStringLiteral("org.athena.Seguranca1"), QStringLiteral("Ajustar")); m << QStringLiteral("senhaAoVivo") << QStringLiteral("sim"); QDBusConnection::systemBus().call(m, QDBus::Block, 10000); }
            Q_EMIT mudou({}, {}); return;
        }
        if (!t.contains(QLatin1String("New password"))) { Q_EMIT mudou(QStringLiteral("agora"), QStringLiteral("Não é a senha de agora")); return; }
        QString q = QStringLiteral("O sistema não aceitou essa senha. Tente uma mais longa");
        if (t.contains(QLatin1String("longer"))) q = QStringLiteral("Muito curta. Use 6 letras ou mais"); else if (t.contains(QLatin1String("too similar")) || t.contains(QLatin1String("case changes only"))) q = QStringLiteral("Parecida demais com a senha de agora"); else if (t.contains(QLatin1String("unchanged")) && t.contains(QLatin1String("has not been changed"))) q = QStringLiteral("É igual à senha de agora"); else if (t.contains(QLatin1String("too simple")) || t.contains(QLatin1String("palindrome"))) q = QStringLiteral("Simples demais. Misture letras e números, ou use várias palavras"); else if (t.contains(QLatin1String("wrapped"))) q = QStringLiteral("Parecida demais com a senha de agora");
        Q_EMIT mudou(QStringLiteral("nova"), q);
    });
    p->start(QStringLiteral("passwd"), QStringList{});
    QByteArray b; if (tinha) b = agora.toUtf8() + '\n'; b += nova.toUtf8() + '\n' + nova.toUtf8() + '\n';
    p->write(b); p->closeWriteChannel(); b.fill('\0');
}
