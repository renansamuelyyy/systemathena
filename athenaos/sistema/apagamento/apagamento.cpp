// Serviço do sistema do Apagamento seguro de discos (Unidades › Apagar com segurança). Roda como root, só quando
// chamado; sai sozinho depois de 2 min parado (nunca no meio de um apagamento).
//
// Segue o NIST SP 800-88 Rev. 2: descobre o que o disco aceita e usa o comando do próprio disco quando ele existe
// (Purgar: Sanitize do NVMe — criptográfico, por blocos ou sobrescrita —, Format NVM criptográfico, ATA Secure Erase
// avançado/normal) ou cobre o disco inteiro com dados aleatórios (Limpar). Depois confere lendo pedaços espalhados
// pelo disco inteiro e devolve o relatório (o app guarda em PDF).
//
// Regras: quem chama precisa da autorização org.athena.discos.apagar (sessão ativa) e da senha dela (conferida aqui
// pelo PAM, nunca guardada); o disco tem que ser um disco inteiro, sem nada montado e sem ser o disco do sistema.
#include <QCoreApplication>
#include <QCryptographicHash>
#include <QDateTime>
#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusContext>
#include <QDBusMessage>
#include <QDBusMetaType>
#include <QElapsedTimer>
#include <QFile>
#include <QDir>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QProcess>
#include <QRegularExpression>
#include <QTimer>
#include <atomic>
#include <fcntl.h>
#include <linux/fs.h>
#include <pwd.h>
#include <security/pam_appl.h>
#include <sys/ioctl.h>
#include <sys/random.h>
#include <sys/stat.h>
#include <thread>
#include <unistd.h>

using MapaTexto = QMap<QString, QString>;
Q_DECLARE_METATYPE(MapaTexto)

namespace
{
struct Resultado {
    int codigo = -1;
    QByteArray saida;
};
Resultado rodar(const QString &prog, const QStringList &args, int espera = 120000, const QByteArray &entrada = {})
{
    QString exe;
    for (const char *d : {"/usr/sbin/", "/sbin/", "/usr/bin/", "/bin/"})
        if (QFileInfo(QLatin1String(d) + prog).isExecutable()) { exe = QLatin1String(d) + prog; break; }
    if (exe.isEmpty()) return {};
    QProcess p;
    p.setProcessChannelMode(QProcess::MergedChannels);
    QProcessEnvironment amb;
    amb.insert(QStringLiteral("PATH"), QStringLiteral("/usr/sbin:/usr/bin:/sbin:/bin"));
    amb.insert(QStringLiteral("LC_ALL"), QStringLiteral("C"));
    p.setProcessEnvironment(amb);
    p.start(exe, args);
    if (!p.waitForStarted(5000)) return {};
    if (!entrada.isEmpty()) p.write(entrada);
    p.closeWriteChannel();
    if (!p.waitForFinished(espera)) { p.kill(); p.waitForFinished(2000); return {-1, p.readAll()}; }
    return {p.exitStatus() == QProcess::NormalExit ? p.exitCode() : -1, p.readAll()};
}

// ── PAM: confere a senha da pessoa (o serviço "athena-apagamento" usa as regras normais de senha) ──
struct Conversa {
    QByteArray senha;
};
int conversar(int n, const struct pam_message **msg, struct pam_response **resp, void *dados)
{
    auto *c = static_cast<Conversa *>(dados);
    auto *r = static_cast<pam_response *>(calloc(size_t(n), sizeof(pam_response)));
    if (!r) return PAM_BUF_ERR;
    for (int i = 0; i < n; ++i)
        if (msg[i]->msg_style == PAM_PROMPT_ECHO_OFF || msg[i]->msg_style == PAM_PROMPT_ECHO_ON) r[i].resp = strdup(c->senha.constData());
    *resp = r;
    return PAM_SUCCESS;
}
bool senhaCerta(const QString &usuario, const QString &senha)
{
    Conversa c{senha.toUtf8()};
    const pam_conv conv{conversar, &c};
    pam_handle_t *h = nullptr;
    if (pam_start("athena-apagamento", usuario.toUtf8().constData(), &conv, &h) != PAM_SUCCESS) return false;
    const int a = pam_authenticate(h, PAM_DISALLOW_NULL_AUTHTOK);
    const int b = a == PAM_SUCCESS ? pam_acct_mgmt(h, 0) : a;
    pam_end(h, b);
    c.senha.fill('\0');
    return a == PAM_SUCCESS && b == PAM_SUCCESS;
}

// ── gerador para a sobrescrita (cada bloco de 4 KiB tem a sua semente: dá para conferir depois sem guardar nada) ──
inline quint64 misturar(quint64 x)
{
    x += 0x9e3779b97f4a7c15ull;
    x = (x ^ (x >> 30)) * 0xbf58476d1ce4e5b9ull;
    x = (x ^ (x >> 27)) * 0x94d049bb133111ebull;
    return x ^ (x >> 31);
}
void blocoAleatorio(quint64 semente, quint64 bloco, unsigned char *saida)
{
    quint64 s = misturar(semente ^ (bloco * 0xd1342543de82ef95ull));
    for (int i = 0; i < 4096; i += 8) {
        s = misturar(s);
        memcpy(saida + i, &s, 8);
    }
}

QString senhaGuardada(const QString &serie)
{
    QString n = serie;
    n.replace(QRegularExpression(QStringLiteral("[^A-Za-z0-9_-]")), QStringLiteral("_"));
    return QStringLiteral("/var/lib/athena/apagamento/") + (n.isEmpty() ? QStringLiteral("sem-serie") : n) + QStringLiteral(".senha");
}

QString nomeDoComputador()
{
    char n[256] = {};
    ::gethostname(n, sizeof n - 1);
    return QString::fromLocal8Bit(n);
}

bool soZeros(const unsigned char *b, int n, unsigned char valor)
{
    for (int i = 0; i < n; ++i)
        if (b[i] != valor) return false;
    return true;
}
}

class Servico : public QObject, protected QDBusContext
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.athena.Apagamento1")
public:
    Servico()
    {
        m_parado.setSingleShot(true);
        m_parado.setInterval(120000);
        connect(&m_parado, &QTimer::timeout, this, [] { if (!s_trabalhando) QCoreApplication::quit(); });
        m_parado.start();
    }

Q_SIGNALS:
    void Progresso(const QString &dispositivo, const QString &etapa, int porcento);
    void Terminou(const QString &dispositivo, bool ok, const QString &relatorio);

public Q_SLOTS:
    // o que o disco aceita (JSON): modelo, série, tamanho, tipo, sistema, montado, metodos[{id, nome, categoria, recomendado}]
    QString Capacidades(const QString &dispositivo)
    {
        m_parado.start();
        uid_t uid;
        if (!quem(&uid)) return QStringLiteral("{\"erro\":\"sem autorização\"}");
        const QString dev = discoValido(dispositivo);
        if (dev.isEmpty()) return QStringLiteral("{\"erro\":\"disco inválido\"}");
        return QString::fromUtf8(QJsonDocument(capacidades(dev)).toJson(QJsonDocument::Compact));
    }

    // começa o apagamento em segundo plano. "" = começou; "senha" = senha errada; "erro: …"
    QString Comecar(const QString &dispositivo, const QString &metodo, bool conferir, const QString &senha)
    {
        m_parado.start();
        uid_t uid;
        if (!quem(&uid)) return QStringLiteral("erro: sem autorização");
        if (s_trabalhando) return QStringLiteral("erro: já tem um apagamento em andamento");
        const passwd *pw = ::getpwuid(uid);
        if (!pw || !senhaCerta(QString::fromLocal8Bit(pw->pw_name), senha)) return QStringLiteral("senha");
        const QString dev = discoValido(dispositivo);
        if (dev.isEmpty()) return QStringLiteral("erro: disco inválido");
        const QJsonObject cap = capacidades(dev);
        if (cap.value(QStringLiteral("sistema")).toBool()) return QStringLiteral("erro: é o disco do sistema");
        if (cap.value(QStringLiteral("montado")).toBool()) return QStringLiteral("erro: o disco está aberto (ejete as partições antes)");
        bool aceito = false;
        for (const QJsonValue &m : cap.value(QStringLiteral("metodos")).toArray())
            if (m.toObject().value(QStringLiteral("id")).toString() == metodo) aceito = true;
        if (!aceito) return QStringLiteral("erro: este disco não aceita esse modo");
        s_trabalhando = true;
        const QString operador = QString::fromLocal8Bit(pw->pw_name);
        std::thread([this, dev, metodo, conferir, cap, operador] { trabalhar(dev, metodo, conferir, cap, operador); }).detach();
        return QString();
    }

    bool Trabalhando() { m_parado.start(); return s_trabalhando; }

    // o relatório do último apagamento (para quem abriu a janela depois, ou perdeu o sinal)
    QString UltimoRelatorio()
    {
        m_parado.start();
        uid_t uid;
        return quem(&uid) ? m_ultimo : QString();
    }

private:
    QTimer m_parado;
    QString m_ultimo;
    static inline std::atomic<bool> s_trabalhando{false};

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
        m << QVariant::fromValue(sujeito) << QStringLiteral("org.athena.discos.apagar") << QVariant::fromValue(MapaTexto()) << quint32(0) << QString();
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

    // só /dev/sdX, /dev/vdX, /dev/nvmeNnM, /dev/mmcblkN (disco inteiro, sem partição)
    static QString discoValido(const QString &d)
    {
        static const QRegularExpression ok(QStringLiteral("^/dev/(sd[a-z]{1,2}|vd[a-z]{1,2}|nvme[0-9]+n[0-9]+|mmcblk[0-9]+)$"));
        if (!ok.match(d).hasMatch()) return {};
        struct stat st;
        if (::stat(QFile::encodeName(d).constData(), &st) != 0 || !S_ISBLK(st.st_mode)) return {};
        return d;
    }

    static QJsonObject lsblk(const QString &dev)
    {
        const Resultado r = rodar(QStringLiteral("lsblk"), {QStringLiteral("-J"), QStringLiteral("-b"), QStringLiteral("-o"),
                                                            QStringLiteral("NAME,PATH,SIZE,MODEL,SERIAL,TRAN,ROTA,RM,MOUNTPOINTS,FSTYPE,TYPE"), dev});
        const QJsonArray l = QJsonDocument::fromJson(r.saida).object().value(QStringLiteral("blockdevices")).toArray();
        return l.isEmpty() ? QJsonObject() : l.first().toObject();
    }

    // o disco tem a raiz do sistema, /boot, /home ou troca ligada?
    static void usoDoDisco(const QJsonObject &no, bool *montado, bool *sistema)
    {
        for (const QJsonValue &m : no.value(QStringLiteral("mountpoints")).toArray()) {
            const QString p = m.toString();
            if (p.isEmpty()) continue;
            *montado = true;
            if (p == QLatin1String("/") || p.startsWith(QLatin1String("/boot")) || p == QLatin1String("/home") || p == QLatin1String("/usr")
                || p == QLatin1String("/var") || p == QLatin1String("[SWAP]"))
                *sistema = true;
        }
        for (const QJsonValue &c : no.value(QStringLiteral("children")).toArray()) usoDoDisco(c.toObject(), montado, sistema);
    }

    static QJsonObject capacidades(const QString &dev)
    {
        const QJsonObject b = lsblk(dev);
        bool montado = false, sistema = false;
        usoDoDisco(b, &montado, &sistema);
        const QString base = QFileInfo(dev).fileName();
        QJsonArray metodos;
        auto metodo = [&](const QString &id, const QString &nome, const QString &cat) {
            metodos.append(QJsonObject{{QStringLiteral("id"), id}, {QStringLiteral("nome"), nome}, {QStringLiteral("categoria"), cat}});
        };
        QJsonObject aceita;
        QString tipo = b.value(QStringLiteral("tran")).toString();
        if (base.startsWith(QLatin1String("nvme"))) {
            tipo = QStringLiteral("nvme");
            const QString ctrl = QStringLiteral("/dev/") + base.left(base.indexOf(QLatin1Char('n'), 4));
            const QJsonObject id = QJsonDocument::fromJson(rodar(QStringLiteral("nvme"), {QStringLiteral("id-ctrl"), ctrl, QStringLiteral("-o"), QStringLiteral("json")}).saida).object();
            const quint32 sanicap = quint32(id.value(QStringLiteral("sanicap")).toDouble());
            const quint32 oacs = quint32(id.value(QStringLiteral("oacs")).toDouble());
            const quint32 fna = quint32(id.value(QStringLiteral("fna")).toDouble());
            aceita.insert(QStringLiteral("sanitizeCriptografico"), bool(sanicap & 1));
            aceita.insert(QStringLiteral("sanitizeBlocos"), bool(sanicap & 2));
            aceita.insert(QStringLiteral("sanitizeSobrescrita"), bool(sanicap & 4));
            aceita.insert(QStringLiteral("formatar"), bool(oacs & 2));
            aceita.insert(QStringLiteral("formatarCriptografico"), bool(oacs & 2) && bool(fna & 4));
            if (sanicap & 1) metodo(QStringLiteral("nvme-sanitize-cripto"), QStringLiteral("Purgar · Sanitize criptográfico"), QStringLiteral("Purgar"));
            if (sanicap & 2) metodo(QStringLiteral("nvme-sanitize-blocos"), QStringLiteral("Purgar · Sanitize por blocos"), QStringLiteral("Purgar"));
            if ((oacs & 2) && (fna & 4)) metodo(QStringLiteral("nvme-formatar-cripto"), QStringLiteral("Purgar · Apagamento criptográfico"), QStringLiteral("Purgar"));
            if (sanicap & 4) metodo(QStringLiteral("nvme-sanitize-sobrescrever"), QStringLiteral("Purgar · Sanitize por sobrescrita"), QStringLiteral("Purgar"));
            if (oacs & 2) metodo(QStringLiteral("nvme-formatar"), QStringLiteral("Limpar · Format NVM"), QStringLiteral("Limpar"));
            aceita.insert(QStringLiteral("controlador"), ctrl);
        } else if (base.startsWith(QLatin1String("sd"))) {
            const QString t = QString::fromUtf8(rodar(QStringLiteral("hdparm"), {QStringLiteral("-I"), dev}, 30000).saida);
            const int i = t.indexOf(QLatin1String("Security:"));
            const QString seg = i >= 0 ? t.mid(i, 700) : QString();
            const bool suporta = seg.contains(QRegularExpression(QStringLiteral("^\\s+supported\\s*$"), QRegularExpression::MultilineOption));
            const bool avancado = suporta && seg.contains(QRegularExpression(QStringLiteral("^\\s+supported: enhanced erase"), QRegularExpression::MultilineOption));
            const bool congelado = seg.contains(QRegularExpression(QStringLiteral("^\\s+frozen\\s*$"), QRegularExpression::MultilineOption));
            bool travado = seg.contains(QRegularExpression(QStringLiteral("^\\s+locked\\s*$"), QRegularExpression::MultilineOption));
            const bool temSenha = QFile::exists(senhaGuardada(b.value(QStringLiteral("serial")).toString().trimmed()));
            if (travado && temSenha) travado = false;   // ficou travado no meio de um apagamento nosso: dá para retomar
            aceita.insert(QStringLiteral("retomar"), temSenha);
            aceita.insert(QStringLiteral("ataSecureErase"), suporta && !travado);
            aceita.insert(QStringLiteral("ataAvancado"), avancado && !travado);
            aceita.insert(QStringLiteral("ataCongelado"), congelado);
            const QRegularExpressionMatch tempo = QRegularExpression(QStringLiteral("(\\d+)min for ENHANCED SECURITY ERASE")).match(seg);
            const QRegularExpressionMatch tempoN = QRegularExpression(QStringLiteral("(\\d+)min for SECURITY ERASE")).match(seg);
            aceita.insert(QStringLiteral("minutosAvancado"), tempo.hasMatch() ? tempo.captured(1).toInt() : 0);
            aceita.insert(QStringLiteral("minutosNormal"), tempoN.hasMatch() ? tempoN.captured(1).toInt() : 0);
            if (avancado && !travado) metodo(QStringLiteral("ata-avancado"), QStringLiteral("Purgar · Secure Erase avançado"), QStringLiteral("Purgar"));
            if (suporta && !travado) metodo(QStringLiteral("ata-normal"), QStringLiteral("Purgar · Secure Erase"), QStringLiteral("Purgar"));
        }
        metodo(QStringLiteral("sobrescrever"), QStringLiteral("Limpar · Sobrescrever uma vez"), QStringLiteral("Limpar"));
        return {{QStringLiteral("dispositivo"), dev},
                {QStringLiteral("modelo"), b.value(QStringLiteral("model")).toString().trimmed()},
                {QStringLiteral("serie"), b.value(QStringLiteral("serial")).toString().trimmed()},
                {QStringLiteral("tamanho"), b.value(QStringLiteral("size")).toDouble()},
                {QStringLiteral("tipo"), tipo},
                {QStringLiteral("ssd"), !b.value(QStringLiteral("rota")).toBool()},
                {QStringLiteral("removivel"), b.value(QStringLiteral("rm")).toBool()},
                {QStringLiteral("montado"), montado},
                {QStringLiteral("sistema"), sistema},
                {QStringLiteral("aceita"), aceita},
                {QStringLiteral("metodos"), metodos}};
    }

    void avisar(const QString &dev, const QString &etapa, int pct)
    {
        QMetaObject::invokeMethod(this, [this, dev, etapa, pct] { Q_EMIT Progresso(dev, etapa, pct); }, Qt::QueuedConnection);
    }

    // amostras: blocos de 4 KiB espalhados pelo disco (sempre os mesmos para a mesma semente)
    static QList<quint64> amostras(quint64 blocos, quint64 semente, int n)
    {
        QList<quint64> l;
        for (int i = 0; i < n; ++i) l << misturar(semente + quint64(i) * 7919) % blocos;
        l << 0 << blocos - 1;   // o começo (tabela de partições) e o fim
        return l;
    }

    static bool lerBloco(int fd, quint64 bloco, unsigned char *buf) { return ::pread(fd, buf, 4096, off_t(bloco * 4096)) == 4096; }

    void trabalhar(const QString &dev, const QString &metodo, bool conferir, const QJsonObject &cap, const QString &operador)
    {
        const QDateTime inicio = QDateTime::currentDateTime();
        QElapsedTimer relogio;
        relogio.start();
        QString erro, ferramenta;
        const QByteArray caminho = QFile::encodeName(dev);
        quint64 bytes = 0;
        {
            const int fd = ::open(caminho.constData(), O_RDONLY | O_CLOEXEC);
            if (fd >= 0) { ::ioctl(fd, BLKGETSIZE64, &bytes); ::close(fd); }
        }
        const quint64 blocos = bytes / 4096;
        quint64 semente = 0;
        if (::getrandom(&semente, sizeof semente, 0) != sizeof semente) semente = quint64(QDateTime::currentMSecsSinceEpoch()) * 0x9e3779b97f4a7c15ull;
        unsigned char *buf = static_cast<unsigned char *>(aligned_alloc(4096, 4 * 1024 * 1024));
        // 1. antes: as impressões das amostras (para saber depois que tudo mudou)
        QList<quint64> pontos;
        QList<QByteArray> antes;
        if (conferir && blocos > 2) {
            avisar(dev, QStringLiteral("preparar"), 0);
            pontos = amostras(blocos, semente, 4094);
            const int fd = ::open(caminho.constData(), O_RDONLY | O_CLOEXEC);
            for (quint64 b : std::as_const(pontos)) {
                if (fd < 0 || !lerBloco(fd, b, buf)) { antes << QByteArray(); continue; }
                antes << QCryptographicHash::hash(QByteArrayView(reinterpret_cast<const char *>(buf), 4096), QCryptographicHash::Sha256);
            }
            if (fd >= 0) ::close(fd);
        }
        avisar(dev, QStringLiteral("apagar"), 0);
        // 2. apagar
        const QJsonObject aceita = cap.value(QStringLiteral("aceita")).toObject();
        if (metodo.startsWith(QLatin1String("nvme-"))) {
            const QString ctrl = aceita.value(QStringLiteral("controlador")).toString();
            if (metodo.startsWith(QLatin1String("nvme-sanitize"))) {
                const QString acao = metodo.endsWith(QLatin1String("cripto")) ? QStringLiteral("4") : metodo.endsWith(QLatin1String("blocos")) ? QStringLiteral("2") : QStringLiteral("3");
                ferramenta = QStringLiteral("nvme sanitize -a ") + acao;
                const Resultado r = rodar(QStringLiteral("nvme"), {QStringLiteral("sanitize"), ctrl, QStringLiteral("-a"), acao}, 60000);
                if (r.codigo != 0) erro = QStringLiteral("o disco recusou o Sanitize: ") + QString::fromUtf8(r.saida).simplified().right(200);
                // o disco trabalha sozinho; o progresso vem do registro de Sanitize (SPROG: 0–65535)
                for (int i = 0; erro.isEmpty() && i < 24 * 3600; ++i) {
                    const QJsonObject log = QJsonDocument::fromJson(rodar(QStringLiteral("nvme"), {QStringLiteral("sanitize-log"), ctrl, QStringLiteral("-o"), QStringLiteral("json")}).saida).object();
                    const QJsonObject x = log.isEmpty() ? log : log.value(log.keys().value(0)).toObject();
                    const int sprog = x.value(QStringLiteral("sprog")).toInt(65535);
                    const int sstat = x.value(QStringLiteral("sstat")).toInt() & 7;
                    avisar(dev, QStringLiteral("apagar"), qMin(99, int(qint64(sprog) * 100 / 65536)));
                    if (sstat == 1) break;                 // terminou com sucesso
                    if (sstat == 3) { erro = QStringLiteral("o Sanitize falhou no disco"); break; }
                    ::sleep(1);
                }
            } else {
                const QString ses = metodo.endsWith(QLatin1String("cripto")) ? QStringLiteral("2") : QStringLiteral("1");
                ferramenta = QStringLiteral("nvme format -s ") + ses;
                const Resultado r = rodar(QStringLiteral("nvme"), {QStringLiteral("format"), dev, QStringLiteral("-s"), ses, QStringLiteral("-f")}, 6 * 3600 * 1000);
                if (r.codigo != 0) erro = QStringLiteral("o disco recusou o Format: ") + QString::fromUtf8(r.saida).simplified().right(200);
            }
        } else if (metodo.startsWith(QLatin1String("ata-"))) {
            // congelado pela placa-mãe: um cochilo de poucos segundos libera (o disco volta "não congelado")
            if (aceita.value(QStringLiteral("ataCongelado")).toBool()) {
                avisar(dev, QStringLiteral("liberar"), 0);
                rodar(QStringLiteral("rtcwake"), {QStringLiteral("-m"), QStringLiteral("mem"), QStringLiteral("-s"), QStringLiteral("6")}, 60000);
                ::sleep(3);
            }
            // a senha temporária do disco fica guardada (só o root lê) até o fim: se a energia cair no meio, o disco
            // fica travado e é esta senha que destrava quando a pessoa começa de novo
            const QString guarda = senhaGuardada(cap.value(QStringLiteral("serie")).toString());
            QString s;
            {
                QFile g(guarda);
                if (g.open(QIODevice::ReadOnly)) s = QString::fromLatin1(g.readAll()).trimmed();
            }
            if (s.isEmpty()) {
                QByteArray senha(16, '\0');
                if (::getrandom(senha.data(), 16, 0) != 16) erro = QStringLiteral("sem números aleatórios");
                s = QString::fromLatin1(senha.toHex());
                QDir().mkpath(QFileInfo(guarda).absolutePath());
                QFile g(guarda);
                if (g.open(QIODevice::WriteOnly)) { g.write(s.toLatin1()); g.flush(); ::fsync(g.handle()); }
            }
            const bool avancado = metodo == QLatin1String("ata-avancado");
            ferramenta = avancado ? QStringLiteral("hdparm --security-erase-enhanced") : QStringLiteral("hdparm --security-erase");
            const int minutos = aceita.value(avancado ? QStringLiteral("minutosAvancado") : QStringLiteral("minutosNormal")).toInt();
            const Resultado p = rodar(QStringLiteral("hdparm"), {QStringLiteral("--user-master"), QStringLiteral("u"), QStringLiteral("--security-set-pass"), s, dev}, 60000);
            if (p.codigo != 0) erro = QStringLiteral("o disco não aceitou preparar o Secure Erase (talvez continue congelado)");
            else {
                std::atomic<bool> fim{false};
                std::thread contador([&] {   // o disco não conta o progresso: estimativa pelo tempo que ele mesmo informa
                    const qint64 total = qMax(1, minutos) * 60000ll;
                    while (!fim) { avisar(dev, QStringLiteral("apagar"), int(qMin<qint64>(97, relogio.elapsed() * 100 / total))); ::sleep(2); }
                });
                const Resultado r = rodar(QStringLiteral("hdparm"), {QStringLiteral("--user-master"), QStringLiteral("u"),
                                                                     avancado ? QStringLiteral("--security-erase-enhanced") : QStringLiteral("--security-erase"), s, dev},
                                          24 * 3600 * 1000);
                fim = true;
                contador.join();
                if (r.codigo != 0) {
                    erro = QStringLiteral("o Secure Erase falhou: ") + QString::fromUtf8(r.saida).simplified().right(200);
                    rodar(QStringLiteral("hdparm"), {QStringLiteral("--user-master"), QStringLiteral("u"), QStringLiteral("--security-disable"), s, dev}, 60000);
                }
                QFile::remove(guarda);
            }
        } else {
            // Limpar: o disco inteiro coberto com dados aleatórios, direto (sem passar pelo cache)
            ferramenta = QStringLiteral("athena: sobrescrita única com dados aleatórios (O_DIRECT)");
            const int fd = ::open(caminho.constData(), O_WRONLY | O_DIRECT | O_CLOEXEC | O_EXCL);
            if (fd < 0) erro = QStringLiteral("não deu para abrir o disco para escrever");
            else {
                const quint64 porVez = 4 * 1024 * 1024 / 4096;
                int ultimo = -1;
                for (quint64 b = 0; b < blocos && erro.isEmpty(); b += porVez) {
                    const quint64 n = qMin(porVez, blocos - b);
                    for (quint64 i = 0; i < n; ++i) blocoAleatorio(semente, b + i, buf + i * 4096);
                    if (::pwrite(fd, buf, n * 4096, off_t(b * 4096)) != ssize_t(n * 4096)) erro = QStringLiteral("erro ao escrever no disco");
                    const int pct = int(b * 100 / qMax<quint64>(1, blocos));
                    if (pct != ultimo) { avisar(dev, QStringLiteral("apagar"), pct); ultimo = pct; }
                }
                // o resto que não fecha um bloco de 4 KiB (raro): zeros
                if (erro.isEmpty() && bytes % 4096) {
                    ::close(fd);
                    const int f2 = ::open(caminho.constData(), O_WRONLY | O_CLOEXEC);
                    memset(buf, 0, 4096);
                    if (f2 >= 0) { if (::pwrite(f2, buf, bytes % 4096, off_t(blocos * 4096)) < 0) erro = QStringLiteral("erro ao escrever o fim do disco"); ::fsync(f2); ::close(f2); }
                } else {
                    ::fsync(fd);
                    ::close(fd);
                }
            }
        }
        // o sistema esquece o que tinha do disco (tabela de partições velha, cache)
        rodar(QStringLiteral("blockdev"), {QStringLiteral("--flushbufs"), dev});
        rodar(QStringLiteral("partprobe"), {dev}, 30000);
        // 3. conferir
        int conferidas = 0, certas = 0;
        QString esperado;
        if (erro.isEmpty() && conferir && !pontos.isEmpty()) {
            avisar(dev, QStringLiteral("conferir"), 0);
            const int fd = ::open(caminho.constData(), O_RDONLY | O_DIRECT | O_CLOEXEC);
            const bool sobrescrita = metodo == QLatin1String("sobrescrever");
            unsigned char *esp = buf + 4096;
            esperado = sobrescrita ? QStringLiteral("os dados aleatórios gravados") : QStringLiteral("diferente do que havia antes");
            for (int i = 0; i < pontos.size(); ++i) {
                if (fd < 0 || !lerBloco(fd, pontos[i], buf)) continue;
                conferidas++;
                bool ok;
                if (sobrescrita && pontos[i] < blocos) {
                    blocoAleatorio(semente, pontos[i], esp);
                    ok = memcmp(buf, esp, 4096) == 0;
                } else {
                    const QByteArray h = QCryptographicHash::hash(QByteArrayView(reinterpret_cast<const char *>(buf), 4096), QCryptographicHash::Sha256);
                    // mudou; ou já era vazio antes e continua vazio (zeros ou 0xFF depois do apagamento do disco)
                    ok = h != antes.value(i) || soZeros(buf, 4096, 0) || soZeros(buf, 4096, 0xFF);
                }
                if (ok) certas++;
                if (i % 64 == 0) avisar(dev, QStringLiteral("conferir"), i * 100 / int(pontos.size()));
            }
            if (fd >= 0) ::close(fd);
            if (conferidas == 0 || certas != conferidas) erro = QStringLiteral("a conferência achou %1 de %2 pedaços sem apagar").arg(conferidas - certas).arg(conferidas);
        }
        free(buf);
        avisar(dev, QStringLiteral("relatorio"), 100);
        QString nomeMetodo;
        QString categoria;
        for (const QJsonValue &m : cap.value(QStringLiteral("metodos")).toArray())
            if (m.toObject().value(QStringLiteral("id")).toString() == metodo) {
                nomeMetodo = m.toObject().value(QStringLiteral("nome")).toString();
                categoria = m.toObject().value(QStringLiteral("categoria")).toString();
            }
        const QJsonObject rel{{QStringLiteral("padrao"), QStringLiteral("NIST SP 800-88 Rev. 2")},
                              {QStringLiteral("dispositivo"), dev},
                              {QStringLiteral("modelo"), cap.value(QStringLiteral("modelo"))},
                              {QStringLiteral("serie"), cap.value(QStringLiteral("serie"))},
                              {QStringLiteral("tamanho"), double(bytes)},
                              {QStringLiteral("tipo"), cap.value(QStringLiteral("tipo"))},
                              {QStringLiteral("metodo"), metodo},
                              {QStringLiteral("nomeMetodo"), nomeMetodo},
                              {QStringLiteral("categoria"), categoria},
                              {QStringLiteral("ferramenta"), ferramenta},
                              {QStringLiteral("inicio"), inicio.toString(Qt::ISODate)},
                              {QStringLiteral("fim"), QDateTime::currentDateTime().toString(Qt::ISODate)},
                              {QStringLiteral("segundos"), double(relogio.elapsed() / 1000)},
                              {QStringLiteral("conferido"), conferir},
                              {QStringLiteral("amostras"), conferidas},
                              {QStringLiteral("amostrasCertas"), certas},
                              {QStringLiteral("esperado"), esperado},
                              {QStringLiteral("operador"), operador},
                              {QStringLiteral("computador"), nomeDoComputador()},
                              {QStringLiteral("resultado"), erro.isEmpty() ? QStringLiteral("apagado") : QStringLiteral("falhou")},
                              {QStringLiteral("erro"), erro}};
        const QString json = QString::fromUtf8(QJsonDocument(rel).toJson(QJsonDocument::Compact));
        QMetaObject::invokeMethod(this, [this, dev, ok = erro.isEmpty(), json] {
            s_trabalhando = false;
            m_ultimo = json;
            m_parado.start();
            Q_EMIT Terminou(dev, ok, json);
        }, Qt::QueuedConnection);
    }
};

int main(int argc, char **argv)
{
    QCoreApplication app(argc, argv);
    qDBusRegisterMetaType<MapaTexto>();
    if (::geteuid() != 0) { qWarning("athena-apagamento: precisa rodar como root"); return 1; }
    ::umask(077);
    Servico s;
    QDBusConnection bus = QDBusConnection::systemBus();
    if (!bus.registerObject(QStringLiteral("/org/athena/Apagamento"), &s, QDBusConnection::ExportAllSlots | QDBusConnection::ExportAllSignals)) return 1;
    if (!bus.registerService(QStringLiteral("org.athena.Apagamento"))) return 1;
    return app.exec();
}

#include "apagamento.moc"
