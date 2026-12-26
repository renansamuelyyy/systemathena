// Serviço do sistema dos ajustes de segurança (Configurações › Privacidade e segurança). Roda como root, só quando
// chamado; sai sozinho depois de 1 min parado. Cada ajuste é uma chave conhecida com valores conhecidos: nada do que
// chega pelo D-Bus vira comando ou caminho.
//
//   Estado() -> JSON {firewall, dns, wifiPrivado, atualizacoes, ultimaAtualizacao, registrosDias, limparDesligar,
//                     usb, usbLiberados[{id, nome}]}
//   Ajustar(chave, valor) -> "" ou "erro: …"
#include <QCoreApplication>
#include <QDateTime>
#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusContext>
#include <QDBusMessage>
#include <QDBusMetaType>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QProcess>
#include <QRegularExpression>
#include <QSaveFile>
#include <QTimer>
#include <sys/stat.h>
#include <unistd.h>

using MapaTexto = QMap<QString, QString>;
Q_DECLARE_METATYPE(MapaTexto)

namespace
{
struct Resultado {
    int codigo = -1;
    QByteArray saida;
};
Resultado rodar(const QString &prog, const QStringList &args, int espera = 60000)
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
    p.closeWriteChannel();
    if (!p.waitForFinished(espera)) { p.kill(); p.waitForFinished(2000); return {-1, p.readAll()}; }
    return {p.exitStatus() == QProcess::NormalExit ? p.exitCode() : -1, p.readAll()};
}
bool escrever(const QString &arquivo, const QByteArray &conteudo)
{
    QDir().mkpath(QFileInfo(arquivo).absolutePath());
    QSaveFile f(arquivo);
    if (!f.open(QIODevice::WriteOnly)) return false;
    f.write(conteudo);
    if (!f.commit()) return false;
    QFile::setPermissions(arquivo, QFileDevice::ReadOwner | QFileDevice::WriteOwner | QFileDevice::ReadGroup | QFileDevice::ReadOther);
    return true;
}
QString ler(const QString &arquivo)
{
    QFile f(arquivo);
    return f.open(QIODevice::ReadOnly) ? QString::fromUtf8(f.readAll()) : QString();
}
bool ativo(const QString &unidade) { return rodar(QStringLiteral("systemctl"), {QStringLiteral("is-enabled"), unidade}).saida.trimmed() == "enabled"; }

const QString RESOLVED = QStringLiteral("/etc/systemd/resolved.conf.d/90-athena.conf");
const QString NM = QStringLiteral("/etc/NetworkManager/conf.d/90-athena-privacidade.conf");
const QString AUTO = QStringLiteral("/etc/apt/apt.conf.d/20auto-upgrades");
const QString JOURNAL = QStringLiteral("/etc/systemd/journald.conf.d/athena.conf");
const QString GRUB = QStringLiteral("/etc/default/grub.d/90-athena-seguranca.cfg");

QByteArray confDns(const QString &qual)
{
    QByteArray dns;
    if (qual == QLatin1String("quad9"))
        dns = "DNS=9.9.9.9#dns.quad9.net 149.112.112.112#dns.quad9.net 2620:fe::fe#dns.quad9.net 2620:fe::9#dns.quad9.net\n"
              "FallbackDNS=1.1.1.1#cloudflare-dns.com 1.0.0.1#cloudflare-dns.com\nDomains=~.\nDNSOverTLS=yes\n";
    else if (qual == QLatin1String("cloudflare"))
        dns = "DNS=1.1.1.1#cloudflare-dns.com 1.0.0.1#cloudflare-dns.com 2606:4700:4700::1111#cloudflare-dns.com\n"
              "FallbackDNS=9.9.9.9#dns.quad9.net\nDomains=~.\nDNSOverTLS=yes\n";
    else dns = "DNSOverTLS=no\n";   // o DNS do roteador, sem embaralhar
    return "# DNS protegido (Configurações › Privacidade e segurança)\n[Resolve]\n" + dns + "DNSSEC=allow-downgrade\nLLMNR=no\nMulticastDNS=no\nCache=yes\n";
}

const QByteArray NM_PRIVADO =
    "# Endereço Wi-Fi privado (Configurações › Privacidade e segurança)\n[device-mac-randomization]\nwifi.scan-rand-mac-address=yes\n\n"
    "[connection-mac-randomization]\nwifi.cloned-mac-address=stable\nethernet.cloned-mac-address=preserve\n\n"
    "[connection]\nipv6.ip6-privacy=2\nipv4.dhcp-send-hostname=false\nipv6.dhcp-send-hostname=false\n";
}

class Servico : public QObject, protected QDBusContext
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.athena.Seguranca1")
public:
    Servico()
    {
        m_parado.setSingleShot(true);
        m_parado.setInterval(60000);
        connect(&m_parado, &QTimer::timeout, qApp, &QCoreApplication::quit);
        m_parado.start();
    }

public Q_SLOTS:
    QString Estado()
    {
        m_parado.start();
        const QString r = ler(RESOLVED);
        const QString dns = !r.contains(QLatin1String("DNSOverTLS=yes")) ? QStringLiteral("desligado")
                          : r.contains(QLatin1String("quad9.net 149")) ? QStringLiteral("quad9") : QStringLiteral("cloudflare");
        const QRegularExpressionMatch dias = QRegularExpression(QStringLiteral("MaxRetentionSec=(\\d+)day")).match(ler(JOURNAL));
        // última atualização de segurança instalada (registro do unattended-upgrades)
        const QFileInfo log(QStringLiteral("/var/log/unattended-upgrades/unattended-upgrades-dpkg.log"));
        QJsonArray liberados;
        const bool usb = ativo(QStringLiteral("usbguard.service"));
        if (usb) {
            for (const QString &l : QString::fromUtf8(rodar(QStringLiteral("usbguard"), {QStringLiteral("list-devices"), QStringLiteral("-a")}).saida).split(QLatin1Char('\n'))) {
                const QRegularExpressionMatch m = QRegularExpression(QStringLiteral("^(\\d+): allow id \\S+ serial \"[^\"]*\" name \"([^\"]*)\"")).match(l);
                if (m.hasMatch() && !m.captured(2).isEmpty()) liberados.append(QJsonObject{{QStringLiteral("id"), m.captured(1).toInt()}, {QStringLiteral("nome"), m.captured(2)}});
            }
        }
        const QJsonObject o{{QStringLiteral("firewall"), ativo(QStringLiteral("nftables.service"))},
                            {QStringLiteral("dns"), dns},
                            {QStringLiteral("wifiPrivado"), QFile::exists(NM)},
                            {QStringLiteral("atualizacoes"), ler(AUTO).contains(QLatin1String("Unattended-Upgrade \"1\""))},
                            {QStringLiteral("ultimaAtualizacao"), log.exists() ? log.lastModified().toString(Qt::ISODate) : QString()},
                            {QStringLiteral("registrosDias"), dias.hasMatch() ? dias.captured(1).toInt() : 0},
                            {QStringLiteral("limparDesligar"), ativo(QStringLiteral("athena-limpar-ao-desligar.service"))},
                            {QStringLiteral("usb"), usb},
                            {QStringLiteral("usbLiberados"), liberados}};
        return QString::fromUtf8(QJsonDocument(o).toJson(QJsonDocument::Compact));
    }

    QString Ajustar(const QString &chave, const QString &valor)
    {
        m_parado.start();
        // a pessoa criou uma senha na Athena do pendrive (com o passwd): a tela de bloqueio e a Loja passam a pedi-la.
        // Não precisa de autorização: só vale ao vivo, só num sentido, e só se a conta tiver mesmo senha
        if (chave == QLatin1String("senhaAoVivo")) {
            if (!QFile::exists(QStringLiteral("/etc/athena/ao-vivo"))) return QString();
            for (const QString &l : ler(QStringLiteral("/etc/shadow")).split(QLatin1Char('\n'))) if (l.startsWith(QLatin1String("athena:$"))) return escrever(QStringLiteral("/etc/athena/ao-vivo-com-senha"), QByteArray()) ? QString() : QStringLiteral("erro: não gravou");
            return QStringLiteral("erro: sem senha");
        }
        if (!autorizado()) return QStringLiteral("erro: sem autorização");
        const bool sim = valor == QLatin1String("sim");
        if (chave == QLatin1String("firewall")) {
            if (sim) return ok(rodar(QStringLiteral("systemctl"), {QStringLiteral("enable"), QStringLiteral("--now"), QStringLiteral("nftables.service")}));
            rodar(QStringLiteral("systemctl"), {QStringLiteral("disable"), QStringLiteral("--now"), QStringLiteral("nftables.service")});
            return ok(rodar(QStringLiteral("nft"), {QStringLiteral("flush"), QStringLiteral("ruleset")}));
        }
        if (chave == QLatin1String("dns")) {
            if (valor != QLatin1String("quad9") && valor != QLatin1String("cloudflare") && valor != QLatin1String("desligado")) return QStringLiteral("erro: valor");
            if (!escrever(RESOLVED, confDns(valor))) return QStringLiteral("erro: não gravou");
            return ok(rodar(QStringLiteral("systemctl"), {QStringLiteral("restart"), QStringLiteral("systemd-resolved.service")}));
        }
        if (chave == QLatin1String("wifiPrivado")) {
            if (sim ? !escrever(NM, NM_PRIVADO) : (QFile::exists(NM) && !QFile::remove(NM))) return QStringLiteral("erro: não gravou");
            return ok(rodar(QStringLiteral("systemctl"), {QStringLiteral("reload"), QStringLiteral("NetworkManager.service")}));
        }
        if (chave == QLatin1String("atualizacoes")) {
            const QByteArray c = QByteArray("APT::Periodic::Update-Package-Lists \"1\";\nAPT::Periodic::Unattended-Upgrade \"") + (sim ? "1" : "0")
                               + "\";\nAPT::Periodic::AutocleanInterval \"7\";\n";
            return escrever(AUTO, c) ? QString() : QStringLiteral("erro: não gravou");
        }
        if (chave == QLatin1String("registrosDias")) {
            const int d = valor.toInt();
            if (d != 1 && d != 7 && d != 30) return QStringLiteral("erro: valor");
            const QByteArray c = "[Journal]\nSystemMaxUse=64M\nRuntimeMaxUse=32M\nMaxRetentionSec=" + QByteArray::number(d) + "day\nForwardToSyslog=no\n";
            if (!escrever(JOURNAL, c)) return QStringLiteral("erro: não gravou");
            return ok(rodar(QStringLiteral("systemctl"), {QStringLiteral("restart"), QStringLiteral("systemd-journald.service")}));
        }
        if (chave == QLatin1String("limparDesligar")) {
            // o serviço do fim do desligamento e a memória zerada ao ser devolvida (vale no próximo início)
            // no SSD quem liga a Athena é o rEFInd, que lê o /boot/refind_linux.conf (e não a configuração do GRUB)
            for (const QString &arq : {QString(GRUB), QStringLiteral("/boot/refind_linux.conf")}) {
                const QString g = ler(arq);
                QString novo = g;
                if (sim && !g.contains(QLatin1String("init_on_free=1"))) novo.replace(QLatin1String("page_alloc.shuffle=1"), QLatin1String("init_on_free=1 page_alloc.shuffle=1"));
                if (!sim) novo.replace(QLatin1String("init_on_free=1 "), QString());
                if (novo != g && !g.isEmpty()) escrever(arq, novo.toUtf8());
            }
            return ok(rodar(QStringLiteral("systemctl"), {sim ? QStringLiteral("enable") : QStringLiteral("disable"), QStringLiteral("athena-limpar-ao-desligar.service")}));
        }
        if (chave == QLatin1String("usb")) {
            if (!QFileInfo(QStringLiteral("/usr/sbin/usbguard-daemon")).exists()) return QStringLiteral("erro: USBGuard ausente");
            if (sim) {
                // o que já está conectado agora fica liberado; teclado e mouse sempre (regra fixa no começo)
                const Resultado p = rodar(QStringLiteral("usbguard"), {QStringLiteral("generate-policy")});
                const QByteArray regras = "# Athena: teclado e mouse sempre; o resto só depois de a pessoa liberar\n"
                                          "allow with-interface one-of { 03:*:* }\nallow with-interface equals { 09:00:* }\n" + (p.codigo == 0 ? p.saida : QByteArray());
                if (!escrever(QStringLiteral("/etc/usbguard/rules.conf"), regras)) return QStringLiteral("erro: não gravou");
                QFile::setPermissions(QStringLiteral("/etc/usbguard/rules.conf"), QFileDevice::ReadOwner | QFileDevice::WriteOwner);
                return ok(rodar(QStringLiteral("systemctl"), {QStringLiteral("enable"), QStringLiteral("--now"), QStringLiteral("usbguard.service")}));
            }
            return ok(rodar(QStringLiteral("systemctl"), {QStringLiteral("disable"), QStringLiteral("--now"), QStringLiteral("usbguard.service")}));
        }
        if (chave == QLatin1String("usbLiberarPorta")) {
            // o aviso "Liberar?" só sabe a porta (1-2, 3-1.4…): acha o aparelho bloqueado nela
            if (!QRegularExpression(QStringLiteral("^[0-9]+-[0-9.]+$")).match(valor).hasMatch()) return QStringLiteral("erro: valor");
            for (const QString &l : QString::fromUtf8(rodar(QStringLiteral("usbguard"), {QStringLiteral("list-devices"), QStringLiteral("-b")}).saida).split(QLatin1Char('\n'))) {
                const QRegularExpressionMatch m = QRegularExpression(QStringLiteral("^(\\d+): block .* via-port \"([^\"]+)\"")).match(l);
                if (m.hasMatch() && m.captured(2) == valor)
                    return ok(rodar(QStringLiteral("usbguard"), {QStringLiteral("allow-device"), QStringLiteral("-p"), m.captured(1)}));
            }
            return QStringLiteral("erro: aparelho não encontrado");
        }
        if (chave == QLatin1String("usbLiberar") || chave == QLatin1String("usbBloquear") || chave == QLatin1String("usbEsquecer")) {
            bool n = false;
            const int id = valor.toInt(&n);
            if (!n || id < 0) return QStringLiteral("erro: valor");
            const QString acao = chave == QLatin1String("usbLiberar") ? QStringLiteral("allow-device") : QStringLiteral("block-device");
            QStringList a{acao, QString::number(id)};
            if (chave != QLatin1String("usbBloquear")) a.insert(1, QStringLiteral("-p"));   // permanente
            return ok(rodar(QStringLiteral("usbguard"), a));
        }
        return QStringLiteral("erro: chave desconhecida");
    }

private:
    QTimer m_parado;
    static QString ok(const Resultado &r) { return r.codigo == 0 ? QString() : QStringLiteral("erro: ") + QString::fromUtf8(r.saida).simplified().right(160); }

    bool autorizado()
    {
        if (!calledFromDBus()) return false;
        const QString remetente = message().service();
        auto u = connection().interface()->serviceUid(remetente);
        if (!u.isValid()) return false;
        if (u.value() == 0) return true;
        QDBusMessage m = QDBusMessage::createMethodCall(QStringLiteral("org.freedesktop.PolicyKit1"), QStringLiteral("/org/freedesktop/PolicyKit1/Authority"),
                                                        QStringLiteral("org.freedesktop.PolicyKit1.Authority"), QStringLiteral("CheckAuthorization"));
        QDBusArgument sujeito;
        sujeito.beginStructure();
        sujeito << QStringLiteral("system-bus-name") << QVariantMap{{QStringLiteral("name"), remetente}};
        sujeito.endStructure();
        // flag 1: pode pedir a senha de administrador (o polkit mostra a janela dele)
        m << QVariant::fromValue(sujeito) << QStringLiteral("org.athena.seguranca.ajustar") << QVariant::fromValue(MapaTexto()) << quint32(1) << QString();
        const QDBusMessage resp = QDBusConnection::systemBus().call(m, QDBus::Block, 120000);
        if (resp.type() != QDBusMessage::ReplyMessage || resp.arguments().isEmpty()) return false;
        const QDBusArgument a = resp.arguments().first().value<QDBusArgument>();
        bool sim = false, desafio = false;
        MapaTexto det;
        a.beginStructure();
        a >> sim >> desafio >> det;
        a.endStructure();
        return sim;
    }
};

int main(int argc, char **argv)
{
    QCoreApplication app(argc, argv);
    qDBusRegisterMetaType<MapaTexto>();
    if (::geteuid() != 0) { qWarning("athena-seguranca: precisa rodar como root"); return 1; }
    ::umask(022);
    Servico s;
    QDBusConnection bus = QDBusConnection::systemBus();
    if (!bus.registerObject(QStringLiteral("/org/athena/Seguranca"), &s, QDBusConnection::ExportAllSlots)) return 1;
    if (!bus.registerService(QStringLiteral("org.athena.Seguranca"))) return 1;
    return app.exec();
}

#include "seguranca.moc"
