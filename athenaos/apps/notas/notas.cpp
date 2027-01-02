#include "notas.h"
#include "../comum/hora.h"
#include "../criptografia/forte.h"
#include "desenho.h"
#include "documento.h"
#include <QAbstractTextDocumentLayout>
#include <QBuffer>
#include <QClipboard>
#include <QDateTime>
#include <QDesktopServices>
#include <QDir>
#include <QCryptographicHash>
#include <QScopedValueRollback>
#include <QDirIterator>
#include <QFile>
#include <QGuiApplication>
#include <QImageReader>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLocale>
#include <QMimeData>
#include <QMimeDatabase>
#include <QPageLayout>
#include <QPageSize>
#include <QPainter>
#include <QPdfWriter>
#include <QPointer>
#include <QProcess>
#include <QRegularExpression>
#include <QSaveFile>
#include <QStandardPaths>
#include <QTextDocument>
#include <QThread>
#include <QUrl>
#include <QUrlQuery>
#include <QUuid>
#include <algorithm>
#include <sys/stat.h>
#include <sys/time.h>
#include <unistd.h>

static QString semAcento(const QString &t) { QString r; for (const QChar c : t.normalized(QString::NormalizationForm_D)) if (c.category() != QChar::Mark_NonSpacing) r += c; return r.toLower(); }
static void hora(const QString &c, qint64 ms) { timeval t[2]; t[0].tv_sec = t[1].tv_sec = ms / 1000; t[0].tv_usec = t[1].tv_usec = (ms % 1000) * 1000; utimes(QFile::encodeName(c).constData(), t); }

QString Notas::raiz() { return QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + QStringLiteral("/athena/notas"); }

Notas::Notas(QObject *pai) : QObject(pai)
{
    const bool primeira = !QDir(raiz()).exists();
    QDir().mkpath(pastaAnexos());
    ::chmod(QFile::encodeName(raiz()).constData(), 0700);
    if (primeira) importar();
    m_reler.setSingleShot(true); m_reler.setInterval(250);
    connect(&m_reler, &QTimer::timeout, this, [this] { ler(); if (QDateTime::currentMSecsSinceEpoch() - m_gravei > 1500) Q_EMIT mudouPorFora(); });
    connect(&m_vigia, &QFileSystemWatcher::directoryChanged, &m_reler, qOverload<>(&QTimer::start));
    m_esquecer.setSingleShot(true); m_esquecer.setInterval(5 * 60 * 1000);
    connect(&m_esquecer, &QTimer::timeout, this, &Notas::fecharTrancadas);
    ler();
    QTimer::singleShot(20000, this, &Notas::faxina);
}
Notas::~Notas()
{
    Forte::limpar(m_chave); for (auto &a : m_anexos) Forte::limpar(a);
    QDir(QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation) + QStringLiteral("/athena-notas")).removeRecursively();
}

// ─── ler o disco
QStringList Notas::anexosDe(const QString &md)
{
    static const QRegularExpression a(QStringLiteral("\\]\\((?:\\.\\./)*\\.anexos/([^)]+)\\)")); QStringList l;
    for (auto it = a.globalMatch(md); it.hasNext();) l << QUrl::fromPercentEncoding(it.next().captured(1).toUtf8());
    return l;
}
NotaInfo Notas::resumir(const QString &markdown, NotaInfo n)
{
    const ResumoNota r = resumirNota(markdown); n.titulo = r.titulo; n.trecho = r.trecho; n.foto = r.foto; n.fixada = r.fixada; n.tarefas = r.tarefas;
    n.compara = semAcento(n.titulo + QLatin1Char('\n') + r.texto);
    return n;
}
NotaInfo Notas::lerNota(const QString &caminho, const QString &pasta) const
{
    NotaInfo n; const QFileInfo f(caminho); n.pasta = pasta; n.id = (pasta.isEmpty() ? QString() : pasta + QLatin1Char('/')) + f.fileName(); n.quando = f.lastModified().toMSecsSinceEpoch();
    QFile a(caminho); if (!a.open(QIODevice::ReadOnly)) return n;
    if (f.suffix() == QLatin1String("trancada")) {
        const auto o = QJsonDocument::fromJson(a.readAll()).object();
        n.trancada = true; n.titulo = o.value(QLatin1String("titulo")).toString(); n.fixada = o.value(QLatin1String("fixada")).toBool(); n.trecho = QStringLiteral("Nota trancada"); n.compara = semAcento(n.titulo);
        return n;
    }
    return resumir(QString::fromUtf8(a.read(1024 * 1024)), n);
}
void Notas::ler()
{
    m_notas.clear(); m_pastas.clear();
    const QStringList filtros{QStringLiteral("*.md"), QStringLiteral("*.trancada")};
    for (const QFileInfo &f : QDir(raiz()).entryInfoList(filtros, QDir::Files)) m_notas << lerNota(f.absoluteFilePath(), {});
    QStringList vigiar{raiz()};
    for (const QFileInfo &d : QDir(raiz()).entryInfoList(QDir::Dirs | QDir::NoDotAndDotDot)) {
        m_pastas << d.fileName(); vigiar << d.absoluteFilePath();
        for (const QFileInfo &f : QDir(d.absoluteFilePath()).entryInfoList(filtros, QDir::Files)) m_notas << lerNota(f.absoluteFilePath(), d.fileName());
    }
    std::sort(m_pastas.begin(), m_pastas.end(), [](const QString &a, const QString &b) { return QString::localeAwareCompare(a, b) < 0; });
    std::sort(m_notas.begin(), m_notas.end(), [](const NotaInfo &a, const NotaInfo &b) { return a.fixada != b.fixada ? a.fixada : a.quando > b.quando; });
    const QStringList tem = m_vigia.directories(); if (tem != vigiar) { if (!tem.isEmpty()) m_vigia.removePaths(tem); m_vigia.addPaths(vigiar); }
    if (m_vista.startsWith(QLatin1String("pasta:")) && !m_pastas.contains(m_vista.mid(6))) m_vista = QStringLiteral("todas");
    filtrar();
}
QString Notas::quando(double ms) const
{
    const QDateTime d = QDateTime::fromMSecsSinceEpoch(qint64(ms)); const QDate h = QDate::currentDate(); const qint64 n = d.date().daysTo(h); const QLocale l;
    if (n <= 0) return QStringLiteral("Hoje, ") + d.toString(Hora::formato());
    if (n == 1) return QStringLiteral("Ontem");
    if (n < 7) { QString s = l.standaloneDayName(d.date().dayOfWeek(), QLocale::LongFormat).section(QLatin1Char('-'), 0, 0); if (!s.isEmpty()) s[0] = s[0].toUpper(); return s; }
    return l.toString(d.date(), d.date().year() == h.year() ? QStringLiteral("d 'de' MMMM") : QStringLiteral("d 'de' MMMM 'de' yyyy"));
}
QString Notas::agoraHaPouco() const
{
    const qint64 s = (QDateTime::currentMSecsSinceEpoch() - m_guardadaEm) / 1000;
    if (!m_guardadaEm) { const NotaInfo *n = achar(m_aberta); return n && n->quando ? QStringLiteral("Salva sozinha, ") + [&] { QString q = quando(double(n->quando)); q[0] = q[0].toLower(); return q; }() : QStringLiteral("Salva sozinha"); }
    return s < 90 ? QStringLiteral("Salva sozinha, agora há pouco") : s < 3600 ? QStringLiteral("Salva sozinha, há %1 min").arg(s / 60) : QStringLiteral("Salva sozinha, às ") + QDateTime::fromMSecsSinceEpoch(m_guardadaEm).toString(Hora::formato());
}
QVariantMap Notas::comoMapa(const NotaInfo &n) const
{
    return {{QStringLiteral("id"), n.id}, {QStringLiteral("titulo"), n.titulo.isEmpty() ? QStringLiteral("Nova nota") : n.titulo}, {QStringLiteral("trecho"), n.trecho}, {QStringLiteral("quando"), quando(double(n.quando))}, {QStringLiteral("foto"), n.foto},
            {QStringLiteral("fixada"), n.fixada}, {QStringLiteral("trancada"), n.trancada}, {QStringLiteral("pasta"), n.pasta}};
}
void Notas::filtrar()
{
    int fix = 0, tar = 0, tra = 0; m_lista.clear();
    const QStringList termos = semAcento(m_busca).split(QLatin1Char(' '), Qt::SkipEmptyParts);
    for (const NotaInfo &n : std::as_const(m_notas)) {
        fix += n.fixada; tar += n.tarefas > 0; tra += n.trancada;
        // procurando, valem todas as notas (menos dentro de uma pasta)
        const bool cabe = m_vista == QLatin1String("todas") || (m_vista == QLatin1String("fixadas") && n.fixada) || (m_vista == QLatin1String("tarefas") && n.tarefas > 0) || (m_vista == QLatin1String("trancadas") && n.trancada) || (m_vista.startsWith(QLatin1String("pasta:")) && n.pasta == m_vista.mid(6));
        if (!cabe) continue;
        bool tudo = true; for (const QString &t : termos) tudo = tudo && n.compara.contains(t); if (!tudo) continue;
        m_lista << comoMapa(n);
    }
    m_contas = {{QStringLiteral("todas"), m_notas.size()}, {QStringLiteral("fixadas"), fix}, {QStringLiteral("tarefas"), tar}, {QStringLiteral("trancadas"), tra}};
    Q_EMIT listaMudou();
}
void Notas::setVista(const QString &v) { if (v == m_vista) return; m_vista = v; filtrar(); }
void Notas::setBusca(const QString &b) { if (b == m_busca) return; m_busca = b; filtrar(); }
const NotaInfo *Notas::achar(const QString &id) const { for (const NotaInfo &n : m_notas) if (n.id == id) return &n; return nullptr; }
QVariantMap Notas::info() const { const NotaInfo *n = achar(m_aberta); QVariantMap m = n ? comoMapa(*n) : QVariantMap(); m[QStringLiteral("destrancada")] = m_abertaTrancada && !m_pedeSenha; return m; }

// ─── gravar
QString Notas::nomeLivre(const QString &pasta, const QString &titulo, const QString &ext, const QString &menos) const
{
    QString b = titulo.simplified(); static const QRegularExpression ruim(QStringLiteral("[/\\\\:*?\"<>|\\x00-\\x1f]")); b.replace(ruim, QStringLiteral("-")); b = b.left(80).trimmed(); while (b.startsWith(QLatin1Char('.'))) b.remove(0, 1);
    if (b.isEmpty()) b = QStringLiteral("Nova nota");
    const QString p = pasta.isEmpty() ? QString() : pasta + QLatin1Char('/');
    for (int i = 1;; ++i) { const QString id = p + b + (i > 1 ? QLatin1Char(' ') + QString::number(i) : QString()) + ext; if (id == menos || !QFile::exists(raiz() + QLatin1Char('/') + id)) return id; }
}
QByteArray Notas::lerArquivo(const QString &id) const { QFile f(raiz() + QLatin1Char('/') + id); return f.open(QIODevice::ReadOnly) ? f.readAll() : QByteArray(); }
bool Notas::gravar(const QString &c, const QByteArray &dado, qint64 quando)
{
    m_gravei = QDateTime::currentMSecsSinceEpoch();
    QSaveFile f(c); if (!f.open(QIODevice::WriteOnly)) return false;
    f.setPermissions(QFile::ReadOwner | QFile::WriteOwner);
    f.write(dado); if (!f.commit()) return false;
    if (quando) hora(c, quando);
    return true;
}
static QByteArray comCabeca(const QString &md, bool fixada) { return (fixada ? QByteArray("---\nfixada: true\n---\n") : QByteArray()) + md.toUtf8(); }
static QString semCabeca(QString t) { if (t.startsWith(QLatin1String("---\n"))) { const int fim = int(t.indexOf(QLatin1String("\n---"), 4)); if (fim > 0) { t = t.mid(fim + 4); if (t.startsWith(QLatin1Char('\n'))) t.remove(0, 1); } } return t; }

void Notas::nova()
{
    renomearArquivo();
    m_aberta.clear(); m_textoAberto.clear(); m_pedeSenha = m_abertaTrancada = false; m_guardadaEm = 0;
    { QMutexLocker l(&m_trava); m_anexos.clear(); }
    if (m_vista == QLatin1String("fixadas") || m_vista == QLatin1String("tarefas") || m_vista == QLatin1String("trancadas")) setVista(QStringLiteral("todas"));
    setBusca({});
    Q_EMIT abertaMudou(); Q_EMIT carregar(QString(), true);
}
void Notas::abrir(const QString &id)
{
    if (id == m_aberta && !m_pedeSenha && !id.isEmpty()) return;
    const QString antes = m_aberta; renomearArquivo();
    m_guardadaEm = 0; { QMutexLocker l(&m_trava); for (auto &a : m_anexos) Forte::limpar(a); m_anexos.clear(); }
    const NotaInfo *n = achar(id);
    if (!n) { m_aberta.clear(); m_textoAberto.clear(); m_pedeSenha = m_abertaTrancada = false; Q_EMIT abertaMudou(); Q_EMIT carregar(QString(), false); return; }
    m_aberta = id; m_abertaTrancada = n->trancada; m_pedeSenha = false; QString md;
    if (n->trancada) {
        QHash<QString, QByteArray> an;
        if (m_chave.isEmpty() || !abrirFechada(lerArquivo(id), &md, &an)) { m_pedeSenha = true; md.clear(); }
        else { QMutexLocker l(&m_trava); m_anexos = an; m_esquecer.start(); }
    } else md = semCabeca(QString::fromUtf8(lerArquivo(id)));
    m_textoAberto = md;
    Q_EMIT abertaMudou(); Q_EMIT carregar(md, false);
}
bool Notas::abrirCaminho(const QString &c)
{
    const QString r = raiz() + QLatin1Char('/'); QString id = c.startsWith(r) ? c.mid(r.size()) : QString();
    if (id.isEmpty() || !achar(id)) return false;
    setBusca({}); if (m_vista != QLatin1String("todas")) setVista(QStringLiteral("todas"));
    abrir(id); return true;
}
void Notas::guardar(const QString &md, const QString &titulo)
{
    if (m_pedeSenha || md == m_textoAberto) return;
    const bool vazia = md.trimmed().isEmpty() || md.trimmed() == QLatin1String("#");
    if (m_aberta.isEmpty()) {
        if (vazia) return;
        m_aberta = nomeLivre(m_vista.startsWith(QLatin1String("pasta:")) ? m_vista.mid(6) : QString(), titulo, QStringLiteral(".md"));
        if (!gravar(raiz() + QLatin1Char('/') + m_aberta, comCabeca(md, false))) { m_aberta.clear(); Q_EMIT aviso(QStringLiteral("Não consegui guardar a nota: veja se há espaço no disco"), false); return; }
    } else {
        const NotaInfo *n = achar(m_aberta); const bool fix = n && n->fixada; QByteArray dado;
        if (m_abertaTrancada) { QMutexLocker l(&m_trava); dado = fechar(md, titulo, m_anexos, fix); m_esquecer.start(); } else dado = comCabeca(md, fix);
        if (dado.isEmpty() || !gravar(raiz() + QLatin1Char('/') + m_aberta, dado)) { Q_EMIT aviso(QStringLiteral("Não consegui guardar a nota: veja se há espaço no disco"), false); return; }
    }
    m_textoAberto = md; m_guardadaEm = QDateTime::currentMSecsSinceEpoch();
    ler(); Q_EMIT abertaMudou();
}
void Notas::renomearArquivo()
{
    const NotaInfo *n = achar(m_aberta); if (!n) return;
    // nota sem nada escrito não fica na lista
    if (!m_abertaTrancada && !m_pedeSenha && (m_textoAberto.trimmed().isEmpty() || m_textoAberto.trimmed() == QLatin1String("#"))) { m_gravei = QDateTime::currentMSecsSinceEpoch(); QFile::remove(raiz() + QLatin1Char('/') + m_aberta); m_aberta.clear(); ler(); return; }
    const QString ext = n->trancada ? QStringLiteral(".trancada") : QStringLiteral(".md"), novo = nomeLivre(n->pasta, n->titulo.isEmpty() ? n->trecho.left(40) : n->titulo, ext, n->id);
    if (novo == n->id) return;
    // "Título 2.md" continua assim se o "Título.md" existe
    m_gravei = QDateTime::currentMSecsSinceEpoch();
    if (QFile::rename(raiz() + QLatin1Char('/') + n->id, raiz() + QLatin1Char('/') + novo)) { m_aberta = novo; ler(); }
}
void Notas::apagar(const QString &id)
{
    const NotaInfo *n = achar(id); if (!n) return;
    Apagada a{id, {}, lerArquivo(id), n->quando}; const qint64 agora = QDateTime::currentMSecsSinceEpoch(); m_gravei = agora;
    // vai para a Lixeira do sistema: dá para trazer de volta depois também. Se não der, a nota fica
    if (!QFile::moveToTrash(raiz() + QLatin1Char('/') + id, &a.lixo)) { Q_EMIT aviso(QStringLiteral("Não deu para mandar para a Lixeira: a nota continua aqui"), false); return; }
    // apagou mais de uma em seguida: o aviso conta todas, e Desfazer traz todas
    if (agora - m_apagouEm > 7000) m_apagadas.clear();
    m_apagouEm = agora; m_apagadas.append(a);
    const bool era = id == m_aberta; if (era) { m_aberta.clear(); m_textoAberto.clear(); m_pedeSenha = m_abertaTrancada = false; }
    ler();
    if (era) { if (m_lista.isEmpty()) { Q_EMIT abertaMudou(); Q_EMIT carregar(QString(), false); } else abrir(m_lista.first().toMap().value(QStringLiteral("id")).toString()); }
    Q_EMIT aviso(m_apagadas.size() == 1 ? QStringLiteral("Nota apagada") : QStringLiteral("%1 notas apagadas").arg(m_apagadas.size()), true);
}
void Notas::desfazerApagar()
{
    const auto l = m_apagadas; m_apagadas.clear(); m_apagouEm = 0; QString ultima;
    for (const Apagada &a : l) {
        if (a.dado.isEmpty()) continue;
        const QString pasta = a.id.contains(QLatin1Char('/')) ? a.id.section(QLatin1Char('/'), 0, 0) : QString();
        if (!pasta.isEmpty()) QDir(raiz()).mkpath(pasta);
        const QString ext = QStringLiteral(".") + QFileInfo(a.id).suffix(), novo = QFile::exists(raiz() + QLatin1Char('/') + a.id) ? nomeLivre(pasta, QFileInfo(a.id).completeBaseName(), ext) : a.id;
        if (!gravar(raiz() + QLatin1Char('/') + novo, a.dado, a.quando)) { Q_EMIT aviso(QStringLiteral("Não consegui trazer de volta. Procure na Lixeira"), false); continue; }
        ultima = novo;
        // a cópia que foi para a Lixeira não precisa ficar lá
        if (!a.lixo.isEmpty()) { const QFileInfo t(a.lixo); QFile::remove(a.lixo); QFile::remove(t.dir().absolutePath() + QStringLiteral("/../info/") + t.fileName() + QStringLiteral(".trashinfo")); }
    }
    ler(); if (!ultima.isEmpty()) abrir(ultima);
}
void Notas::fixar(const QString &id)
{
    const NotaInfo *n = achar(id); if (!n) return;
    const QString c = raiz() + QLatin1Char('/') + id; const bool f = !n->fixada; const qint64 q = n->quando;
    if (n->trancada) { auto o = QJsonDocument::fromJson(lerArquivo(id)).object(); o[QStringLiteral("fixada")] = f; gravar(c, QJsonDocument(o).toJson(QJsonDocument::Compact), q); }
    else gravar(c, comCabeca(semCabeca(QString::fromUtf8(lerArquivo(id))), f), q);       // fixar não muda a data da nota
    ler(); Q_EMIT abertaMudou();
}
void Notas::mover(const QString &id, const QString &pasta)
{
    const NotaInfo *n = achar(id); if (!n || n->pasta == pasta) return;
    if (!pasta.isEmpty()) QDir(raiz()).mkpath(pasta);
    const QString novo = nomeLivre(pasta, QFileInfo(id).completeBaseName(), QStringLiteral(".") + QFileInfo(id).suffix()); m_gravei = QDateTime::currentMSecsSinceEpoch();
    if (!QFile::rename(raiz() + QLatin1Char('/') + id, raiz() + QLatin1Char('/') + novo)) return;
    if (m_aberta == id) m_aberta = novo;
    ler(); Q_EMIT abertaMudou(); Q_EMIT aviso(pasta.isEmpty() ? QStringLiteral("Tirada da pasta") : QStringLiteral("Movida para ") + pasta, false);
}
QString Notas::duplicar(const QString &id)
{
    const NotaInfo *n = achar(id); if (!n || n->trancada) return {};
    QString t = QString::fromUtf8(lerArquivo(id));
    // os anexos também ganham cópia: apagar uma nota não mexe na outra
    for (const QString &a : anexosDe(t)) { const QString b = QUuid::createUuid().toString(QUuid::Id128).left(8) + QLatin1Char('-') + a.section(QLatin1Char('-'), 1); if (QFile::copy(pastaAnexos() + QLatin1Char('/') + a, pastaAnexos() + QLatin1Char('/') + b)) t.replace(QString::fromLatin1(QUrl::toPercentEncoding(a)), QString::fromLatin1(QUrl::toPercentEncoding(b))); }
    const QString titulo = n->titulo + QStringLiteral(" (cópia)"); t = semCabeca(t); if (t.startsWith(QLatin1String("# "))) t.replace(0, qMax<qsizetype>(0, t.indexOf(QLatin1Char('\n'))), QStringLiteral("# ") + titulo);
    const QString novo = nomeLivre(n->pasta, titulo, QStringLiteral(".md")); gravar(raiz() + QLatin1Char('/') + novo, t.toUtf8()); ler(); abrir(novo); return novo;
}
static bool nomeDePasta(const QString &n) { return !n.trimmed().isEmpty() && !n.contains(QLatin1Char('/')) && !n.startsWith(QLatin1Char('.')) && n.size() <= 80; }
bool Notas::novaPasta(const QString &nome) { const QString n = nome.simplified(); if (!nomeDePasta(n) || QDir(raiz() + QLatin1Char('/') + n).exists()) return false; m_gravei = QDateTime::currentMSecsSinceEpoch(); if (!QDir(raiz()).mkdir(n)) return false; m_vista = QStringLiteral("pasta:") + n; ler(); return true; }
bool Notas::renomearPasta(const QString &de, const QString &para)
{
    const QString n = para.simplified(); if (n == de) return true; if (!nomeDePasta(n) || QDir(raiz() + QLatin1Char('/') + n).exists()) return false;
    m_gravei = QDateTime::currentMSecsSinceEpoch(); if (!QDir(raiz()).rename(de, n)) return false;
    if (m_aberta.startsWith(de + QLatin1Char('/'))) m_aberta = n + m_aberta.mid(de.size());
    if (m_vista == QStringLiteral("pasta:") + de) m_vista = QStringLiteral("pasta:") + n;
    ler(); Q_EMIT abertaMudou(); return true;
}
void Notas::apagarPasta(const QString &nome)
{
    const QList<NotaInfo> l = m_notas; int n = 0;
    for (const NotaInfo &i : l) if (i.pasta == nome) { mover(i.id, {}); ++n; }
    m_gravei = QDateTime::currentMSecsSinceEpoch(); QDir(raiz()).rmdir(nome); ler();
    Q_EMIT aviso(n ? QStringLiteral("Pasta apagada. As notas dela continuam em Todas") : QStringLiteral("Pasta apagada"), false);
}

// ─── notas trancadas
// .senha: { sal, prova } — a prova é um selo que só abre com a chave certa. Uma senha só para todas as notas trancadas.
static QString arquivoSenha() { return Notas::raiz() + QStringLiteral("/.senha"); }
bool Notas::temSenha() const { return QFile::exists(arquivoSenha()); }
void Notas::comChave(const QString &senha, const QByteArray &sal, std::function<void(QByteArray)> depois)
{
    ocupar(true); QByteArray s = senha.normalized(QString::NormalizationForm_C).toUtf8(); QPointer<Notas> eu(this);
    // 128 MiB e 4 passadas: caro para quem tenta adivinhar, e cabe num computador de 4 GB
    auto *t = QThread::create([eu, s, sal, depois]() mutable { QByteArray k = Forte::argon(s, sal, 128 * 1024, 4); Forte::limpar(s); QMetaObject::invokeMethod(qApp, [eu, k, depois] { if (eu) { eu->ocupar(false); depois(k); } }); });
    connect(t, &QThread::finished, t, &QObject::deleteLater); t->start(); Forte::limpar(s);
}
void Notas::criarSenha(const QString &senha)
{
    if (temSenha() || senha.size() < 4) return;
    const QByteArray sal = Forte::aleatorio(16);
    comChave(senha, sal, [this, sal](const QByteArray &k) {
        if (k.isEmpty()) { Q_EMIT aviso(QStringLiteral("Não consegui criar a senha: falta memória livre"), false); return; }
        const QJsonObject o{{QStringLiteral("sal"), QString::fromLatin1(sal.toBase64())}, {QStringLiteral("prova"), QString::fromLatin1(Forte::selar(k, "athena-notas", "prova").toBase64())}};
        if (!gravar(arquivoSenha(), QJsonDocument(o).toJson(QJsonDocument::Compact))) return;
        m_chave = k; m_esquecer.start(); Q_EMIT abertaMudou(); Q_EMIT destrancou();
    });
}
void Notas::destrancar(const QString &senha)
{
    QFile f(arquivoSenha()); if (!f.open(QIODevice::ReadOnly)) return;
    const auto o = QJsonDocument::fromJson(f.readAll()).object(); const QByteArray sal = QByteArray::fromBase64(o.value(QLatin1String("sal")).toString().toLatin1()), prova = QByteArray::fromBase64(o.value(QLatin1String("prova")).toString().toLatin1());
    comChave(senha, sal, [this, prova](const QByteArray &k) {
        QByteArray p; if (k.isEmpty() || !Forte::abrirSelo(k, prova, "prova", &p)) { Q_EMIT senhaErrada(); return; }
        m_chave = k; m_esquecer.start();
        if (m_pedeSenha) { const QString id = m_aberta; m_aberta.clear(); abrir(id); } else Q_EMIT abertaMudou();
        Q_EMIT destrancou();
    });
}
QByteArray Notas::fechar(const QString &md, const QString &titulo, const QHash<QString, QByteArray> &anexos, bool fixada) const
{
    QJsonObject a; const QStringList usados = anexosDe(md); for (auto it = anexos.cbegin(); it != anexos.cend(); ++it) if (usados.contains(it.key())) a[it.key()] = QString::fromLatin1(it.value().toBase64());
    QByteArray claro = QJsonDocument(QJsonObject{{QStringLiteral("texto"), md}, {QStringLiteral("anexos"), a}}).toJson(QJsonDocument::Compact);
    const QByteArray selo = Forte::selar(m_chave, claro, "nota"); Forte::limpar(claro); if (selo.isEmpty()) return {};
    return QJsonDocument(QJsonObject{{QStringLiteral("titulo"), titulo}, {QStringLiteral("fixada"), fixada}, {QStringLiteral("versao"), 1}, {QStringLiteral("selo"), QString::fromLatin1(selo.toBase64())}}).toJson(QJsonDocument::Compact);
}
bool Notas::abrirFechada(const QByteArray &arq, QString *md, QHash<QString, QByteArray> *anexos) const
{
    const auto o = QJsonDocument::fromJson(arq).object(); QByteArray claro;
    if (!Forte::abrirSelo(m_chave, QByteArray::fromBase64(o.value(QLatin1String("selo")).toString().toLatin1()), "nota", &claro)) return false;
    const auto c = QJsonDocument::fromJson(claro).object(); Forte::limpar(claro);
    *md = c.value(QLatin1String("texto")).toString(); const auto a = c.value(QLatin1String("anexos")).toObject();
    for (auto it = a.begin(); it != a.end(); ++it) anexos->insert(it.key(), QByteArray::fromBase64(it.value().toString().toLatin1()));
    return true;
}
// o texto aberto que estava no disco é escrito por cima antes de sumir
void Notas::sumirCom(const QString &c) const
{
    QFile f(c); if (f.open(QIODevice::ReadWrite)) { const qint64 n = f.size(); for (qint64 i = 0; i < n; i += 65536) f.write(Forte::aleatorio(int(qMin<qint64>(65536, n - i)))); f.flush(); ::fsync(f.handle()); f.close(); }
    QFile::remove(c);
}
void Notas::trancar(const QString &id)
{
    const NotaInfo *n = achar(id); if (!n || n->trancada || m_chave.isEmpty()) return;
    const QString md = semCabeca(QString::fromUtf8(lerArquivo(id))), titulo = n->titulo; QHash<QString, QByteArray> an; bool outros = false;
    for (const QString &a : anexosDe(md)) { QFile f(pastaAnexos() + QLatin1Char('/') + a); if (f.open(QIODevice::ReadOnly)) an.insert(a, f.readAll()); }
    const QByteArray dado = fechar(md, titulo, an, n->fixada); if (dado.isEmpty()) return;
    const QString novo = nomeLivre(n->pasta, titulo, QStringLiteral(".trancada")); const qint64 q = n->quando;
    if (!gravar(raiz() + QLatin1Char('/') + novo, dado, q)) return;
    // confere que abre antes de sumir com o texto aberto
    QString volta; QHash<QString, QByteArray> v2; if (!abrirFechada(lerArquivo(novo), &volta, &v2) || volta != md) { QFile::remove(raiz() + QLatin1Char('/') + novo); Q_EMIT aviso(QStringLiteral("Não consegui trancar esta nota"), false); return; }
    Q_UNUSED(outros)
    sumirCom(raiz() + QLatin1Char('/') + id); for (const QString &a : an.keys()) sumirCom(pastaAnexos() + QLatin1Char('/') + a);
    ler(); if (m_aberta == id) { m_aberta.clear(); abrir(novo); }
    Q_EMIT aviso(QStringLiteral("Nota trancada"), false);
}
void Notas::tirarTranca(const QString &id)
{
    const NotaInfo *n = achar(id); if (!n || !n->trancada || m_chave.isEmpty()) return;
    QString md; QHash<QString, QByteArray> an; if (!abrirFechada(lerArquivo(id), &md, &an)) return;
    for (auto it = an.cbegin(); it != an.cend(); ++it) gravar(pastaAnexos() + QLatin1Char('/') + it.key(), it.value());
    const QString novo = nomeLivre(n->pasta, n->titulo, QStringLiteral(".md")); if (!gravar(raiz() + QLatin1Char('/') + novo, comCabeca(md, n->fixada), n->quando)) return;
    QFile::remove(raiz() + QLatin1Char('/') + id); ler(); if (m_aberta == id) { m_aberta.clear(); abrir(novo); }
    Q_EMIT aviso(QStringLiteral("A nota não está mais trancada"), false);
}
void Notas::trocarSenha(const QString &velha, const QString &nova)
{
    QFile f(arquivoSenha()); if (nova.size() < 4 || !f.open(QIODevice::ReadOnly)) return;
    const auto o = QJsonDocument::fromJson(f.readAll()).object(); const QByteArray sal = QByteArray::fromBase64(o.value(QLatin1String("sal")).toString().toLatin1()), prova = QByteArray::fromBase64(o.value(QLatin1String("prova")).toString().toLatin1());
    comChave(velha, sal, [this, prova, nova](const QByteArray &k) {
        QByteArray p; if (k.isEmpty() || !Forte::abrirSelo(k, prova, "prova", &p)) { Q_EMIT senhaErrada(); return; }
        const QByteArray sal2 = Forte::aleatorio(16);
        comChave(nova, sal2, [this, k, sal2](const QByteArray &k2) {
            if (k2.isEmpty()) return;
            // todas as cópias novas ficam prontas antes de trocar a primeira
            QHash<QString, QByteArray> prontas;
            for (const NotaInfo &n : std::as_const(m_notas)) if (n.trancada) {
                QString md; QHash<QString, QByteArray> an; m_chave = k; if (!abrirFechada(lerArquivo(n.id), &md, &an)) continue;
                m_chave = k2; prontas.insert(n.id, fechar(md, n.titulo, an, n.fixada));
            }
            const QList<NotaInfo> l = m_notas; for (const NotaInfo &n : l) if (prontas.contains(n.id)) gravar(raiz() + QLatin1Char('/') + n.id, prontas.value(n.id), n.quando);
            m_chave = k2; gravar(arquivoSenha(), QJsonDocument(QJsonObject{{QStringLiteral("sal"), QString::fromLatin1(sal2.toBase64())}, {QStringLiteral("prova"), QString::fromLatin1(Forte::selar(k2, "athena-notas", "prova").toBase64())}}).toJson(QJsonDocument::Compact));
            m_esquecer.start(); ler(); Q_EMIT destrancou(); Q_EMIT aviso(QStringLiteral("Senha das notas trocada"), false);
        });
    });
}
void Notas::fecharTrancadas()
{
    if (m_chave.isEmpty()) return;
    Forte::limpar(m_chave); m_chave.clear(); { QMutexLocker l(&m_trava); for (auto &a : m_anexos) Forte::limpar(a); m_anexos.clear(); }
    QDir(QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation) + QStringLiteral("/athena-notas")).removeRecursively();
    if (m_abertaTrancada) { m_pedeSenha = true; m_textoAberto.clear(); Q_EMIT abertaMudou(); Q_EMIT carregar(QString(), false); } else Q_EMIT abertaMudou();
}

// ─── anexos
bool Notas::ehFoto(const QUrl &u) const { return u.isLocalFile() && QMimeDatabase().mimeTypeForFile(u.toLocalFile()).name().startsWith(QLatin1String("image/")); }
static QString nomeDeAnexo(const QString &base, const QString &ext) { static const QRegularExpression ruim(QStringLiteral("[^\\p{L}\\p{N} ._-]")); QString b = base; b.replace(ruim, QStringLiteral("-")); return QUuid::createUuid().toString(QUuid::Id128).left(8) + QLatin1Char('-') + b.left(40).trimmed() + ext; }
QString Notas::guardarFoto(const QUrl &u)
{
    if (!ehFoto(u)) return {};
    const QString c = u.toLocalFile(); QImageReader r(c); r.setAutoTransform(true); const QSize t = r.size(); const QFileInfo f(c); const QString ext = f.suffix().toLower();
    static const QStringList web{QStringLiteral("jpg"), QStringLiteral("jpeg"), QStringLiteral("png"), QStringLiteral("webp"), QStringLiteral("gif")};
    // foto comum entra como está; as muito grandes (câmera) e os formatos raros viram JPEG de até 2560 px
    if (web.contains(ext) && f.size() < 4 * 1024 * 1024 && qMax(t.width(), t.height()) <= 4096) return guardarAnexo(c, false);
    QImage i = r.read(); if (i.isNull()) return {};
    if (qMax(i.width(), i.height()) > 2560) i = i.scaled(2560, 2560, Qt::KeepAspectRatio, Qt::SmoothTransformation);
    const QString tmp = QDir::tempPath() + QLatin1Char('/') + QUuid::createUuid().toString(QUuid::Id128) + (i.hasAlphaChannel() ? QStringLiteral(".png") : QStringLiteral(".jpg")); if (!i.save(tmp, nullptr, 90)) return {};
    const QString novo = nomeDeAnexo(f.completeBaseName(), QLatin1Char('.') + QFileInfo(tmp).suffix()); QFile a(tmp); if (!a.open(QIODevice::ReadOnly)) return {}; const QByteArray d = a.readAll(); a.remove();
    if (m_abertaTrancada) { QMutexLocker l(&m_trava); m_anexos.insert(novo, d); return novo; }
    return gravar(pastaAnexos() + QLatin1Char('/') + novo, d) ? novo : QString();
}
QString Notas::guardarFotoColada()
{
    const QImage i = qvariant_cast<QImage>(QGuiApplication::clipboard()->mimeData()->imageData()); if (i.isNull()) return {};
    const QString novo = nomeDeAnexo(QStringLiteral("colada"), QStringLiteral(".png")); QByteArray d; { QBuffer b(&d); b.open(QIODevice::WriteOnly); i.save(&b, "PNG"); }
    if (m_abertaTrancada) { QMutexLocker l(&m_trava); m_anexos.insert(novo, d); return novo; }
    return gravar(pastaAnexos() + QLatin1Char('/') + novo, d) ? novo : QString();
}
QString Notas::guardarAnexo(const QString &c, bool tirar)
{
    const QFileInfo f(c); const QString novo = nomeDeAnexo(f.completeBaseName(), QLatin1Char('.') + f.suffix().toLower()); QFile a(c); if (!a.open(QIODevice::ReadOnly)) return {};
    const QByteArray d = a.readAll(); a.close(); bool ok = true;
    if (m_abertaTrancada) { QMutexLocker l(&m_trava); m_anexos.insert(novo, d); } else ok = gravar(pastaAnexos() + QLatin1Char('/') + novo, d);
    if (ok && tirar) { if (m_abertaTrancada) sumirCom(c); else QFile::remove(c); }
    return ok ? novo : QString();
}
QString Notas::guardarDesenho(const QString &json, const QString &velho)
{
    Q_UNUSED(velho)      // o velho fica até a faxina, para o desfazer funcionar
    const QString novo = nomeDeAnexo(QStringLiteral("desenho"), QStringLiteral(".desenho")); const QByteArray d = json.toUtf8();
    if (m_abertaTrancada) { QMutexLocker l(&m_trava); m_anexos.insert(novo, d); return novo; }
    return gravar(pastaAnexos() + QLatin1Char('/') + novo, d) ? novo : QString();
}
QString Notas::lerDesenho(const QString &nome) const { { QMutexLocker l(&m_trava); if (m_anexos.contains(nome)) return QString::fromUtf8(m_anexos.value(nome)); } QFile f(pastaAnexos() + QLatin1Char('/') + nome); return f.open(QIODevice::ReadOnly) ? QString::fromUtf8(f.readAll()) : QString(); }
QString Notas::caminhoDoAnexo(const QString &nome)
{
    QMutexLocker l(&m_trava); if (!m_anexos.contains(nome)) return pastaAnexos() + QLatin1Char('/') + nome;
    const QString p = QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation) + QStringLiteral("/athena-notas"); QDir().mkpath(p); ::chmod(QFile::encodeName(p).constData(), 0700);
    const QString c = p + QLatin1Char('/') + nome; QFile f(c); if (!f.exists() && f.open(QIODevice::WriteOnly)) f.write(m_anexos.value(nome)); return c;
}
void Notas::abrirAnexo(const QString &nome) { QDesktopServices::openUrl(QUrl::fromLocalFile(caminhoDoAnexo(nome))); }
QImage Notas::foto(const QString &nome, const QSize &alvo, bool escuro) const
{
    QByteArray d; { QMutexLocker l(&m_trava); d = m_anexos.value(nome); }
    const QString c = pastaAnexos() + QLatin1Char('/') + nome;
    if (nome.endsWith(QLatin1String(".desenho"))) { if (d.isEmpty()) { QFile f(c); if (f.open(QIODevice::ReadOnly)) d = f.readAll(); } return Desenho::pintar(d, alvo, escuro); }
    QBuffer b(&d); QImageReader r; if (d.isEmpty()) r.setFileName(c); else { b.open(QIODevice::ReadOnly); r.setDevice(&b); }
    r.setAutoTransform(true); const QSize t = r.size(); const bool deitada = r.transformation() & QImageIOHandler::TransformationRotate90;
    if (t.isValid() && !alvo.isEmpty()) { QSize q = deitada ? alvo.transposed() : alvo; const QSize s = t.scaled(q, Qt::KeepAspectRatioByExpanding); if (s.width() < t.width()) r.setScaledSize(s); }
    return r.read();
}
void Notas::faxina()
{
    // anexos que nenhuma nota usa há mais de 30 dias
    QSet<QString> usados; for (const NotaInfo &n : std::as_const(m_notas)) if (!n.trancada) for (const QString &a : anexosDe(QString::fromUtf8(lerArquivo(n.id)))) usados << a;
    const QDateTime limite = QDateTime::currentDateTime().addDays(-30);
    for (const QFileInfo &f : QDir(pastaAnexos()).entryInfoList(QDir::Files)) if (!usados.contains(f.fileName()) && f.lastModified() < limite) QFile::remove(f.absoluteFilePath());
}
// as fotos que o Markdown aponta ao lado dele (o "Exportar em Markdown…" põe numa pasta "(anexos)"; outros apps, onde quiserem) entram junto
QString Notas::trazerFotos(const QString &t, const QString &pasta, QStringList *vieram, int *faltam)
{
    static const QRegularExpression foto(QStringLiteral("!\\[([^\\]]*)\\]\\((?!https?:|data:|(?:\\.\\./)*\\.anexos/)(?:file://)?([^)]+)\\)")); QString r; qsizetype u = 0;
    const QScopedValueRollback aberta(m_abertaTrancada, false);        // (a nota aberta não tem nada com isso: se ela for trancada, a foto não vai parar dentro dela)
    for (auto m = foto.globalMatch(t); m.hasNext();) {
        const auto k = m.next(); const QString c = QDir(pasta).absoluteFilePath(QUrl::fromPercentEncoding(k.captured(2).trimmed().toUtf8())); const QString n = guardarFoto(QUrl::fromLocalFile(c));
        if (n.isEmpty()) { if (faltam) ++*faltam; } else if (vieram) *vieram << pastaAnexos() + QLatin1Char('/') + n;
        QString antes = t.mid(u, k.capturedStart() - u); r += antes; u = k.capturedEnd();
        if (n.isEmpty()) r += k.captured(0);
        else { while (r.endsWith(QLatin1Char('\n'))) r.chop(1); if (!r.isEmpty()) r += QStringLiteral("\n\n"); r += QStringLiteral("![%1](.anexos/%2)").arg(k.captured(1), QString::fromLatin1(QUrl::toPercentEncoding(n))); qsizetype q = u; while (q < t.size() && (t[q] == QLatin1Char('\n') || t[q] == QLatin1Char(' '))) ++q; u = q; if (q < t.size()) r += QStringLiteral("\n\n"); }
    }
    return r + t.mid(u);
}
void Notas::importar()
{
    // as notas do app antigo (Marknote) vêm junto; os arquivos dele ficam onde estão
    const QString base = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation);
    for (const QString &p : {base + QStringLiteral("/KDE/marknote"), base + QStringLiteral("/marknote"), QDir::homePath() + QStringLiteral("/Notes")}) {
        if (!QDir(p).exists()) continue;
        QDirIterator it(p, {QStringLiteral("*.md")}, QDir::Files, QDirIterator::Subdirectories);
        while (it.hasNext()) {
            const QFileInfo f(it.next()); const QString pasta = QDir(p).relativeFilePath(f.absolutePath()) == QLatin1String(".") ? QString() : QFileInfo(f.absolutePath()).fileName();
            QFile a(f.absoluteFilePath()); if (!a.open(QIODevice::ReadOnly)) continue;
            QString t = semCabeca(QString::fromUtf8(a.readAll()));
            t = trazerFotos(t, f.absolutePath(), nullptr, nullptr);
            if (!t.trimmed().startsWith(QLatin1String("# "))) t = QStringLiteral("# ") + f.completeBaseName() + QStringLiteral("\n\n") + t;
            if (!pasta.isEmpty()) QDir(raiz()).mkpath(pasta);
            gravar(raiz() + QLatin1Char('/') + nomeLivre(pasta, f.completeBaseName(), QStringLiteral(".md")), t.toUtf8(), f.lastModified().toMSecsSinceEpoch());
        }
    }
}

// duas notas são a mesma quando o texto é o mesmo (o endereço da foto muda de uma cópia para a outra e não conta)
static QByteArray seloDe(const QByteArray &d)
{
    static const QRegularExpression foto(QStringLiteral("!\\[([^\\]]*)\\]\\([^)]*\\)"));
    return QCryptographicHash::hash(semCabeca(QString::fromUtf8(d)).replace(foto, QStringLiteral("![\\1]")).simplified().toUtf8(), QCryptographicHash::Sha256);
}
// "Trazer notas…": as de uma pasta copiada por "Copiar meus arquivos", da Cópia de segurança ou de qualquer app que use Markdown.
// Nada é trocado: nota igual é pulada, e nome repetido ganha um número.
QVariantMap Notas::trazer(const QUrl &de)
{
    const QString p = QDir::cleanPath(de.toLocalFile()); int vieram = 0, iguais = 0, trancadas = 0, falhou = 0; if (de.isEmpty() || !QDir(p).exists() || p == QDir::cleanPath(raiz())) return {{QStringLiteral("vieram"), 0}};
    const auto ler1 = [](const QString &c) { QFile f(c); return f.open(QIODevice::ReadOnly) ? f.readAll() : QByteArray(); };
    QSet<QByteArray> tenho; for (const NotaInfo &n : std::as_const(m_notas)) tenho << seloDe(lerArquivo(n.id));
    // se ali dentro há notas copiadas pela Athena (a pasta com os anexos ou a senha, ou a "Notas" do "Copiar meus arquivos"), vêm só elas:
    // o leia-me de um programa não é nota. Senão, vale o que a pessoa escolheu.
    const auto daAthena = [](const QString &c) { return QFileInfo(c + QStringLiteral("/.anexos")).isDir() || QFile::exists(c + QStringLiteral("/.senha")); };
    QStringList bases; if (daAthena(p)) bases << p; else if (daAthena(p + QStringLiteral("/Notas"))) bases << p + QStringLiteral("/Notas"); else {
        for (QDirIterator q(p, QDir::Dirs | QDir::NoDotAndDotDot | QDir::NoSymLinks, QDirIterator::Subdirectories); q.hasNext();) if (const QString c = q.next(); daAthena(c)) bases << c;
        if (bases.isEmpty()) bases << (QFileInfo(p + QStringLiteral("/Notas")).isDir() ? p + QStringLiteral("/Notas") : p);
    }
    m_trazidas.clear(); m_trouxeSenha = false; QStringList anexos; int semFoto = 0;
    for (const QString &base : std::as_const(bases)) for (QDirIterator it(base, {QStringLiteral("*.md"), QStringLiteral("*.markdown"), QStringLiteral("*.trancada")}, QDir::Files, QDirIterator::Subdirectories); it.hasNext();) {
        const QFileInfo f(it.next()); QByteArray d = ler1(f.absoluteFilePath()); if (d.trimmed().isEmpty()) continue;
        const QString pasta = QDir::cleanPath(f.absolutePath()) == base ? QString() : QFileInfo(f.absolutePath()).fileName(); const bool tranca = f.suffix() == QLatin1String("trancada");
        if (!tranca) { const QString corpo = semCabeca(QString::fromUtf8(d)); if (!corpo.trimmed().startsWith(QLatin1String("# "))) d = (QStringLiteral("# ") + f.completeBaseName() + QStringLiteral("\n\n") + corpo).toUtf8(); }
        const QByteArray m = seloDe(d); if (tenho.contains(m)) { ++iguais; continue; } tenho << m; QByteArray selo = m;
        if (tranca) {       // com outra senha não abriria aqui: fica de fora, e a pessoa fica sabendo
            const QByteArray dela = ler1(base + QStringLiteral("/.senha")); if (!dela.isEmpty() && !QFile::exists(arquivoSenha())) m_trouxeSenha = gravar(arquivoSenha(), dela);
            if (dela.isEmpty() || ler1(arquivoSenha()) != dela) { ++trancadas; continue; }
        } else {
            d = trazerFotos(QString::fromUtf8(d), f.absolutePath(), &anexos, &semFoto).toUtf8(); selo = seloDe(d);
            for (const QString &a : anexosDe(QString::fromUtf8(d))) {
                if (a.contains(QLatin1Char('/'))) continue;
                const QString c = base + QStringLiteral("/.anexos/") + a, aqui = pastaAnexos() + QLatin1Char('/') + a; if (QFile::exists(aqui)) continue; if (!QFile::exists(c)) ++semFoto; else if (QFile::copy(c, aqui)) anexos << aqui; else ++falhou;
            }
        }
        if (!pasta.isEmpty() && !QDir(raiz() + QLatin1Char('/') + pasta).exists()) { QDir(raiz()).mkpath(pasta); m_trazidas.insert(raiz() + QLatin1Char('/') + pasta, {}); }
        const QString c = raiz() + QLatin1Char('/') + nomeLivre(pasta, f.completeBaseName(), tranca ? QStringLiteral(".trancada") : QStringLiteral(".md"));
        if (gravar(c, d, f.lastModified().toMSecsSinceEpoch())) { ++vieram; m_trazidas.insert(c, selo); } else ++falhou;
    }
    for (const QString &x : std::as_const(anexos)) m_trazidas.insert(x, QByteArrayLiteral("anexo"));
    ler(); return {{QStringLiteral("vieram"), vieram}, {QStringLiteral("iguais"), iguais}, {QStringLiteral("trancadas"), trancadas}, {QStringLiteral("falhou"), falhou}, {QStringLiteral("semFoto"), semFoto}};
}

// "Desfazer" do aviso: tira o que acabou de chegar. Nota que a pessoa já mudou, e pasta que ganhou outra nota, ficam.
void Notas::desfazerTrazer()
{
    if (m_trazidas.isEmpty()) return;
    QStringList pastas; bool ficou = false; m_gravei = QDateTime::currentMSecsSinceEpoch();
    for (auto x = m_trazidas.cbegin(); x != m_trazidas.cend(); ++x) {
        if (x.value().isEmpty()) { pastas << x.key(); continue; } if (x.value() == "anexo") continue;
        QFile f(x.key()); if (!f.open(QIODevice::ReadOnly)) continue; const QByteArray d = f.readAll(); f.close();
        if (seloDe(d) == x.value()) QFile::remove(x.key()); else ficou = true;
    }
    if (!ficou) { for (auto x = m_trazidas.cbegin(); x != m_trazidas.cend(); ++x) if (x.value() == "anexo") QFile::remove(x.key()); if (m_trouxeSenha) QFile::remove(arquivoSenha()); }
    for (const QString &c : std::as_const(pastas)) QDir().rmdir(c);       // (só sai se estiver vazia)
    const bool era = !m_aberta.isEmpty() && !QFile::exists(raiz() + QLatin1Char('/') + m_aberta); if (era) { m_aberta.clear(); m_textoAberto.clear(); m_pedeSenha = m_abertaTrancada = false; }
    m_trazidas.clear(); m_trouxeSenha = false; ler();
    if (era) { if (m_lista.isEmpty()) { Q_EMIT abertaMudou(); Q_EMIT carregar(QString(), false); } else abrir(m_lista.first().toMap().value(QStringLiteral("id")).toString()); }
}

// ─── compartilhar
void Notas::copiar(const QString &t) const { QGuiApplication::clipboard()->setText(t); }
// na área de transferência, os anexos vão junto (de uma nota trancada, eles não existem no disco)
static const QString tipoNota = QStringLiteral("application/x-athena-nota");
void Notas::copiarNota(const QString &md, const QString &texto)
{
    QJsonObject a; for (const QString &n : anexosDe(md)) { QMutexLocker l(&m_trava); if (m_anexos.contains(n)) a[n] = QString::fromLatin1(m_anexos.value(n).toBase64()); }
    auto *m = new QMimeData; m->setText(texto); m->setData(tipoNota, QJsonDocument(QJsonObject{{QStringLiteral("texto"), md}, {QStringLiteral("anexos"), a}}).toJson(QJsonDocument::Compact)); QGuiApplication::clipboard()->setMimeData(m);
}
QString Notas::trazerAnexos(QString md, const QJsonObject &de)
{
    // cada nota fica com a cópia dela: tirar de uma não tira da outra
    for (const QString &a : anexosDe(md)) {
        QByteArray d = QByteArray::fromBase64(de.value(a).toString().toLatin1()); if (d.isEmpty()) { QFile f(pastaAnexos() + QLatin1Char('/') + a); if (f.open(QIODevice::ReadOnly)) d = f.readAll(); }
        const QString b = QUuid::createUuid().toString(QUuid::Id128).left(8) + QLatin1Char('-') + a.section(QLatin1Char('-'), 1);
        if (m_abertaTrancada) { QMutexLocker l(&m_trava); m_anexos.insert(b, d); } else gravar(pastaAnexos() + QLatin1Char('/') + b, d);
        md.replace(QStringLiteral(".anexos/") + QString::fromLatin1(QUrl::toPercentEncoding(a)), QStringLiteral(".anexos/") + QString::fromLatin1(QUrl::toPercentEncoding(b)));
    }
    return md;
}
QVariantMap Notas::areaDeTransferencia()
{
    if (const QMimeData *n = QGuiApplication::clipboard()->mimeData(); n && n->hasFormat(tipoNota)) { const QJsonObject o = QJsonDocument::fromJson(n->data(tipoNota)).object(); return {{QStringLiteral("nota"), trazerAnexos(o.value(QStringLiteral("texto")).toString(), o.value(QStringLiteral("anexos")).toObject())}}; }
    const QMimeData *m = QGuiApplication::clipboard()->mimeData(); QVariantList fotos; if (!m) return {};
    for (const QUrl &u : m->urls()) if (ehFoto(u)) fotos << u;
    return {{QStringLiteral("foto"), fotos.isEmpty() && m->hasImage() && !m->hasText()}, {QStringLiteral("arquivos"), fotos}, {QStringLiteral("texto"), m->text()}};
}
bool Notas::exportarMarkdown(const QUrl &u)
{
    // com anexos, sai uma pasta ao lado com as fotos
    const QString c = u.toLocalFile(); QString t = m_textoAberto; const QStringList an = anexosDe(t); const QFileInfo f(c);
    if (!an.isEmpty()) { const QString p = f.completeBaseName() + QStringLiteral(" (anexos)"); QDir(f.absolutePath()).mkpath(p); for (const QString &a : an) { QFile::copy(caminhoDoAnexo(a), f.absolutePath() + QLatin1Char('/') + p + QLatin1Char('/') + a); t.replace(QStringLiteral(".anexos/") + QString::fromLatin1(QUrl::toPercentEncoding(a)), QString::fromLatin1(QUrl::toPercentEncoding(p + QLatin1Char('/') + a, "/"))); } }
    QSaveFile a(c); if (!a.open(QIODevice::WriteOnly)) return false; a.write(t.toUtf8()); const bool ok = a.commit(); Q_EMIT aviso(ok ? QStringLiteral("Guardada em ") + f.dir().dirName() : QStringLiteral("Não consegui guardar ali"), false); return ok;
}
bool Notas::escreverPdf(const QString &c)
{
    QPdfWriter w(c); w.setPageSize(QPageSize(QPageSize::A4)); w.setPageMargins(QMarginsF(20, 18, 20, 18), QPageLayout::Millimeter); w.setResolution(144); w.setCreator(QStringLiteral("Notas")); w.setTitle(info().value(QStringLiteral("titulo")).toString());
    QTextDocument d; QFont fo(QStringLiteral("Inter")); fo.setPointSizeF(11); d.setDefaultFont(fo); d.documentLayout()->setPaintDevice(&w);
    const QSizeF pag(w.width(), w.height()); QString h = Documento::html(m_textoAberto);
    for (const QString &a : anexosDe(m_textoAberto)) { QImage i = foto(a, QSize(int(pag.width()) * 2, int(pag.width()) * 2)); if (i.isNull()) continue; const double k = qMin(1., qMin(pag.width() / i.width(), pag.height() * .55 / i.height())); d.addResource(QTextDocument::ImageResource, QUrl(a), i); h.replace(QStringLiteral("<img src='%1'>").arg(a.toHtmlEscaped()), QStringLiteral("<img src='%1' width='%2' height='%3'>").arg(a.toHtmlEscaped()).arg(int(i.width() * k)).arg(int(i.height() * k))); }
    d.setHtml(h); d.setPageSize(pag); d.print(&w);
    return QFileInfo(c).size() > 500;
}
QString Notas::paraImprimir() { const QString c = QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation) + QStringLiteral("/athena-notas-impressao.pdf"); QFile::remove(c); return escreverPdf(c) ? c : QString(); }
bool Notas::exportarPdf(const QUrl &u)
{
    const QString c = u.toLocalFile(); const bool ok = escreverPdf(c); Q_EMIT aviso(ok ? QStringLiteral("PDF guardado em ") + QFileInfo(c).dir().dirName() : QStringLiteral("Não consegui guardar o PDF ali"), false); return ok;
}
bool Notas::temCelular() const { return !QStandardPaths::findExecutable(QStringLiteral("kdeconnect-cli")).isEmpty(); }
void Notas::enviarAoCelular(const QString &texto)
{
    auto *p = new QProcess(this);
    connect(p, &QProcess::finished, this, [this, p, texto] {
        const QString id = QString::fromUtf8(p->readAllStandardOutput()).split(QLatin1Char('\n'), Qt::SkipEmptyParts).value(0).trimmed(); p->deleteLater();
        if (id.isEmpty()) { Q_EMIT aviso(QStringLiteral("Nenhum celular conectado"), false); return; }
        QProcess::startDetached(QStringLiteral("kdeconnect-cli"), {QStringLiteral("-d"), id, QStringLiteral("--share-text"), texto}); Q_EMIT aviso(QStringLiteral("Enviando para o celular…"), false);
    });
    p->start(QStringLiteral("kdeconnect-cli"), {QStringLiteral("-a"), QStringLiteral("--id-only")});
}
void Notas::enviarPorEmail(const QString &titulo, const QString &texto) { QUrl u(QStringLiteral("mailto:")); QUrlQuery q; q.addQueryItem(QStringLiteral("subject"), QString::fromLatin1(QUrl::toPercentEncoding(titulo))); q.addQueryItem(QStringLiteral("body"), QString::fromLatin1(QUrl::toPercentEncoding(texto))); u.setQuery(q); QDesktopServices::openUrl(u); }
