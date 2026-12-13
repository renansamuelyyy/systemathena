// Serviço do sistema dos cofres fortes (roda como root, só quando chamado; sai sozinho depois de 2 min parado).
//
// Faz só o que precisa de root: liga a área do arquivo do cofre a um dispositivo (losetup), abre o embaralhamento
// (dm-crypt "plain", AES-256-XTS, chave de 64 bytes recebida pelo D-Bus e passada pela entrada padrão), cria o sistema
// de arquivos na primeira vez e monta em ~/Cofres/<nome>; e o caminho de volta para trancar.
//
// Regras: quem chama precisa da autorização org.athena.cofre.usar (sessão ativa); o arquivo tem que ser um arquivo comum
// da própria pessoa, dentro da pasta pessoal dela; o ponto de montagem é sempre ~/Cofres/<nome>, sem atalhos (symlinks).
#include <QCoreApplication>
#include <QCryptographicHash>
#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusContext>
#include <QDBusMessage>
#include <QDBusMetaType>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QProcess>
#include <QThread>
#include <QElapsedTimer>
#include <QTimer>
#include <fcntl.h>
#include <openssl/crypto.h>
#include <pwd.h>
#include <sys/stat.h>
#include <unistd.h>

using MapaTexto = QMap<QString, QString>;
Q_DECLARE_METATYPE(MapaTexto)

namespace
{
constexpr quint64 MIB = 1024ull * 1024ull;

struct Resultado {
    int codigo = -1;
    QByteArray saida;
    QString falha;   // por que não rodou (não iniciou, passou do tempo, caiu)
    qint64 ms = 0;
};
Resultado rodar(const QString &prog, const QStringList &args, const QByteArray &entrada = {}, int espera = 120000)
{
    QElapsedTimer t;
    t.start();
    QProcess p;
    p.setProcessChannelMode(QProcess::MergedChannels);
    QProcessEnvironment amb;
    amb.insert(QStringLiteral("PATH"), QStringLiteral("/usr/sbin:/usr/bin:/sbin:/bin"));
    amb.insert(QStringLiteral("LC_ALL"), QStringLiteral("C"));
    p.setProcessEnvironment(amb);
    // o caminho certo varia entre versões (/usr/sbin, /sbin, /usr/bin); só procura em pastas do sistema
    QString exe = prog;
    QStringList argsReais = args;
    if (!QFileInfo(exe).isExecutable()) {
        exe.clear();
        const QString base = QFileInfo(prog).fileName();
        QStringList nomes{base};
        if (base == QLatin1String("mkfs.ext4")) nomes << QStringLiteral("mke2fs");
        for (const QString &nome : std::as_const(nomes)) {
            for (const char *d : {"/usr/sbin/", "/sbin/", "/usr/bin/", "/bin/"}) {
                const QString c = QLatin1String(d) + nome;
                if (QFileInfo(c).isExecutable()) { exe = c; break; }
            }
            if (!exe.isEmpty()) {
                if (nome == QLatin1String("mke2fs")) argsReais.prepend(QStringLiteral("ext4")), argsReais.prepend(QStringLiteral("-t"));
                break;
            }
        }
        if (exe.isEmpty()) exe = prog;
    }
    p.start(exe, argsReais);
    Resultado r;
    if (!p.waitForStarted(5000)) { r.falha = QStringLiteral("não iniciou: ") + p.errorString(); r.ms = t.elapsed(); return r; }
    if (!entrada.isEmpty()) p.write(entrada);
    p.closeWriteChannel();
    if (!p.waitForFinished(espera)) {
        r.falha = QStringLiteral("passou do tempo: ") + p.errorString();
        p.kill(); p.waitForFinished(2000);
        r.saida = p.readAll(); r.ms = t.elapsed();
        return r;
    }
    r.saida = p.readAll();
    r.ms = t.elapsed();
    if (p.exitStatus() == QProcess::NormalExit) r.codigo = p.exitCode();
    else r.falha = QStringLiteral("caiu: ") + p.errorString();
    return r;
}

bool nomeValido(const QString &n)
{
    if (n.isEmpty() || n.size() > 80 || n.startsWith(QLatin1Char('.')) || n.contains(QLatin1Char('/')) || n.contains(QChar(0))) return false;
    for (QChar c : n)
        if (c.unicode() < 32) return false;
    return true;
}

// diretório dono da pessoa, sem symlink (cria se faltar); devolve false se algo estiver estranho
bool pastaDaPessoa(const QString &caminho, uid_t uid, gid_t gid)
{
    struct stat st;
    const QByteArray c = QFile::encodeName(caminho);
    if (::lstat(c.constData(), &st) != 0) {
        if (::mkdir(c.constData(), 0700) != 0) return false;
        if (::lchown(c.constData(), uid, gid) != 0) return false;
        if (::lstat(c.constData(), &st) != 0) return false;
    }
    return S_ISDIR(st.st_mode) && !S_ISLNK(st.st_mode) && st.st_uid == uid;
}
}

class Servico : public QObject, protected QDBusContext
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.athena.Cofre1")
public:
    Servico()
    {
        m_parado.setSingleShot(true);
        m_parado.setInterval(120000);
        connect(&m_parado, &QTimer::timeout, qApp, &QCoreApplication::quit);
        m_parado.start();
    }

public Q_SLOTS:
    // abre [inicio, inicio+tamanho) do arquivo com a chave e monta em ~/Cofres/<nome> (formatar: só cria o sistema de
    // arquivos e fecha).
    // Devolve "" (aberto), "chave" (a chave não abre: não há sistema de arquivos ali) ou "erro: …"
    QString Abrir(const QString &arquivo, qulonglong inicio, qulonglong tamanho, const QByteArray &chave, const QString &nome, bool formatar)
    {
        m_parado.start();
        QByteArray k = chave;
        const QString r = abrir(arquivo, inicio, tamanho, k, nome, formatar);
        if (!k.isEmpty()) OPENSSL_cleanse(k.data(), size_t(k.size()));
        return r;
    }

    // tranca a área aberta deste arquivo; forcar = fecha à força os programas que estiverem usando a pasta
    QString Trancar(const QString &arquivo, qulonglong inicio, bool forcar)
    {
        m_parado.start();
        uid_t uid;
        QString erro;
        const QString real = conferirArquivo(arquivo, &uid, &erro);
        if (real.isEmpty()) return erro;
        return trancar(nomeMapa(uid, real, inicio), forcar);
    }

    // áreas abertas da pessoa: "arquivo|inicio|pasta"
    QStringList Abertos()
    {
        m_parado.start();
        uid_t uid;
        if (!quem(&uid)) return {};
        QStringList r;
        const QString pre = QStringLiteral("athena-cofre-%1-").arg(uid);
        for (auto it = m_abertos.cbegin(); it != m_abertos.cend(); ++it)
            if (it.key().startsWith(pre) && montadoEm(it.key()) != QString()) r << it.value();
        return r;
    }

private:
    QHash<QString, QString> m_abertos;   // nome do mapa -> "arquivo|inicio|pasta"
    QTimer m_parado;

    // uid de quem chamou + autorização do polkit
    bool quem(uid_t *uid)
    {
        if (!calledFromDBus()) return false;
        const QString remetente = message().service();
        auto u = connection().interface()->serviceUid(remetente);
        if (!u.isValid()) return false;
        *uid = u.value();
        if (*uid == 0) return true;
        QDBusMessage m = QDBusMessage::createMethodCall(QStringLiteral("org.freedesktop.PolicyKit1"), QStringLiteral("/org/freedesktop/PolicyKit1/Authority"),
                                                        QStringLiteral("org.freedesktop.PolicyKit1.Authority"), QStringLiteral("CheckAuthorization"));
        QDBusArgument sujeito;
        sujeito.beginStructure();
        sujeito << QStringLiteral("system-bus-name") << QVariantMap{{QStringLiteral("name"), remetente}};
        sujeito.endStructure();
        m << QVariant::fromValue(sujeito) << QStringLiteral("org.athena.cofre.usar") << QVariant::fromValue(MapaTexto()) << quint32(0) << QString();
        const QDBusMessage resp = QDBusConnection::systemBus().call(m, QDBus::Block, 30000);
        if (resp.type() != QDBusMessage::ReplyMessage || resp.arguments().isEmpty()) return false;
        const QDBusArgument a = resp.arguments().first().value<QDBusArgument>();
        bool autorizado = false, desafio = false;
        MapaTexto det;
        a.beginStructure();
        a >> autorizado >> desafio >> det;
        a.endStructure();
        return autorizado;
    }

    QString conferirArquivo(const QString &arquivo, uid_t *uid, QString *erro)
    {
        if (!quem(uid)) { *erro = QStringLiteral("erro: sem autorização"); return {}; }
        const passwd *pw = ::getpwuid(*uid);
        if (!pw) { *erro = QStringLiteral("erro: pessoa desconhecida"); return {}; }
        const QString casa = QFile::decodeName(pw->pw_dir);
        const QString real = QFileInfo(arquivo).canonicalFilePath();
        struct stat st;
        if (real.isEmpty() || !real.startsWith(casa + QLatin1Char('/')) || ::lstat(QFile::encodeName(real).constData(), &st) != 0 || !S_ISREG(st.st_mode)
            || st.st_uid != *uid || st.st_nlink != 1) {
            *erro = QStringLiteral("erro: arquivo do cofre inválido");
            return {};
        }
        return real;
    }

    static QString nomeMapa(uid_t uid, const QString &real, quint64 inicio)
    {
        const QByteArray h = QCryptographicHash::hash((real + QLatin1Char('|') + QString::number(inicio)).toUtf8(), QCryptographicHash::Sha256).toHex().left(16);
        return QStringLiteral("athena-cofre-%1-%2").arg(uid).arg(QString::fromLatin1(h));
    }

    static QString montadoEm(const QString &mapa)
    {
        QFile f(QStringLiteral("/proc/self/mounts"));
        if (!f.open(QIODevice::ReadOnly)) return {};
        const QString dev = QStringLiteral("/dev/mapper/") + mapa;
        for (const QByteArray &l : f.readAll().split('\n')) {
            const QList<QByteArray> c = l.split(' ');
            if (c.size() > 2 && QString::fromUtf8(c[0]) == dev) {
                QString p = QString::fromUtf8(c[1]);
                p.replace(QStringLiteral("\\040"), QStringLiteral(" "));
                return p;
            }
        }
        return {};
    }

    QString abrir(const QString &arquivo, quint64 inicio, quint64 tamanho, const QByteArray &chave, const QString &nome, bool formatar)
    {
        uid_t uid;
        QString erro;
        const QString real = conferirArquivo(arquivo, &uid, &erro);
        if (real.isEmpty()) return erro;
        if (chave.size() != 64) return QStringLiteral("erro: chave inválida");
        if (!nomeValido(nome)) return QStringLiteral("erro: nome inválido");
        if (inicio % MIB || tamanho % MIB || tamanho < 16 * MIB || inicio + tamanho > quint64(QFileInfo(real).size())) return QStringLiteral("erro: área inválida");
        const passwd *pw = ::getpwuid(uid);
        const QString casa = QFile::decodeName(pw->pw_dir);
        const gid_t gid = pw->pw_gid;
        const QString pastaCofres = casa + QStringLiteral("/Cofres"), ponto = pastaCofres + QLatin1Char('/') + nome;
        if (!pastaDaPessoa(pastaCofres, uid, gid) || !pastaDaPessoa(ponto, uid, gid)) return QStringLiteral("erro: pasta ~/Cofres");
        const QString mapa = nomeMapa(uid, real, inicio);
        if (!montadoEm(mapa).isEmpty()) return QString();   // já aberto

        // 1. o pedaço do arquivo vira um dispositivo
        const Resultado lo = rodar(QStringLiteral("/usr/sbin/losetup"),
                                   {QStringLiteral("--find"), QStringLiteral("--show"), QStringLiteral("--offset"), QString::number(inicio), QStringLiteral("--sizelimit"),
                                    QString::number(tamanho), QStringLiteral("--"), real});
        const QString loop = QString::fromUtf8(lo.saida).trimmed();
        if (lo.codigo != 0 || !loop.startsWith(QLatin1String("/dev/loop"))) return QStringLiteral("erro: losetup");
        // 2. o embaralhamento (sem cabeçalho); a chave entra pela entrada padrão, nunca na linha de comando
        const Resultado cs = rodar(QStringLiteral("/usr/sbin/cryptsetup"),
                                   {QStringLiteral("open"), QStringLiteral("--type"), QStringLiteral("plain"), QStringLiteral("--cipher"), QStringLiteral("aes-xts-plain64"),
                                    QStringLiteral("--key-size"), QStringLiteral("512"), QStringLiteral("--key-file=-"), QStringLiteral("--keyfile-size=64"),
                                    QStringLiteral("--batch-mode"), loop, mapa},
                                   chave);
        if (cs.codigo != 0) {
            rodar(QStringLiteral("/usr/sbin/losetup"), {QStringLiteral("-d"), loop});
            return QStringLiteral("erro: cryptsetup");
        }
        const QString dev = QStringLiteral("/dev/mapper/") + mapa;
        auto desfazer = [&] {
            rodar(QStringLiteral("/usr/sbin/cryptsetup"), {QStringLiteral("close"), mapa});
            rodar(QStringLiteral("/usr/sbin/losetup"), {QStringLiteral("-d"), loop});
        };
        // espera o dispositivo aparecer (o udev cria o nó em /dev/mapper)
        rodar(QStringLiteral("/usr/bin/udevadm"), {QStringLiteral("settle"), QStringLiteral("--timeout=10")});
        for (int i = 0; i < 50 && !QFileInfo::exists(dev); ++i) QThread::msleep(100);
        // 3. chave certa = existe um ext4 ali (com a chave errada só há ruído)
        const bool temExt4 = QString::fromUtf8(rodar(QStringLiteral("/usr/sbin/blkid"), {QStringLiteral("-p"), QStringLiteral("-o"), QStringLiteral("value"),
                                                                                     QStringLiteral("-s"), QStringLiteral("TYPE"), dev})
                                                   .saida)
                                 .trimmed()
                             == QLatin1String("ext4");
        if (!temExt4 && !formatar) { desfazer(); return QStringLiteral("chave"); }
        if (formatar) {
            if (temExt4) { desfazer(); return QStringLiteral("erro: já existe um cofre nesta área"); }
            const Resultado mk = rodar(QStringLiteral("/usr/sbin/mkfs.ext4"),
                                       {QStringLiteral("-q"), QStringLiteral("-F"), QStringLiteral("-m"), QStringLiteral("0"), QStringLiteral("-L"), QStringLiteral("Cofre"),
                                        QStringLiteral("-E"), QStringLiteral("root_owner=%1:%2,nodiscard").arg(uid).arg(gid), dev},
                                       {}, 600000);
            if (mk.codigo != 0) {
                desfazer();
                const QString detalhe = QString::fromUtf8(mk.saida).simplified().right(300);
                qWarning("athena-cofre: mkfs falhou (%d): %s", mk.codigo, qPrintable(detalhe));
                return QStringLiteral("erro: mkfs (%1, %2 ms, %3) %4").arg(mk.codigo).arg(mk.ms).arg(mk.falha, detalhe);
            }
            // formatar só prepara: fecha de novo (quem chamou abre em seguida, se quiser)
            desfazer();
            return QString();
        }
        // 4. monta na pasta da pessoa (sem programas com privilégio, sem dispositivos)
        const Resultado mo = rodar(QStringLiteral("/usr/bin/mount"),
                                   {QStringLiteral("-t"), QStringLiteral("ext4"), QStringLiteral("-o"), QStringLiteral("nosuid,nodev,noatime,nodiscard"), dev, ponto});
        if (mo.codigo != 0) {
            desfazer();
            const QString detalhe = QString::fromUtf8(mo.saida).simplified().right(300);
            qWarning("athena-cofre: mount falhou (%d): %s", mo.codigo, qPrintable(detalhe));
            return QStringLiteral("erro: mount (%1) %2").arg(mo.codigo).arg(detalhe);
        }
        m_abertos.insert(mapa, real + QLatin1Char('|') + QString::number(inicio) + QLatin1Char('|') + ponto);
        return QString();
    }

    QString trancar(const QString &mapa, bool forcar)
    {
        const QString ponto = montadoEm(mapa);
        if (!ponto.isEmpty()) {
            Resultado um = rodar(QStringLiteral("/usr/bin/umount"), {ponto});
            if (um.codigo != 0 && forcar) {
                // programas com arquivo do cofre aberto: pede para fechar, depois fecha à força
                rodar(QStringLiteral("/usr/bin/fuser"), {QStringLiteral("-k"), QStringLiteral("-TERM"), QStringLiteral("-m"), ponto});
                QThread::msleep(1500);
                rodar(QStringLiteral("/usr/bin/fuser"), {QStringLiteral("-k"), QStringLiteral("-KILL"), QStringLiteral("-m"), ponto});
                QThread::msleep(500);
                um = rodar(QStringLiteral("/usr/bin/umount"), {ponto});
            }
            if (um.codigo != 0) return QStringLiteral("ocupado");
        }
        // o dispositivo que está por baixo (para soltar depois de fechar)
        QString loop;
        for (const QByteArray &l : rodar(QStringLiteral("/usr/sbin/cryptsetup"), {QStringLiteral("status"), mapa}).saida.split('\n')) {
            const QByteArray t = l.trimmed();
            if (t.startsWith("device:")) loop = QString::fromUtf8(t.mid(7)).trimmed();
        }
        if (QFile::exists(QStringLiteral("/dev/mapper/") + mapa) && rodar(QStringLiteral("/usr/sbin/cryptsetup"), {QStringLiteral("close"), mapa}).codigo != 0)
            return QStringLiteral("erro: cryptsetup close");
        if (loop.startsWith(QLatin1String("/dev/loop"))) rodar(QStringLiteral("/usr/sbin/losetup"), {QStringLiteral("-d"), loop});
        m_abertos.remove(mapa);
        return QString();
    }
};

int main(int argc, char **argv)
{
    QCoreApplication app(argc, argv);
    qDBusRegisterMetaType<MapaTexto>();
    if (::geteuid() != 0) { qWarning("athena-cofre-sistema: precisa rodar como root"); return 1; }
    ::umask(077);
    Servico s;
    QDBusConnection bus = QDBusConnection::systemBus();
    if (!bus.registerObject(QStringLiteral("/org/athena/Cofre"), &s, QDBusConnection::ExportAllSlots)) return 1;
    if (!bus.registerService(QStringLiteral("org.athena.Cofre"))) return 1;
    return app.exec();
}

#include "sistema.moc"
