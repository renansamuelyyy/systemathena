#include "pecas.h"
#include "forte.h"
#include <QDir>
#include <QFile>
#include <QProcess>
#include <QRegularExpression>
#include <QStandardPaths>
#include <QStorageInfo>
#include <QTemporaryDir>

namespace
{
struct Saida {
    int codigo = -1;
    QByteArray out, err;
};
Saida rodar(const QString &prog, const QStringList &args, const QByteArray &entrada = {}, int espera = 60000)
{
    QProcess p;
    QProcessEnvironment amb = QProcessEnvironment::systemEnvironment();
    amb.insert(QStringLiteral("TPM2TOOLS_TCTI"), QStringLiteral("device:/dev/tpmrm0"));
    amb.insert(QStringLiteral("LC_ALL"), QStringLiteral("C"));
    p.setProcessEnvironment(amb);
    p.start(prog, args);
    if (!p.waitForStarted(5000)) return {};
    if (!entrada.isEmpty()) p.write(entrada);
    p.closeWriteChannel();
    if (!p.waitForFinished(espera)) { p.kill(); p.waitForFinished(2000); return {}; }
    return {p.exitStatus() == QProcess::NormalExit ? p.exitCode() : -1, p.readAllStandardOutput(), p.readAllStandardError()};
}
QString prog(const char *n) { return QStandardPaths::findExecutable(QString::fromLatin1(n)); }

// pasta temporária na memória (XDG_RUNTIME_DIR é tmpfs, só da pessoa); os arquivos somem no fim
struct Temp {
    QTemporaryDir dir{QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation) + QStringLiteral("/athena-tpm-XXXXXX")};
    QString f(const char *n) const { return dir.path() + QLatin1Char('/') + QLatin1String(n); }
    bool escrever(const char *n, const QByteArray &b) const
    {
        QFile a(f(n));
        if (!a.open(QIODevice::WriteOnly)) return false;
        a.setPermissions(QFileDevice::ReadOwner | QFileDevice::WriteOwner);
        return a.write(b) == b.size();
    }
    ~Temp()
    {
        // apaga escrevendo zeros por cima antes (é RAM, mas não custa)
        for (const QString &n : QDir(dir.path()).entryList(QDir::Files)) {
            QFile a(dir.path() + QLatin1Char('/') + n);
            if (a.open(QIODevice::ReadWrite)) { a.write(QByteArray(int(a.size()), '\0')); a.close(); }
        }
    }
};
}

namespace Tpm
{
bool presente() { return QFile::exists(QStringLiteral("/dev/tpmrm0")) && !prog("tpm2_unseal").isEmpty(); }

static bool primario(const Temp &t)
{
    // a chave primária do chip é sempre a mesma (mesmo modelo): não precisa guardar
    return rodar(prog("tpm2_createprimary"), {QStringLiteral("-Q"), QStringLiteral("-C"), QStringLiteral("o"), QStringLiteral("-g"), QStringLiteral("sha256"),
                                             QStringLiteral("-G"), QStringLiteral("ecc"), QStringLiteral("-c"), t.f("prim.ctx")})
               .codigo
           == 0;
}

bool selar(const QByteArray &auth, const QByteArray &segredo, QByteArray *pub, QByteArray *priv)
{
    if (!presente()) return false;
    Temp t;
    if (!t.dir.isValid() || !t.escrever("auth", auth) || !t.escrever("seg", segredo) || !primario(t)) return false;
    const Saida s = rodar(prog("tpm2_create"), {QStringLiteral("-Q"), QStringLiteral("-C"), t.f("prim.ctx"), QStringLiteral("-g"), QStringLiteral("sha256"),
                                                QStringLiteral("-u"), t.f("o.pub"), QStringLiteral("-r"), t.f("o.priv"), QStringLiteral("-i"), t.f("seg"),
                                                QStringLiteral("-p"), QStringLiteral("file:") + t.f("auth")});
    if (s.codigo != 0) return false;
    QFile a(t.f("o.pub")), b(t.f("o.priv"));
    if (!a.open(QIODevice::ReadOnly) || !b.open(QIODevice::ReadOnly)) return false;
    *pub = a.readAll();
    *priv = b.readAll();
    return !pub->isEmpty() && !priv->isEmpty();
}

bool abrir(const QByteArray &auth, const QByteArray &pub, const QByteArray &priv, QByteArray *segredo, bool *travado)
{
    *travado = false;
    if (!presente()) return false;
    Temp t;
    if (!t.dir.isValid() || !t.escrever("auth", auth) || !t.escrever("o.pub", pub) || !t.escrever("o.priv", priv) || !primario(t)) return false;
    if (rodar(prog("tpm2_load"), {QStringLiteral("-Q"), QStringLiteral("-C"), t.f("prim.ctx"), QStringLiteral("-u"), t.f("o.pub"), QStringLiteral("-r"),
                                  t.f("o.priv"), QStringLiteral("-c"), t.f("o.ctx")})
            .codigo
        != 0)
        return false;
    const Saida s = rodar(prog("tpm2_unseal"), {QStringLiteral("-c"), t.f("o.ctx"), QStringLiteral("-p"), QStringLiteral("file:") + t.f("auth")});
    if (s.codigo != 0) {
        *travado = s.err.contains("lockout") || s.err.contains("0x921");
        return false;
    }
    *segredo = s.out;
    return !segredo->isEmpty();
}

int tentativasRestantes()
{
    if (!presente()) return -1;
    const Saida s = rodar(prog("tpm2_getcap"), {QStringLiteral("properties-variable")});
    if (s.codigo != 0) return -1;
    auto valor = [&](const char *nome) -> int {
        const QRegularExpression re(QLatin1String(nome) + QStringLiteral(":\\s*(?:raw:\\s*)?(0x[0-9a-fA-F]+|\\d+)"));
        const auto m = re.match(QString::fromUtf8(s.out));
        if (!m.hasMatch()) return -1;
        bool ok;
        const int v = m.captured(1).toInt(&ok, 0);
        return ok ? v : -1;
    };
    const int cont = valor("TPM2_PT_LOCKOUT_COUNTER"), max = valor("TPM2_PT_MAX_AUTH_FAIL");
    return cont < 0 || max <= 0 ? -1 : std::max(0, max - cont);
}

void limitarTentativas()
{
    if (!presente()) return;
    rodar(prog("tpm2_dictionarylockout"), {QStringLiteral("-Q"), QStringLiteral("-s"), QStringLiteral("-n"), QStringLiteral("5"), QStringLiteral("-t"),
                                           QStringLiteral("600"), QStringLiteral("-l"), QStringLiteral("3600")});
}
}

namespace Fido
{
bool disponivel() { return !prog("fido2-assert").isEmpty() && !prog("fido2-token").isEmpty(); }

QStringList dispositivos()
{
    if (!disponivel()) return {};
    QStringList r;
    for (const QByteArray &l : rodar(prog("fido2-token"), {QStringLiteral("-L")}, {}, 8000).out.split('\n')) {
        const int i = l.indexOf(": ");
        if (i > 0) r << QString::fromUtf8(l.left(i));
    }
    return r;
}

QString nome(const QString &dispositivo)
{
    for (const QByteArray &l : rodar(prog("fido2-token"), {QStringLiteral("-L")}, {}, 8000).out.split('\n'))
        if (l.startsWith(dispositivo.toUtf8() + ": ")) {
            // "/dev/hidraw3: vendor=0x1050, product=0x0407 (Yubico YubiKey OTP+FIDO+CCID)"
            const int a = l.indexOf('('), b = l.lastIndexOf(')');
            if (a > 0 && b > a) return QString::fromUtf8(l.mid(a + 1, b - a - 1));
        }
    return QStringLiteral("Chave de segurança");
}

static const QByteArray RP = "athena.cofre";

bool criar(const QString &dispositivo, QByteArray *credencial)
{
    const QByteArray entrada = Forte::aleatorio(32).toBase64() + '\n' + RP + "\ncofre\n" + Forte::aleatorio(16).toBase64() + '\n';
    const Saida s = rodar(prog("fido2-cred"), {QStringLiteral("-M"), QStringLiteral("-h"), dispositivo}, entrada, 60000);
    if (s.codigo != 0) return false;
    // saída: hash, rp, formato, dados do autenticador, id da credencial, assinatura, certificado
    const QList<QByteArray> l = s.out.split('\n');
    if (l.size() < 5) return false;
    *credencial = QByteArray::fromBase64(l[4].trimmed());
    return !credencial->isEmpty();
}

bool segredo(const QString &dispositivo, const QByteArray &credencial, const QByteArray &sal, QByteArray *saida)
{
    const QByteArray entrada = Forte::aleatorio(32).toBase64() + '\n' + RP + '\n' + credencial.toBase64() + '\n' + sal.toBase64() + '\n';
    const Saida s = rodar(prog("fido2-assert"), {QStringLiteral("-G"), QStringLiteral("-h"), dispositivo}, entrada, 60000);
    if (s.codigo != 0) return false;
    // a última linha não vazia é o segredo (hmac-secret)
    QList<QByteArray> l = s.out.trimmed().split('\n');
    *saida = QByteArray::fromBase64(l.isEmpty() ? QByteArray() : l.last().trimmed());
    return saida->size() == 32;
}
}

namespace Pendrive
{
QVariantList montados()
{
    QVariantList r;
    for (const QStorageInfo &v : QStorageInfo::mountedVolumes()) {
        const QString raiz = v.rootPath();
        if (!v.isValid() || !v.isReady() || v.isReadOnly()) continue;
        if (!raiz.startsWith(QLatin1String("/run/media/")) && !raiz.startsWith(QLatin1String("/media/"))) continue;
        QString nome = v.displayName();
        if (nome.isEmpty() || nome == raiz) nome = QDir(raiz).dirName();
        r.append(QVariantMap{{QStringLiteral("raiz"), raiz}, {QStringLiteral("nome"), nome}, {QStringLiteral("tamanho"), double(v.bytesTotal())}});
    }
    return r;
}

QString arquivoChave(const QString &raiz, const QString &cofre, const QString &chave)
{
    return raiz + QStringLiteral("/.athena-cofre/") + cofre + QLatin1Char('-') + chave + QStringLiteral(".chave");
}
}
