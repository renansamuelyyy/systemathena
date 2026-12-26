#include "detalhes.h"
#include "../comum/delegado.h"
#include "../fotos/exif.h"
#include "../fotos/video.h"

#include <KApplicationTrader>
#include <KFileItem>
#include <KIO/CopyJob>
#include <KIO/FileUndoManager>
#include <QClipboard>
#include <QCryptographicHash>
#include <QDir>
#include <QFileInfo>
#include <QGuiApplication>
#include <QImageReader>
#include <QLibrary>
#include <QLocale>
#include <QElapsedTimer>
#include <QMimeDatabase>
#include <QMutex>
#include <QRegularExpression>
#include <QPointer>
#include <QStandardPaths>
#include <QStorageInfo>
#include <QThreadPool>
#include <QtConcurrent>
#include <array>
#include <fts.h>
#include <sys/stat.h>
#include <sys/vfs.h>
#include <unistd.h>

namespace
{
const QLocale BR(QLocale::Portuguese, QLocale::Brazil);
QString tam(qint64 b) { return BR.formattedDataSize(b, b < 1000000 ? 0 : 1, QLocale::DataSizeSIFormat).replace(QLatin1String("kB"), QLatin1String("KB")); }
QString cap(QString s) { if (!s.isEmpty()) s[0] = s[0].toUpper(); return s; }

QString quando(const QDateTime &t)
{
    if (!t.isValid()) return {};
    const QDateTime d = t.toLocalTime(); const qint64 n = d.date().daysTo(QDate::currentDate());
    const QString h = BR.toString(d.time(), QStringLiteral("HH:mm"));
    if (n == 0) return QStringLiteral("hoje, ") + h;
    if (n == 1) return QStringLiteral("ontem, ") + h;
    return BR.toString(d.date(), QStringLiteral("d 'de' MMMM 'de' yyyy, ")) + h;
}
QString lugar(const QString &p)
{
    if (p == QLatin1String("/")) return QStringLiteral("Este computador");
    if (p == QDir::homePath()) return QStringLiteral("Início");
    return p.section(QLatin1Char('/'), -1);
}
QString duracao(qint64 ms)
{
    const int s = int((ms + 500) / 1000);
    return s >= 3600 ? QStringLiteral("%1:%2:%3").arg(s / 3600).arg(s / 60 % 60, 2, 10, QLatin1Char('0')).arg(s % 60, 2, 10, QLatin1Char('0')) : QStringLiteral("%1:%2").arg(s / 60).arg(s % 60, 2, 10, QLatin1Char('0'));
}

// os tipos que a pessoa conhece
enum Classe { Foto, Video, Musica, Documento, Compactado, Programa, Outro, NClasses };
struct NomeClasse { const char *um, *varios, *titulo, *cor; };
const std::array<NomeClasse, NClasses> CLASSES{{{"foto", "fotos", "Fotos", "#3478F6"}, {"vídeo", "vídeos", "Vídeos", "#FF9500"}, {"música", "músicas", "Músicas", "#FF2D55"}, {"documento", "documentos", "Documentos", "#30B0C7"},
                                                {"compactado", "compactados", "Compactados", "#AF52DE"}, {"programa", "programas", "Programas", "#34C759"}, {"outro arquivo", "outros arquivos", "Outros", "#8E8E93"}}};
Classe classeDoMime(const QString &m)
{
    if (m.startsWith(QLatin1String("image/"))) return Foto;
    if (m.startsWith(QLatin1String("video/"))) return Video;
    if (m.startsWith(QLatin1String("audio/"))) return Musica;
    static const QRegularExpression doc(QStringLiteral("^text/|pdf|epub|msword|officedocument|opendocument|ms-excel|ms-powerpoint|rtf|x-latex|x-tex")), zip(QStringLiteral("zip|x-rar|vnd\\.rar|7z|x-tar|-compressed|gzip|bzip|x-xz|zstd|x-cd-image|x-iso9660-image$")),
        prog(QStringLiteral("x-executable|x-pie-executable|appimage|debian\\.binary|x-ms-dos-executable|x-msdownload|x-msi|portable-executable|x-desktop|flatpak|x-sharedlib"));
    if (prog.match(m).hasMatch()) return Programa;
    if (doc.match(m).hasMatch()) return Documento;
    return zip.match(m).hasMatch() ? Compactado : Outro;
}
Classe classeDoNome(const QString &nome, QHash<QString, int> &vistos)
{
    const int p = nome.lastIndexOf(QLatin1Char('.'));
    const QString s = p > 0 ? nome.mid(p + 1).toLower() : QString();
    if (s.isEmpty() || s.size() > 12) return Outro;
    const auto it = vistos.constFind(s);
    if (it != vistos.constEnd()) return Classe(*it);
    static const QMimeDatabase b;
    const Classe c = classeDoMime(b.mimeTypeForFile(QStringLiteral("x.") + s, QMimeDatabase::MatchExtension).name());
    vistos.insert(s, c);
    return c;
}
QString lista(const QStringList &l) { return l.size() < 2 ? l.value(0) : l.mid(0, l.size() - 1).join(QStringLiteral(", ")) + QStringLiteral(" e ") + l.last(); }
QString plural(qint64 n, const char *um, const char *varios) { return QStringLiteral("%1 %2").arg(BR.toString(n), QString::fromUtf8(n == 1 ? um : varios)); }

struct Soma {
    std::array<qint64, NClasses> n{}, bytes{};
    qint64 pastas = 0, total = 0, fechadas = 0;
};
// dá os números de uma contagem do jeito que a janela mostra (as três partes maiores e o resto junto)
QVariantMap mostrar(const Soma &s, bool pronta, bool partes)
{
    QVariantMap r{{QStringLiteral("pronta"), pronta}, {QStringLiteral("tamanho"), tam(s.total)}, {QStringLiteral("bytes"), s.total}};
    QStringList l; qint64 outros = 0; int mostrados = 0;
    std::array<int, NClasses> ordem{}; for (int i = 0; i < NClasses; ++i) ordem[i] = i;
    std::stable_sort(ordem.begin(), ordem.end() - 1, [&](int a, int b) { return s.n[a] > s.n[b]; });
    for (int i : ordem) { if (!s.n[i]) continue; if (i == Outro || mostrados == 3) { outros += s.n[i]; continue; } l << plural(s.n[i], CLASSES[i].um, CLASSES[i].varios); ++mostrados; }
    if (outros) l << (l.isEmpty() ? plural(outros, "arquivo", "arquivos") : plural(outros, "outro arquivo", "outros arquivos"));
    if (s.pastas) l << plural(s.pastas, "pasta", "pastas");
    r[QStringLiteral("resumo")] = l.isEmpty() ? (pronta ? QStringLiteral("Vazia") : QString()) : lista(l);
    QVariantList p;
    if (partes && s.total > 0) {
        std::stable_sort(ordem.begin(), ordem.end() - 1, [&](int a, int b) { return s.bytes[a] > s.bytes[b]; });
        qint64 resto = 0; int k = 0;
        for (int i : ordem) {
            if (!s.bytes[i]) continue;
            if (i == Outro || k == 3 || s.bytes[i] * 200 < s.total) { resto += s.bytes[i]; continue; }
            ++k; p << QVariantMap{{QStringLiteral("nome"), QString::fromUtf8(CLASSES[i].titulo)}, {QStringLiteral("texto"), tam(s.bytes[i])}, {QStringLiteral("parte"), double(s.bytes[i]) / s.total}, {QStringLiteral("cor"), QString::fromLatin1(CLASSES[i].cor)}};
        }
        if (resto) p << QVariantMap{{QStringLiteral("nome"), QString::fromUtf8(CLASSES[Outro].titulo)}, {QStringLiteral("texto"), tam(resto)}, {QStringLiteral("parte"), double(resto) / s.total}, {QStringLiteral("cor"), QString::fromLatin1(CLASSES[Outro].cor)}};
    }
    r[QStringLiteral("partes")] = p;
    r[QStringLiteral("fechadas")] = s.fechadas;
    return r;
}

// vídeo e música: tamanho e duração, pela mesma biblioteca do Fotos (só entra na memória se precisar)
QLibrary &biblioteca()
{
    static QLibrary l(qEnvironmentVariable("ATHENA_FOTOS_VIDEO", QStringLiteral(ATHENA_LIB "/libathena-fotos-video.so")));
    static QMutex m; QMutexLocker t(&m);
    if (!l.isLoaded()) l.load();
    return l;
}
InfoVideo midia(const QString &c)
{
    InfoVideo r;
    if (auto f = reinterpret_cast<FnInfoVideo>(biblioteca().resolve("athena_video_info"))) f(c, &r);
    return r;
}

// pendrive formatado como no Windows: não guarda quem pode mexer em cada arquivo
bool semDono(const QString &c)
{
    struct statfs s;
    if (statfs(QFile::encodeName(c).constData(), &s) != 0) return false;
    switch (quint32(s.f_type)) { case 0x4d44: case 0x2011BAB0: case 0x5346544E: case 0x7366746E: case 0x65735546: case 0x9660: case 0x15013346: return true; }
    return false;
}
bool ehPrograma(const QString &m)
{
    static const QStringList l{QStringLiteral("application/x-executable"), QStringLiteral("application/x-pie-executable"), QStringLiteral("application/vnd.appimage"), QStringLiteral("application/x-iso9660-appimage"), QStringLiteral("application/x-shellscript"), QStringLiteral("text/x-python"), QStringLiteral("text/x-python3"), QStringLiteral("application/x-perl"), QStringLiteral("application/x-ruby")};
    return l.contains(m);
}
mode_t comNivel(mode_t m, bool outros, int nivel, bool pasta)
{
    const mode_t r = outros ? 0044 : 0400, w = outros ? 0022 : 0200, x = outros ? 0011 : 0100;
    m &= ~(r | w | (outros || pasta ? x : 0));
    if (nivel >= 1) { m |= r; if (pasta || (outros && (m & 0100))) m |= x; }
    if (nivel >= 2) m |= w;
    return m & 07777;
}
int nivelDe(mode_t m, bool outros)
{
    if (!outros) return m & 0200 ? 2 : m & 0400 ? 1 : 0;
    // "outras pessoas" é o grupo e os outros: vale o que o de fora consegue
    return m & 0002 ? 2 : m & 0004 ? 1 : 0;
}
}

Detalhes::Detalhes(QObject *pai) : QObject(pai)
{
    m_reler.setSingleShot(true); m_reler.setInterval(250);
    connect(&m_reler, &QTimer::timeout, this, &Detalhes::ler);
    const auto mexeram = [this] { m_reler.start(); };
    connect(&m_vigia, &QFileSystemWatcher::fileChanged, this, mexeram);
    connect(&m_vigia, &QFileSystemWatcher::directoryChanged, this, mexeram);
}
QImage Detalhes::quadro(const QString &video, int lado)
{
    QImage i;
    if (auto f = reinterpret_cast<FnQuadroVideo>(biblioteca().resolve("athena_video_quadro"))) f(video, lado, &i);
    return i;
}
Detalhes::~Detalhes() { parar(); }

void Detalhes::parar() { for (Freio *f : {&m_contagem, &m_aplicacao, &m_leitura}) if (*f) { **f = true; f->reset(); } }

QStringList Detalhes::caminhos() const { QStringList l; for (const QUrl &u : m_urls) if (u.isLocalFile()) l << QDir::cleanPath(u.toLocalFile()); return l; }

void Detalhes::setUrls(const QList<QUrl> &u)
{
    parar();
    m_urls.clear();
    // "desktop:/foto.jpg" e outros endereços do KDE que têm um arquivo de verdade por trás
    for (const QUrl &x : u) { bool local = false; const QUrl v = x.isLocalFile() ? x : KFileItem(x).mostLocalUrl(&local); m_urls << (local || x.isLocalFile() ? v.adjusted(QUrl::StripTrailingSlash) : x); }
    m_conta.clear(); m_prova.clear(); m_dentro.clear();
    if (!m_vigia.files().isEmpty()) m_vigia.removePaths(m_vigia.files());
    if (!m_vigia.directories().isEmpty()) m_vigia.removePaths(m_vigia.directories());
    ler();
    QStringList v = caminhos().mid(0, 40); for (const QString &c : caminhos().mid(0, 4)) v << QFileInfo(c).absolutePath();
    v.removeDuplicates(); if (!v.isEmpty()) m_vigia.addPaths(v);
    contar();
}

void Detalhes::ler()
{
    const QStringList cs = caminhos();
    if (!cs.isEmpty() && std::none_of(cs.cbegin(), cs.cend(), [](const QString &c) { const QFileInfo i(c); return i.exists() || i.isSymLink(); })) { Q_EMIT sumiu(); return; }
    QVariantMap d; QVariantList linhas;
    const auto linha = [&](const char *r, const QString &v, bool leva = false) { if (!v.isEmpty()) linhas << QVariantMap{{QStringLiteral("rotulo"), QString::fromUtf8(r)}, {QStringLiteral("valor"), v}, {QStringLiteral("leva"), leva}}; };
    m_mime.clear();
    static const QMimeDatabase base;
    if (m_urls.size() > 1) {
        d[QStringLiteral("varios")] = true;
        d[QStringLiteral("nome")] = QStringLiteral("%1 itens").arg(BR.toString(m_urls.size()));
        QVariantList pilha;
        for (const QUrl &u : m_urls) {
            const KFileItem k(u); const bool foto = u.isLocalFile() && k.mimetype().startsWith(QLatin1String("image/"));
            if (pilha.size() < 3) pilha << QVariantMap{{QStringLiteral("foto"), foto ? u.toLocalFile() : QString()}, {QStringLiteral("icone"), k.iconName()}};
        }
        d[QStringLiteral("pilha")] = pilha;
        d[QStringLiteral("local")] = cs.size() == m_urls.size();
    } else if (m_urls.size() == 1) {
        const QUrl u = m_urls.first(); const KFileItem k(u);
        const bool local = u.isLocalFile(); const QString c = local ? QDir::cleanPath(u.toLocalFile()) : QString();
        const QFileInfo fi(c);
        const bool pasta = local ? fi.isDir() : k.isDir();
        const QMimeType m = local ? base.mimeTypeForFile(c) : k.determineMimeType();
        m_mime = m.name();
        const QStorageInfo disco(c); struct stat aqui, acima;     // a raiz de um disco: a pasta de cima já é de outro
        const bool raiz = local && pasta && disco.isValid() && (c == QLatin1String("/") || (stat(QFile::encodeName(c).constData(), &aqui) == 0 && stat(QFile::encodeName(fi.absolutePath()).constData(), &acima) == 0 && aqui.st_dev != acima.st_dev));
        d[QStringLiteral("local")] = local; d[QStringLiteral("pasta")] = pasta; d[QStringLiteral("mime")] = m_mime;
        d[QStringLiteral("nome")] = local ? (c == QDir::homePath() || c == QLatin1String("/") ? lugar(c) : fi.fileName()) : k.text();
        d[QStringLiteral("icone")] = m_mime == QLatin1String("application/x-ms-dos-executable") || m_mime == QLatin1String("application/vnd.microsoft.portable-executable") || c.endsWith(QLatin1String(".exe"), Qt::CaseInsensitive) ? QStringLiteral("exe:") + QString::fromUtf8(QUrl::toPercentEncoding(c)) : k.iconName();
        d[QStringLiteral("renomeia")] = local && !raiz && c != QDir::homePath() && QFileInfo(fi.absolutePath()).isWritable();
        const Classe cl = classeDoMime(m_mime);
        const QString suf = fi.suffix().toUpper();
        QString tipo;
        if (pasta) tipo = raiz ? QStringLiteral("Disco") : QString();
        else if (cl == Foto) {
            QImageReader r(c); r.setAutoTransform(true); QSize s = r.size(); if (r.transformation() & QImageIOHandler::TransformationRotate90) s.transpose();
            const QString f = r.format().isEmpty() ? suf : QString::fromLatin1(r.format()).toUpper();
            tipo = (f == QLatin1String("SVG") || f == QLatin1String("SVGZ") ? QStringLiteral("Desenho ") : QStringLiteral("Foto ")) + f;
            if (s.isValid()) { tipo += QStringLiteral(", %1 × %2").arg(s.width()).arg(s.height()); d[QStringLiteral("foto")] = c; d[QStringLiteral("proporcao")] = double(s.width()) / s.height(); }
        } else if (cl == Video || cl == Musica) {
            const InfoVideo v = local ? midia(c) : InfoVideo{};
            tipo = (cl == Video ? QStringLiteral("Vídeo ") : QStringLiteral("Música ")) + suf;
            if (cl == Video && v.w) tipo += QStringLiteral(", %1 × %2").arg(v.w).arg(v.h);
            linha("Tipo", tipo); linha("Duração", v.duracao > 0 ? duracao(v.duracao) : QString()); tipo.clear();
            if (cl == Video && v.w) d[QStringLiteral("video")] = c;
        } else tipo = cap(m.comment()) + (suf.isEmpty() || suf.size() > 8 || m.comment().contains(suf, Qt::CaseInsensitive) ? QString() : QStringLiteral(" (%1)").arg(suf.toLower().prepend(QLatin1Char('.'))));
        linha("Tipo", tipo);
        if (!(raiz && c != QDir::homePath())) linha("Tamanho", pasta ? QStringLiteral("…") : tam(local ? fi.size() : qint64(k.size())));
        if (raiz) { linha("Em uso", tam(disco.bytesTotal() - disco.bytesFree())); linha("Livre", QStringLiteral("%1 de %2").arg(tam(disco.bytesAvailable()), tam(disco.bytesTotal()))); d[QStringLiteral("disco")] = true; }
        if (fi.isSymLink()) linha("Atalho de", fi.symLinkTarget());
        if (local && c != QLatin1String("/")) linha("Onde", lugar(fi.absolutePath()), true);
        else if (!local) linha("Onde", u.adjusted(QUrl::RemoveFilename | QUrl::StripTrailingSlash).toDisplayString());
        if (cl == Foto && local) { const Exif e = lerExif(c); if (e.data) linha("Tirada", quando(QDateTime::fromMSecsSinceEpoch(e.data))); linha("Câmera", e.camera); }
        if (pasta && local) { const QDateTime n = fi.birthTime(); if (n.isValid()) linha("Criada", quando(n).section(QLatin1Char(','), 0, n.date().daysTo(QDate::currentDate()) > 1 ? 0 : -1)); else linha("Mudada", quando(fi.lastModified())); }
        else linha("Mudada", local ? quando(fi.lastModified()) : quando(k.time(KFileItem::ModificationTime)));
    }
    d[QStringLiteral("linhas")] = linhas;
    m_d = d;
    Q_EMIT mudou();
    lerApp(); lerAcesso();
}

// ── nome
void Detalhes::renomear(const QString &novo)
{
    if (m_urls.size() != 1 || !m_d.value(QStringLiteral("renomeia")).toBool()) return;
    const QUrl u = m_urls.first(); const QString n = novo.trimmed();
    if (n == u.fileName()) return;
    if (n.isEmpty() || n.contains(QLatin1Char('/')) || n == QLatin1String(".") || n == QLatin1String("..")) { Q_EMIT erro(QStringLiteral("Esse nome não pode ser usado")); Q_EMIT mudou(); return; }
    QUrl para = u.adjusted(QUrl::RemoveFilename); para.setPath(para.path() + n);
    if (QFileInfo::exists(para.toLocalFile())) { Q_EMIT erro(QStringLiteral("Já existe um item chamado “%1” aqui").arg(n)); Q_EMIT mudou(); return; }
    m_vigia.blockSignals(true);
    KIO::CopyJob *job = KIO::moveAs(u, para, KIO::HideProgressInfo);
    KIO::FileUndoManager::self()->recordJob(KIO::FileUndoManager::Rename, {u}, para, job);
    connect(job, &KJob::result, this, [this, para](KJob *j) {
        m_vigia.blockSignals(false);
        if (j->error()) { Q_EMIT erro(j->errorString()); Q_EMIT mudou(); return; }
        const QVariantMap c = m_conta; setUrls({para});
        if (!m_d.value(QStringLiteral("pasta")).toBool()) { m_conta = c; Q_EMIT contaMudou(); }
    });
}

// ── o app que abre
void Detalhes::lerApp()
{
    QVariantMap a;
    if (m_urls.size() == 1 && !m_d.value(QStringLiteral("pasta")).toBool() && !m_mime.isEmpty() && !ehPrograma(m_mime) && m_mime != QLatin1String("application/x-desktop")) {
        a[QStringLiteral("mostra")] = true;
        if (const KService::Ptr s = KApplicationTrader::preferredService(m_mime)) { a[QStringLiteral("id")] = s->storageId(); a[QStringLiteral("nome")] = s->name(); a[QStringLiteral("icone")] = s->icon(); }
    }
    if (a == m_app) return;
    m_app = a; Q_EMIT appMudou();
}
void Detalhes::definirApp(const QString &id)
{
    const KService::Ptr s = KService::serviceByStorageId(id);
    if (s && !m_mime.isEmpty()) KApplicationTrader::setPreferredService(m_mime, s);
    lerApp();
}
void Detalhes::escolherApp()
{
    const QUrl u = m_urls.value(0); const QString sufixo = QFileInfo(u.fileName()).suffix().toLower();
    Delegado::perguntar(this, QStringLiteral("abrircom"), {{QStringLiteral("arquivo"), u.isLocalFile() ? u.toLocalFile() : u.fileName()}, {QStringLiteral("mime"), m_mime}, {QStringLiteral("uri"), u.toDisplayString()}, {QStringLiteral("semSempre"), true}, {QStringLiteral("botao"), QStringLiteral("Usar este")}, {QStringLiteral("titulo"), QStringLiteral("Abrir os arquivos %1 com").arg(sufixo.isEmpty() ? QStringLiteral("deste tipo") : QLatin1Char('.') + sufixo)}}, [this](const QJsonObject &r) {
        if (!r.value(QStringLiteral("ok")).toBool()) return;
        if (const KService::Ptr s = KService::serviceByDesktopName(r.value(QStringLiteral("app")).toString())) definirApp(s->storageId());
    });
}

// ── quem pode mexer
void Detalhes::lerAcesso()
{
    QVariantMap a; const QStringList cs = caminhos();
    if (!cs.isEmpty() && cs.size() == m_urls.size()) {
        int eu = -2, outros = -2, prog = -2; bool dono = true, sem = false; QString nota, donoNome;
        for (const QString &c : cs) {
            struct stat s; if (stat(QFile::encodeName(c).constData(), &s) != 0) continue;
            sem = sem || semDono(c);
            const bool meu = s.st_uid == geteuid();
            if (!meu) { dono = false; donoNome = QFileInfo(c).owner(); }
            const int e = meu ? nivelDe(s.st_mode, false) : access(QFile::encodeName(c).constData(), W_OK) == 0 ? 2 : access(QFile::encodeName(c).constData(), R_OK) == 0 ? 1 : 0, o = nivelDe(s.st_mode, true);
            eu = eu == -2 || eu == e ? e : -1; outros = outros == -2 || outros == o ? o : -1;
            const int p = S_ISREG(s.st_mode) && ehPrograma(QMimeDatabase().mimeTypeForFile(c).name()) ? (s.st_mode & 0100 ? 1 : 0) : -1;
            prog = prog == -2 || prog == p ? p : -1;
        }
        a = {{QStringLiteral("mostra"), eu != -2}, {QStringLiteral("dono"), dono && !sem}, {QStringLiteral("eu"), eu}, {QStringLiteral("outros"), outros}, {QStringLiteral("programa"), prog}, {QStringLiteral("semDono"), sem}};
        if (sem) nota = QStringLiteral("Este disco não guarda quem pode mexer: vale para todo mundo que usar");
        else if (!dono) nota = donoNome == QLatin1String("root") || donoNome.isEmpty() ? QStringLiteral("É do sistema: aqui não dá para mudar") : QStringLiteral("É de %1: só essa pessoa muda isto").arg(donoNome);
        else if (outros > 0) {
            // de que adianta liberar um arquivo dentro de uma pasta fechada? diz qual é
            QString p = QFileInfo(cs.first()).absolutePath();
            while (p.size() > 1) { struct stat s; if (stat(QFile::encodeName(p).constData(), &s) == 0 && !(s.st_mode & 0001)) { nota = QStringLiteral("Mesmo assim ninguém chega aqui: a pasta %1 está fechada para outras pessoas").arg(lugar(p)); break; } p = QFileInfo(p).absolutePath(); }
        }
        a[QStringLiteral("nota")] = nota;
    }
    if (a == m_acesso) return;
    m_acesso = a; Q_EMIT acessoMudou();
}
void Detalhes::definirAcesso(bool outros, int nivel)
{
    for (const QString &c : caminhos()) {
        struct stat s; const QByteArray b = QFile::encodeName(c);
        if (stat(b.constData(), &s) == 0 && chmod(b.constData(), comNivel(s.st_mode, outros, nivel, S_ISDIR(s.st_mode))) != 0) { Q_EMIT erro(QStringLiteral("Não deu para mudar quem pode mexer em “%1”").arg(QFileInfo(c).fileName())); break; }
    }
    m_dentro.clear(); Q_EMIT dentroMudou();
    lerAcesso(); m_reler.start();
}
void Detalhes::definirPrograma(bool pode)
{
    for (const QString &c : caminhos()) {
        struct stat s; const QByteArray b = QFile::encodeName(c);
        if (stat(b.constData(), &s) != 0) continue;
        mode_t m = s.st_mode & 07777; if (pode) m |= 0100 | ((m & 0040) >> 2) | ((m & 0004) >> 2); else m &= ~0111;
        if (chmod(b.constData(), m) != 0) Q_EMIT erro(QStringLiteral("Não deu para mudar “%1”").arg(QFileInfo(c).fileName()));
    }
    lerAcesso();
}
// a mesma escolha para tudo que está dentro da pasta. Os itens ocultos ficam como estão: é onde os apps guardam senhas e chaves
void Detalhes::valerDentro()
{
    const QString c = caminhos().value(0);
    const int eu = m_acesso.value(QStringLiteral("eu")).toInt(), outros = m_acesso.value(QStringLiteral("outros")).toInt();
    if (c.isEmpty() || eu < 0 || outros < 0 || m_aplicacao) return;
    m_dentro = {{QStringLiteral("estado"), QStringLiteral("rodando")}}; Q_EMIT dentroMudou();
    Freio f = std::make_shared<std::atomic_bool>(false); m_aplicacao = f;
    QPointer<Detalhes> eus(this);
    QThreadPool::globalInstance()->start([eus, f, c, eu, outros] {
        QByteArray b = QFile::encodeName(c); char *l[] = {b.data(), nullptr}; qint64 n = 0, falhas = 0;
        if (FTS *t = fts_open(l, FTS_PHYSICAL | FTS_XDEV | FTS_NOCHDIR, nullptr)) {
            while (FTSENT *e = fts_read(t)) {
                if (*f) break;
                if (e->fts_level > 0 && e->fts_name[0] == '.') { if (e->fts_info == FTS_D) fts_set(t, e, FTS_SKIP); continue; }
                const bool pasta = e->fts_info == FTS_D || e->fts_info == FTS_DNR;
                if (e->fts_level == 0 || (!pasta && e->fts_info != FTS_F) || e->fts_statp->st_uid != geteuid()) continue;
                const mode_t m = comNivel(comNivel(e->fts_statp->st_mode, false, eu, pasta), true, outros, pasta);
                if (m == (e->fts_statp->st_mode & 07777)) { ++n; continue; }
                if (chmod(e->fts_accpath, m) == 0) ++n; else ++falhas;
                if (e->fts_info == FTS_DNR) fts_set(t, e, FTS_AGAIN);
            }
            fts_close(t);
        }
        QMetaObject::invokeMethod(qApp, [eus, f, n, falhas] {
            if (!eus || *f) return;
            eus->m_aplicacao.reset();
            eus->m_dentro = {{QStringLiteral("estado"), QStringLiteral("pronto")}, {QStringLiteral("itens"), n}, {QStringLiteral("falhas"), falhas}};
            Q_EMIT eus->dentroMudou();
        });
    });
}

// ── tamanho: conta uma pasta (ou várias coisas) aos poucos, sem travar a janela
void Detalhes::contar()
{
    const bool varios = m_urls.size() > 1, pasta = m_d.value(QStringLiteral("pasta")).toBool();
    if (!varios && (!pasta || !m_d.value(QStringLiteral("local")).toBool() || m_d.value(QStringLiteral("disco")).toBool())) return;
    if (m_contagem) *m_contagem = true;
    Freio f = std::make_shared<std::atomic_bool>(false); m_contagem = f;
    QPointer<Detalhes> eu(this); const QStringList cs = caminhos();
    QThreadPool::globalInstance()->start([eu, f, cs, varios] {
        Soma s, topo; QHash<QString, int> vistos; QElapsedTimer t; t.start();
        const auto manda = [&](bool pronta) {
            QVariantMap m = mostrar(s, pronta, !varios);
            if (varios) m[QStringLiteral("resumo")] = mostrar(topo, true, false).value(QStringLiteral("resumo"));
            QMetaObject::invokeMethod(qApp, [eu, f, m] { if (eu && !*f) { eu->m_conta = m; Q_EMIT eu->contaMudou(); } });
        };
        if (varios) {
            for (const QString &c : cs) { const QFileInfo i(c); if (i.isDir() && !i.isSymLink()) ++topo.pastas; else ++topo.n[classeDoNome(i.fileName(), vistos)]; }
            manda(false);
        }
        for (const QString &c : cs) {
            QByteArray b = QFile::encodeName(c); char *l[] = {b.data(), nullptr};
            FTS *a = fts_open(l, FTS_PHYSICAL | FTS_COMFOLLOW | FTS_NOCHDIR, nullptr);
            if (!a) continue;
            while (FTSENT *e = fts_read(a)) {
                if (*f) { fts_close(a); return; }
                switch (e->fts_info) {
                case FTS_D: if (e->fts_level > 0) ++s.pastas; break;
                case FTS_DNR: ++s.fechadas; break;
                case FTS_F: case FTS_DEFAULT: { const Classe k = classeDoNome(QFile::decodeName(e->fts_name), vistos); ++s.n[k]; s.bytes[k] += e->fts_statp->st_size; s.total += e->fts_statp->st_size; break; }
                default: break;
                }
                if (t.elapsed() > 220) { t.restart(); manda(false); }
            }
            fts_close(a);
        }
        manda(true);
    });
}

// ── o arquivo chegou inteiro?
static QCryptographicHash::Algorithm porTamanho(int n) { return n == 32 ? QCryptographicHash::Md5 : n == 40 ? QCryptographicHash::Sha1 : n == 96 ? QCryptographicHash::Sha384 : n == 128 ? QCryptographicHash::Sha512 : QCryptographicHash::Sha256; }
void Detalhes::conferir(const QString &texto)
{
    const QString c = caminhos().value(0);
    if (c.isEmpty()) return;
    // o site pode mostrar "sha256:abc…  arquivo.zip": fica só o código
    static const QRegularExpression hex(QStringLiteral("(?<![0-9a-fA-F])([0-9a-fA-F]{128}|[0-9a-fA-F]{96}|[0-9a-fA-F]{64}|[0-9a-fA-F]{40}|[0-9a-fA-F]{32})(?![0-9a-fA-F])"));
    const QString codigo = hex.match(texto).captured(1).toLower();
    if (m_leitura) { *m_leitura = true; m_leitura.reset(); }
    if (!texto.trimmed().isEmpty() && codigo.isEmpty()) { m_prova = {{QStringLiteral("estado"), QStringLiteral("pronto")}, {QStringLiteral("igual"), QStringLiteral("invalido")}}; Q_EMIT provaMudou(); return; }
    m_prova = {{QStringLiteral("estado"), QStringLiteral("lendo")}, {QStringLiteral("parte"), 0.0}}; Q_EMIT provaMudou();
    Freio f = std::make_shared<std::atomic_bool>(false); m_leitura = f;
    QPointer<Detalhes> eu(this); const bool copiar = texto.trimmed().isEmpty();
    QThreadPool::globalInstance()->start([eu, f, c, codigo, copiar] {
        const auto manda = [eu, f, copiar](const QVariantMap &m) { QMetaObject::invokeMethod(qApp, [eu, f, m, copiar] {
            if (!eu || *f) return;
            eu->m_prova = m; Q_EMIT eu->provaMudou();
            if (copiar && m.value(QStringLiteral("estado")).toString() == QLatin1String("pronto")) eu->copiarCodigo();
        }); };
        QFile a(c); QCryptographicHash h(porTamanho(codigo.size())); QElapsedTimer t; t.start();
        if (!a.open(QIODevice::ReadOnly)) { manda({{QStringLiteral("estado"), QStringLiteral("erro")}}); return; }
        QByteArray b(1 << 20, Qt::Uninitialized); qint64 lido = 0; const qint64 total = qMax<qint64>(1, a.size());
        for (;;) {
            if (*f) return;
            const qint64 n = a.read(b.data(), b.size());
            if (n < 0) { manda({{QStringLiteral("estado"), QStringLiteral("erro")}}); return; }
            if (!n) break;
            h.addData(QByteArrayView(b.constData(), n)); lido += n;
            if (t.elapsed() > 120) { t.restart(); manda({{QStringLiteral("estado"), QStringLiteral("lendo")}, {QStringLiteral("parte"), double(lido) / total}}); }
        }
        const QString r = QString::fromLatin1(h.result().toHex());
        manda({{QStringLiteral("estado"), QStringLiteral("pronto")}, {QStringLiteral("parte"), 1.0}, {QStringLiteral("codigo"), r}, {QStringLiteral("igual"), codigo.isEmpty() ? QString() : r == codigo ? QStringLiteral("sim") : QStringLiteral("nao")}});
    });
}
void Detalhes::copiarCodigo()
{
    const QString c = m_prova.value(QStringLiteral("codigo")).toString();
    if (!c.isEmpty()) QGuiApplication::clipboard()->setText(c);
}
