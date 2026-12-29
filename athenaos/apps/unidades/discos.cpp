#include "discos.h"
#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusMetaType>
#include <QDBusReply>
#include <QDateTime>
#include <QDesktopServices>
#include <QDir>
#include <QFile>
#include <QCoreApplication>
#include <QPointer>
#include <QProcess>
#include <QSet>
#include <QStandardPaths>
#include <QThread>
#include <QUrl>
#include <QtConcurrent/QtConcurrent>
#include <algorithm>
#include <cmath>
#include <dirent.h>
#include <fcntl.h>
#include <sys/stat.h>
#include <sys/statvfs.h>
#include <unistd.h>

namespace
{
const QString UD = QStringLiteral("org.freedesktop.UDisks2");
const QString I_DRIVE = QStringLiteral("org.freedesktop.UDisks2.Drive");
const QString I_ATA = QStringLiteral("org.freedesktop.UDisks2.Drive.Ata");
const QString I_NVME = QStringLiteral("org.freedesktop.UDisks2.NVMe.Controller");
const QString I_BLOCK = QStringLiteral("org.freedesktop.UDisks2.Block");
const QString I_FS = QStringLiteral("org.freedesktop.UDisks2.Filesystem");
const QString I_PART = QStringLiteral("org.freedesktop.UDisks2.Partition");
const QString I_TABELA = QStringLiteral("org.freedesktop.UDisks2.PartitionTable");
const QString I_CRYPT = QStringLiteral("org.freedesktop.UDisks2.Encrypted");

QString texto(const QVariant &v)
{
    QByteArray b = v.toByteArray();
    while (b.endsWith('\0')) b.chop(1);
    return QString::fromUtf8(b);
}
QString caminho(const QVariant &v) { return v.value<QDBusObjectPath>().path(); }
QStringList montagens(const QVariantMap &fs)
{
    QStringList r;
    const QVariant v = fs.value(QStringLiteral("MountPoints"));
    QList<QByteArray> l;
    if (v.canConvert<QDBusArgument>()) l = qdbus_cast<QList<QByteArray>>(v.value<QDBusArgument>());
    else l = v.value<QList<QByteArray>>();
    for (QByteArray b : std::as_const(l)) {
        while (b.endsWith('\0')) b.chop(1);
        if (!b.isEmpty()) r.append(QString::fromUtf8(b));
    }
    return r;
}
// tamanho como o fabricante escreve (1 GB = 1000³)
QString tamanhoDeCaixa(double b)
{
    if (b >= 1e12) { const double t = b / 1e12; return QString::number(t, 'f', t < 10 ? 1 : 0).replace(QLatin1Char('.'), QLatin1Char(',')).replace(QStringLiteral(",0"), QString()) + QStringLiteral(" TB"); }
    if (b >= 1e9) return QString::number(std::round(b / 1e9)) + QStringLiteral(" GB");
    return QString::number(std::round(b / 1e6)) + QStringLiteral(" MB");
}
QVariantMap opcoes() { return {{QStringLiteral("auth.no_user_interaction"), false}}; }

// espaço usado de verdade (blocos) por uma pasta, sem sair do disco dela e contando cada arquivo uma vez só
double tamanhoDaPasta(const QString &pasta, dev_t disco)
{
    double total = 0;
    QSet<QPair<quint64, quint64>> vistos;
    QList<QByteArray> fila{QFile::encodeName(pasta)};
    while (!fila.isEmpty()) {
        const QByteArray d = fila.takeLast();
        DIR *dir = opendir(d.constData());
        if (!dir) continue;
        const int fd = dirfd(dir);
        while (dirent *e = readdir(dir)) {
            if (!strcmp(e->d_name, ".") || !strcmp(e->d_name, "..")) continue;
            struct stat s{};
            if (fstatat(fd, e->d_name, &s, AT_SYMLINK_NOFOLLOW) != 0 || s.st_dev != disco) continue;
            if (S_ISDIR(s.st_mode)) { fila.append(d + '/' + e->d_name); total += double(s.st_blocks) * 512; continue; }
            if (s.st_nlink > 1) {
                const QPair<quint64, quint64> k(s.st_dev, s.st_ino);
                if (vistos.contains(k)) continue;
                vistos.insert(k);
            }
            total += double(s.st_blocks) * 512;
        }
        closedir(dir);
    }
    return total;
}

QDBusMessage chamar(const QString &obj, const QString &iface, const QString &metodo, const QVariantList &args)
{
    auto m = QDBusMessage::createMethodCall(UD, obj, iface, metodo);
    m.setArguments(args);
    m.setInteractiveAuthorizationAllowed(true);
    return QDBusConnection::systemBus().call(m, QDBus::Block, 5 * 60 * 1000);
}
QString erroAmigavel(const QDBusMessage &r)
{
    const QString n = r.errorName();
    if (n.endsWith(QLatin1String("DeviceBusy"))) return QStringLiteral("Está em uso. Feche os arquivos dele e tente de novo.");
    if (n.endsWith(QLatin1String("NotAuthorized")) || n.endsWith(QLatin1String("NotAuthorizedCanObtain")) || n.endsWith(QLatin1String("NotAuthorizedDismissed")))
        return QStringLiteral("Precisa da sua senha para isso.");
    return r.errorMessage().isEmpty() ? QStringLiteral("Não deu certo.") : r.errorMessage();
}
}

Discos::Discos(QObject *pai) : QObject(pai)
{
    qDBusRegisterMetaType<QMap<QString, QVariantMap>>();
    qDBusRegisterMetaType<Objetos>();
    qDBusRegisterMetaType<QList<QByteArray>>();
    m_atrasar.setSingleShot(true);
    m_atrasar.setInterval(250);
    connect(&m_atrasar, &QTimer::timeout, this, &Discos::ler);
    auto bus = QDBusConnection::systemBus();
    const QString om = QStringLiteral("org.freedesktop.DBus.ObjectManager");
    bus.connect(UD, QStringLiteral("/org/freedesktop/UDisks2"), om, QStringLiteral("InterfacesAdded"), &m_atrasar, SLOT(start()));
    bus.connect(UD, QStringLiteral("/org/freedesktop/UDisks2"), om, QStringLiteral("InterfacesRemoved"), &m_atrasar, SLOT(start()));
    bus.connect(UD, QString(), QStringLiteral("org.freedesktop.DBus.Properties"), QStringLiteral("PropertiesChanged"), &m_atrasar, SLOT(start()));
    ler();
}

QString Discos::driveDoBloco(const QString &inicio, const Objetos &o) const
{
    QString bloco = inicio;
    for (int i = 0; i < 4; ++i) {   // cleartext → partição criptografada → disco
        const QVariantMap b = o.value(QDBusObjectPath(bloco)).value(I_BLOCK);
        const QString d = caminho(b.value(QStringLiteral("Drive")));
        if (!d.isEmpty() && d != QLatin1String("/")) return d;
        const QString atras = caminho(b.value(QStringLiteral("CryptoBackingDevice")));
        if (atras.isEmpty() || atras == QLatin1String("/")) return {};
        bloco = atras;
    }
    return {};
}

QList<QString> Discos::blocosDoDrive(const QString &drive, const Objetos &o) const
{
    QList<QString> r;
    for (auto it = o.cbegin(); it != o.cend(); ++it) {
        if (!it.value().contains(I_BLOCK)) continue;
        if (driveDoBloco(it.key().path(), o) == drive) r.append(it.key().path());
    }
    return r;
}

void Discos::ler()
{
    auto m = QDBusMessage::createMethodCall(UD, QStringLiteral("/org/freedesktop/UDisks2"), QStringLiteral("org.freedesktop.DBus.ObjectManager"),
                                            QStringLiteral("GetManagedObjects"));
    const QDBusMessage r = QDBusConnection::systemBus().call(m, QDBus::Block, 5000);
    Objetos o;
    if (r.type() == QDBusMessage::ReplyMessage && !r.arguments().isEmpty()) r.arguments().first().value<QDBusArgument>() >> o;
    m_objetos = o;

    QVariantList lista;
    for (auto it = o.cbegin(); it != o.cend(); ++it) {
        if (!it.value().contains(I_DRIVE)) continue;
        const QString id = it.key().path();
        const QVariantMap d = it.value().value(I_DRIVE);
        if (d.value(QStringLiteral("Optical")).toBool() || d.value(QStringLiteral("Size")).toULongLong() == 0) continue;
        const QList<QString> blocos = blocosDoDrive(id, o);
        QString dispositivo, rotulo, formato;
        bool cripto = false, sistema = false;
        bool daAthena = false;   // o pendrive de onde a Athena está rodando: não ejeta, não formata, não apaga
        double maiorFs = -1;
        QStringList pontos;
        double total = 0, livre = 0;
        QSet<dev_t> contados;
        for (const QString &b : blocos) {
            const auto &ifs = o.value(QDBusObjectPath(b));
            const QVariantMap blk = ifs.value(I_BLOCK);
            if (blk.value(QStringLiteral("HintIgnore")).toBool()) continue;
            if (!ifs.contains(I_PART) && caminho(blk.value(QStringLiteral("Drive"))) == id) dispositivo = texto(blk.value(QStringLiteral("Device")));
            if (blk.value(QStringLiteral("IdUsage")).toString() == QLatin1String("crypto")) cripto = true;
            if (!ifs.contains(I_FS)) continue;
            const double tam = blk.value(QStringLiteral("Size")).toDouble();
            if (tam > maiorFs) {
                maiorFs = tam;
                rotulo = blk.value(QStringLiteral("IdLabel")).toString();
                formato = blk.value(QStringLiteral("IdType")).toString();
            }
            for (const QString &p : montagens(ifs.value(I_FS))) {
                if (p.startsWith(QLatin1String("/boot"))) continue;
                if (p == QLatin1String("/")) sistema = true;
                if (p.startsWith(QLatin1String("/run/live/"))) daAthena = true;
                pontos.append(p);
                struct statvfs s{};
                struct stat st{};
                if (stat(QFile::encodeName(p).constData(), &st) != 0 || contados.contains(st.st_dev)) continue;
                if (statvfs(QFile::encodeName(p).constData(), &s) == 0) {
                    contados.insert(st.st_dev);
                    total += double(s.f_blocks) * s.f_frsize;
                    livre += double(s.f_bavail) * s.f_frsize;
                }
            }
        }
        const QString bus = d.value(QStringLiteral("ConnectionBus")).toString();
        const bool removivel = d.value(QStringLiteral("Removable")).toBool() || d.value(QStringLiteral("MediaRemovable")).toBool();
        const int rotacao = d.value(QStringLiteral("RotationRate")).toInt();
        const double tamanho = d.value(QStringLiteral("Size")).toDouble();
        const bool pelaPorta = !sistema && (bus == QLatin1String("usb") || removivel || d.value(QStringLiteral("Ejectable")).toBool());
        const bool conectado = pelaPorta && !daAthena;
        QString tipo;
        if (pelaPorta) tipo = rotacao > 0 ? QStringLiteral("HD externo") : (rotacao == 0 && tamanho >= 120e9 ? QStringLiteral("SSD externo")
                              : dispositivo.contains(QLatin1String("mmcblk")) ? QStringLiteral("Cartão de memória") : QStringLiteral("Pendrive"));
        else if (dispositivo.contains(QLatin1String("nvme"))) tipo = QStringLiteral("SSD NVMe");
        else if (rotacao == 0) tipo = QStringLiteral("SSD");
        else if (rotacao > 0) tipo = QStringLiteral("HD");
        else tipo = QStringLiteral("Disco");
        const QString modelo = (d.value(QStringLiteral("Vendor")).toString() + QLatin1Char(' ') + d.value(QStringLiteral("Model")).toString()).simplified();
        QString nome = sistema ? (tipo.startsWith(QLatin1String("SSD")) ? QStringLiteral("SSD do sistema") : tipo == QLatin1String("HD") ? QStringLiteral("HD do sistema") : QStringLiteral("Disco do sistema"))
                     : daAthena ? tipo + QStringLiteral(" da Athena") : conectado ? tipo : (modelo.isEmpty() ? tipo : modelo);
        const QString marca = !rotulo.isEmpty() ? rotulo : (!d.value(QStringLiteral("Vendor")).toString().trimmed().isEmpty() ? d.value(QStringLiteral("Vendor")).toString().trimmed() : modelo);
        const QString sub = (marca.isEmpty() ? QString() : marca + QStringLiteral(" · ")) + tamanhoDeCaixa(tamanho);

        // saúde e temperatura (SMART dos discos SATA, registro de saúde dos NVMe)
        QString saude = QStringLiteral("—"), temperatura = QStringLiteral("—");
        const QVariantMap ata = it.value().value(I_ATA), nvme = it.value().value(I_NVME);
        if (!ata.isEmpty() && ata.value(QStringLiteral("SmartSupported")).toBool() && ata.value(QStringLiteral("SmartEnabled")).toBool()) {
            saude = ata.value(QStringLiteral("SmartFailing")).toBool() ? QStringLiteral("Com problema — faça um backup") : QStringLiteral("Boa");
            const double k = ata.value(QStringLiteral("SmartTemperature")).toDouble();
            if (k > 200) temperatura = QString::number(std::lround(k - 273.15)) + QStringLiteral(" °C");
        } else if (!nvme.isEmpty()) {
            const QStringList avisos = nvme.value(QStringLiteral("SmartCriticalWarning")).toStringList();
            saude = avisos.isEmpty() ? QStringLiteral("Boa") : QStringLiteral("Com problema — faça um backup");
            const double k = nvme.value(QStringLiteral("SmartTemperature")).toDouble();
            if (k > 200) temperatura = QString::number(std::lround(k - 273.15)) + QStringLiteral(" °C");
        }
        QString nomeFormato = formato == QLatin1String("vfat") ? QStringLiteral("FAT32") : formato == QLatin1String("exfat") ? QStringLiteral("exFAT")
                            : formato == QLatin1String("ntfs") ? QStringLiteral("NTFS") : formato == QLatin1String("btrfs") ? QStringLiteral("Btrfs")
                            : formato == QLatin1String("hfsplus") || formato == QLatin1String("hfs") ? QStringLiteral("HFS+ (Mac)") : formato == QLatin1String("apfs") ? QStringLiteral("APFS (Mac)")
                            : formato == QLatin1String("iso9660") || formato == QLatin1String("udf") ? QStringLiteral("Imagem de disco, só para ler") : formato == QLatin1String("swap") ? QStringLiteral("Memória de troca") : formato;
        if (cripto) nomeFormato = (nomeFormato.isEmpty() ? QString() : nomeFormato + QStringLiteral(" · ")) + QStringLiteral("criptografado");
        if (daAthena) nomeFormato = QStringLiteral("Sistema da Athena, só para ler");
        if (nomeFormato.isEmpty()) nomeFormato = QStringLiteral("sem formato");

        lista.append(QVariantMap{
            {QStringLiteral("id"), id}, {QStringLiteral("nome"), nome}, {QStringLiteral("sub"), sub}, {QStringLiteral("tipo"), tipo},
            {QStringLiteral("formato"), nomeFormato}, {QStringLiteral("rotulo"), rotulo}, {QStringLiteral("sistema"), sistema},
            {QStringLiteral("conectado"), conectado}, {QStringLiteral("daAthena"), daAthena}, {QStringLiteral("tamanho"), tamanho}, {QStringLiteral("montado"), !pontos.isEmpty()},
            {QStringLiteral("total"), total}, {QStringLiteral("livre"), livre}, {QStringLiteral("usado"), total - livre},
            {QStringLiteral("pontos"), pontos}, {QStringLiteral("saude"), saude}, {QStringLiteral("temperatura"), temperatura},
            {QStringLiteral("dispositivo"), dispositivo}, {QStringLiteral("cripto"), cripto},
            {QStringLiteral("simbolo"), pelaPorta ? (tipo == QLatin1String("Pendrive") ? QStringLiteral("usb") : tipo.startsWith(QLatin1String("Cart")) ? QStringLiteral("cartao") : QStringLiteral("disco"))
                                                  : (sistema ? QStringLiteral("ssd") : QStringLiteral("disco"))},
            {QStringLiteral("cor"), pelaPorta ? (tipo == QLatin1String("Pendrive") ? QStringLiteral("#FF9F0A") : QStringLiteral("#0A84FF")) : (sistema ? QStringLiteral("#8E8E93") : QStringLiteral("#636366"))}});
        if (sistema) calcularPartes(QStringLiteral("/"), total - livre);
    }
    // o disco do sistema primeiro, depois os de dentro, depois os conectados
    std::stable_sort(lista.begin(), lista.end(), [](const QVariant &a, const QVariant &b) {
        auto peso = [](const QVariantMap &m) { return m.value(QStringLiteral("sistema")).toBool() ? 0 : m.value(QStringLiteral("conectado")).toBool() ? 2 : 1; };
        return peso(a.toMap()) < peso(b.toMap());
    });
    m_lista = lista;
    Q_EMIT mudou();
}

void Discos::calcularPartes(const QString &raiz, double usado)
{
    // no máximo a cada 10 min (andar pela pasta pessoal e por /usr leva alguns segundos)
    const qint64 agora = QDateTime::currentMSecsSinceEpoch();
    if (m_partesEm && agora - m_partesEm < 10 * 60 * 1000) return;
    m_partesEm = agora;
    QPointer<Discos> eu(this);
    (void)QtConcurrent::run([eu, raiz, usado] {
        struct stat s{};
        if (stat(QFile::encodeName(raiz).constData(), &s) != 0) return;
        const dev_t disco = s.st_dev;
        double apps = 0;
        for (const QString &p : {QStringLiteral("/usr"), QStringLiteral("/opt"), QStringLiteral("/var/lib/flatpak")}) apps += tamanhoDaPasta(p, disco);
        const double pessoal = tamanhoDaPasta(QDir::homePath(), disco);
        const QVariantMap r{{QStringLiteral("apps"), apps}, {QStringLiteral("pessoal"), pessoal},
                            {QStringLiteral("sistema"), std::max(0.0, usado - apps - pessoal)}};
        QMetaObject::invokeMethod(qApp, [eu, r] { if (eu) { eu->m_partes = r; Q_EMIT eu->partesMudou(); } }, Qt::QueuedConnection);
    });
}

void Discos::montar(const QString &id)
{
    const Objetos o = m_objetos;
    for (const QString &b : blocosDoDrive(id, o)) {
        const auto ifs = o.value(QDBusObjectPath(b));
        if (ifs.contains(I_FS) && montagens(ifs.value(I_FS)).isEmpty() && !ifs.value(I_BLOCK).value(QStringLiteral("HintIgnore")).toBool()) {
            setOcupado(true);
            QPointer<Discos> eu(this);
            (void)QtConcurrent::run([eu, b] {
                const QDBusMessage r = chamar(b, I_FS, QStringLiteral("Mount"), {opcoes()});
                QMetaObject::invokeMethod(qApp, [eu, r] {
                    if (!eu) return;
                    eu->setOcupado(false);
                    if (r.type() == QDBusMessage::ErrorMessage) Q_EMIT eu->aviso(erroAmigavel(r));
                    else QDesktopServices::openUrl(QUrl::fromLocalFile(r.arguments().value(0).toString()));
                }, Qt::QueuedConnection);
            });
            return;
        }
    }
    for (const QString &b : blocosDoDrive(id, o))
        if (o.value(QDBusObjectPath(b)).contains(I_CRYPT)) { Q_EMIT aviso(QStringLiteral("Este disco é criptografado: abra pelo Arquivos para digitar a senha dele.")); return; }
    Q_EMIT aviso(QStringLiteral("Não tem nada para abrir neste disco. Ele precisa ser formatado."));
}

void Discos::abrir(const QString &id)
{
    for (const QVariant &v : std::as_const(m_lista)) {
        const QVariantMap d = v.toMap();
        if (d.value(QStringLiteral("id")).toString() != id) continue;
        const QStringList p = d.value(QStringLiteral("pontos")).toStringList();
        if (d.value(QStringLiteral("sistema")).toBool()) { QDesktopServices::openUrl(QUrl::fromLocalFile(QDir::homePath())); return; }
        if (!p.isEmpty()) { QDesktopServices::openUrl(QUrl::fromLocalFile(p.first())); return; }
        montar(id);
        return;
    }
}

void Discos::ejetar(const QString &id)
{
    const Objetos o = m_objetos;
    const QVariantMap drive = o.value(QDBusObjectPath(id)).value(I_DRIVE);
    QList<QString> desmontar, trancar;
    for (const QString &b : blocosDoDrive(id, o)) {
        const auto ifs = o.value(QDBusObjectPath(b));
        if (ifs.contains(I_FS) && !montagens(ifs.value(I_FS)).isEmpty()) desmontar.append(b);
        if (ifs.contains(I_CRYPT) && caminho(ifs.value(I_CRYPT).value(QStringLiteral("CleartextDevice"))) != QLatin1String("/")) trancar.append(b);
    }
    const bool desligar = drive.value(QStringLiteral("CanPowerOff")).toBool(), ejetavel = drive.value(QStringLiteral("Ejectable")).toBool();
    setOcupado(true);
    QPointer<Discos> eu(this);
    (void)QtConcurrent::run([eu, id, desmontar, trancar, desligar, ejetavel] {
        QString erro;
        for (const QString &b : desmontar) {
            const QDBusMessage r = chamar(b, I_FS, QStringLiteral("Unmount"), {opcoes()});
            if (r.type() == QDBusMessage::ErrorMessage) { erro = erroAmigavel(r); break; }
        }
        if (erro.isEmpty())
            for (const QString &b : trancar) chamar(b, I_CRYPT, QStringLiteral("Lock"), {opcoes()});
        if (erro.isEmpty() && (desligar || ejetavel)) {
            const QDBusMessage r = chamar(id, I_DRIVE, desligar ? QStringLiteral("PowerOff") : QStringLiteral("Eject"), {opcoes()});
            if (r.type() == QDBusMessage::ErrorMessage && desmontar.isEmpty()) erro = erroAmigavel(r);
        }
        QMetaObject::invokeMethod(qApp, [eu, erro] {
            if (!eu) return;
            eu->setOcupado(false);
            Q_EMIT eu->aviso(erro.isEmpty() ? QStringLiteral("Pode tirar com segurança.") : erro);
        }, Qt::QueuedConnection);
    });
}

void Discos::formatar(const QString &id, const QString &nomeDado, const QString &tipo)
{
    bool permitido = false;
    for (const QVariant &v : std::as_const(m_lista)) {
        const QVariantMap d = v.toMap();
        if (d.value(QStringLiteral("id")).toString() == id) permitido = d.value(QStringLiteral("conectado")).toBool() && !d.value(QStringLiteral("sistema")).toBool();
    }
    if (!permitido) { Q_EMIT aviso(QStringLiteral("Este disco não pode ser formatado daqui.")); return; }
    const Objetos o = m_objetos;
    QString inteiro;
    QList<QString> desmontar, trancar;
    for (const QString &b : blocosDoDrive(id, o)) {
        const auto ifs = o.value(QDBusObjectPath(b));
        if (!ifs.contains(I_PART) && caminho(ifs.value(I_BLOCK).value(QStringLiteral("Drive"))) == id) inteiro = b;
        if (ifs.contains(I_FS) && !montagens(ifs.value(I_FS)).isEmpty()) desmontar.append(b);
        if (ifs.contains(I_CRYPT) && caminho(ifs.value(I_CRYPT).value(QStringLiteral("CleartextDevice"))) != QLatin1String("/")) trancar.append(b);
    }
    if (inteiro.isEmpty()) { Q_EMIT aviso(QStringLiteral("Não achei o disco para formatar.")); return; }
    // nome do jeito que cada formato aceita
    QString nome = nomeDado.trimmed();
    if (tipo == QLatin1String("vfat")) nome = nome.toUpper().left(11);
    else if (tipo == QLatin1String("exfat")) nome = nome.left(15);
    else if (tipo == QLatin1String("ext4")) nome = nome.left(16);
    else nome = nome.left(32);
    const QString tipoParticao = tipo == QLatin1String("vfat") ? QStringLiteral("0x0c") : tipo == QLatin1String("ext4") ? QStringLiteral("0x83") : QStringLiteral("0x07");
    setOcupado(true);
    QPointer<Discos> eu(this);
    (void)QtConcurrent::run([eu, inteiro, desmontar, trancar, nome, tipo, tipoParticao] {
        QString erro;
        for (const QString &b : desmontar) {
            const QDBusMessage r = chamar(b, I_FS, QStringLiteral("Unmount"), {opcoes()});
            if (r.type() == QDBusMessage::ErrorMessage) { erro = erroAmigavel(r); break; }
        }
        for (const QString &b : trancar) if (erro.isEmpty()) chamar(b, I_CRYPT, QStringLiteral("Lock"), {opcoes()});
        if (erro.isEmpty()) {
            // tabela nova (MBR: a que todo computador, TV e som de carro lê) e uma partição do disco inteiro
            QVariantMap op = opcoes();
            op.insert(QStringLiteral("tear-down"), true);
            QDBusMessage r = chamar(inteiro, I_BLOCK, QStringLiteral("Format"), {QStringLiteral("dos"), op});
            if (r.type() == QDBusMessage::ErrorMessage) erro = erroAmigavel(r);
        }
        QString particao;
        if (erro.isEmpty()) {
            QVariantMap fo = opcoes();
            if (!nome.isEmpty()) fo.insert(QStringLiteral("label"), nome);
            if (tipo == QLatin1String("ext4")) fo.insert(QStringLiteral("take-ownership"), true);
            // a tabela nova leva um instante para aparecer no sistema
            for (int i = 0; i < 20; ++i) {
                const QDBusMessage r = chamar(inteiro, I_TABELA, QStringLiteral("CreatePartitionAndFormat"),
                    {QVariant::fromValue(quint64(1024 * 1024)), QVariant::fromValue(quint64(0)), tipoParticao, QString(), opcoes(), tipo, fo});
                if (r.type() != QDBusMessage::ErrorMessage) { particao = caminho(r.arguments().value(0)); break; }
                if (!r.errorName().contains(QLatin1String("UnknownInterface")) && !r.errorName().contains(QLatin1String("UnknownMethod")) && i > 2) { erro = erroAmigavel(r); break; }
                QThread::msleep(500);
            }
            if (particao.isEmpty() && erro.isEmpty()) erro = QStringLiteral("A formatação não terminou.");
        }
        if (erro.isEmpty() && !particao.isEmpty()) chamar(particao, I_FS, QStringLiteral("Mount"), {opcoes()});
        QMetaObject::invokeMethod(qApp, [eu, erro] {
            if (!eu) return;
            eu->setOcupado(false);
            Q_EMIT eu->aviso(erro.isEmpty() ? QStringLiteral("Pronto: formatado.") : erro);
        }, Qt::QueuedConnection);
    });
}

void Discos::particoes()
{
    if (!QProcess::startDetached(QStringLiteral("partitionmanager"), {}))
        Q_EMIT aviso(QStringLiteral("O editor de partições não está instalado."));
}
