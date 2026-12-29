#include "../comum/tamanho.h"
#include "geral.h"

#include "../comum/ao_ligar.h"
#include "../comum/placas.h"
#include <KApplicationTrader>
#include <KConfigGroup>
#include <KDesktopFile>
#include <KPluginMetaData>
#include <KService>
#include <KSharedConfig>

#include <QJSValue>
#include <QDateTime>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusReply>
#include <QDBusVariant>
#include <QDir>
#include <QDirIterator>
#include <QFile>
#include <QFileInfo>
#include <QMimeDatabase>
#include <QProcess>
#include <QRegularExpression>
#include <QSaveFile>
#include <QStandardPaths>
#include <QStorageInfo>
#include <QSysInfo>
#include <QLocale>

namespace
{
KConfigGroup grupoDe(const KSharedConfig::Ptr &c, const QStringList &grupos)
{
    if (grupos.isEmpty()) return c->group(QString());
    KConfigGroup g = c->group(grupos.first());
    for (int i = 1; i < grupos.size(); ++i) g = g.group(grupos.at(i));
    return g;
}
KSharedConfig::Ptr abrir(const QString &arquivo)
{
    if (arquivo.startsWith(QLatin1Char('/'))) return KSharedConfig::openConfig(arquivo, KConfig::SimpleConfig);
    auto c = KSharedConfig::openConfig(arquivo);
    c->reparseConfiguration();
    return c;
}
// SOMENTE TESTE: ATHENA_TESTE_DBUS="org.kde.KWin=org.teste.KWin" troca um serviço por um de mentira (mouse e touchpad na bancada)
QString servicoDe(const QString &s)
{
    static const QString troca = qEnvironmentVariable("ATHENA_TESTE_DBUS");
    return !troca.isEmpty() && troca.section(QLatin1Char('='), 0, 0) == s ? troca.section(QLatin1Char('='), 1) : s;
}
QDBusConnection barramento(bool sistema) { return sistema ? QDBusConnection::systemBus() : QDBusConnection::sessionBus(); }

// converte o valor vindo do QML (número é sempre double) para o tipo da propriedade
QVariant noTipo(const QVariant &valor, const QVariant &modelo)
{
    if (!modelo.isValid()) return valor;
    QVariant v = valor;
    if (v.convert(modelo.metaType())) return v;
    return valor;
}
}

Geral::Geral(QObject *pai) : QObject(pai) {}

QString Geral::iconeDoArquivo(const QString &nome) const { static QMimeDatabase db; return db.mimeTypeForFile(nome, QMimeDatabase::MatchExtension).iconName(); }

QVariant Geral::ler(const QString &arquivo, const QStringList &grupos, const QString &chave, const QVariant &padrao) const
{
    const KConfigGroup g = grupoDe(abrir(arquivo), grupos);
    if (!g.hasKey(chave)) return padrao;
    const QString bruto = g.readEntry(chave, QString());
    switch (padrao.typeId()) {
    case QMetaType::Bool: return g.readEntry(chave, padrao.toBool());
    case QMetaType::Int: case QMetaType::LongLong: case QMetaType::UInt: return g.readEntry(chave, padrao.toInt());
    case QMetaType::Double: return g.readEntry(chave, padrao.toDouble());
    case QMetaType::QStringList: return g.readEntry(chave, padrao.toStringList());
    default: return bruto;
    }
}

void Geral::gravar(const QString &arquivo, const QStringList &grupos, const QString &chave, const QVariant &veio)
{
    // uma lista feita no QML ([…].concat) chega embrulhada: sem abrir o embrulho ela era gravada vazia
    const QVariant valor = veio.userType() == qMetaTypeId<QJSValue>() ? veio.value<QJSValue>().toVariant() : veio;
    auto c = abrir(arquivo);
    KConfigGroup g = grupoDe(c, grupos);
    const auto flags = KConfig::Persistent | KConfig::Notify;
    switch (valor.typeId()) {
    case QMetaType::Bool: g.writeEntry(chave, valor.toBool(), flags); break;
    case QMetaType::Double: {
        const double d = valor.toDouble();
        if (d == qRound64(d)) g.writeEntry(chave, qint64(d), flags);
        else g.writeEntry(chave, d, flags);
        break;
    }
    case QMetaType::QStringList: case QMetaType::QVariantList: g.writeEntry(chave, valor.toStringList(), flags); break;
    default: g.writeEntry(chave, valor.toString(), flags); break;
    }
    c->sync();
    ++m_versao;
    Q_EMIT mudou();
}

void Geral::apagar(const QString &arquivo, const QStringList &grupos, const QString &chave)
{
    auto c = abrir(arquivo);
    KConfigGroup g = grupoDe(c, grupos);
    g.deleteEntry(chave, KConfig::Persistent | KConfig::Notify);
    c->sync();
    ++m_versao;
    Q_EMIT mudou();
}

QStringList Geral::subgrupos(const QString &arquivo, const QStringList &grupos) const
{
    return grupoDe(abrir(arquivo), grupos).groupList();
}

QVariant Geral::lerDbus(bool sistema, const QString &servico, const QString &caminho, const QString &interface, const QString &prop) const
{
    auto m = QDBusMessage::createMethodCall(servicoDe(servico), caminho, QStringLiteral("org.freedesktop.DBus.Properties"), QStringLiteral("Get"));
    m << interface << prop;
    const QDBusMessage r = barramento(sistema).call(m, QDBus::Block, 2000);
    if (r.type() != QDBusMessage::ReplyMessage || r.arguments().isEmpty()) return {};
    return r.arguments().first().value<QDBusVariant>().variant();
}

bool Geral::gravarDbus(bool sistema, const QString &servico, const QString &caminho, const QString &interface, const QString &prop, const QVariant &valor)
{
    const QVariant atual = lerDbus(sistema, servico, caminho, interface, prop);
    auto m = QDBusMessage::createMethodCall(servicoDe(servico), caminho, QStringLiteral("org.freedesktop.DBus.Properties"), QStringLiteral("Set"));
    m << interface << prop << QVariant::fromValue(QDBusVariant(noTipo(valor, atual)));
    const QDBusMessage r = barramento(sistema).call(m, QDBus::Block, 3000);
    ++m_versao;
    Q_EMIT mudou();
    return r.type() == QDBusMessage::ReplyMessage;
}

QVariant Geral::chamarDbus(bool sistema, const QString &servico, const QString &caminho, const QString &interface, const QString &metodo, const QVariantList &args, int espera)
{
    auto m = QDBusMessage::createMethodCall(servicoDe(servico), caminho, interface, metodo);
    m.setInteractiveAuthorizationAllowed(true);     // a senha de administrador, quando precisa, é pedida pelo sistema
    for (const QVariant &a : args) m << a;
    const QDBusMessage r = barramento(sistema).call(m, QDBus::Block, espera);
    ++m_versao;
    Q_EMIT mudou();
    if (r.type() == QDBusMessage::ErrorMessage) return QVariant(QStringLiteral("erro:") + r.errorMessage());
    return r.arguments().isEmpty() ? QVariant(true) : r.arguments().first();
}

QVariantList Geral::indice() const
{
    QVariantList r; QFile f(QStringLiteral("/usr/share/athena/ajustes.txt")); if (!f.open(QIODevice::ReadOnly)) return r;
    while (!f.atEnd()) {
        const QStringList p = QString::fromUtf8(f.readLine()).trimmed().split(QLatin1Char('|')); if (p.size() < 2 || p[0].startsWith(QLatin1Char('#'))) continue;
        r << QVariantMap{{QStringLiteral("pagina"), p[0]}, {QStringLiteral("nome"), p[1]}, {QStringLiteral("palavras"), p.value(2)}};
    }
    return r;
}

QString Geral::acertarRelogio(int ano, int mes, int dia, int hora, int minuto)
{
    const QDateTime d(QDate(ano, mes, dia), QTime(hora, minuto)); if (!d.isValid() || ano < 2020) return QStringLiteral("Essa data não existe");
    const QString td = QStringLiteral("org.freedesktop.timedate1");
    const QVariant r = chamarDbus(true, td, QStringLiteral("/org/freedesktop/timedate1"), td, QStringLiteral("SetTime"), {QVariant::fromValue<qlonglong>(d.toMSecsSinceEpoch() * 1000), false, true}, 60000);
    return r.toString().startsWith(QLatin1String("erro:")) ? QStringLiteral("Não deu para acertar. Desligue o acerto pela internet e tente de novo") : QString();
}

void Geral::sinalDbus(const QString &caminho, const QString &interface, const QString &nome)
{
    QDBusConnection::sessionBus().send(QDBusMessage::createSignal(caminho, interface, nome));
}

QString Geral::agora(const QString &programa, const QStringList &args) const
{
    QProcess p;
    p.start(programa, args);
    if (!p.waitForFinished(3000)) { p.kill(); p.waitForFinished(500); }
    return QString::fromUtf8(p.readAllStandardOutput());
}

void Geral::rodar(const QString &id, const QString &programa, const QStringList &args)
{
    auto *p = new QProcess(this);
    connect(p, &QProcess::finished, this, [this, p, id](int codigo) {
        Q_EMIT terminou(id, codigo, QString::fromUtf8(p->readAllStandardOutput() + p->readAllStandardError()));
        p->deleteLater();
        ++m_versao;
        Q_EMIT mudou();
    });
    connect(p, &QProcess::errorOccurred, this, [this, p, id](QProcess::ProcessError e) {
        if (e == QProcess::FailedToStart) { Q_EMIT terminou(id, -1, QString()); p->deleteLater(); }
    });
    p->start(programa, args);
}

void Geral::abrirPrograma(const QString &programa, const QStringList &args) { QProcess::startDetached(programa, args); }
bool Geral::existePrograma(const QString &programa) const { return !QStandardPaths::findExecutable(programa).isEmpty(); }

QString Geral::lerArquivo(const QString &caminho) const
{
    QFile f(caminho);
    return f.open(QIODevice::ReadOnly) ? QString::fromUtf8(f.readAll()) : QString();
}

bool Geral::escreverArquivo(const QString &caminho, const QString &texto)
{
    QDir().mkpath(QFileInfo(caminho).absolutePath());
    QSaveFile f(caminho);
    if (!f.open(QIODevice::WriteOnly)) return false;
    f.write(texto.toUtf8());
    return f.commit();
}

bool Geral::apagarArquivo(const QString &caminho) { return QFile::remove(caminho); }
QString Geral::pastaConfig() const { return QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation); }
QString Geral::pastaDados() const { return QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation); }

void Geral::efeitoKWin(const QString &efeito, bool ligado)
{
    gravar(QStringLiteral("kwinrc"), {QStringLiteral("Plugins")}, efeito + QStringLiteral("Enabled"), ligado);
    auto m = QDBusMessage::createMethodCall(QStringLiteral("org.kde.KWin"), QStringLiteral("/Effects"), QStringLiteral("org.kde.kwin.Effects"),
                                            ligado ? QStringLiteral("loadEffect") : QStringLiteral("unloadEffect"));
    m << efeito;
    QDBusConnection::sessionBus().asyncCall(m);
}

void Geral::reconfigurarKWin()
{
    QDBusConnection::sessionBus().asyncCall(QDBusMessage::createMethodCall(QStringLiteral("org.kde.KWin"), QStringLiteral("/KWin"), QStringLiteral("org.kde.KWin"), QStringLiteral("reconfigure")));
}

QVariantList Geral::appsPara(const QString &mime) const
{
    QVariantList r;
    for (const KService::Ptr &s : KApplicationTrader::queryByMimeType(mime)) {
        if (s->noDisplay() && s->storageId() != QLatin1String("athena-arquivos.desktop")) continue;
        r.append(QVariantMap{{QStringLiteral("id"), s->storageId()}, {QStringLiteral("nome"), s->name()}, {QStringLiteral("icone"), s->icon()}});
    }
    return r;
}

QString Geral::padraoPara(const QString &mime) const
{
    const KService::Ptr s = KApplicationTrader::preferredService(mime);
    return s ? s->storageId() : QString();
}

void Geral::definirPadrao(const QStringList &mimes, const QString &app)
{
    const KService::Ptr s = KService::serviceByStorageId(app);
    if (!s) return;
    for (const QString &m : mimes) KApplicationTrader::setPreferredService(m, s);
    ++m_versao;
    Q_EMIT mudou();
}

QVariantList Geral::inicioAutomatico() const
{
    return AoLigar::lista();
}

void Geral::definirInicioAutomatico(const QString &id, bool ligado)
{
    AoLigar::definir(id, ligado);
    ++m_versao;
    Q_EMIT mudou();
}

// desligar "Lembrar as buscas" também apaga as que já estavam guardadas
void Geral::esquecerBuscas() { QFile::remove(QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + QStringLiteral("/athena/buscas")); }

QVariantList Geral::appsComAvisos() const
{
    QVariantList r;
    const auto c = abrir(QStringLiteral("plasmanotifyrc"));
    QStringList ids = c->group(QStringLiteral("Applications")).groupList();
    // e os apps instalados que dizem mandar avisos
    for (const KService::Ptr &s : KApplicationTrader::query([](const KService::Ptr &s) {
             return s->property<bool>(QStringLiteral("X-GNOME-UsesNotifications")) && !s->noDisplay(); }))
        if (!ids.contains(s->desktopEntryName())) ids.append(s->desktopEntryName());
    for (const QString &id : std::as_const(ids)) {
        const KService::Ptr s = KService::serviceByDesktopName(id);
        if (!s || id == QLatin1String("org.kde.klipper")) continue;   // a área de transferência aqui é a da Athena
        static const QHash<QString, QString> nomes{{QStringLiteral("org.kde.drkonqi"), QStringLiteral("Avisos de erro")}, {QStringLiteral("org.kde.spectacle"), QStringLiteral("Captura de tela")}};
        r.append(QVariantMap{{QStringLiteral("id"), id}, {QStringLiteral("nome"), nomes.value(id, s->name())}, {QStringLiteral("icone"), s->icon()}});
    }
    std::sort(r.begin(), r.end(), [](const QVariant &a, const QVariant &b) {
        return QString::localeAwareCompare(a.toMap().value(QStringLiteral("nome")).toString(), b.toMap().value(QStringLiteral("nome")).toString()) < 0;
    });
    return r;
}

QVariantMap Geral::sobre() const
{
    QVariantMap r;
    // sistema
    const QString os = lerArquivo(QStringLiteral("/etc/os-release"));
    const auto valor = [&](const QString &k) {
        const auto m = QRegularExpression(QStringLiteral("^%1=\"?([^\"\\n]*)\"?$").arg(k), QRegularExpression::MultilineOption).match(os);
        return m.hasMatch() ? m.captured(1) : QString();
    };
    r[QStringLiteral("sistema")] = valor(QStringLiteral("PRETTY_NAME"));
    r[QStringLiteral("kernel")] = QSysInfo::kernelVersion();
    r[QStringLiteral("nome")] = QSysInfo::machineHostName();
    // processador
    const QString cpu = lerArquivo(QStringLiteral("/proc/cpuinfo"));
    const auto mc = QRegularExpression(QStringLiteral("^model name\\s*:\\s*(.+)$"), QRegularExpression::MultilineOption).match(cpu);
    QString proc = mc.hasMatch() ? mc.captured(1).simplified() : QSysInfo::currentCpuArchitecture();
    proc.remove(QRegularExpression(QStringLiteral("\\((R|TM)\\)|CPU|Processor|\\d+-Core"), QRegularExpression::CaseInsensitiveOption));
    const int nucleos = cpu.count(QStringLiteral("processor\t"));
    r[QStringLiteral("processador")] = proc.simplified() + (nucleos > 0 ? QStringLiteral(" · %1 núcleos").arg(nucleos) : QString());
    // memória e disco
    const QLocale br(QLocale::Portuguese, QLocale::Brazil);
    const auto mm = QRegularExpression(QStringLiteral("^MemTotal:\\s*(\\d+)"), QRegularExpression::MultilineOption).match(lerArquivo(QStringLiteral("/proc/meminfo")));
    if (mm.hasMatch()) r[QStringLiteral("memoria")] = br.formattedDataSize(mm.captured(1).toLongLong() * 1024, 1, QLocale::DataSizeTraditionalFormat);
    const QStorageInfo d(QDir::rootPath());
    r[QStringLiteral("disco")] = QStringLiteral("%1 livres de %2").arg(Tamanho::disco(double(d.bytesAvailable())),
                                                                       Tamanho::disco(double(d.bytesTotal())));
    // todas as placas de vídeo, com o modelo
    const QStringList placas = placasDeVideo();
    r[QStringLiteral("placas")] = placas.isEmpty() ? QStringList{QStringLiteral("—")} : placas;
    return r;
}
