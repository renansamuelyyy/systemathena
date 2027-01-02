#include "../comum/tamanho.h"
#include "biblioteca.h"
#include "../comum/hora.h"
#include <QCryptographicHash>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusObjectPath>
#include <QDataStream>
#include <QDir>
#include <QDirIterator>
#include <QFile>
#include <QFileSystemWatcher>
#include <QGuiApplication>
#include <QClipboard>
#include <QImageReader>
#include <QJsonArray>
#include <QJsonDocument>
#include <QLibrary>
#include <QLocale>
#include <QMimeData>
#include <QMutex>
#include <QPageSize>
#include <QPainter>
#include <QPdfWriter>
#include <QProcess>
#include <QSaveFile>
#include <QStandardPaths>
#include <QStorageInfo>
#include "../comum/email.h"
#include <QDesktopServices>
#include <algorithm>
#include <cmath>
#include <KConfigGroup>
#include <KSharedConfig>
#include "exif.h"
#include "imagens.h"
#include "video.h"

static const QLocale PT(QLocale::Portuguese, QLocale::Brazil);
static QString cap(QString s) { if (!s.isEmpty()) s[0] = s[0].toUpper(); return s; }

// ── vídeos: a biblioteca do FFmpeg entra na primeira vez que aparece um vídeo novo
static QLibrary &libVideo()
{
    static QLibrary l(qEnvironmentVariable("ATHENA_FOTOS_VIDEO", QStringLiteral(ATHENA_LIB "/libathena-fotos-video.so")));
    static QMutex m;
    QMutexLocker t(&m);
    if (!l.isLoaded() && !l.load()) qWarning().noquote() << "athena-fotos: vídeo:" << l.errorString();
    return l;
}
InfoVideo infoVideo(const QString &c)
{
    InfoVideo r;
    if (auto f = reinterpret_cast<FnInfoVideo>(libVideo().resolve("athena_video_info"))) f(c, &r);
    return r;
}
QImage quadroVideo(const QString &c, int lado)
{
    QImage i;
    if (auto f = reinterpret_cast<FnQuadroVideo>(libVideo().resolve("athena_video_quadro"))) f(c, lado, &i);
    return i;
}

int Biblioteca::zoomGuardado() const { return KSharedConfig::openConfig(QStringLiteral("athenarc"))->group(QStringLiteral("Fotos")).readEntry("Zoom", 3); }
void Biblioteca::guardarZoom(int n) { auto c = KSharedConfig::openConfig(QStringLiteral("athenarc")); c->group(QStringLiteral("Fotos")).writeEntry("Zoom", n); c->sync(); }

QString Biblioteca::pastaDados()
{
    const QString p = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + QStringLiteral("/athena/fotos");
    QDir().mkpath(p);
    return p;
}
QString Biblioteca::pastaCache()
{
    const QString p = QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation) + QStringLiteral("/athena/fotos");
    QDir().mkpath(p);
    return p;
}

Biblioteca::Biblioteca(QObject *pai) : QObject(pai)
{
    m_fila.setMaxThreadCount(1);
    m_espera.setSingleShot(true);
    m_espera.setInterval(900);
    connect(&m_espera, &QTimer::timeout, this, &Biblioteca::atualizar);
    m_gravar.setSingleShot(true);
    m_gravar.setInterval(1500);
    connect(&m_gravar, &QTimer::timeout, this, &Biblioteca::guardarIndice);
    carregarDados();
}

Biblioteca::~Biblioteca()
{
    *m_parar = true;
    m_fila.waitForDone(3000);
    if (m_indiceMudou) guardarIndice();
}

QStringList Biblioteca::raizes() const
{
    QStringList r;
    for (auto o : {QStandardPaths::PicturesLocation, QStandardPaths::MoviesLocation}) {
        const QString p = QDir::cleanPath(QStandardPaths::writableLocation(o));
        // sem as pastas do usuário definidas, o Qt devolve a pasta pessoal inteira: aí não serve
        if (!p.isEmpty() && p != QDir::homePath() && !r.contains(p)) r << p;
    }
    for (const QString &p : m_pastasExtras) if (!r.contains(p) && QFileInfo(p).isDir()) r << p;
    // pasta dentro de outra já lida não entra duas vezes
    QStringList s;
    for (const QString &p : std::as_const(r)) if (std::none_of(r.cbegin(), r.cend(), [&](const QString &o) { return p != o && p.startsWith(o + QLatin1Char('/')); })) s << p;
    return s;
}

// ── leitura ────────────────────────────────────────────────────────────────

void Biblioteca::marcar(Foto &f)
{
    f.marcas &= ~(Foto::DaCamera | Foto::Print);
    const QString c = f.caminho, nome = c.section(QLatin1Char('/'), -1);
    if (c.contains(QLatin1String("/Prints/")) || c.contains(QLatin1String("/Screenshots/")) || nome.startsWith(QLatin1String("Screenshot"), Qt::CaseInsensitive)
        || nome.startsWith(QLatin1String("Captura de"), Qt::CaseInsensitive) || nome.startsWith(QLatin1String("Print "), Qt::CaseInsensitive)) f.marcas |= Foto::Print;
    else if (c.contains(QStringLiteral("/Câmera/")) || c.contains(QLatin1String("/Camera/")) || c.contains(QLatin1String("/DCIM/"))) f.marcas |= Foto::DaCamera;
}

Foto Biblioteca::lerFoto(const QFileInfo &fi)
{
    Foto f;
    f.caminho = fi.absoluteFilePath();
    f.tamanho = fi.size();
    f.mtime = fi.lastModified().toMSecsSinceEpoch();
    f.video = ehVideo(f.caminho);
    marcar(f);
    if (f.video) {
        const InfoVideo v = infoVideo(f.caminho);
        f.w = v.w; f.h = v.h; f.duracao = qint32(qMin<qint64>(v.duracao, INT_MAX)); f.data = v.data;
    } else {
        QImageReader r(f.caminho);
        QSize t = r.size();
        if (r.transformation() & QImageIOHandler::TransformationRotate90) t.transpose();
        f.w = t.width(); f.h = t.height();
        if (f.w <= 0 && !r.canRead()) { f.w = f.h = 0; }
        const Exif x = lerExif(f.caminho);
        f.data = x.data;
        if (!x.camera.isEmpty() && !(f.marcas & Foto::Print)) f.marcas |= Foto::DaCamera;
    }
    if (!f.data) f.data = dataDoNome(fi.fileName());
    if (!f.data) f.data = f.mtime;
    return f;
}

void Biblioteca::comecar()
{
    if (m_comecou) return;
    m_comecou = true;
    if (carregarIndice()) { m_pronta = true; lerApagadas(); contar(); Q_EMIT lendoMudou(); Q_EMIT mudou(); }
    else lerApagadas();
    ler();
}

void Biblioteca::atualizar()
{
    if (!m_comecou) return;
    lerApagadas();
    ler();
}

void Biblioteca::ler()
{
    if (m_lendo) { m_deNovo = true; return; }
    m_lendo = true;
    Q_EMIT lendoMudou();
    // o que já se conhece: caminho → (tamanho, data do arquivo)
    auto sabe = std::make_shared<QHash<QString, QPair<qint64, qint64>>>();
    for (const Foto &f : m_fotos) if (f.viva && !(f.marcas & (Foto::Apagada | Foto::Avulsa))) sabe->insert(f.caminho, {f.tamanho, f.mtime});
    const QStringList onde = raizes();
    auto parar = m_parar;
    m_fila.start([this, sabe, onde, parar] {
        auto l = std::make_shared<Leitura>();
        QSet<QString> vistas;
        QStringList pastas;
        QElapsedTimer t; t.start();
        QStringList fila = onde;
        QSet<QString> jaFoi;
        while (!fila.isEmpty() && !*parar) {
            const QString p = fila.takeFirst();
            const QString real = QFileInfo(p).canonicalFilePath();
            if (real.isEmpty() || jaFoi.contains(real)) continue;
            jaFoi.insert(real);
            pastas << p;
            const auto lista = QDir(p).entryInfoList(QDir::Dirs | QDir::Files | QDir::NoDotAndDotDot, QDir::NoSort);
            for (const QFileInfo &fi : lista) {
                if (*parar) return;
                if (fi.isDir()) { if (!fi.fileName().startsWith(QLatin1Char('.'))) fila << fi.absoluteFilePath(); continue; }
                const QString c = fi.absoluteFilePath();
                if ((!ehFoto(c) && !ehVideo(c)) || fi.size() == 0) continue;
                vistas.insert(c);
                const auto s = sabe->constFind(c);
                if (s != sabe->cend() && s->first == fi.size() && s->second == fi.lastModified().toMSecsSinceEpoch()) continue;
                l->novas.push_back(lerFoto(fi));
                // aos poucos, para as fotos irem aparecendo na primeira leitura
                if (t.elapsed() > 700) {
                    QMetaObject::invokeMethod(this, [this, l] { receber(l, false); }, Qt::QueuedConnection);
                    l = std::make_shared<Leitura>();
                    t.restart();
                }
            }
        }
        l->vistas = vistas;
        l->pastas = pastas;
        QMetaObject::invokeMethod(this, [this, l] { receber(l, true); }, Qt::QueuedConnection);
    });
}

int Biblioteca::por(const Foto &f)
{
    const int i = m_porCaminho.value(f.caminho, -1);
    if (i >= 0) {
        Foto &v = m_fotos[i];
        const bool mesma = v.tamanho == f.tamanho && v.mtime == f.mtime;
        const quint64 h = v.dhash; const quint32 tom = v.tom; const bool tem = v.temHash && mesma;
        const quint8 avulsa = v.marcas & f.marcas & Foto::Avulsa;
        v = f;
        v.marcas = (v.marcas & ~Foto::Avulsa) | avulsa;
        if (tem) { v.dhash = h; v.tom = tom; v.temHash = true; }
        return i;
    }
    m_fotos.push_back(f);
    m_porCaminho.insert(f.caminho, int(m_fotos.size()) - 1);
    return int(m_fotos.size()) - 1;
}

void Biblioteca::receber(const std::shared_ptr<Leitura> &l, bool fim)
{
    bool nova = !l->novas.empty();
    QList<int> trocadas;
    for (const Foto &f : l->novas) { const bool havia = m_porCaminho.contains(f.caminho); const int i = por(f); if (havia) trocadas << i; }
    if (fim) {
        for (Foto &f : m_fotos)
            if (f.viva && !(f.marcas & (Foto::Apagada | Foto::Avulsa)) && !l->vistas.contains(f.caminho)) {
                // some da biblioteca (apagada ou movida por fora); se o arquivo mudou de lugar, acharMovidas arruma
                f.viva = false;
                m_porCaminho.remove(f.caminho);
                nova = true;
            }
        m_lendo = false;
        m_pronta = true;
        if (!m_vigia) {
            m_vigia = new QFileSystemWatcher(this);
            connect(m_vigia, &QFileSystemWatcher::directoryChanged, &m_espera, qOverload<>(&QTimer::start));
        }
        QStringList quer = l->pastas.mid(0, 800);
        quer << QDir::homePath() + QStringLiteral("/.local/share/Trash/files");
        const QStringList tem = m_vigia->directories();
        QStringList tirar, porNovas;
        for (const QString &p : tem) if (!quer.contains(p)) tirar << p;
        for (const QString &p : std::as_const(quer)) if (!tem.contains(p) && QFileInfo::exists(p)) porNovas << p;
        if (!tirar.isEmpty()) m_vigia->removePaths(tirar);
        if (!porNovas.isEmpty()) m_vigia->addPaths(porNovas);
        if (nova) acharMovidas();
    }
    if (nova) { m_indiceMudou = true; m_gravar.start(); contar(); Q_EMIT mudou(); for (int i : trocadas) Q_EMIT fotoMudou(i); }
    if (fim) {
        Q_EMIT lendoMudou();
        if (m_deNovo) { m_deNovo = false; ler(); }
        else { Q_EMIT leuTudo(); QTimer::singleShot(4000, this, [this] { if (!m_lendo) { exportarLembrancas(); limparMiniaturas(); } }); }
    }
}

void Biblioteca::contar()
{
    m_nFotos = m_nVideos = 0;
    for (const Foto &f : m_fotos) if (f.viva && !(f.marcas & (Foto::Apagada | Foto::Avulsa))) ++(f.video ? m_nVideos : m_nFotos);
    ++m_versao;
}

// favorita ou foto de álbum que a pessoa mudou de pasta (ou renomeou por fora): acha pelo tamanho e pelo nome
void Biblioteca::acharMovidas()
{
    QHash<qint64, QStringList> porTamanho;
    bool feito = false;
    const auto procurar = [&](const QString &c, qint64 tam) -> QString {
        if (m_porCaminho.contains(c) || QFileInfo::exists(c)) return {};
        for (const Apagada &a : std::as_const(m_apagadas)) if (a.original == c) return {};
        if (!feito) { feito = true; for (const Foto &f : m_fotos) if (f.viva && !(f.marcas & Foto::Apagada)) porTamanho[f.tamanho] << f.caminho; }
        const QStringList l = porTamanho.value(tam);
        for (const QString &o : l) if (o.section(QLatin1Char('/'), -1) == c.section(QLatin1Char('/'), -1)) return o;
        return l.size() == 1 ? l.first() : QString();
    };
    QHash<QString, QString> trocas;
    for (auto i = m_favoritas.cbegin(); i != m_favoritas.cend(); ++i) if (const QString n = procurar(i.key(), i.value()); !n.isEmpty()) trocas.insert(i.key(), n);
    for (const Album &a : std::as_const(m_albuns)) for (const QString &c : a.fotos) if (!trocas.contains(c)) if (const QString n = procurar(c, a.tamanhos.value(c)); !n.isEmpty()) trocas.insert(c, n);
    for (auto i = trocas.cbegin(); i != trocas.cend(); ++i) trocarCaminho(i.key(), i.value());
    if (!trocas.isEmpty()) guardarDados();
}

void Biblioteca::trocarCaminho(const QString &de, const QString &para)
{
    if (m_favoritas.contains(de)) m_favoritas.insert(para, m_favoritas.take(de));
    for (Album &a : m_albuns) {
        const int i = a.fotos.indexOf(de);
        if (i < 0) continue;
        if (a.fotos.contains(para)) a.fotos.removeAt(i); else a.fotos[i] = para;
        a.tamanhos.insert(para, a.tamanhos.take(de));
    }
    if (m_edicoes.contains(de)) m_edicoes.insert(para, m_edicoes.take(de));
}

void Biblioteca::arquivoMudou(const QString &c)
{
    const QFileInfo fi(c);
    if (!fi.exists()) return;
    Foto f = lerFoto(fi);
    const int velho = idDe(c);
    if (velho >= 0) f.marcas |= m_fotos[velho].marcas & Foto::Avulsa;
    const int i = por(f);
    if (velho >= 0 && (f.marcas & Foto::Avulsa)) m_fotos[i].marcas |= Foto::Avulsa;
    for (auto &a : m_albuns) if (a.tamanhos.contains(c)) a.tamanhos[c] = f.tamanho;
    if (m_favoritas.contains(c)) m_favoritas[c] = f.tamanho;
    m_indiceMudou = true;
    m_gravar.start();
    guardarDados();
    contar();
    Q_EMIT mudou();
    Q_EMIT fotoMudou(i);
}

// ── o índice (cache: se sumir, é refeito) ──────────────────────────────────

static const quint32 INDICE = 0x41464f34;   // "AFO4"

void Biblioteca::guardarIndice()
{
    m_indiceMudou = false;
    QSaveFile f(pastaCache() + QStringLiteral("/indice"));
    if (!f.open(QIODevice::WriteOnly)) return;
    QDataStream s(&f);
    s.setVersion(QDataStream::Qt_6_5);
    quint32 n = 0;
    for (const Foto &x : m_fotos) n += x.viva && !(x.marcas & (Foto::Apagada | Foto::Avulsa));
    s << INDICE << n;
    for (const Foto &x : m_fotos)
        if (x.viva && !(x.marcas & (Foto::Apagada | Foto::Avulsa)))
            s << x.caminho << x.tamanho << x.mtime << x.data << qint32(x.w) << qint32(x.h) << x.duracao << x.dhash << x.tom << x.temHash << x.video << x.marcas;
    f.commit();
}

bool Biblioteca::carregarIndice()
{
    QFile f(pastaCache() + QStringLiteral("/indice"));
    if (!f.open(QIODevice::ReadOnly)) return false;
    QDataStream s(&f);
    s.setVersion(QDataStream::Qt_6_5);
    quint32 m = 0, n = 0;
    s >> m >> n;
    if (m != INDICE || n > 2000000) return false;
    m_fotos.reserve(m_fotos.size() + n);
    for (quint32 i = 0; i < n && s.status() == QDataStream::Ok; ++i) {
        Foto x; qint32 w, h;
        s >> x.caminho >> x.tamanho >> x.mtime >> x.data >> w >> h >> x.duracao >> x.dhash >> x.tom >> x.temHash >> x.video >> x.marcas;
        x.w = w; x.h = h;
        if (s.status() == QDataStream::Ok) por(x);
    }
    return n > 0;
}

// ── favoritas, álbuns e edições (dados da pessoa) ──────────────────────────

void Biblioteca::carregarDados()
{
    QFile f(pastaDados() + QStringLiteral("/dados.json"));
    if (!f.open(QIODevice::ReadOnly)) return;
    const QJsonObject o = QJsonDocument::fromJson(f.readAll()).object();
    for (const auto &v : o[QStringLiteral("favoritas")].toArray()) m_favoritas.insert(v[QStringLiteral("c")].toString(), v[QStringLiteral("t")].toInteger());
    for (const auto &v : o[QStringLiteral("albuns")].toArray()) {
        Album a;
        a.nome = v[QStringLiteral("nome")].toString();
        for (const auto &x : v[QStringLiteral("fotos")].toArray()) { const QString c = x[QStringLiteral("c")].toString(); a.fotos << c; a.tamanhos.insert(c, x[QStringLiteral("t")].toInteger()); }
        if (!a.nome.isEmpty()) m_albuns << a;
    }
    for (const auto &v : o[QStringLiteral("pastas")].toArray()) m_pastasExtras << v.toString();
    const QJsonObject e = o[QStringLiteral("edicoes")].toObject();
    for (auto i = e.begin(); i != e.end(); ++i) m_edicoes.insert(i.key(), {i.value()[QStringLiteral("original")].toString(), i.value()[QStringLiteral("receita")].toObject()});
}

void Biblioteca::guardarDados()
{
    QJsonArray fav, alb, pas;
    QStringList cf = m_favoritas.keys();
    cf.sort();
    for (const QString &c : std::as_const(cf)) fav << QJsonObject{{QStringLiteral("c"), c}, {QStringLiteral("t"), m_favoritas.value(c)}};
    for (const Album &a : std::as_const(m_albuns)) {
        QJsonArray l;
        for (const QString &c : a.fotos) l << QJsonObject{{QStringLiteral("c"), c}, {QStringLiteral("t"), a.tamanhos.value(c)}};
        alb << QJsonObject{{QStringLiteral("nome"), a.nome}, {QStringLiteral("fotos"), l}};
    }
    for (const QString &p : std::as_const(m_pastasExtras)) pas << p;
    QJsonObject ed;
    for (auto i = m_edicoes.cbegin(); i != m_edicoes.cend(); ++i) ed.insert(i.key(), QJsonObject{{QStringLiteral("original"), i->original}, {QStringLiteral("receita"), i->receita}});
    QSaveFile f(pastaDados() + QStringLiteral("/dados.json"));
    if (!f.open(QIODevice::WriteOnly)) { Q_EMIT aviso(QStringLiteral("Não consegui guardar a mudança: o disco está cheio ou protegido"), false); return; }
    f.write(QJsonDocument(QJsonObject{{QStringLiteral("favoritas"), fav}, {QStringLiteral("albuns"), alb}, {QStringLiteral("pastas"), pas}, {QStringLiteral("edicoes"), ed}}).toJson(QJsonDocument::Compact));
    if (!f.commit()) Q_EMIT aviso(QStringLiteral("Não consegui guardar a mudança: o disco está cheio ou protegido"), false);
}

void Biblioteca::guardarEdicao(const QString &c, const Edicao &e) { m_edicoes.insert(c, e); guardarDados(); }
void Biblioteca::esquecerEdicao(const QString &c) { m_edicoes.remove(c); guardarDados(); }

Biblioteca::Album *Biblioteca::album(const QString &nome)
{
    for (Album &a : m_albuns) if (a.nome == nome) return &a;
    return nullptr;
}

QVariantList Biblioteca::albuns() const
{
    QVariantList r;
    for (const Album &a : m_albuns) {
        int n = 0, capa = -1;
        for (const QString &c : a.fotos) { const int i = idDe(c); if (i >= 0) { ++n; capa = i; } }
        r << QVariantMap{{QStringLiteral("nome"), a.nome}, {QStringLiteral("n"), n}, {QStringLiteral("capa"), capa >= 0 ? enderecoMini(foto(capa)) : QString()}};
    }
    return r;
}

QVariantList Biblioteca::pastas() const
{
    QVariantList r;
    const QString casa = QDir::homePath();
    for (const QString &p : raizes()) {
        QString n = p;
        if (n.startsWith(casa + QLatin1Char('/'))) n = n.mid(casa.size() + 1);
        r << QVariantMap{{QStringLiteral("caminho"), p}, {QStringLiteral("nome"), n}, {QStringLiteral("fixa"), !m_pastasExtras.contains(p)}};
    }
    return r;
}

void Biblioteca::porPasta(const QUrl &u)
{
    const QString p = QDir::cleanPath(u.toLocalFile());
    if (p.isEmpty() || !QFileInfo(p).isDir()) return;
    for (const QString &r : raizes()) if (p == r || p.startsWith(r + QLatin1Char('/'))) { Q_EMIT aviso(QStringLiteral("Essa pasta já está na biblioteca"), false); return; }
    if (p == QDir::homePath() || p == QLatin1String("/")) { Q_EMIT aviso(QStringLiteral("Escolha uma pasta de fotos, não a pasta pessoal inteira"), false); return; }
    m_pastasExtras << p;
    guardarDados();
    Q_EMIT mudou();
    ler();
}
void Biblioteca::pedirPasta(const QString &titulo, const QString &botao, const QString &para)
{
    static int n = 0;
    auto bus = QDBusConnection::sessionBus();
    const QString ficha = QStringLiteral("athenafotos%1").arg(++n);
    const QString quem = bus.baseService().mid(1).replace(QLatin1Char('.'), QLatin1Char('_'));
    m_pedidoPara = para;
    bus.connect(QStringLiteral("org.freedesktop.portal.Desktop"), QStringLiteral("/org/freedesktop/portal/desktop/request/%1/%2").arg(quem, ficha), QStringLiteral("org.freedesktop.portal.Request"),
                QStringLiteral("Response"), this, SLOT(respostaDoPortal(uint,QVariantMap)));
    auto m = QDBusMessage::createMethodCall(QStringLiteral("org.freedesktop.portal.Desktop"), QStringLiteral("/org/freedesktop/portal/desktop"), QStringLiteral("org.freedesktop.portal.FileChooser"), QStringLiteral("OpenFile"));
    m << QString() << titulo << QVariantMap{{QStringLiteral("handle_token"), ficha}, {QStringLiteral("directory"), true}, {QStringLiteral("modal"), true}, {QStringLiteral("accept_label"), botao},
                                            {QStringLiteral("current_folder"), QFile::encodeName(QDir::homePath()) + '\0'}};
    auto *v = new QDBusPendingCallWatcher(bus.asyncCall(m, 20000), this);
    connect(v, &QDBusPendingCallWatcher::finished, this, [this, v, titulo, para] { if (v->isError()) { qWarning().noquote() << "athena-fotos: portal:" << v->error().message(); Q_EMIT semPortal(titulo, para); } v->deleteLater(); });
}
void Biblioteca::respostaDoPortal(uint r, const QVariantMap &m)
{
    const QStringList l = m.value(QStringLiteral("uris")).toStringList();
    if (r == 0 && !l.isEmpty()) Q_EMIT pastaEscolhida(QUrl(l.first()), m_pedidoPara);
}
void Biblioteca::tirarPasta(const QString &p) { m_pastasExtras.removeAll(p); guardarDados(); Q_EMIT mudou(); ler(); }

void Biblioteca::favoritar(const QList<int> &ids, bool sim)
{
    for (int i : ids) {
        const Foto &f = foto(i);
        if (f.caminho.isEmpty()) continue;
        if (sim) m_favoritas.insert(f.caminho, f.tamanho); else m_favoritas.remove(f.caminho);
    }
    guardarDados();
    ++m_versao;
    for (int i : ids) Q_EMIT fotoMudou(i);
    Q_EMIT mudou();
}

bool Biblioteca::criarAlbum(const QString &nome, const QList<int> &ids)
{
    const QString n = nome.simplified();
    if (n.isEmpty()) return false;
    if (album(n)) { Q_EMIT aviso(QStringLiteral("Já existe um álbum com esse nome"), false); return false; }
    m_albuns << Album{n, {}, {}};
    porNoAlbum(n, ids);
    return true;
}
void Biblioteca::porNoAlbum(const QString &nome, const QList<int> &ids)
{
    Album *a = album(nome);
    if (!a) return;
    int n = 0;
    for (int i : ids) { const Foto &f = foto(i); if (!f.caminho.isEmpty() && !a->fotos.contains(f.caminho)) { a->fotos << f.caminho; a->tamanhos.insert(f.caminho, f.tamanho); ++n; } }
    guardarDados();
    ++m_versao;
    Q_EMIT mudou();
    if (!ids.isEmpty()) Q_EMIT aviso(n == 0 ? QStringLiteral("Já estava no álbum %1").arg(nome) : n == 1 ? QStringLiteral("1 foto no álbum %1").arg(nome) : QStringLiteral("%1 fotos no álbum %2").arg(n).arg(nome), false);
}
void Biblioteca::tirarDoAlbum(const QString &nome, const QList<int> &ids)
{
    Album *a = album(nome);
    if (!a) return;
    for (int i : ids) { a->fotos.removeAll(foto(i).caminho); a->tamanhos.remove(foto(i).caminho); }
    guardarDados(); ++m_versao; Q_EMIT mudou();
}
bool Biblioteca::renomearAlbum(const QString &nome, const QString &novo)
{
    const QString n = novo.simplified();
    Album *a = album(nome);
    if (!a || n.isEmpty()) return false;
    if (n != nome && album(n)) { Q_EMIT aviso(QStringLiteral("Já existe um álbum com esse nome"), false); return false; }
    a->nome = n;
    guardarDados(); ++m_versao; Q_EMIT mudou();
    return true;
}
void Biblioteca::apagarAlbum(const QString &nome)
{
    for (int i = 0; i < m_albuns.size(); ++i) if (m_albuns[i].nome == nome) { m_albuns.removeAt(i); break; }
    guardarDados(); ++m_versao; Q_EMIT mudou();
    Q_EMIT aviso(QStringLiteral("Álbum apagado. As fotos continuam na biblioteca"), false);
}

// ── vistas ─────────────────────────────────────────────────────────────────

static QString semAcento(const QString &s)
{
    QString r;
    for (const QChar c : s.normalized(QString::NormalizationForm_D)) if (c.category() != QChar::Mark_NonSpacing) r += c.toLower();
    return r;
}

std::vector<int> Biblioteca::ids(const QString &vista, const QString &busca) const
{
    std::vector<int> r;
    if (vista == QLatin1String("apagadas")) { for (const Apagada &a : m_apagadas) r.push_back(a.id); }
    else if (vista == QLatin1String("pasta")) { for (int i : m_pastaAberta) if (foto(i).viva) r.push_back(i); return r; }
    else if (vista.startsWith(QLatin1String("album:"))) { if (const Album *a = album(vista.mid(6))) for (const QString &c : a->fotos) if (const int i = idDe(c); i >= 0) r.push_back(i); }
    else if (vista.startsWith(QLatin1String("lembranca:"))) { for (const Memoria &m : memorias()) if (m.chave == vista.mid(10)) r = m.ids; }
    else {
        const bool fav = vista == QLatin1String("favoritas"), vid = vista == QLatin1String("videos"), cam = vista == QLatin1String("camera"), pri = vista == QLatin1String("prints");
        for (int i = 0; i < int(m_fotos.size()); ++i) {
            const Foto &f = m_fotos[i];
            if (!f.viva || (f.marcas & (Foto::Apagada | Foto::Avulsa))) continue;
            if ((fav && !m_favoritas.contains(f.caminho)) || (vid && !f.video) || (cam && !(f.marcas & Foto::DaCamera)) || (pri && !(f.marcas & Foto::Print))) continue;
            r.push_back(i);
        }
    }
    const QStringList palavras = semAcento(busca).split(QLatin1Char(' '), Qt::SkipEmptyParts);
    if (!palavras.isEmpty()) {
        QHash<QString, QString> doAlbum;
        for (const Album &a : m_albuns) for (const QString &c : a.fotos) doAlbum[c] += QLatin1Char(' ') + semAcento(a.nome);
        QStringList pastasBase = raizes();
        r.erase(std::remove_if(r.begin(), r.end(), [&](int i) {
            const Foto &f = m_fotos[i];
            QString c = f.caminho;
            for (const QString &p : std::as_const(pastasBase)) if (c.startsWith(p)) { c = c.mid(p.size()); break; }
            const QDate d = QDateTime::fromMSecsSinceEpoch(f.data).date();
            const QString t = semAcento(c) + doAlbum.value(f.caminho) + QLatin1Char(' ') + semAcento(PT.toString(d, QStringLiteral("d MMMM yyyy dddd"))) + d.toString(QStringLiteral(" dd/MM/yyyy"))
                + (f.video ? QLatin1String(" video") : QLatin1String(" foto")) + (m_favoritas.contains(f.caminho) ? QLatin1String(" favorita") : QLatin1String()) + ((f.marcas & Foto::Print) ? QLatin1String(" print") : QLatin1String())
                + ((f.marcas & Foto::DaCamera) ? QLatin1String(" camera") : QLatin1String());
            return std::any_of(palavras.cbegin(), palavras.cend(), [&](const QString &p) { return !t.contains(p); });
        }), r.end());
    }
    if (vista != QLatin1String("apagadas"))
        std::sort(r.begin(), r.end(), [&](int a, int b) { const Foto &x = m_fotos[a], &y = m_fotos[b]; return x.data != y.data ? x.data > y.data : x.caminho > y.caminho; });
    return r;
}

static QString nomeBonito(const QString &arquivo)
{
    QString n = QFileInfo(arquivo).completeBaseName();
    n.replace(QLatin1Char('_'), QLatin1Char(' '));
    return cap(n.simplified());
}
static QString tamanhoTexto(qint64 b)
{
    return Tamanho::disco(double(b));
}

QVariantMap Biblioteca::dados(int id) const
{
    const Foto &f = foto(id);
    if (f.caminho.isEmpty()) return {};
    if (f.w <= 0 && !f.video && (f.marcas & Foto::Avulsa)) {   // vizinha da foto aberta de fora: lida só agora
        const Foto n = lerFoto(QFileInfo(f.caminho));
        Foto &x = const_cast<Biblioteca *>(this)->m_fotos[id];
        x.w = n.w; x.h = n.h; x.data = n.data;
    }
    const QDateTime d = QDateTime::fromMSecsSinceEpoch(f.data);
    QString nome = f.caminho, onde = f.caminho.section(QLatin1Char('/'), -2, -2);
    for (const Apagada &a : m_apagadas) if (a.id == id) { nome = a.original; onde = a.original.section(QLatin1Char('/'), -2, -2); }
    const QString ext = QFileInfo(nome).suffix().toLower();
    return {{QStringLiteral("id"), id}, {QStringLiteral("caminho"), f.caminho}, {QStringLiteral("url"), QUrl::fromLocalFile(f.caminho)}, {QStringLiteral("arquivo"), nome.section(QLatin1Char('/'), -1)},
            {QStringLiteral("titulo"), nomeBonito(nome)}, {QStringLiteral("dia"), cap(PT.toString(d, d.date().year() == QDate::currentDate().year() ? QStringLiteral("dddd, d 'de' MMMM") : QStringLiteral("d 'de' MMMM 'de' yyyy")))},
            {QStringLiteral("hora"), d.toString(Hora::formato())}, {QStringLiteral("w"), f.w}, {QStringLiteral("h"), f.h}, {QStringLiteral("video"), f.video}, {QStringLiteral("duracao"), f.duracao},
            {QStringLiteral("favorita"), favorita(id)}, {QStringLiteral("apagada"), bool(f.marcas & Foto::Apagada)}, {QStringLiteral("pasta"), onde}, {QStringLiteral("animada"), ext == QLatin1String("gif")},
            {QStringLiteral("mini"), enderecoMini(f)}, {QStringLiteral("grande"), enderecoGrande(f)}, {QStringLiteral("editada"), m_edicoes.contains(f.caminho)}, {QStringLiteral("proporcao"), f.proporcao()}};
}

QVariantMap Biblioteca::detalhes(int id) const
{
    const Foto &f = foto(id);
    QVariantMap m = dados(id);
    if (m.isEmpty()) return m;
    QVariantList l;
    const auto linha = [&l](const QString &a, const QString &b) { if (!b.isEmpty()) l << QVariantMap{{QStringLiteral("nome"), a}, {QStringLiteral("valor"), b}}; };
    linha(QStringLiteral("Arquivo"), m[QStringLiteral("arquivo")].toString());
    linha(QStringLiteral("Tamanho"), (f.w > 0 ? QStringLiteral("%1 × %2, ").arg(f.w).arg(f.h) : QString()) + tamanhoTexto(f.tamanho));
    if (f.video && f.duracao > 0) linha(QStringLiteral("Duração"), QStringLiteral("%1:%2").arg(f.duracao / 60000).arg(f.duracao / 1000 % 60, 2, 10, QLatin1Char('0')));
    linha(QStringLiteral("Tirada em"), QDateTime::fromMSecsSinceEpoch(f.data).toString(QStringLiteral("dd/MM/yyyy, ") + Hora::formato()));
    if (!f.video) {
        const Exif x = lerExif(f.caminho);
        linha(QStringLiteral("Câmera"), x.camera);
        QStringList a;
        if (x.abertura > 0) a << QStringLiteral("f/") + PT.toString(x.abertura, 'f', 1);
        if (x.exposicao > 0) a << (x.exposicao < 1 ? QStringLiteral("1/%1 s").arg(qRound(1 / x.exposicao)) : PT.toString(x.exposicao, 'g', 2) + QStringLiteral(" s"));
        if (x.iso > 0) a << QStringLiteral("ISO %1").arg(x.iso);
        if (!a.isEmpty()) linha(QStringLiteral("Ajustes"), a.join(QStringLiteral(", ")));
        if (x.local) { m[QStringLiteral("local")] = true; m[QStringLiteral("lat")] = x.lat; m[QStringLiteral("lon")] = x.lon; }
    }
    linha(QStringLiteral("Pasta"), m[QStringLiteral("pasta")].toString());
    QStringList al;
    if (favorita(id)) al << QStringLiteral("Favoritas");
    for (const Album &a : m_albuns) if (a.fotos.contains(f.caminho)) al << a.nome;
    linha(QStringLiteral("Álbuns"), al.join(QStringLiteral(", ")));
    m[QStringLiteral("linhas")] = l;
    m[QStringLiteral("cores")] = coresDaFoto(f);
    return m;
}

QString Biblioteca::paraImprimir(const QList<int> &ids)
{
    const QString c = QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation) + QStringLiteral("/athena-fotos-impressao.pdf"); QFile::remove(c); int n = 0;
    {
        QPdfWriter w(c); w.setCreator(QStringLiteral("Fotos")); w.setResolution(300); w.setPageSize(QPageSize(QPageSize::A4)); w.setPageMargins(QMarginsF(8, 8, 8, 8), QPageLayout::Millimeter); QPainter p;
        for (const QString &f : caminhos(ids)) {
            QImageReader l(f); l.setAutoTransform(true); QSize t = l.size(); if (t.isValid() && qMax(t.width(), t.height()) > 3400) l.setScaledSize(t.scaled(3400, 3400, Qt::KeepAspectRatio)); const QImage i = l.read(); if (i.isNull()) continue;      // vídeo ou arquivo estragado
            w.setPageOrientation(i.width() > i.height() ? QPageLayout::Landscape : QPageLayout::Portrait); if (n++ ? !w.newPage() : !p.begin(&w)) break;
            const QSize q = i.size().scaled(w.width(), w.height(), Qt::KeepAspectRatio); p.setRenderHint(QPainter::SmoothPixmapTransform); p.drawImage(QRect(QPoint((w.width() - q.width()) / 2, (w.height() - q.height()) / 2), q), i);
        }
        if (p.isActive()) p.end();
    }
    if (!n) { QFile::remove(c); return {}; } return c;
}
QStringList Biblioteca::caminhos(const QList<int> &ids) const { QStringList r; for (int i : ids) if (!foto(i).caminho.isEmpty()) r << foto(i).caminho; return r; }
QVariantList Biblioteca::enderecos(const QList<int> &ids) const { QVariantList r; for (const QString &c : caminhos(ids)) r << QUrl::fromLocalFile(c); return r; }
QVariantList Biblioteca::enderecosDe(const std::vector<int> &ids) const { QVariantList r; for (int i : ids) r << enderecoMini(foto(i)); return r; }

// ── apagar, desfazer e a Lixeira ───────────────────────────────────────────

static QString lixo() { return QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + QStringLiteral("/Trash"); }

void Biblioteca::lerApagadas()
{
    QHash<QString, int> antes;
    for (const Apagada &a : std::as_const(m_apagadas)) antes.insert(foto(a.id).caminho, a.id);
    m_apagadas.clear();
    const auto l = QDir(lixo() + QStringLiteral("/info")).entryInfoList({QStringLiteral("*.trashinfo")}, QDir::Files | QDir::Hidden);
    for (const QFileInfo &fi : l) {
        const QString nome = fi.fileName().chopped(10);
        if (!ehFoto(nome) && !ehVideo(nome)) continue;
        const QFileInfo arq(lixo() + QStringLiteral("/files/") + nome);
        if (!arq.isFile()) continue;
        QFile f(fi.absoluteFilePath());
        if (!f.open(QIODevice::ReadOnly)) continue;
        QString original; qint64 quando = 0;
        for (const QByteArray &lin : f.readAll().split('\n')) {
            if (lin.startsWith("Path=")) original = QString::fromUtf8(QByteArray::fromPercentEncoding(lin.mid(5)));
            else if (lin.startsWith("DeletionDate=")) quando = QDateTime::fromString(QString::fromLatin1(lin.mid(13)).trimmed(), Qt::ISODate).toMSecsSinceEpoch();
        }
        if (original.isEmpty()) continue;
        const QString c = arq.absoluteFilePath();
        int id = antes.value(c, -1);
        if (id < 0 || !foto(id).viva) {
            Foto x = lerFoto(arq);
            x.marcas = Foto::Apagada;
            id = por(x);
            m_fotos[id].marcas = Foto::Apagada;
            m_fotos[id].viva = true;
        }
        m_apagadas << Apagada{id, original, fi.absoluteFilePath(), quando};
        antes.remove(c);
    }
    for (int id : std::as_const(antes)) if (id >= 0 && (m_fotos[id].marcas & Foto::Apagada)) { m_fotos[id].viva = false; m_porCaminho.remove(m_fotos[id].caminho); }
    std::sort(m_apagadas.begin(), m_apagadas.end(), [](const Apagada &a, const Apagada &b) { return a.quando > b.quando; });
}

void Biblioteca::apagar(const QList<int> &ids)
{
    int n = 0, falhou = 0;
    QStringList foram;
    for (int i : ids) {
        if (i < 0 || i >= int(m_fotos.size())) continue;
        Foto &f = m_fotos[i];
        if (!f.viva || (f.marcas & Foto::Apagada)) continue;
        QString novo;
        if (!QFile::moveToTrash(f.caminho, &novo)) { ++falhou; continue; }
        foram << novo;
        f.viva = false;
        m_porCaminho.remove(f.caminho);
        ++n;
    }
    lerApagadas();
    // apagou mais de uma em seguida: o aviso conta todas, e Desfazer traz todas
    const qint64 agora = QDateTime::currentMSecsSinceEpoch(); if (agora - m_apagouEm > 7000) m_ultimasApagadas.clear();
    m_apagouEm = agora; n += int(m_ultimasApagadas.size());
    for (const Apagada &a : std::as_const(m_apagadas)) if (foram.contains(foto(a.id).caminho)) m_ultimasApagadas << a.id;
    Q_EMIT desfazerMudou();
    m_indiceMudou = true; m_gravar.start();
    contar();
    Q_EMIT mudou();
    if (falhou) Q_EMIT aviso(falhou == 1 ? QStringLiteral("Não consegui apagar 1 foto: sem permissão nessa pasta") : QStringLiteral("Não consegui apagar %1 fotos: sem permissão nessa pasta").arg(falhou), false);
    else if (n) Q_EMIT aviso(n == 1 ? QStringLiteral("Foi para Apagadas") : QStringLiteral("%1 foram para Apagadas").arg(n), !m_ultimasApagadas.isEmpty());
}
void Biblioteca::desfazerApagar() { const QList<int> l = m_ultimasApagadas; m_ultimasApagadas.clear(); m_apagouEm = 0; Q_EMIT desfazerMudou(); restaurar(l); }

void Biblioteca::restaurar(const QList<int> &ids)
{
    int n = 0;
    QStringList voltaram;
    for (int i : ids) {
        const auto a = std::find_if(m_apagadas.cbegin(), m_apagadas.cend(), [i](const Apagada &x) { return x.id == i; });
        if (a == m_apagadas.cend()) continue;
        const QFileInfo alvo(a->original);
        QDir().mkpath(alvo.absolutePath());
        QString para = a->original;
        for (int k = 2; QFileInfo::exists(para); ++k) para = alvo.absolutePath() + QLatin1Char('/') + alvo.completeBaseName() + QStringLiteral(" (%1).").arg(k) + alvo.suffix();
        if (!QFile::rename(foto(i).caminho, para)) continue;
        QFile::remove(a->info);
        if (para != a->original) trocarCaminho(a->original, para);
        voltaram << para;
        ++n;
    }
    lerApagadas();
    for (const QString &c : std::as_const(voltaram)) por(lerFoto(QFileInfo(c)));
    m_indiceMudou = true; m_gravar.start();
    contar();
    Q_EMIT mudou();
    if (n) Q_EMIT aviso(n == 1 ? QStringLiteral("A foto voltou para o lugar dela") : QStringLiteral("%1 fotos voltaram para o lugar delas").arg(n), false);
    else if (!ids.isEmpty()) Q_EMIT aviso(QStringLiteral("Não consegui trazer de volta: a pasta não deixa gravar"), false);
}

void Biblioteca::apagarDeVez(const QList<int> &ids)
{
    int n = 0;
    for (int i : ids) {
        const auto a = std::find_if(m_apagadas.cbegin(), m_apagadas.cend(), [i](const Apagada &x) { return x.id == i; });
        if (a == m_apagadas.cend() || !QFile::remove(foto(i).caminho)) continue;
        QFile::remove(a->info);
        m_favoritas.remove(a->original);
        for (Album &al : m_albuns) { al.fotos.removeAll(a->original); al.tamanhos.remove(a->original); }
        if (m_edicoes.contains(a->original)) QFile::remove(m_edicoes.take(a->original).original);   // a original guardada também
        ++n;
    }
    guardarDados();
    lerApagadas();
    contar();
    Q_EMIT mudou();
    if (n) Q_EMIT aviso(n == 1 ? QStringLiteral("Apagada de vez") : QStringLiteral("%1 apagadas de vez").arg(n), false);
}

QString Biblioteca::renomear(int id, const QString &nome)
{
    if (id < 0 || id >= int(m_fotos.size())) return {};
    Foto &f = m_fotos[id];
    QString n = nome.simplified();
    n.replace(QLatin1Char('/'), QLatin1Char('-'));
    if (n.isEmpty() || n == nomeBonito(f.caminho)) return {};
    if (n.startsWith(QLatin1Char('.'))) return QStringLiteral("O nome não pode começar com ponto");
    const QFileInfo fi(f.caminho);
    const QString para = fi.absolutePath() + QLatin1Char('/') + n + QLatin1Char('.') + fi.suffix();
    if (para == f.caminho) return {};
    if (QFileInfo::exists(para)) return QStringLiteral("Já existe uma foto com esse nome nessa pasta");
    if (n.toUtf8().size() > 240) return QStringLiteral("Esse nome é comprido demais");
    if (!QFile::rename(f.caminho, para)) return QStringLiteral("Não consegui mudar o nome: a pasta não deixa gravar");
    trocarCaminho(f.caminho, para);
    m_porCaminho.remove(f.caminho);
    f.caminho = para;
    m_porCaminho.insert(para, id);
    guardarDados();
    m_indiceMudou = true; m_gravar.start();
    ++m_versao;
    Q_EMIT mudou();
    Q_EMIT fotoMudou(id);
    return {};
}

// ── levar as fotos para outros lugares ─────────────────────────────────────

void Biblioteca::copiar(const QList<int> &ids)
{
    auto *d = new QMimeData;
    QList<QUrl> l;
    QByteArray g = "copy";
    for (const QString &c : caminhos(ids)) { l << QUrl::fromLocalFile(c); g += '\n' + QUrl::fromLocalFile(c).toEncoded(); }
    if (l.isEmpty()) { delete d; return; }
    d->setUrls(l);
    d->setData(QStringLiteral("x-special/gnome-copied-files"), g);
    // uma foto só: vai também a imagem, para colar na conversa ou no documento
    if (ids.size() == 1 && !foto(ids[0]).video) { const QImage i = lerImagem(foto(ids[0]).caminho, QSize(2560, 2560)); if (!i.isNull()) d->setImageData(i); }
    QGuiApplication::clipboard()->setMimeData(d);
    Q_EMIT aviso(ids.size() == 1 ? QStringLiteral("Copiada. É só colar onde quiser") : QStringLiteral("%1 copiadas. É só colar onde quiser").arg(l.size()), false);
}

void Biblioteca::copiarPara(const QList<int> &ids, const QUrl &pasta)
{
    const QString p = pasta.toLocalFile();
    const QStringList l = caminhos(ids);
    if (p.isEmpty() || l.isEmpty()) return;
    Q_EMIT aviso(QStringLiteral("Copiando…"), false);
    m_fila.start([this, p, l] {
        int n = 0;
        for (const QString &c : l) {
            const QFileInfo fi(c);
            QString para = p + QLatin1Char('/') + fi.fileName();
            for (int k = 2; QFileInfo::exists(para); ++k) para = p + QLatin1Char('/') + fi.completeBaseName() + QStringLiteral(" (%1).").arg(k) + fi.suffix();
            n += QFile::copy(c, para);
        }
        QMetaObject::invokeMethod(this, [this, n, t = l.size(), nome = p.section(QLatin1Char('/'), -1)] {
            Q_EMIT aviso(n < t ? QStringLiteral("Só %1 de %2 couberam ou puderam ser gravadas").arg(n).arg(t) : n == 1 ? QStringLiteral("Cópia salva em %1").arg(nome) : QStringLiteral("%1 cópias salvas em %2").arg(n).arg(nome), false);
        }, Qt::QueuedConnection);
    });
}

void Biblioteca::enviarAoCelular(const QList<int> &ids)
{
    const QStringList l = caminhos(ids);
    auto *p = new QProcess(this);
    connect(p, &QProcess::finished, this, [this, p, l] {
        const QString id = QString::fromUtf8(p->readAllStandardOutput()).split(QLatin1Char('\n'), Qt::SkipEmptyParts).value(0).trimmed();
        p->deleteLater();
        if (id.isEmpty()) { Q_EMIT aviso(QStringLiteral("Nenhum celular conectado. Ligue um em Configurações, Compartilhamento"), false); return; }
        for (const QString &c : l) QProcess::startDetached(QStringLiteral("kdeconnect-cli"), {QStringLiteral("-d"), id, QStringLiteral("--share"), c});
        Q_EMIT aviso(QStringLiteral("Enviando para o celular…"), false);
    });
    connect(p, &QProcess::errorOccurred, this, [this, p](QProcess::ProcessError e) { if (e == QProcess::FailedToStart) { p->deleteLater(); Q_EMIT aviso(QStringLiteral("Este computador não tem o programa que fala com o celular"), false); } });
    p->start(QStringLiteral("kdeconnect-cli"), {QStringLiteral("-a"), QStringLiteral("--id-only")});
}

void Biblioteca::enviarPorEmail(const QList<int> &ids)
{
    const QStringList l = caminhos(ids); if (l.isEmpty()) return;
    if (const QString e = Email::enviar(l); !e.isEmpty()) Q_EMIT aviso(e, false);
}

void Biblioteca::mostrarNoArquivos(int id)
{
    auto m = QDBusMessage::createMethodCall(QStringLiteral("org.freedesktop.FileManager1"), QStringLiteral("/org/freedesktop/FileManager1"), QStringLiteral("org.freedesktop.FileManager1"), QStringLiteral("ShowItems"));
    m << QStringList{QUrl::fromLocalFile(foto(id).caminho).toString(QUrl::FullyEncoded)} << QString();
    QDBusConnection::sessionBus().asyncCall(m);
}

void Biblioteca::papelDeParede(int id)
{
    const Foto &f = foto(id);
    if (f.caminho.isEmpty()) return;
    auto *p = new QProcess(this);
    connect(p, &QProcess::finished, this, [this, p](int r) {
        p->deleteLater();
        Q_EMIT aviso(r == 0 ? QStringLiteral("Pronto, é o novo papel de parede") : QStringLiteral("Não consegui trocar o papel de parede"), false);
        // a barra ajusta a cor do texto ao papel novo na hora
        QDBusConnection::sessionBus().asyncCall(QDBusMessage::createMethodCall(QStringLiteral("org.athena.Barra"), QStringLiteral("/org/athena/Barra"), QStringLiteral("org.athena.Barra"), QStringLiteral("papelMudou")));
    });
    connect(p, &QProcess::errorOccurred, this, [this, p](QProcess::ProcessError e) { if (e == QProcess::FailedToStart) { p->deleteLater(); Q_EMIT aviso(QStringLiteral("Não consegui trocar o papel de parede"), false); } });
    p->start(QStringLiteral("plasma-apply-wallpaperimage"), {f.caminho});
}

void Biblioteca::verNoMapa(double lat, double lon)
{
    const QString c = QString::number(lat, 'f', 6) + QLatin1Char(',') + QString::number(lon, 'f', 6);
    if (!QProcess::startDetached(QStringLiteral("athena-mapas"), {QStringLiteral("geo:") + c})        /* (com "geo:": no Brasil a latitude é negativa, e "-8,04" sozinho parecia uma opção) */) QDesktopServices::openUrl(QUrl(QStringLiteral("https://www.google.com/maps?q=") + c));
}
void Biblioteca::abrirVideo(int id) { QDesktopServices::openUrl(QUrl::fromLocalFile(foto(id).caminho)); }

// ── meses, anos e lembranças ───────────────────────────────────────────────

// as capas de um grupo: favoritas primeiro, depois as deitadas, espalhadas no tempo
std::vector<int> Biblioteca::capas(const std::vector<int> &ids, int n) const
{
    std::vector<std::pair<double, int>> v;
    const int t = int(ids.size());
    for (int k = 0; k < t; ++k) {
        const Foto &f = foto(ids[k]);
        double p = 0;
        if (m_favoritas.contains(f.caminho)) p += 6;
        if (f.marcas & Foto::Print) p -= 5;
        if (f.video) p -= 1.5;
        if (f.caminho.endsWith(QLatin1String(".png"), Qt::CaseInsensitive) || f.caminho.endsWith(QLatin1String(".gif"), Qt::CaseInsensitive)) p -= 2;   // recortes, figurinhas
        const double a = f.proporcao();
        p += a >= 1.2 && a <= 2.2 ? 2 : a > 2.6 || a < .5 ? -2 : 0;
        if (qint64(f.w) * f.h > 1500000) p += 1; else if (qint64(f.w) * f.h < 200000) p -= 3;
        v.push_back({p + ((k * 7919) % 101) / 101.0, k});
    }
    std::sort(v.begin(), v.end(), [](const auto &a, const auto &b) { return a.first > b.first; });
    std::vector<int> r;
    const int longe = qMax(1, t / qMax(1, n * 3));
    for (int passada = 0; passada < 2 && int(r.size()) < n; ++passada)
        for (const auto &x : v) {
            if (int(r.size()) >= n) break;
            if (std::find(r.begin(), r.end(), x.second) != r.end()) continue;
            if (!passada && std::any_of(r.begin(), r.end(), [&](int o) { return std::abs(o - x.second) < longe; })) continue;
            r.push_back(x.second);
        }
    for (int &k : r) k = ids[k];
    return r;
}

QVariantList Biblioteca::meses(int colunas) const
{
    QVariantList linhas;
    const std::vector<int> todas = ids(QStringLiteral("biblioteca"), {});
    struct M { int ano, mes; std::vector<int> ids; };
    std::vector<M> ms;
    for (int i : todas) {
        const QDate d = QDateTime::fromMSecsSinceEpoch(foto(i).data).date();
        if (ms.empty() || ms.back().ano != d.year() || ms.back().mes != d.month()) ms.push_back({d.year(), d.month(), {}});
        ms.back().ids.push_back(i);
    }
    for (size_t k = 0; k < ms.size();) {
        const int ano = ms[k].ano;
        size_t fim = k;
        while (fim < ms.size() && ms[fim].ano == ano) ++fim;
        linhas << QVariantMap{{QStringLiteral("ano"), QString::number(ano)}, {QStringLiteral("altura"), 54}};
        bool primeira = true;
        while (k < fim) {
            const int resta = int(fim - k);
            int n = primeira ? 2 : colunas;
            if (!primeira && resta == colunas + 1) n = qMax(2, (colunas + 1) / 2);   // sem deixar um cartão sozinho no fim
            n = qMin(n, resta);
            QVariantList cs;
            for (int c = 0; c < n; ++c, ++k) {
                const M &m = ms[k];
                const bool grande = primeira && c == 0;
                const int extras = m.ids.size() < 4 ? 0 : grande ? 3 : (c + linhas.size()) % 2 ? 2 : 0;
                const auto cp = capas(m.ids, 1 + extras);
                QVariantList ar;
                for (int i : cp) ar << enderecoMini(foto(i));
                cs << QVariantMap{{QStringLiteral("nome"), cap(PT.standaloneMonthName(m.mes))}, {QStringLiteral("n"), int(m.ids.size())}, {QStringLiteral("capas"), ar},
                                  {QStringLiteral("peso"), grande ? 1.75 : extras ? 1.2 : 1.0}, {QStringLiteral("chave"), QStringLiteral("%1-%2").arg(m.ano).arg(m.mes, 2, 10, QLatin1Char('0'))}, {QStringLiteral("grande"), grande}};
            }
            linhas << QVariantMap{{QStringLiteral("cartoes"), cs}, {QStringLiteral("altura"), primeira ? 352 : 270}};
            primeira = false;
        }
    }
    return linhas;
}

QVariantList Biblioteca::anos() const
{
    std::vector<std::pair<int, std::vector<int>>> v;
    for (int i : ids(QStringLiteral("biblioteca"), {})) {
        const int a = QDateTime::fromMSecsSinceEpoch(foto(i).data).date().year();
        if (v.empty() || v.back().first != a) v.push_back({a, {}});
        v.back().second.push_back(i);
    }
    QVariantList linhas;
    for (size_t k = 0; k < v.size();) {
        QVariantList cs;
        const int n = k == 0 ? 1 : qMin<int>(2, int(v.size() - k));
        for (int c = 0; c < n; ++c, ++k) {
            const auto cp = capas(v[k].second, v[k].second.size() < 4 ? 1 : 4);
            cs << QVariantMap{{QStringLiteral("nome"), QString::number(v[k].first)}, {QStringLiteral("n"), int(v[k].second.size())}, {QStringLiteral("capas"), enderecosDe(cp)}, {QStringLiteral("peso"), 1.0},
                              {QStringLiteral("chave"), QString::number(v[k].first)}, {QStringLiteral("grande"), true}};
        }
        linhas << QVariantMap{{QStringLiteral("cartoes"), cs}, {QStringLiteral("altura"), n == 1 && k == 1 ? 400 : 300}};
    }
    return linhas;
}

// o nome de um grupo de fotos: o álbum ou a pasta de onde a maioria veio; senão, a época
QString Biblioteca::titulo(const std::vector<int> &ids, qint64 ini, qint64 fim) const
{
    const int maioria = qMax(1, int(ids.size() * 6 / 10));
    for (const Album &a : m_albuns) {
        const QSet<QString> s(a.fotos.cbegin(), a.fotos.cend());
        if (std::count_if(ids.begin(), ids.end(), [&](int i) { return s.contains(foto(i).caminho); }) >= maioria) return a.nome;
    }
    QHash<QString, int> pastas;
    for (int i : ids) ++pastas[foto(i).caminho.section(QLatin1Char('/'), 0, -2)];
    static const QSet<QString> comuns{QStringLiteral("câmera"), QStringLiteral("camera"), QStringLiteral("dcim"), QStringLiteral("prints"), QStringLiteral("screenshots"), QStringLiteral("whatsapp images"), QStringLiteral("download"), QStringLiteral("downloads"), QStringLiteral("100andro")};
    const QStringList base = raizes();
    static const QRegularExpression soNumeros(QStringLiteral("^[\\d\\s._-]+$"));
    for (auto p = pastas.cbegin(); p != pastas.cend(); ++p)
        if (p.value() >= maioria && !base.contains(p.key())) {
            const QString n = p.key().section(QLatin1Char('/'), -1);
            if (!comuns.contains(n.toLower()) && !soNumeros.match(n).hasMatch()) return cap(QString(n).replace(QLatin1Char('_'), QLatin1Char(' ')));
        }
    const QDate a = QDateTime::fromMSecsSinceEpoch(ini).date(), b = QDateTime::fromMSecsSinceEpoch(fim).date();
    const QString mes = PT.standaloneMonthName(b.month()).toLower();
    const int dias = int(a.daysTo(b)) + 1;
    if (dias == 1) return cap(PT.standaloneDayName(a.dayOfWeek()).section(QLatin1Char('-'), 0, 0)) + QStringLiteral(", ") + PT.toString(a, QStringLiteral("d 'de' MMMM"));
    if (dias <= 3 && (a.dayOfWeek() >= 5 || b.dayOfWeek() >= 6)) return QStringLiteral("Fim de semana de %1").arg(mes);
    if (dias <= 9) return QStringLiteral("Uma semana de %1").arg(mes);
    return cap(PT.standaloneMonthName(b.month())) + QStringLiteral(" de %1").arg(b.year());
}

static QString periodo(qint64 ini, qint64 fim)
{
    const QDate a = QDateTime::fromMSecsSinceEpoch(ini).date(), b = QDateTime::fromMSecsSinceEpoch(fim).date();
    const QString ano = b.year() == QDate::currentDate().year() ? QString() : QStringLiteral(" de %1").arg(b.year());
    if (a == b) return PT.toString(a, QStringLiteral("d 'de' MMMM")) + ano;
    if (a.month() == b.month() && a.year() == b.year()) return QStringLiteral("de %1 a %2").arg(a.day()).arg(PT.toString(b, QStringLiteral("d 'de' MMMM"))) + ano;
    return QStringLiteral("de %1 a %2").arg(PT.toString(a, QStringLiteral("d 'de' MMMM")), PT.toString(b, QStringLiteral("d 'de' MMMM"))) + ano;
}

const std::vector<Biblioteca::Memoria> &Biblioteca::memorias() const
{
    // refaz só quando a biblioteca ou o dia mudam
    if (m_memVersao != m_versao || m_memDia != QDate::currentDate()) { m_memVersao = m_versao; m_memDia = QDate::currentDate(); m_memorias = montarMemorias(); }
    return m_memorias;
}

std::vector<Biblioteca::Memoria> Biblioteca::montarMemorias() const
{
    std::vector<int> todas;
    for (int i : ids(QStringLiteral("biblioteca"), {})) if (!(foto(i).marcas & Foto::Print)) todas.push_back(i);
    const QDate hoje = QDate::currentDate();
    std::vector<Memoria> r;
    QSet<int> usadas;
    const auto fazer = [&](std::vector<int> v, const QString &chave, const QString &quando, QString nome = {}) {
        qint64 a = foto(v.front()).data, b = a;
        for (int i : v) { a = qMin(a, foto(i).data); b = qMax(b, foto(i).data); }
        Memoria m;
        m.chave = chave;
        m.quando = quando;
        m.titulo = nome.isEmpty() ? titulo(v, a, b) : nome;
        m.sub = (v.size() == 1 ? QStringLiteral("1 foto, ") : QStringLiteral("%1 fotos, ").arg(v.size())) + periodo(a, b);
        m.capa = capas(v, 6);
        m.ids = std::move(v);
        return m;
    };
    // neste dia (e nos três vizinhos), em outros anos
    for (int k = 1; k <= 30; ++k) {
        const QDate alvo = hoje.addYears(-k);
        std::vector<int> v;
        for (int i : todas) if (qAbs(QDateTime::fromMSecsSinceEpoch(foto(i).data).date().daysTo(alvo)) <= 3) v.push_back(i);
        if (v.empty()) continue;
        for (int i : v) usadas.insert(i);
        r.push_back(fazer(v, QStringLiteral("dia-%1").arg(alvo.year()), k == 1 ? QStringLiteral("Nesta época, há um ano") : QStringLiteral("Nesta época, em %1").arg(alvo.year())));
        const bool exato = std::any_of(v.begin(), v.end(), [&](int i) { return QDateTime::fromMSecsSinceEpoch(foto(i).data).date() == alvo; });
        if (exato) r.back().quando = QStringLiteral("Neste dia, em %1").arg(alvo.year());
        if (r.size() >= 4) break;
    }
    // álbuns com pelo menos três fotos
    for (const Album &a : m_albuns) {
        std::vector<int> v = ids(QStringLiteral("album:") + a.nome, {});
        if (v.size() < 3) continue;
        if (std::any_of(r.begin(), r.end(), [&](const Memoria &m) { return m.titulo == a.nome; })) continue;
        for (int i : v) usadas.insert(i);
        r.push_back(fazer(v, QStringLiteral("album-") + a.nome, QStringLiteral("Do álbum"), a.nome));
    }
    // passeios: fotos seguidas, sem parar mais de um dia e meio
    std::vector<Memoria> passeios;
    for (size_t i = 0; i < todas.size();) {
        size_t j = i + 1;
        while (j < todas.size() && foto(todas[j - 1]).data - foto(todas[j]).data < 36LL * 3600000) ++j;
        std::vector<int> v(todas.begin() + i, todas.begin() + j);
        i = j;
        if (v.size() < 4 || std::count_if(v.begin(), v.end(), [&](int x) { return usadas.contains(x); }) * 2 > int(v.size())) continue;
        const QDate d = QDateTime::fromMSecsSinceEpoch(foto(v.front()).data).date();
        passeios.push_back(fazer(v, QStringLiteral("passeio-") + d.toString(QStringLiteral("yyyyMMdd")), QStringLiteral("Lembrança")));
    }
    // os maiores primeiro, e a cada dia começa por outro (a mesma lista o dia todo)
    std::stable_sort(passeios.begin(), passeios.end(), [](const Memoria &a, const Memoria &b) { return a.ids.size() > b.ids.size(); });
    if (passeios.size() > 24) passeios.resize(24);
    if (passeios.size() > 4) std::rotate(passeios.begin(), passeios.begin() + hoje.toJulianDay() % passeios.size(), passeios.end());
    const std::vector<int> fav = ids(QStringLiteral("favoritas"), {});
    if (fav.size() >= 4) r.push_back(fazer(fav, QStringLiteral("favoritas"), QStringLiteral("Marcadas com coração"), QStringLiteral("Suas favoritas")));
    for (Memoria &m : passeios) r.push_back(std::move(m));
    return r;
}

QVariantList Biblioteca::lembrancas() const
{
    QVariantList r;
    for (const Memoria &m : memorias()) {
        QVariantList g;
        for (int i : m.capa) g << enderecoGrande(foto(i));
        r << QVariantMap{{QStringLiteral("chave"), m.chave}, {QStringLiteral("titulo"), m.titulo}, {QStringLiteral("sub"), m.sub}, {QStringLiteral("quando"), m.quando}, {QStringLiteral("n"), int(m.ids.size())},
                         {QStringLiteral("capa"), m.capa.empty() ? QString() : enderecoGrande(foto(m.capa.front()))}, {QStringLiteral("capas"), g}};
    }
    return r;
}

QVariantMap Biblioteca::lembranca(const QString &chave) const
{
    for (const Memoria &m : memorias()) if (m.chave == chave) {
        // para assistir: até 40 fotos espalhadas pela lembrança, da mais antiga para a mais nova
        QVariantList g;
        const int t = int(m.ids.size()), n = qMin(40, t);
        for (int k = 0; k < n; ++k) { const Foto &f = foto(m.ids[t - 1 - size_t(k) * t / n]); if (!f.video) g << enderecoGrande(f); }
        return {{QStringLiteral("chave"), m.chave}, {QStringLiteral("titulo"), m.titulo}, {QStringLiteral("sub"), m.sub}, {QStringLiteral("quando"), m.quando}, {QStringLiteral("fotos"), g}};
    }
    return {};
}

// o widget Lembranças da área de trabalho mostra estas (uma por dia); o nome do arquivo leva a chave e o título
void Biblioteca::exportarLembrancas() const
{
    const QString p = pastaDados() + QStringLiteral("/lembrancas");
    QDir().mkpath(p);
    QStringList ficam;
    int n = 0;
    for (const Memoria &m : memorias()) {
        if (m.capa.empty() || ++n > 12) break;
        const Foto &f = foto(m.capa.front());
        QString t = m.titulo;
        t.replace(QLatin1Char('/'), QLatin1Char('-'));
        const QString nome = QStringLiteral("%1~%2~%3.jpg").arg(n, 2, 10, QLatin1Char('0')).arg(QString::fromLatin1(QUrl::toPercentEncoding(m.chave)), t.left(60));
        ficam << nome;
        const QFileInfo ja(p + QLatin1Char('/') + nome);
        if (ja.exists() && ja.lastModified().toMSecsSinceEpoch() > f.mtime) continue;
        const QImage i = f.video ? miniatura(f.caminho, f.mtime, true) : lerImagem(f.caminho, QSize(900, 900));
        if (!i.isNull()) i.convertToFormat(QImage::Format_RGB32).save(ja.absoluteFilePath(), "JPG", 86);
    }
    for (const QString &a : QDir(p).entryList(QDir::Files)) if (!ficam.contains(a)) QFile::remove(p + QLatin1Char('/') + a);
}

// as miniaturas guardadas não passam de 300 MB: saem as que não são vistas há mais tempo
void Biblioteca::limparMiniaturas()
{
    if (m_limpou) return;
    m_limpou = true;
    auto parar = m_parar;
    m_fila.start([parar, p = pastaCache() + QStringLiteral("/mini")] {
        auto l = QDir(p).entryInfoList(QDir::Files, QDir::NoSort);
        qint64 total = 0;
        for (const QFileInfo &f : std::as_const(l)) total += f.size();
        if (total < 300LL * 1000 * 1000) return;
        std::vector<std::pair<qint64, int>> o;
        for (int i = 0; i < l.size(); ++i) o.push_back({qMax(l[i].lastRead(), l[i].lastModified()).toSecsSinceEpoch(), i});
        std::sort(o.begin(), o.end());
        for (const auto &x : o) { if (*parar || total < 220LL * 1000 * 1000) break; total -= l[x.second].size(); QFile::remove(l[x.second].absoluteFilePath()); }
    });
}

// ── repetidas ──────────────────────────────────────────────────────────────

void Biblioteca::procurarRepetidas()
{
    if (m_procurando >= 0) return;
    m_procurando = 0;
    Q_EMIT repetidasMudou();
    struct Item { int id; QString c; qint64 mtime; bool video; };
    auto falta = std::make_shared<std::vector<Item>>();
    for (int i : ids(QStringLiteral("biblioteca"), {})) if (!foto(i).temHash) falta->push_back({i, foto(i).caminho, foto(i).mtime, foto(i).video});
    auto parar = m_parar;
    m_fila.start([this, falta, parar] {
        struct Feita { int id; quint64 h; quint32 tom; };
        std::vector<Feita> r;
        QElapsedTimer t; t.start();
        for (size_t k = 0; k < falta->size() && !*parar; ++k) {
            const Item &x = (*falta)[k];
            const QImage m = miniatura(x.c, x.mtime, x.video);
            r.push_back({x.id, impressao(m), tomDaFoto(m)});
            if (t.elapsed() > 250) { t.restart(); const int p = int(k * 100 / falta->size()); QMetaObject::invokeMethod(this, [this, p] { m_procurando = p; Q_EMIT repetidasMudou(); }, Qt::QueuedConnection); }
        }
        QMetaObject::invokeMethod(this, [this, r] {
            for (const auto &x : r) { m_fotos[x.id].dhash = x.h; m_fotos[x.id].tom = x.tom; m_fotos[x.id].temHash = true; }
            if (!r.empty()) { m_indiceMudou = true; m_gravar.start(); }
            // iguais: mesma "impressão" (até 2 pontos de 64 diferentes) e mesmo formato; vídeo só se tiver a mesma duração
            const std::vector<int> v = ids(QStringLiteral("biblioteca"), {});
            QList<QList<int>> grupos;
            QSet<int> foi;
            // quatro pedaços de 16 bits: com até 2 pontos diferentes, algum pedaço é igual
            std::array<QMultiHash<quint16, int>, 4> cestos;
            for (int i : v) { const Foto &f = foto(i); if (f.temHash && f.dhash) for (int p = 0; p < 4; ++p) cestos[p].insert(quint16(f.dhash >> (16 * p)), i); }
            for (int i : v) {
                const Foto &f = foto(i);
                if (!f.temHash || !f.dhash || foi.contains(i)) continue;
                QList<int> g{i};
                for (int p = 0; p < 4; ++p)
                    for (auto it = cestos[p].constFind(quint16(f.dhash >> (16 * p))); it != cestos[p].cend() && it.key() == quint16(f.dhash >> (16 * p)); ++it) {
                        const int j = it.value();
                        if (j == i || foi.contains(j) || g.contains(j)) continue;
                        const Foto &o = foto(j);
                        if (o.video != f.video || qPopulationCount(o.dhash ^ f.dhash) > 2 || std::abs(o.proporcao() / f.proporcao() - 1) > .015) continue;
                        bool mesmoTom = true;
                        for (int s = 0; s < 32; s += 8) mesmoTom &= std::abs(int(o.tom >> s & 255) - int(f.tom >> s & 255)) <= 7;
                        if (!mesmoTom) continue;
                        if (f.video && std::abs(o.duracao - f.duracao) > 700) continue;
                        g << j;
                    }
                if (g.size() < 2) continue;
                for (int j : std::as_const(g)) foi.insert(j);
                // a melhor primeiro: mais pontos, depois a favorita, depois o arquivo maior, depois a mais antiga
                std::sort(g.begin(), g.end(), [this](int a, int b) {
                    const Foto &x = foto(a), &y = foto(b);
                    const qint64 px = qint64(x.w) * x.h, py = qint64(y.w) * y.h;
                    if (px != py) return px > py;
                    if (favorita(a) != favorita(b)) return favorita(a);
                    if (x.tamanho != y.tamanho) return x.tamanho > y.tamanho;
                    return x.data != y.data ? x.data < y.data : x.caminho.size() < y.caminho.size();
                });
                grupos << g;
            }
            m_grupos = grupos;
            m_repetidas.clear();
            for (const auto &g : std::as_const(grupos)) {
                QVariantList l; qint64 sobra = 0;
                for (int k = 0; k < g.size(); ++k) {
                    const Foto &f = foto(g[k]);
                    if (k) sobra += f.tamanho;
                    l << QVariantMap{{QStringLiteral("id"), g[k]}, {QStringLiteral("mini"), enderecoMini(f)}, {QStringLiteral("nome"), f.caminho.section(QLatin1Char('/'), -1)}, {QStringLiteral("proporcao"), f.proporcao()},
                                     {QStringLiteral("sub"), QStringLiteral("%1 × %2, %3").arg(f.w).arg(f.h).arg(tamanhoTexto(f.tamanho))}, {QStringLiteral("pasta"), f.caminho.section(QLatin1Char('/'), -2, -2)}};
                }
                m_repetidas << QVariantMap{{QStringLiteral("fotos"), l}, {QStringLiteral("sobra"), sobra}, {QStringLiteral("sobraTexto"), tamanhoTexto(sobra)}};
            }
            m_procurando = -1;
            Q_EMIT repetidasMudou();
        }, Qt::QueuedConnection);
    });
}

void Biblioteca::ficarComAMelhor(int grupo)
{
    QList<int> fora;
    for (int g = 0; g < m_grupos.size(); ++g) {
        if (grupo >= 0 && g != grupo) continue;
        QList<int> l = m_grupos[g];
        l.removeIf([this](int i) { return !foto(i).viva || (foto(i).marcas & Foto::Apagada); });     // alguma pode ter saído nesse meio tempo
        if (l.size() < 2) continue;
        bool fav = false;
        for (int k = 1; k < l.size(); ++k) {
            // a que fica herda o lugar das outras: favorita e álbuns
            const QString sai = foto(l[k]).caminho;
            fav |= favorita(l[k]);
            for (Album &a : m_albuns) if (a.fotos.contains(sai) && !a.fotos.contains(foto(l[0]).caminho)) { a.fotos << foto(l[0]).caminho; a.tamanhos.insert(foto(l[0]).caminho, foto(l[0]).tamanho); }
            fora << l[k];
        }
        if (fav) m_favoritas.insert(foto(l[0]).caminho, foto(l[0]).tamanho);
    }
    guardarDados();
    apagar(fora);
    if (grupo < 0) { m_grupos.clear(); m_repetidas.clear(); } else { m_grupos.removeAt(grupo); m_repetidas.removeAt(grupo); }
    Q_EMIT repetidasMudou();
}

// ── arquivo aberto de fora ─────────────────────────────────────────────────

int Biblioteca::abrirArquivo(const QString &caminho)
{
    const QFileInfo alvo(caminho);
    if (!alvo.exists()) return -1;
    m_pastaAberta.clear();
    auto l = QDir(alvo.absolutePath()).entryInfoList(QDir::Files, QDir::Name | QDir::IgnoreCase | QDir::LocaleAware);
    if (std::none_of(l.cbegin(), l.cend(), [&](const QFileInfo &f) { return f.absoluteFilePath() == alvo.absoluteFilePath(); })) l << alvo;
    int achou = -1;
    for (const QFileInfo &fi : std::as_const(l)) {
        const QString c = fi.absoluteFilePath();
        const bool este = c == alvo.absoluteFilePath();
        if (!este && !ehFoto(c)) continue;
        int i = idDe(c);
        if (i < 0) {
            // só o que está sendo aberto é lido agora; os vizinhos, quando chegar a vez deles
            Foto f;
            if (este) f = lerFoto(fi);
            else { f.caminho = c; f.tamanho = fi.size(); f.mtime = fi.lastModified().toMSecsSinceEpoch(); f.data = dataDoNome(fi.fileName()); if (!f.data) f.data = f.mtime; f.video = ehVideo(c); }
            f.marcas |= Foto::Avulsa;
            i = por(f);
            m_fotos[i].marcas |= Foto::Avulsa;
        }
        if (este) achou = i;
        m_pastaAberta.push_back(i);
    }
    return achou;
}
