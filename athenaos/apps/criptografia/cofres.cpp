#include "cofres.h"
#include "../comum/hora.h"
#include "rastros.h"
#include <KConfigGroup>
#include <QCoreApplication>
#include <QDateTime>
#include <QDesktopServices>
#include <QDir>
#include <QDirIterator>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLocale>
#include <QProcess>
#include <QStandardPaths>
#include <QUrl>
#include <QUuid>
#include <functional>
#include <QPointer>
#include <QtConcurrent/QtConcurrent>

namespace
{
QString programa(const QStringList &nomes)
{
    for (const QString &n : nomes) {
        const QString p = QStandardPaths::findExecutable(n);
        if (!p.isEmpty()) return p;
    }
    return {};
}
QString montagensAgora()
{
    QFile f(QStringLiteral("/proc/self/mounts"));
    return f.open(QIODevice::ReadOnly) ? QString::fromUtf8(f.readAll()) : QString();
}
bool montado(const QString &mounts, const QString &onde)
{
    QString e = onde;
    e.replace(QLatin1Char(' '), QStringLiteral("\\040"));
    for (const QString &l : mounts.split(QLatin1Char('\n'))) {
        const QStringList c = l.split(QLatin1Char(' '));
        // cofre comum (gocryptfs) ou forte (área do arquivo aberta pelo serviço do sistema)
        if (c.size() > 2 && c[1] == e && (c[2].contains(QLatin1String("gocryptfs")) || c[0].startsWith(QLatin1String("/dev/mapper/athena-cofre-")))) return true;
    }
    return false;
}
QPair<double, int> medir(const QString &pasta, bool cifrada)
{
    double t = 0;
    int n = 0;
    QDirIterator it(pasta, QDir::Files | QDir::Hidden | QDir::NoSymLinks, QDirIterator::Subdirectories);
    while (it.hasNext()) {
        it.next();
        const QString nome = it.fileName();
        if (cifrada && (nome == QLatin1String("gocryptfs.conf") || nome == QLatin1String("gocryptfs.diriv"))) continue;
        t += it.fileInfo().size();
        ++n;
    }
    return {t, n};
}
}

Cofres::Cofres(QObject *pai)
    : QObject(pai)
    , m_cfg(KSharedConfig::openConfig(QStringLiteral("athena-cofresrc"), KConfig::SimpleConfig))
{
    // trancado sozinho (tempo sem uso) ou por outro programa: confere as montagens a cada 2 s
    m_conferir.setInterval(2000);
    connect(&m_conferir, &QTimer::timeout, this, [this] {
        const QString m = montagensAgora();
        if (m != m_montagens) ler();
    });
    m_conferir.start();
    ler();
}

bool Cofres::temGocryptfs() const { return !programa({QStringLiteral("gocryptfs")}).isEmpty(); }
QString Cofres::pastaCifrada(const QString &id) { return QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + QStringLiteral("/athena/cofres/") + id; }
QString Cofres::pastaAberta(const QString &nome) { return QDir::homePath() + QStringLiteral("/Cofres/") + nome; }

void Cofres::ler()
{
    m_cfg->reparseConfiguration();
    m_montagens = montagensAgora();
    const QJsonArray l = QJsonDocument::fromJson(m_cfg->group(QStringLiteral("Cofres")).readEntry("Lista", QStringLiteral("[]")).toUtf8()).array();
    const QLocale br(QLocale::Portuguese, QLocale::Brazil);
    QVariantList r;
    for (const auto &x : l) {
        QVariantMap c = x.toObject().toVariantMap();
        const QString id = c.value(QStringLiteral("id")).toString(), nome = c.value(QStringLiteral("nome")).toString();
        const bool aberto = montado(m_montagens, pastaAberta(nome));
        // o tamanho vem depois (contar os arquivos de um cofre grande leva tempo): mantém o último conhecido
        const QVariantMap antes = cofre(id);
        const double tam = antes.value(QStringLiteral("aberto")).toBool() == aberto ? antes.value(QStringLiteral("tamanho"), -1.0).toDouble() : -1.0;
        const int n = antes.value(QStringLiteral("arquivos"), -1).toInt();
        const int apos = c.value(QStringLiteral("trancarApos"), 15).toInt();
        c.insert(QStringLiteral("aberto"), aberto);
        c.insert(QStringLiteral("pasta"), QStringLiteral("Pasta pessoal › Cofres › ") + nome);
        c.insert(QStringLiteral("tamanho"), tam);
        c.insert(QStringLiteral("arquivos"), n);
        c.insert(QStringLiteral("trancarApos"), apos);
        c.insert(QStringLiteral("criadoTexto"), br.toString(QDateTime::fromMSecsSinceEpoch(qint64(c.value(QStringLiteral("criado")).toDouble())).date(), QStringLiteral("d 'de' MMMM 'de' yyyy")));
        c.insert(QStringLiteral("forte"), c.value(QStringLiteral("forte")).toBool());
        if (c.value(QStringLiteral("copiaUltima")).toDouble() > 0) {
            const QDateTime u = QDateTime::fromMSecsSinceEpoch(qint64(c.value(QStringLiteral("copiaUltima")).toDouble()));
            c.insert(QStringLiteral("copiaTexto"), (u.date() == QDate::currentDate() ? QStringLiteral("hoje, ") : br.toString(u.date(), QStringLiteral("d/MM, "))) + u.toString(Hora::formato()));
        }
        r.append(c);
    }
    m_lista = r;
    Q_EMIT mudou();
    // tamanho e quantos arquivos, de cada cofre, fora da janela
    QList<std::tuple<QString, QString, bool>> medidas;
    for (const QVariant &v : std::as_const(m_lista)) {
        const QVariantMap c = v.toMap();
        const bool aberto = c.value(QStringLiteral("aberto")).toBool();
        // cofre forte trancado: o tamanho de dentro é segredo (o arquivo tem sempre o mesmo tamanho)
        if (c.value(QStringLiteral("forte")).toBool() && !aberto) continue;
        medidas.append({c.value(QStringLiteral("id")).toString(),
                        aberto ? pastaAberta(c.value(QStringLiteral("nome")).toString()) : pastaCifrada(c.value(QStringLiteral("id")).toString()), aberto});
    }
    QPointer<Cofres> eu(this);
    (void)QtConcurrent::run([eu, medidas] {
        QHash<QString, QPair<double, int>> r;
        for (const auto &[id, pasta, aberto] : medidas) r.insert(id, medir(pasta, !aberto));
        QMetaObject::invokeMethod(qApp, [eu, r] {
            if (!eu) return;
            for (QVariant &v : eu->m_lista) {
                QVariantMap c = v.toMap();
                const QString id = c.value(QStringLiteral("id")).toString();
                if (!r.contains(id)) continue;
                c.insert(QStringLiteral("tamanho"), r.value(id).first);
                c.insert(QStringLiteral("arquivos"), r.value(id).second);
                v = c;
            }
            Q_EMIT eu->mudou();
        }, Qt::QueuedConnection);
    });
}

QVariantMap Cofres::cofre(const QString &id) const
{
    for (const QVariant &v : m_lista)
        if (v.toMap().value(QStringLiteral("id")).toString() == id) return v.toMap();
    return {};
}

void Cofres::gravarLista(const QVariantList &l)
{
    QJsonArray a;
    for (const QVariant &v : l) {
        QVariantMap c = v.toMap();
        // só o que é do cofre (o resto é calculado na hora)
        for (const char *k : {"aberto", "pasta", "tamanho", "arquivos", "criadoTexto", "copiaTexto"}) c.remove(QLatin1String(k));
        a.append(QJsonObject::fromVariantMap(c));
    }
    m_cfg->group(QStringLiteral("Cofres")).writeEntry("Lista", QString::fromUtf8(QJsonDocument(a).toJson(QJsonDocument::Compact)), KConfig::Notify);
    m_cfg->sync();
}

void Cofres::rodarComSenha(const QStringList &args, const QString &senha, std::function<void(int, const QString &)> fim)
{
    auto *p = new QProcess(this);
    p->setProcessChannelMode(QProcess::MergedChannels);
    connect(p, &QProcess::finished, this, [p, fim](int codigo, QProcess::ExitStatus estado) {
        const QString saida = QString::fromUtf8(p->readAll());
        p->deleteLater();
        fim(estado == QProcess::NormalExit ? codigo : -1, saida);
    });
    connect(p, &QProcess::errorOccurred, this, [p, fim](QProcess::ProcessError e) {
        if (e != QProcess::FailedToStart) return;
        p->deleteLater();
        fim(-2, QString());
    });
    p->start(programa({QStringLiteral("gocryptfs")}), args);
    QByteArray b = senha.toUtf8() + '\n';
    p->write(b);
    p->closeWriteChannel();
    b.fill('\0');
}

void Cofres::criar(const QString &nomeDado, const QString &senha)
{
    QString nome = nomeDado.trimmed();
    nome.remove(QLatin1Char('/'));
    if (nome.isEmpty()) { Q_EMIT resultado(QStringLiteral("criar"), false, QStringLiteral("Dê um nome para o cofre.")); return; }
    if (senha.size() < 6) { Q_EMIT resultado(QStringLiteral("criar"), false, QStringLiteral("A senha precisa ter pelo menos 6 caracteres.")); return; }
    for (const QVariant &v : std::as_const(m_lista))
        if (v.toMap().value(QStringLiteral("nome")).toString().compare(nome, Qt::CaseInsensitive) == 0) {
            Q_EMIT resultado(QStringLiteral("criar"), false, QStringLiteral("Já existe um cofre com esse nome."));
            return;
        }
    if (!temGocryptfs()) { Q_EMIT resultado(QStringLiteral("criar"), false, QStringLiteral("Falta o gocryptfs no sistema.")); return; }
    const QString id = QUuid::createUuid().toString(QUuid::WithoutBraces).left(8);
    const QString cifrada = pastaCifrada(id);
    QDir().mkpath(cifrada);
    QFile::setPermissions(cifrada, QFileDevice::ReadOwner | QFileDevice::WriteOwner | QFileDevice::ExeOwner);
    setOcupado(true);
    rodarComSenha({QStringLiteral("-init"), QStringLiteral("-q"), QStringLiteral("--"), cifrada}, senha, [this, id, nome, senha, cifrada](int codigo, const QString &) {
        if (codigo != 0) {
            QDir(cifrada).removeRecursively();
            setOcupado(false);
            Q_EMIT resultado(QStringLiteral("criar"), false, QStringLiteral("Não deu para criar o cofre."));
            return;
        }
        QVariantList l = m_lista;
        l.append(QVariantMap{{QStringLiteral("id"), id}, {QStringLiteral("nome"), nome}, {QStringLiteral("criado"), double(QDateTime::currentMSecsSinceEpoch())},
                             {QStringLiteral("trancarApos"), 15}});
        gravarLista(l);
        ler();
        setOcupado(false);
        Q_EMIT resultado(QStringLiteral("criar"), true, id);
        destrancar(id, senha);   // já abre o cofre novo para pôr os arquivos
    });
}

void Cofres::destrancar(const QString &id, const QString &senha)
{
    const QVariantMap c = cofre(id);
    if (c.isEmpty()) return;
    if (c.value(QStringLiteral("aberto")).toBool()) { abrir(id); return; }
    const QString onde = pastaAberta(c.value(QStringLiteral("nome")).toString());
    QDir().mkpath(onde);
    QStringList args{QStringLiteral("-q")};
    const int apos = c.value(QStringLiteral("trancarApos")).toInt();
    if (apos > 0) args << QStringLiteral("-idle") << QStringLiteral("%1m").arg(apos);
    args << QStringLiteral("--") << pastaCifrada(id) << onde;
    setOcupado(true);
    rodarComSenha(args, senha, [this, id, onde](int codigo, const QString &) {
        setOcupado(false);
        ler();
        if (codigo == 0) { Q_EMIT resultado(QStringLiteral("destrancar"), true, QString()); abrir(id); return; }
        QDir().rmdir(onde);
        // 12: senha errada (código do gocryptfs)
        Q_EMIT resultado(QStringLiteral("destrancar"), false, codigo == 12 ? QStringLiteral("Senha errada.") : QStringLiteral("Não deu para destrancar."));
    });
}

void Cofres::trancar(const QString &id)
{
    const QVariantMap c = cofre(id);
    if (c.isEmpty()) return;
    const QString onde = pastaAberta(c.value(QStringLiteral("nome")).toString());
    auto *p = new QProcess(this);
    p->setProcessChannelMode(QProcess::MergedChannels);
    setOcupado(true);
    connect(p, &QProcess::finished, this, [this, p, onde](int codigo) {
        p->deleteLater();
        setOcupado(false);
        if (codigo == 0) { QDir().rmdir(onde); limparRastros(onde); }
        ler();
        Q_EMIT resultado(QStringLiteral("trancar"), codigo == 0, codigo == 0 ? QString() : QStringLiteral("Tem arquivo do cofre aberto. Feche e tente de novo."));
    });
    p->start(programa({QStringLiteral("fusermount3"), QStringLiteral("fusermount")}), {QStringLiteral("-u"), onde});
}

void Cofres::abrir(const QString &id)
{
    const QVariantMap c = cofre(id);
    if (c.value(QStringLiteral("aberto")).toBool()) QDesktopServices::openUrl(QUrl::fromLocalFile(pastaAberta(c.value(QStringLiteral("nome")).toString())));
}

void Cofres::apagar(const QString &id)
{
    const QVariantMap c = cofre(id);
    if (c.isEmpty() || c.value(QStringLiteral("aberto")).toBool()) { Q_EMIT resultado(QStringLiteral("apagar"), false, QStringLiteral("Tranque o cofre antes de apagar.")); return; }
    // vai para a Lixeira ainda embaralhado: dá para desfazer (e só abre com a senha)
    if (!QFile::moveToTrash(pastaCifrada(id))) QDir(pastaCifrada(id)).removeRecursively();
    QVariantList l;
    for (const QVariant &v : std::as_const(m_lista))
        if (v.toMap().value(QStringLiteral("id")).toString() != id) l.append(v);
    gravarLista(l);
    ler();
    Q_EMIT resultado(QStringLiteral("apagar"), true, QString());
}

void Cofres::trancarApos(const QString &id, int minutos)
{
    QVariantList l = m_lista;
    for (QVariant &v : l) {
        QVariantMap c = v.toMap();
        if (c.value(QStringLiteral("id")).toString() == id) { c.insert(QStringLiteral("trancarApos"), minutos); v = c; }
    }
    gravarLista(l);
    ler();
}

bool Cofres::existeNome(const QString &nome) const
{
    for (const QVariant &v : m_lista)
        if (v.toMap().value(QStringLiteral("nome")).toString().compare(nome, Qt::CaseInsensitive) == 0) return true;
    return false;
}

void Cofres::adicionar(const QVariantMap &c)
{
    QVariantList l = m_lista;
    l.append(c);
    gravarLista(l);
    ler();
}

void Cofres::atualizar(const QString &id, const QVariantMap &campos)
{
    QVariantList l = m_lista;
    for (QVariant &v : l) {
        QVariantMap c = v.toMap();
        if (c.value(QStringLiteral("id")).toString() != id) continue;
        for (auto it = campos.cbegin(); it != campos.cend(); ++it) c.insert(it.key(), it.value());
        v = c;
    }
    gravarLista(l);
    ler();
}

void Cofres::remover(const QString &id)
{
    QVariantList l;
    for (const QVariant &v : std::as_const(m_lista))
        if (v.toMap().value(QStringLiteral("id")).toString() != id) l.append(v);
    gravarLista(l);
    ler();
}

QString Cofres::arquivoAbertos() { return QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation) + QStringLiteral("/athena/cofres-abertos.json"); }

void Cofres::anotarAberto(const QString &id, const QString &chave)
{
    // na memória (XDG_RUNTIME_DIR): com que chave cada cofre forte foi aberto, para o vigia trancar se ela sair
    QDir().mkpath(QFileInfo(arquivoAbertos()).path());
    QFile f(arquivoAbertos());
    QJsonObject o;
    if (f.open(QIODevice::ReadOnly)) { o = QJsonDocument::fromJson(f.readAll()).object(); f.close(); }
    if (chave == QLatin1String("-")) o.remove(id);
    else o.insert(id, chave);
    if (f.open(QIODevice::WriteOnly | QIODevice::Truncate)) f.write(QJsonDocument(o).toJson(QJsonDocument::Compact));
    ler();
}
