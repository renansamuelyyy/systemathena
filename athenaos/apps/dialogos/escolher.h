#pragma once
#include "../comum/tamanho.h"
// Janelas de Abrir e Salvar: lugares e aparelhos da lateral, nomes, checagem do que já existe e pasta nova.
#include "etiquetas.h"
#include "nomes.h"
#include <Solid/Device>
#include <Solid/DeviceNotifier>
#include <Solid/OpticalDrive>
#include <Solid/StorageAccess>
#include <Solid/StorageDrive>
#include <Solid/StorageVolume>
#include <QDateTime>
#include <QDir>
#include <QFileInfo>
#include <QImageReader>
#include <QLocale>
#include <QMimeDatabase>
#include <QObject>
#include <QStandardPaths>
#include <QUrl>

class Escolher : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QVariantList lugares READ lugares CONSTANT)
    Q_PROPERTY(QVariantList aparelhos READ aparelhos NOTIFY aparelhosMudou)
public:
    explicit Escolher(QObject *p = nullptr) : QObject(p) {}
    QVariantList lugares() const
    {
        const auto l = [](const char *nome, const char *icone, const QUrl &u) { return QVariantMap{{QStringLiteral("nome"), QString::fromUtf8(nome)}, {QStringLiteral("icone"), QString::fromLatin1(icone)}, {QStringLiteral("url"), u}}; };
        const auto u = [](QStandardPaths::StandardLocation x) { return QUrl::fromLocalFile(QStandardPaths::writableLocation(x)); };
        return {l("Recentes", "relogio", QUrl(QStringLiteral("recentlyused:/files"))), l("Área de trabalho", "mesa", u(QStandardPaths::DesktopLocation)), l("Documentos", "doc", u(QStandardPaths::DocumentsLocation)),
                l("Downloads", "baixar", u(QStandardPaths::DownloadLocation)), l("Imagens", "foto", u(QStandardPaths::PicturesLocation)), l("Músicas", "musica", u(QStandardPaths::MusicLocation)), l("Vídeos", "filme", u(QStandardPaths::MoviesLocation))};
    }
    QVariantList aparelhos()
    {
        if (!m_lidos) { m_lidos = true; ler(); auto *n = Solid::DeviceNotifier::instance(); connect(n, &Solid::DeviceNotifier::deviceAdded, this, &Escolher::ler); connect(n, &Solid::DeviceNotifier::deviceRemoved, this, &Escolher::ler); }
        return m_aparelhos;
    }
    Q_INVOKABLE void montar(const QString &udi)
    {
        Solid::Device d(udi); auto *a = d.as<Solid::StorageAccess>();
        if (!a) return;
        if (a->isAccessible()) { Q_EMIT montado(QUrl::fromLocalFile(a->filePath())); return; }
        connect(a, &Solid::StorageAccess::setupDone, this, [this, udi](Solid::ErrorType e) { Solid::Device d(udi); auto *a = d.as<Solid::StorageAccess>(); if (e == Solid::NoError && a) Q_EMIT montado(QUrl::fromLocalFile(a->filePath())); ler(); }, Qt::SingleShotConnection);
        a->setup();
    }
    Q_INVOKABLE QUrl pasta(const QString &p) const { return QUrl::fromLocalFile(p); }
    Q_INVOKABLE QUrl subir(const QUrl &u) const { return u.isLocalFile() ? QUrl::fromLocalFile(QFileInfo(QDir::cleanPath(u.toLocalFile())).absolutePath()) : QUrl::fromLocalFile(QDir::homePath()); }
    Q_INVOKABLE QString caminho(const QUrl &u) const { return u.toLocalFile(); }
    Q_INVOKABLE bool existe(const QString &c) const { return QFileInfo::exists(c); }
    Q_INVOKABLE bool ehPasta(const QString &c) const { return QFileInfo(c).isDir(); }
    Q_INVOKABLE bool podeGravar(const QString &p) const { return QFileInfo(p).isDir() && QFileInfo(p).isWritable(); }
    Q_INVOKABLE QString casa() const { return QDir::homePath(); }
    Q_INVOKABLE QString inicial(const QString &pedida, const QString &tipo) const
    {
        if (!pedida.isEmpty() && QFileInfo(pedida).isDir()) return QDir::cleanPath(pedida);
        const auto l = tipo == QLatin1String("foto") ? QStandardPaths::PicturesLocation : tipo == QLatin1String("video") ? QStandardPaths::MoviesLocation : tipo == QLatin1String("musica") ? QStandardPaths::MusicLocation : tipo == QLatin1String("baixar") ? QStandardPaths::DownloadLocation : QStandardPaths::DocumentsLocation;
        const QString p = QStandardPaths::writableLocation(l);
        return QFileInfo(p).isDir() ? p : QDir::homePath();
    }
    Q_INVOKABLE QString nomeDaPasta(const QString &p) const
    {
        const QString c = QDir::cleanPath(p);
        if (c == QDir::homePath()) return QStringLiteral("Pasta pessoal");
        if (c == QLatin1String("/")) return QStringLiteral("Arquivos do sistema");
        return QFileInfo(c).fileName();
    }
    Q_INVOKABLE QString iconeDaPasta(const QString &p) const
    {
        const QString c = QDir::cleanPath(p);
        static const QList<QPair<QStandardPaths::StandardLocation, const char *>> l{{QStandardPaths::DocumentsLocation, "folder-documents"}, {QStandardPaths::PicturesLocation, "folder-pictures"}, {QStandardPaths::DownloadLocation, "folder-downloads"}, {QStandardPaths::MusicLocation, "folder-music"}, {QStandardPaths::MoviesLocation, "folder-videos"}, {QStandardPaths::DesktopLocation, "user-desktop"}};
        for (const auto &[onde, i] : l) if (QStandardPaths::writableLocation(onde) == c) return QString::fromLatin1(i);
        return c == QDir::homePath() ? QStringLiteral("user-home") : QStringLiteral("folder");
    }
    // pasta nova; devolve o caminho dela ou vazio
    Q_INVOKABLE QString novaPasta(const QString &dentro, const QString &nome) const
    {
        const QString n = nome.trimmed();
        if (n.isEmpty() || n.contains(QLatin1Char('/')) || n == QLatin1String(".") || n == QLatin1String("..")) return {};
        const QString c = dentro + QLatin1Char('/') + n;
        return QFileInfo(c).isDir() || QDir().mkdir(c) ? c : QString();
    }
    Q_INVOKABLE QStringList cores() const { return Etiquetas::coresTodas(); }
    Q_INVOKABLE QStringList etiquetas() const { return Etiquetas::todas(); }
    // o tamanho e o dia de um arquivo ("2,4 MB, ontem"), e se é foto
    Q_INVOKABLE QVariantMap sobre(const QString &c) const
    {
        const QFileInfo f(c); if (!f.exists()) return {};
        const QLocale br(QLocale::Portuguese, QLocale::Brazil);
        const QDate d = f.lastModified().date(), h = QDate::currentDate();
        const QString dia = d == h ? QStringLiteral("hoje") : d == h.addDays(-1) ? QStringLiteral("ontem") : br.toString(d, d.year() == h.year() ? QStringLiteral("d 'de' MMMM") : QStringLiteral("d 'de' MMMM 'de' yyyy"));
        const QMimeType m = QMimeDatabase().mimeTypeForFile(f);
        const bool foto = m.name().startsWith(QLatin1String("image/")) && QImageReader(c).canRead();
        return {{QStringLiteral("texto"), f.isDir() ? QStringLiteral("Pasta, %1").arg(dia) : Tamanho::disco(double(f.size())) + QStringLiteral(", ") + dia}, {QStringLiteral("foto"), foto}, {QStringLiteral("icone"), f.isDir() ? iconeDaPasta(c) : m.iconName()}, {QStringLiteral("quando"), f.lastModified()}, {QStringLiteral("tamanho"), f.size()}};
    }
    Q_INVOKABLE QString nomeLivre(const QString &c) const
    {
        const QFileInfo f(c); QString fim = f.completeSuffix(); if (fim.contains(QLatin1Char('.')) && !fim.startsWith(QLatin1String("tar."))) fim = f.suffix();
        QString base = f.fileName(); if (!fim.isEmpty()) { base.chop(fim.size() + 1); fim.prepend(QLatin1Char('.')); }
        for (int i = 2;; ++i) { const QString n = QStringLiteral("%1 %2%3").arg(base).arg(i).arg(fim); if (!QFileInfo::exists(f.absolutePath() + QLatin1Char('/') + n)) return n; }
    }
    // o nome do botão azul: o do app, a não ser que seja um genérico ("OK", "_Open")
    Q_INVOKABLE QString rotulo(QString dado, const QString &nosso) const
    {
        dado.remove(QLatin1Char('_')).remove(QLatin1Char('&'));
        static const QSet<QString> comuns{QStringLiteral("ok"), QStringLiteral("open"), QStringLiteral("select"), QStringLiteral("choose"), QStringLiteral("save"), QStringLiteral("abrir"), QStringLiteral("salvar"), QStringLiteral("selecionar"), QStringLiteral("escolher"), QStringLiteral("guardar")};
        return dado.trimmed().isEmpty() || comuns.contains(dado.trimmed().toLower()) ? nosso : dado.trimmed();
    }
    // o que os filtros pedem, em palavras: "uma foto", "fotos", "um vídeo", "um arquivo"
    Q_INVOKABLE QVariantMap oQue(const QVariantList &filtros, bool pasta, bool varios) const
    {
        if (pasta) return {{QStringLiteral("frase"), varios ? QStringLiteral("pastas") : QStringLiteral("uma pasta")}, {QStringLiteral("tipo"), QStringLiteral("pasta")}};
        QSet<QString> t; QMimeDatabase db;
        for (const QVariant &f : filtros)
            for (const QString &p : f.toMap().value(QStringLiteral("padroes")).toStringList()) {
                if (p == QLatin1String("*") || p == QLatin1String("*.*") || p == QLatin1String("application/octet-stream")) continue;
                const QString m = p.contains(QLatin1Char('/')) ? p : db.mimeTypeForFile(QString(p).replace(QLatin1Char('*'), QLatin1Char('a')).remove(QRegularExpression(QStringLiteral("[\\[\\]]"))), QMimeDatabase::MatchExtension).name();
                t.insert(m.startsWith(QLatin1String("image/")) ? QStringLiteral("foto") : m.startsWith(QLatin1String("video/")) ? QStringLiteral("video") : m.startsWith(QLatin1String("audio/")) ? QStringLiteral("musica") : m == QLatin1String("application/pdf") ? QStringLiteral("pdf") : QStringLiteral("arquivo"));
            }
        const QString u = t.size() == 1 ? *t.cbegin() : t == QSet<QString>{QStringLiteral("foto"), QStringLiteral("video")} ? QStringLiteral("fotovideo") : QStringLiteral("arquivo");
        static const QHash<QString, QPair<QString, QString>> n{{"foto", {"uma foto", "fotos"}}, {"video", {QStringLiteral("um vídeo"), QStringLiteral("vídeos")}}, {"musica", {QStringLiteral("uma música"), QStringLiteral("músicas")}}, {"pdf", {"um PDF", "PDFs"}}, {"fotovideo", {QStringLiteral("uma foto ou um vídeo"), QStringLiteral("fotos ou vídeos")}}, {"arquivo", {"um arquivo", "arquivos"}}};
        return {{QStringLiteral("frase"), varios ? n[u].second : n[u].first}, {QStringLiteral("tipo"), u == QLatin1String("fotovideo") ? QStringLiteral("foto") : u}};
    }
    // a terminação que o formato escolhido pede ("*.txt" → "txt")
    Q_INVOKABLE QStringList terminacoes(const QVariantMap &filtro) const
    {
        QStringList r; QMimeDatabase db;
        for (const QString &p : filtro.value(QStringLiteral("padroes")).toStringList()) {
            if (p.contains(QLatin1Char('/'))) { if (!p.endsWith(QLatin1Char('*'))) if (const QString s = db.mimeTypeForName(p).preferredSuffix(); !s.isEmpty()) r << s; }
            else {
                QString s = p; static const QRegularExpression par(QStringLiteral("\\[(\\w)\\w\\]")); s.replace(par, QStringLiteral("\\1"));     // "*.[tT][xX][tT]" → "*.txt"
                if (s.startsWith(QLatin1String("*.")) && !s.mid(2).contains(QLatin1Char('*')) && s.size() > 2) r << s.mid(2).toLower();
            }
        }
        r.removeDuplicates();
        return r;
    }
Q_SIGNALS:
    void aparelhosMudou();
    void montado(const QUrl &url);
private:
    void ler()
    {
        QVariantList r;
        for (const Solid::Device &d : Solid::Device::listFromType(Solid::DeviceInterface::StorageAccess)) {
            Solid::Device p = d; for (int i = 0; i < 4 && p.isValid() && !p.is<Solid::StorageDrive>(); ++i) p = p.parent();
            const auto *drive = p.isValid() ? p.as<Solid::StorageDrive>() : nullptr;
            if (!drive || !(drive->isRemovable() || drive->isHotpluggable())) continue;
            const auto *v = d.as<Solid::StorageVolume>();
            if (v && (v->isIgnored() || v->usage() != Solid::StorageVolume::FileSystem)) continue;
            const auto *a = d.as<Solid::StorageAccess>();
            if (!a || a->filePath().startsWith(QLatin1String("/run/live/"))) continue;
            const QString nome = v && !v->label().isEmpty() ? v->label() : d.description();
            r << QVariantMap{{QStringLiteral("udi"), d.udi()}, {QStringLiteral("nome"), nome.isEmpty() ? QStringLiteral("Pendrive") : nome}, {QStringLiteral("icone"), QStringLiteral("pen")}, {QStringLiteral("url"), a->isAccessible() ? QUrl::fromLocalFile(a->filePath()) : QUrl()}};
        }
        // cofres abertos (montados na pasta pessoal pelo app Criptografia)
        QFile m(QStringLiteral("/proc/self/mounts"));
        if (m.open(QIODevice::ReadOnly))
            for (const QByteArray &l : m.readAll().split('\n')) {
                const auto c = l.split(' ');
                if (c.size() < 3 || !(c[2].contains("gocryptfs") || c[0].contains("athena-cofre"))) continue;
                const QString p = QString::fromUtf8(c[1]).replace(QStringLiteral("\\040"), QStringLiteral(" "));
                r << QVariantMap{{QStringLiteral("udi"), QString()}, {QStringLiteral("nome"), QFileInfo(p).fileName()}, {QStringLiteral("icone"), QStringLiteral("cadeado")}, {QStringLiteral("url"), QUrl::fromLocalFile(p)}};
            }
        if (r != m_aparelhos) { m_aparelhos = r; Q_EMIT aparelhosMudou(); }
    }
    QVariantList m_aparelhos; bool m_lidos = false;
};
