#include "ajustes.h"
#include "janela.h"

#include <KConfigGroup>
#include <KDesktopFile>
#include <KSharedConfig>
#include <KUser>

#include <QDateTime>
#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusReply>
#include <QDBusVariant>
#include <QDBusPendingCallWatcher>
#include <QDBusObjectPath>
#include <QCoreApplication>
#include <QDir>
#include <QDirIterator>
#include <QFile>
#include <QFileInfo>
#include <QImage>
#include <QGuiApplication>
#include <QImageReader>
#include <QScreen>
#include <QJsonArray>
#include <QPointer>
#include <QTimer>
#include <QJsonDocument>
#include <QLibrary>
#include <functional>
#include <QJsonObject>
#include <QPainter>
#include <QPainterPath>
#include <QProcess>
#include <QRegularExpression>
#include <QStandardPaths>
#include <QtMath>
#include <algorithm>
#include <memory>
#include <cmath>
#include <QDebug>
#include <tuple>

namespace
{
const QColor AZUL_DO_SISTEMA(52, 120, 246);   // o destaque das cores AthenaClaro/AthenaEscuro

// apps da doca, na ordem do desenho (os que não estiverem instalados ficam de fora)
const QStringList APPS_DA_DOCA = {
    QStringLiteral("athena-arquivos"), QStringLiteral("org.kde.falkon"), QStringLiteral("org.kde.elisa"),
    QStringLiteral("athena-fotos"), QStringLiteral("org.kde.haruna"), QStringLiteral("org.kde.merkuro.calendar"),
    QStringLiteral("org.kde.marknote"), QStringLiteral("org.kde.kcalc"), QStringLiteral("org.kde.konsole"),
    QStringLiteral("org.kde.discover"), QStringLiteral("org.kde.plasma-systemmonitor"), QStringLiteral("athena-configuracoes")};

KSharedConfig::Ptr athenarc() { return KSharedConfig::openConfig(QStringLiteral("athenarc")); }
KSharedConfig::Ptr kwinrc() { return KSharedConfig::openConfig(QStringLiteral("kwinrc")); }

QString pastaLocalApps() { return QStandardPaths::writableLocation(QStandardPaths::ApplicationsLocation); }

// o .desktop do sistema (fora da pasta da pessoa)
QString desktopDoSistema(const QString &app)
{
    const auto todos = QStandardPaths::locateAll(QStandardPaths::ApplicationsLocation, app + QStringLiteral(".desktop"));
    for (const QString &c : todos)
        if (!c.startsWith(pastaLocalApps())) return c;
    return {};
}

QString nomeDoPapel(const QString &pasta)
{
    QFile f(pasta + QStringLiteral("/metadata.json"));
    if (f.open(QIODevice::ReadOnly)) {
        const auto o = QJsonDocument::fromJson(f.readAll()).object().value(QStringLiteral("KPlugin")).toObject();
        const QString n = o.value(QStringLiteral("Name[pt_BR]")).toString(o.value(QStringLiteral("Name")).toString());
        if (!n.isEmpty()) return n;
    }
    return QFileInfo(pasta).fileName();
}

// papel animado: pacote de papel de parede com contents/videos/*.mp4 (tocado pelo plugin org.athena.vivo)
bool papelAnimado(const QString &pasta)
{
    return !QDir(pasta + QStringLiteral("/contents/videos")).entryList({QStringLiteral("*.mp4"), QStringLiteral("*.webm"), QStringLiteral("*.mkv")}, QDir::Files).isEmpty();
}

static KSharedConfig::Ptr bloqueiorc()
{
    static KSharedConfig::Ptr c = KSharedConfig::openConfig(QStringLiteral("athena-bloqueiorc"));
    return c;
}

// imagem de um pacote de papel de parede no tamanho da tela: a menor que cobre a tela (os nomes são "LxA.ext");
// assim um papel 8K não é aberto inteiro (130 MB) quando a tela é 1080p — o pacote já traz a versão reduzida
static QString imagemParaTela(const QString &pastaImagens)
{
    const QScreen *tela = QGuiApplication::primaryScreen();
    const QSize alvo = tela ? (QSizeF(tela->size()) * tela->devicePixelRatio()).toSize() : QSize(1920, 1080);
    QString melhor, maior; qint64 melhorArea = 0, maiorArea = 0;
    const auto lista = QDir(pastaImagens).entryInfoList({QStringLiteral("*.jpg"), QStringLiteral("*.jpeg"), QStringLiteral("*.png"), QStringLiteral("*.webp")}, QDir::Files);
    for (const QFileInfo &f : lista) {
        QSize t;
        const QStringList wh = f.completeBaseName().split(QLatin1Char('x'));
        if (wh.size() == 2) t = QSize(wh[0].toInt(), wh[1].toInt());
        if (t.isEmpty()) t = QImageReader(f.absoluteFilePath()).size();
        const qint64 area = qint64(t.width()) * t.height();
        if (area > maiorArea) { maiorArea = area; maior = f.absoluteFilePath(); }
        if (t.width() >= alvo.width() && t.height() >= alvo.height() && (melhor.isEmpty() || area < melhorArea)) { melhorArea = area; melhor = f.absoluteFilePath(); }
    }
    return melhor.isEmpty() ? maior : melhor;
}

QString miniaturaDoPapel(const QString &pasta)
{
    for (const char *n : {"contents/screenshot.jpg", "contents/screenshot.png"})
        if (QFile::exists(pasta + QLatin1Char('/') + QLatin1String(n))) return pasta + QLatin1Char('/') + QLatin1String(n);
    QDirIterator it(pasta + QStringLiteral("/contents/images"), {QStringLiteral("*.jpg"), QStringLiteral("*.png"), QStringLiteral("*.jpeg"), QStringLiteral("*.webp")}, QDir::Files);
    return it.hasNext() ? it.next() : QString();
}

// forma dos ícones (superelipse, a mesma do desenho dos ícones da Athena)
QPainterPath superelipse(const QRectF &r)
{
    QPainterPath p;
    const qreal n = 5.0, cx = r.center().x(), cy = r.center().y(), a = r.width() / 2, b = r.height() / 2;
    for (int i = 0; i <= 360; ++i) {
        const qreal t = qDegreesToRadians(qreal(i));
        const qreal c = qCos(t), s = qSin(t);
        const QPointF q(cx + a * (c < 0 ? -1 : 1) * qPow(qAbs(c), 2 / n), cy + b * (s < 0 ? -1 : 1) * qPow(qAbs(s), 2 / n));
        i ? p.lineTo(q) : p.moveTo(q);
    }
    p.closeSubpath();
    return p;
}
}

Ajustes::Ajustes(QObject *pai) : QObject(pai)
{
    lerTema();
    lerPapeis();
    m_globais = KConfigWatcher::create(KSharedConfig::openConfig(QStringLiteral("kdeglobals")));
    connect(m_globais.data(), &KConfigWatcher::configChanged, this, [this] { lerTema(); });
    m_kwin = KConfigWatcher::create(kwinrc());
    connect(m_kwin.data(), &KConfigWatcher::configChanged, this, &Ajustes::kwinMudou);
    m_vivo = KConfigWatcher::create(bloqueiorc());
    connect(m_vivo.data(), &KConfigWatcher::configChanged, this, [this](const KConfigGroup &g) { if (g.name() == QLatin1String("Vivo")) Q_EMIT vivoMudou(); });
    m_athena = KConfigWatcher::create(athenarc());
    connect(m_athena.data(), &KConfigWatcher::configChanged, this, [this] { Q_EMIT temaMudou(); Q_EMIT docaMudou(); });
}

void Ajustes::rodar(const QString &programa, const QStringList &args, std::function<void(int, const QByteArray &)> fim)
{
    auto *p = new QProcess(this);
    p->setProcessChannelMode(QProcess::MergedChannels);
    connect(p, &QProcess::finished, this, [p, fim](int codigo) {
        const QByteArray saida = p->readAll();
        if (fim) fim(codigo, saida);
        p->deleteLater();
    });
    connect(p, &QProcess::errorOccurred, this, [p, programa](QProcess::ProcessError e) {
        if (e == QProcess::FailedToStart) { qWarning() << "athena-configuracoes: não abriu" << programa; p->deleteLater(); }
    });
    p->start(programa, args);
}

// ───────────────────────── Aparência

void Ajustes::lerTema()
{
    KSharedConfig::openConfig(QStringLiteral("kdeglobals"))->reparseConfiguration();
    athenarc()->reparseConfiguration();
    const KConfigGroup g = KSharedConfig::openConfig(QStringLiteral("kdeglobals"))->group(QStringLiteral("General"));
    m_escuro = g.readEntry("ColorScheme", QString()).contains(QLatin1String("Escuro"));
    // a escolha da pessoa fica no athenarc (fonte certa); sem ela, a do sistema
    const QString propria = athenarc()->group(QStringLiteral("Aparencia")).readEntry("Destaque", QString());
    const QString a = propria.isEmpty() ? g.readEntry("AccentColor", QString()) : propria;
    QColor c;
    if (a.contains(QLatin1Char(','))) {
        const auto p = a.split(QLatin1Char(','));
        if (p.size() >= 3) c = QColor(p[0].toInt(), p[1].toInt(), p[2].toInt());
    } else if (!a.isEmpty()) c = QColor(a);
    m_destaque = c.isValid() ? c : AZUL_DO_SISTEMA;
    Q_EMIT temaMudou();
}

QString Ajustes::modo() const
{
    return athenarc()->group(QStringLiteral("Aparencia")).readEntry("Modo", m_escuro ? QStringLiteral("escuro") : QStringLiteral("claro"));
}

QString Ajustes::estiloIcones() const
{
    const QString tema = KSharedConfig::openConfig(QStringLiteral("kdeglobals"))->group(QStringLiteral("Icons")).readEntry("Theme", QString());
    return athenarc()->group(QStringLiteral("Aparencia")).readEntry("Icones", tema.contains(QLatin1String("Plano")) ? QStringLiteral("plano") : QStringLiteral("vidro"));
}

// um só caminho aplica o tema (o mesmo que o relógio do modo automático usa): athena-tema-auto lê o athenarc
void Ajustes::aplicarTema()
{
    athenarc()->sync();
    rodar(QStringLiteral("athena-tema-auto"), {}, [this](int, const QByteArray &) { lerTema(); });
}

void Ajustes::definirModo(const QString &m)
{
    athenarc()->group(QStringLiteral("Aparencia")).writeEntry("Modo", m);
    // o automático troca às 7h e às 18h por um temporizador do systemd (dorme o resto do tempo)
    rodar(QStringLiteral("systemctl"), {QStringLiteral("--user"), m == QLatin1String("auto") ? QStringLiteral("enable") : QStringLiteral("disable"),
                                        QStringLiteral("--now"), QStringLiteral("athena-tema-auto.timer")});
    aplicarTema();
    Q_EMIT temaMudou();
}

void Ajustes::definirDestaque(const QColor &cor)
{
    athenarc()->group(QStringLiteral("Aparencia")).writeEntry("Destaque", cor.name());
    m_destaque = cor;
    aplicarTema();
    Q_EMIT temaMudou();
}

bool Ajustes::iconesGrafite() const
{
    return athenarc()->group(QStringLiteral("Aparencia")).readEntry("IconesGrafite", false);
}

void Ajustes::definirIconesGrafite(bool sim)
{
    athenarc()->group(QStringLiteral("Aparencia")).writeEntry("IconesGrafite", sim);
    aplicarTema();
    Q_EMIT temaMudou();
}

void Ajustes::definirEstiloIcones(const QString &estilo)
{
    athenarc()->group(QStringLiteral("Aparencia")).writeEntry("Icones", estilo, KConfig::Persistent | KConfig::Notify);
    aplicarTema();
    Q_EMIT temaMudou();
}

void Ajustes::lerPapeis()
{
    // papel atual: o da área de trabalho (primeira área com papel de imagem)
    auto cfg = KSharedConfig::openConfig(QStringLiteral("plasma-org.kde.plasma.desktop-appletsrc"));
    cfg->reparseConfiguration();
    const KConfigGroup conts = cfg->group(QStringLiteral("Containments"));
    m_papel.clear();
    for (const QString &id : conts.groupList()) {
        const KConfigGroup g = conts.group(id);
        // a área de trabalho é a "folder" ou a "desktopcontainment" (painéis também têm papel, mas não contam)
        const QString tipo = g.readEntry("plugin", QString());
        if (tipo != QLatin1String("org.kde.plasma.folder") && tipo != QLatin1String("org.kde.desktopcontainment")) continue;
        const QString plugin = g.readEntry("wallpaperplugin", QStringLiteral("org.kde.image"));
        m_cadaHora = plugin == QLatin1String("org.kde.slideshow");
        const int fill = g.group(QStringLiteral("Wallpaper")).group(plugin).group(QStringLiteral("General")).readEntry("FillMode", 2);
        m_ajuste = qMax(0, QList<int>{2, 1, 0, 6, 3}.indexOf(fill));
        QString img = g.group(QStringLiteral("Wallpaper")).group(QStringLiteral("org.kde.image")).group(QStringLiteral("General")).readEntry("Image", QString());
        if (plugin == QLatin1String("org.athena.vivo"))
            img = g.group(QStringLiteral("Wallpaper")).group(plugin).group(QStringLiteral("General")).readEntry("Pacote", QStringLiteral("/usr/share/wallpapers/AthenaHorizonte"));
        if (img.startsWith(QLatin1String("file://"))) img = QUrl(img).toLocalFile();
        while (img.endsWith(QLatin1Char('/'))) img.chop(1);
        // a imagem dentro de um pacote de papel de parede vale pelo pacote (é assim que a lista guarda)
        if (img.contains(QLatin1String("/contents/images"))) img = img.left(img.indexOf(QLatin1String("/contents/")));
        if (!img.isEmpty()) { m_papel = img; break; }
    }

    m_papeis.clear();
    QStringList vistos;
    const auto pastas = QStandardPaths::locateAll(QStandardPaths::GenericDataLocation, QStringLiteral("wallpapers"), QStandardPaths::LocateDirectory);
    QVariantList athena, outros;
    for (const QString &base : pastas) {
        const QDir d(base);
        for (const QFileInfo &fi : d.entryInfoList(QDir::Dirs | QDir::Files | QDir::NoDotAndDotDot, QDir::Name)) {
            const QString nome = fi.fileName();
            if (vistos.contains(nome)) continue;
            QVariantMap p;
            if (fi.isDir()) {
                const QString mini = miniaturaDoPapel(fi.absoluteFilePath());
                if (mini.isEmpty()) continue;
                p[QStringLiteral("nome")] = nomeDoPapel(fi.absoluteFilePath());
                p[QStringLiteral("miniatura")] = QUrl::fromLocalFile(mini);
                // imagem grande (clara e escura) para a prévia da página Papel de parede
                // (no tamanho da tela: um papel 8K não é aberto inteiro só para a prévia)
                QString clara = imagemParaTela(fi.absoluteFilePath() + QStringLiteral("/contents/images"));
                if (clara.isEmpty()) clara = mini;
                const QString escura = imagemParaTela(fi.absoluteFilePath() + QStringLiteral("/contents/images_dark"));
                p[QStringLiteral("grande")] = QUrl::fromLocalFile(clara);
                p[QStringLiteral("grandeEscura")] = QUrl::fromLocalFile(escura.isEmpty() ? clara : escura);
                p[QStringLiteral("animado")] = papelAnimado(fi.absoluteFilePath());
                if (p[QStringLiteral("animado")].toBool()) {
                    QDirIterator iv(fi.absoluteFilePath() + QStringLiteral("/contents/videos"), {QStringLiteral("*.mp4"), QStringLiteral("*.webm"), QStringLiteral("*.mkv"), QStringLiteral("*.mov")}, QDir::Files);
                    if (iv.hasNext()) p[QStringLiteral("video")] = QUrl::fromLocalFile(iv.next());
                }
            } else {
                if (!QStringList{QStringLiteral("jpg"), QStringLiteral("jpeg"), QStringLiteral("png"), QStringLiteral("webp")}.contains(fi.suffix().toLower())) continue;
                p[QStringLiteral("nome")] = fi.completeBaseName();
                p[QStringLiteral("miniatura")] = QUrl::fromLocalFile(fi.absoluteFilePath());
                p[QStringLiteral("grande")] = p[QStringLiteral("miniatura")];
                p[QStringLiteral("grandeEscura")] = p[QStringLiteral("miniatura")];
            }
            vistos << nome;
            p[QStringLiteral("caminho")] = fi.absoluteFilePath();
            p[QStringLiteral("daAthena")] = nome.startsWith(QLatin1String("Athena"));
            (nome.startsWith(QLatin1String("Athena")) ? athena : outros) << p;
        }
    }
    // ordem do desenho; da Athena primeiro, depois as fotos que a pessoa adicionou (papéis de outros pacotes ficam fora)
    static const QStringList ordem = {QStringLiteral("AthenaFloresta"), QStringLiteral("AthenaArco"), QStringLiteral("AthenaPraia"), QStringLiteral("AthenaAurora"), QStringLiteral("AthenaEstrelas"),
                                      QStringLiteral("AthenaPassaros"), QStringLiteral("AthenaPoste"), QStringLiteral("AthenaMontanhas"), QStringLiteral("AthenaLamina"),
                                      QStringLiteral("AthenaHorizonte"), QStringLiteral("AthenaOrbita")};
    std::stable_sort(athena.begin(), athena.end(), [](const QVariant &a, const QVariant &b) {
        auto pos = [](const QVariant &v) { const int i = ordem.indexOf(QFileInfo(v.toMap().value(QStringLiteral("caminho")).toString()).fileName()); return i < 0 ? 999 : i; };
        return pos(a) < pos(b);
    });
    const QString daPessoa = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + QStringLiteral("/wallpapers");
    QVariantList proprios;
    for (const QVariant &v : outros)
        if (v.toMap().value(QStringLiteral("caminho")).toString().startsWith(daPessoa)) proprios << v;
    m_papeis = athena + proprios;
    qInfo().noquote() << "athena-configuracoes: papel atual" << m_papel;
    Q_EMIT papelMudou();
}

void Ajustes::definirPapel(const QString &caminho)
{
    m_papel = caminho;
    m_cadaHora = false;
    Q_EMIT papelMudou();
    if (papelAnimado(caminho)) {
        // papel animado: o plugin da Athena na área de trabalho (parado) e na tela de bloqueio (andando)
        QString js = QStringLiteral("var ds = desktops(); for (var i = 0; i < ds.length; ++i) { var d = ds[i]; d.wallpaperPlugin = 'org.athena.vivo'; "
                                    "d.currentConfigGroup = ['Wallpaper', 'org.athena.vivo', 'General']; d.writeConfig('Pacote', %1); }");
        scriptPlasma(js.arg(QString::fromUtf8(QJsonDocument(QJsonArray{caminho}).toJson(QJsonDocument::Compact)).mid(1).chopped(1)));
        if (papelBloqueio()) papelNoBloqueio();
        return;
    }
    rodar(QStringLiteral("plasma-apply-wallpaperimage"), {caminho}, [this, caminho](int, const QByteArray &) {
        // a barra ajusta a cor do texto ao papel novo na hora
        auto b = QDBusMessage::createMethodCall(QStringLiteral("org.athena.Barra"), QStringLiteral("/org/athena/Barra"), QStringLiteral("org.athena.Barra"), QStringLiteral("PapelMudou"));
        b << caminho;
        QDBusConnection::sessionBus().call(b, QDBus::NoBlock);
        if (papelBloqueio()) papelNoBloqueio();
        if (m_ajuste != 0) definirAjustePapel(m_ajuste);      // o aplicador volta para "preencher"
        else lerPapeis();
    });
}

// roda um script do próprio Plasma (a mesma API de scripts da área de trabalho)
void Ajustes::scriptPlasma(const QString &js)
{
    auto m = QDBusMessage::createMethodCall(QStringLiteral("org.kde.plasmashell"), QStringLiteral("/PlasmaShell"), QStringLiteral("org.kde.PlasmaShell"), QStringLiteral("evaluateScript"));
    m << js;
    auto *w = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(m), this);
    connect(w, &QDBusPendingCallWatcher::finished, this, [this, w] { w->deleteLater(); lerPapeis(); });
}

void Ajustes::definirAjustePapel(int indice)
{
    static const QList<int> modos{2, 1, 0, 6, 3};
    m_ajuste = qBound(0, indice, int(modos.size()) - 1);
    Q_EMIT papelMudou();
    scriptPlasma(QStringLiteral("var ds = desktops(); for (var i = 0; i < ds.length; ++i) { var d = ds[i]; "
                                "d.currentConfigGroup = ['Wallpaper', d.wallpaperPlugin, 'General']; d.writeConfig('FillMode', %1); }")
                     .arg(modos[m_ajuste]));
}

bool Ajustes::papelBloqueio() const
{
    return athenarc()->group(QStringLiteral("Papel")).readEntry("Bloqueio", true);
}

void Ajustes::papelNoBloqueio()
{
    if (m_papel.isEmpty()) return;
    auto cfg = KSharedConfig::openConfig(QStringLiteral("kscreenlockerrc"));
    KConfigGroup g = cfg->group(QStringLiteral("Greeter"));
    if (papelAnimado(m_papel)) {
        g.writeEntry("WallpaperPlugin", QStringLiteral("org.athena.vivo"));
        g.group(QStringLiteral("Wallpaper")).group(QStringLiteral("org.athena.vivo")).group(QStringLiteral("General")).writeEntry("Pacote", m_papel);
        cfg->sync();
        return;
    }
    g.writeEntry("WallpaperPlugin", QStringLiteral("org.kde.image"));
    KConfigGroup gi = g.group(QStringLiteral("Wallpaper")).group(QStringLiteral("org.kde.image")).group(QStringLiteral("General"));
    const QString url = QUrl::fromLocalFile(m_papel).toString() + (QFileInfo(m_papel).isDir() ? QStringLiteral("/") : QString());
    gi.writeEntry("Image", url);
    gi.writeEntry("PreviewImage", url);
    cfg->sync();
}

void Ajustes::definirPapelBloqueio(bool sim)
{
    athenarc()->group(QStringLiteral("Papel")).writeEntry("Bloqueio", sim, KConfig::Persistent | KConfig::Notify);
    athenarc()->sync();
    if (sim) papelNoBloqueio();
    Q_EMIT papelMudou();
}

void Ajustes::definirPapelCadaHora(bool sim)
{
    m_cadaHora = sim;
    Q_EMIT papelMudou();
    static const QList<int> modos{2, 1, 0, 6, 3};
    if (sim) {
        // apresentação do próprio Plasma: os papéis da Athena, um por hora
        scriptPlasma(QStringLiteral("var ds = desktops(); for (var i = 0; i < ds.length; ++i) { var d = ds[i]; d.wallpaperPlugin = 'org.kde.slideshow'; "
                                    "d.currentConfigGroup = ['Wallpaper', 'org.kde.slideshow', 'General']; "
                                    "d.writeConfig('SlidePaths', '/usr/share/wallpapers/'); d.writeConfig('SlideInterval', 3600); "
                                    "d.writeConfig('SlideshowMode', 0); d.writeConfig('FillMode', %1); }").arg(modos[m_ajuste]));
    } else {
        definirPapel(m_papel);
    }
}

void Ajustes::adicionarPapel(const QUrl &arquivo)
{
    const QString origem = arquivo.toLocalFile();
    if (origem.isEmpty()) return;
    const QString pasta = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + QStringLiteral("/wallpapers");
    QDir().mkpath(pasta);
    QString destino = pasta + QLatin1Char('/') + QFileInfo(origem).fileName();
    if (QFileInfo(origem).absoluteFilePath() != QFileInfo(destino).absoluteFilePath()) {
        QFile::remove(destino);
        if (!QFile::copy(origem, destino)) { Q_EMIT aviso(QStringLiteral("Não deu para copiar a foto.")); return; }
    }
    definirPapel(destino);
}

// ───────────────────────── Papel animado (o plugin org.athena.vivo lê athena-bloqueiorc [Vivo])

QString Ajustes::vivoSaida() const
{
    const QString s = bloqueiorc()->group(QStringLiteral("Vivo")).readEntry("Saida", QStringLiteral("impulso"));
    return QStringList{QStringLiteral("suave"), QStringLiteral("impulso"), QStringLiteral("misto")}.contains(s) ? s : QStringLiteral("impulso");
}
bool Ajustes::vivoNaArea() const { return bloqueiorc()->group(QStringLiteral("Vivo")).readEntry("NaArea", false); }
bool Ajustes::vivoReduzir() const { return bloqueiorc()->group(QStringLiteral("Vivo")).readEntry("ReduzirMovimento", false); }

static void gravarVivo(const char *chave, const QVariant &valor)
{
    KConfigGroup g = bloqueiorc()->group(QStringLiteral("Vivo"));
    g.writeEntry(chave, valor, KConfig::Persistent | KConfig::Notify);
    bloqueiorc()->sync();
}
void Ajustes::definirVivoSaida(const QString &saida) { gravarVivo("Saida", saida); Q_EMIT vivoMudou(); }
void Ajustes::definirVivoNaArea(bool sim) { gravarVivo("NaArea", sim); Q_EMIT vivoMudou(); }
void Ajustes::definirVivoReduzir(bool sim) { gravarVivo("ReduzirMovimento", sim); Q_EMIT vivoMudou(); }

// vídeo da pessoa: vira um pacote de papel animado em ~/.local/share/wallpapers/<nome>, com o primeiro quadro
// como imagem parada e miniatura (tirado do próprio vídeo, sem programa de fora)
void Ajustes::adicionarVideo(const QUrl &arquivo)
{
    const QString origem = arquivo.toLocalFile();
    if (origem.isEmpty() || m_adicionandoVideo) return;
    const QFileInfo fo(origem);
    const QString base = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + QStringLiteral("/wallpapers/")
                         + fo.completeBaseName().replace(QRegularExpression(QStringLiteral("[^\\p{L}\\p{N} _.-]")), QStringLiteral("_"));
    QDir(base).removeRecursively();
    for (const char *sub : {"/contents/videos", "/contents/images", "/contents/images_dark"}) QDir().mkpath(base + QLatin1String(sub));
    const QString video = base + QStringLiteral("/contents/videos/") + fo.fileName();
    if (!QFile::copy(origem, video)) { Q_EMIT aviso(QStringLiteral("Não deu para copiar o vídeo.")); QDir(base).removeRecursively(); return; }
    QFile meta(base + QStringLiteral("/metadata.json"));
    if (meta.open(QIODevice::WriteOnly))
        meta.write(QJsonDocument(QJsonObject{{QStringLiteral("KPlugin"), QJsonObject{{QStringLiteral("Id"), QFileInfo(base).fileName()}, {QStringLiteral("Name"), fo.completeBaseName()}}},
                                             {QStringLiteral("X-Athena-Animado"), true}}).toJson());
    meta.close();

    m_adicionandoVideo = true;
    Q_EMIT vivoMudou();
    // o quadro do vídeo vem de uma biblioteca à parte (Qt Multimedia só agora, não ao abrir as Configurações)
    QLibrary lib(QStringLiteral(ATHENA_LIB) + QStringLiteral("/libathena-poster"));
    using Poster = void (*)(QObject *, const QString &, const std::function<void(const QImage &)> &);
    auto poster = reinterpret_cast<Poster>(lib.resolve("athena_poster_video"));
    auto terminar = [this, base](const QImage &img) {
        m_adicionandoVideo = false;
        if (img.isNull()) {
            QDir(base).removeRecursively();
            Q_EMIT aviso(QStringLiteral("Esse vídeo não abre. Tente um MP4, WebM ou MKV."));
            Q_EMIT vivoMudou();
            return;
        }
        const QImage rgb = img.convertToFormat(QImage::Format_RGB32);
        const QString nome = QStringLiteral("%1x%2.png").arg(rgb.width()).arg(rgb.height());
        rgb.save(base + QStringLiteral("/contents/images/") + nome);
        rgb.save(base + QStringLiteral("/contents/images_dark/") + nome);
        rgb.scaledToWidth(400, Qt::SmoothTransformation).save(base + QStringLiteral("/contents/screenshot.jpg"), "JPG", 90);
        Q_EMIT vivoMudou();
        definirPapel(base);
    };
    if (!poster) { qWarning() << "athena-configuracoes: sem a biblioteca do vídeo:" << lib.errorString(); terminar({}); return; }
    poster(this, video, terminar);
}

// ───────────────────────── Conta (foto da pessoa)
// A foto escolhida fica em ~/.face.icon (é a que o KDE mostra na tela de bloqueio) e também na conta do sistema
// (AccountsService), para a tela de login. Sem foto escolhida, a tela de bloqueio mostra a foto padrão anônima.

QString Ajustes::nomeConta() const
{
    const KUser eu;
    const QString n = eu.property(KUser::FullName).toString().section(QLatin1Char(','), 0, 0).trimmed();
    return n.isEmpty() ? eu.loginName() : n;
}

QUrl Ajustes::fotoConta() const
{
    const QString face = QDir::homePath() + QStringLiteral("/.face.icon");
    if (!QFileInfo(face).isFile() || QFileInfo(face).size() == 0) return {};
    QUrl u = QUrl::fromLocalFile(face);
    u.setQuery(QStringLiteral("v=%1").arg(m_fotoVersao ? m_fotoVersao : QFileInfo(face).lastModified().toMSecsSinceEpoch()));
    return u;
}

void Ajustes::iconeDaConta(const QString &arquivo)
{
    // AccountsService: /org/freedesktop/Accounts/User<uid> . SetIconFile (vazio = sem foto)
    const QString caminho = QStringLiteral("/org/freedesktop/Accounts/User%1").arg(KUserId::currentUserId().nativeId());
    auto m = QDBusMessage::createMethodCall(QStringLiteral("org.freedesktop.Accounts"), caminho,
                                            QStringLiteral("org.freedesktop.Accounts.User"), QStringLiteral("SetIconFile"));
    m << arquivo;
    auto *w = new QDBusPendingCallWatcher(QDBusConnection::systemBus().asyncCall(m), this);
    connect(w, &QDBusPendingCallWatcher::finished, this, [w] {
        if (w->isError()) qInfo().noquote() << "athena-configuracoes: foto na conta do sistema:" << w->error().message();
        w->deleteLater();
    });
}

void Ajustes::salvarFoto(const QUrl &arquivo, qreal cx, qreal cy, qreal lado)
{
    QImageReader leitor(arquivo.toLocalFile());
    leitor.setAutoTransform(true);
    const QImage img = leitor.read();
    if (img.isNull()) { Q_EMIT aviso(QStringLiteral("Essa imagem não abre.")); return; }
    const qreal l = qBound(qreal(1), lado * img.width(), qreal(qMin(img.width(), img.height())));
    QRectF r(cx * img.width() - l / 2, cy * img.height() - l / 2, l, l);
    r.moveLeft(qBound(qreal(0), r.left(), img.width() - l));
    r.moveTop(qBound(qreal(0), r.top(), img.height() - l));
    const QImage foto = img.copy(r.toAlignedRect()).scaled(512, 512, Qt::IgnoreAspectRatio, Qt::SmoothTransformation)
                            .convertToFormat(QImage::Format_RGB32);
    const QString face = QDir::homePath() + QStringLiteral("/.face.icon");
    QFile::remove(face);
    if (!foto.save(face, "PNG")) { Q_EMIT aviso(QStringLiteral("Não deu para guardar a foto.")); return; }
    m_fotoVersao = QDateTime::currentMSecsSinceEpoch();
    Q_EMIT fotoMudou();
    iconeDaConta(face);
}

void Ajustes::usarFotoPadrao()
{
    QFile::remove(QDir::homePath() + QStringLiteral("/.face.icon"));
    m_fotoVersao = QDateTime::currentMSecsSinceEpoch();
    Q_EMIT fotoMudou();
    iconeDaConta(QString());
}

// ───────────────────────── Doca e área de trabalho

bool Ajustes::iconesAnimados() const
{
    return athenarc()->group(QStringLiteral("Doca")).readEntry("IconesAnimados", true);
}

void Ajustes::definirIconesAnimados(bool sim)
{
    athenarc()->group(QStringLiteral("Doca")).writeEntry("IconesAnimados", sim, KConfig::Persistent | KConfig::Notify);
    athenarc()->sync();
    auto m = QDBusMessage::createMethodCall(QStringLiteral("org.athena.Doca"), QStringLiteral("/org/athena/Doca"), QStringLiteral("org.athena.Doca"), QStringLiteral("DefinirIconesAnimados"));
    m << sim;
    QDBusConnection::sessionBus().asyncCall(m);
    Q_EMIT docaMudou();
}

QVariantList Ajustes::appsDaDoca() const
{
    QVariantList r;
    const QString alternativos = QStringLiteral("/usr/share/athena/icones-alternativos/");
    for (const QString &app : APPS_DA_DOCA) {
        const QString sistema = desktopDoSistema(app);
        if (sistema.isEmpty()) continue;
        const KDesktopFile d(sistema);
        QVariantMap m;
        m[QStringLiteral("id")] = app;
        m[QStringLiteral("nome")] = d.readName();
        m[QStringLiteral("iconeTema")] = d.readIcon();
        // o escolhido (cópia do .desktop na pasta da pessoa, marcada como nossa)
        QString escolhido;
        const QString local = pastaLocalApps() + QLatin1Char('/') + app + QStringLiteral(".desktop");
        if (QFile::exists(local)) {
            const KDesktopFile l(local);
            if (l.desktopGroup().readEntry("X-Athena-Icone", false)) escolhido = l.readIcon();
        }
        m[QStringLiteral("escolhido")] = escolhido;
        QVariantList vars;
        const QDir dv(alternativos + app);
        for (const QFileInfo &fi : dv.entryInfoList({QStringLiteral("*.png"), QStringLiteral("*.svg")}, QDir::Files, QDir::Name)) {
            QString nome = fi.completeBaseName();
            nome.remove(QRegularExpression(QStringLiteral("^\\d+-")));   // "1-Bolhas" → "Bolhas" (o número só ordena)
            vars << QVariantMap{{QStringLiteral("nome"), nome}, {QStringLiteral("arquivo"), fi.absoluteFilePath()}};
        }
        if (!escolhido.isEmpty() && escolhido.startsWith(QLatin1Char('/')) && !escolhido.startsWith(alternativos))
            vars << QVariantMap{{QStringLiteral("nome"), QStringLiteral("Sua foto")}, {QStringLiteral("arquivo"), escolhido}};
        m[QStringLiteral("variantes")] = vars;
        r << m;
    }
    return r;
}

void Ajustes::avisarDoca()
{
    // o menu de apps do Plasma lê um índice (ksycoca); a doca relê os ícones pelo D-Bus
    rodar(QStringLiteral("kbuildsycoca6"), {}, [](int, const QByteArray &) {
        QDBusConnection::sessionBus().asyncCall(QDBusMessage::createMethodCall(QStringLiteral("org.athena.Doca"), QStringLiteral("/org/athena/Doca"),
                                                                                 QStringLiteral("org.athena.Doca"), QStringLiteral("RecarregarIcones")));
    });
    Q_EMIT docaMudou();
}

void Ajustes::definirIconeApp(const QString &app, const QString &arquivo)
{
    const QString local = pastaLocalApps() + QLatin1Char('/') + app + QStringLiteral(".desktop");
    if (arquivo.isEmpty()) {
        // volta ao do tema: só apaga a cópia se ela for nossa (não mexe num .desktop que a pessoa fez)
        if (QFile::exists(local) && KDesktopFile(local).desktopGroup().readEntry("X-Athena-Icone", false)) QFile::remove(local);
        avisarDoca();
        return;
    }
    const QString sistema = desktopDoSistema(app);
    if (sistema.isEmpty()) return;
    QDir().mkpath(pastaLocalApps());
    QFile::remove(local);
    if (!QFile::copy(sistema, local)) { Q_EMIT aviso(QStringLiteral("Não deu para trocar o ícone.")); return; }
    QFile(local).setPermissions(QFileDevice::ReadOwner | QFileDevice::WriteOwner | QFileDevice::ReadGroup | QFileDevice::ReadOther);
    {
        KDesktopFile d(local);
        KConfigGroup g = d.desktopGroup();
        g.writeEntry("Icon", arquivo);
        g.writeEntry("X-Athena-Icone", true);
        d.sync();
    }
    avisarDoca();
}

void Ajustes::iconeDeImagem(const QString &app, const QUrl &imagem)
{
    QImage src(imagem.toLocalFile());
    if (src.isNull()) { Q_EMIT aviso(QStringLiteral("Essa imagem não abriu.")); return; }
    // molde dos ícones: corpo 824/1024 no centro, cantos contínuos, sombra para baixo
    const int S = 512, corpo = 412, o = (S - corpo) / 2;
    const int lado = qMin(src.width(), src.height());
    src = src.copy((src.width() - lado) / 2, (src.height() - lado) / 2, lado, lado)
              .scaled(corpo, corpo, Qt::IgnoreAspectRatio, Qt::SmoothTransformation).convertToFormat(QImage::Format_ARGB32_Premultiplied);
    const QPainterPath forma = superelipse(QRectF(o, o, corpo, corpo));

    std::vector<float> a(size_t(S) * S, 0.f), b(size_t(S) * S, 0.f);
    QImage m(S, S, QImage::Format_Grayscale8);
    for (auto [dy, sig, op, alvo] : {std::tuple{6, 9, .26f, &a}, std::tuple{16, 30, .20f, &b}}) {
        m.fill(0);
        QPainter p(&m);
        p.setRenderHint(QPainter::Antialiasing);
        p.setPen(Qt::NoPen);
        p.setBrush(Qt::white);
        p.drawPath(forma.translated(0, dy * S / 1024.0));
        p.end();
        for (int y = 0; y < S; ++y)
            for (int x = 0; x < S; ++x) (*alvo)[size_t(y) * S + x] = m.constScanLine(y)[x] / 255.f * op;
        desfocarAlfa(*alvo, S, S, qMax(1, sig * S / 1024));
    }
    QImage out(S, S, QImage::Format_ARGB32_Premultiplied);
    for (int y = 0; y < S; ++y) {
        QRgb *l = reinterpret_cast<QRgb *>(out.scanLine(y));
        for (int x = 0; x < S; ++x) {
            const size_t i = size_t(y) * S + x;
            l[x] = qPremultiply(qRgba(8, 10, 22, int(qBound(0.f, 1.f - (1.f - a[i]) * (1.f - b[i]), 1.f) * 255)));
        }
    }
    {
        QPainter p(&out);
        p.setRenderHint(QPainter::Antialiasing);
        p.setRenderHint(QPainter::SmoothPixmapTransform);
        p.setClipPath(forma);
        p.drawImage(o, o, src);
    }
    const QString pasta = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + QStringLiteral("/athena/icones");
    QDir().mkpath(pasta);
    // nome novo a cada troca: assim ninguém mostra a imagem antiga guardada em cache
    for (const QFileInfo &fi : QDir(pasta).entryInfoList({app + QStringLiteral("-*.png")}, QDir::Files)) QFile::remove(fi.absoluteFilePath());
    const QString destino = pasta + QLatin1Char('/') + app + QLatin1Char('-') + QString::number(QDateTime::currentMSecsSinceEpoch()) + QStringLiteral(".png");
    if (!out.save(destino)) { Q_EMIT aviso(QStringLiteral("Não deu para salvar o ícone.")); return; }
    definirIconeApp(app, destino);
}

// ───────────────────────── Multitarefa

void Ajustes::avisarKWin()
{
    kwinrc()->sync();
    auto bus = QDBusConnection::sessionBus();
    bus.asyncCall(QDBusMessage::createMethodCall(QStringLiteral("org.kde.KWin"), QStringLiteral("/KWin"), QStringLiteral("org.kde.KWin"), QStringLiteral("reconfigure")));
    auto m = QDBusMessage::createMethodCall(QStringLiteral("org.kde.KWin"), QStringLiteral("/Effects"), QStringLiteral("org.kde.kwin.Effects"), QStringLiteral("reconfigureEffect"));
    m << QStringLiteral("athena_visao");
    bus.asyncCall(m);
    Q_EMIT kwinMudou();
}

bool Ajustes::cantoAtivo() const
{
    // (quem desligou o canto na visão geral do KDE, BorderActivate=9, continua com ele desligado na da Athena)
    const bool antes = kwinrc()->group(QStringLiteral("Effect-overview")).readEntry("BorderActivate", 7) != 9;
    return kwinrc()->group(QStringLiteral("Effect-athena_visao")).readEntry("Canto", antes);
}

void Ajustes::definirCantoAtivo(bool sim)
{
    kwinrc()->group(QStringLiteral("Effect-athena_visao")).writeEntry("Canto", sim, KConfig::Persistent | KConfig::Notify);
    avisarKWin();
}

bool Ajustes::encaixar() const
{
    return kwinrc()->group(QStringLiteral("Windows")).readEntry("ElectricBorderTiling", true);
}

void Ajustes::definirEncaixar(bool sim)
{
    KConfigGroup g = kwinrc()->group(QStringLiteral("Windows"));
    g.writeEntry("ElectricBorderTiling", sim, KConfig::Persistent | KConfig::Notify);      // meia tela nas laterais
    g.writeEntry("ElectricBorderMaximize", sim, KConfig::Persistent | KConfig::Notify);    // tela cheia no alto
    avisarKWin();
}

int Ajustes::areas() const
{
    QDBusMessage m = QDBusMessage::createMethodCall(QStringLiteral("org.kde.KWin"), QStringLiteral("/VirtualDesktopManager"),
                                                    QStringLiteral("org.freedesktop.DBus.Properties"), QStringLiteral("Get"));
    m << QStringLiteral("org.kde.KWin.VirtualDesktopManager") << QStringLiteral("count");
    const QDBusReply<QDBusVariant> r = QDBusConnection::sessionBus().call(m, QDBus::Block, 800);
    if (r.isValid()) return int(r.value().variant().toUInt());
    return kwinrc()->group(QStringLiteral("Desktops")).readEntry("Number", 1);
}

void Ajustes::definirAreas(int n)
{
    n = qBound(1, n, 6);
    auto bus = QDBusConnection::sessionBus();
    const QString svc = QStringLiteral("org.kde.KWin"), obj = QStringLiteral("/VirtualDesktopManager"), itf = QStringLiteral("org.kde.KWin.VirtualDesktopManager");
    // lista atual (posição, id, nome)
    QDBusMessage g = QDBusMessage::createMethodCall(svc, obj, QStringLiteral("org.freedesktop.DBus.Properties"), QStringLiteral("Get"));
    g << itf << QStringLiteral("desktops");
    const QDBusMessage rr = bus.call(g, QDBus::Block, 1000);
    QStringList ids;
    if (rr.type() == QDBusMessage::ReplyMessage && !rr.arguments().isEmpty()) {
        const QDBusArgument arg = rr.arguments().first().value<QDBusVariant>().variant().value<QDBusArgument>();
        arg.beginArray();
        while (!arg.atEnd()) {
            uint pos;
            QString id, nome;
            arg.beginStructure();
            arg >> pos >> id >> nome;
            arg.endStructure();
            ids << id;
        }
        arg.endArray();
    }
    for (int i = ids.size(); i < n; ++i) {
        auto c = QDBusMessage::createMethodCall(svc, obj, itf, QStringLiteral("createDesktop"));
        c << uint(i) << QStringLiteral("Área de trabalho %1").arg(i + 1);
        bus.call(c, QDBus::Block, 1000);
    }
    for (int i = ids.size() - 1; i >= n; --i) {
        auto c = QDBusMessage::createMethodCall(svc, obj, itf, QStringLiteral("removeDesktop"));
        c << ids[i];
        bus.call(c, QDBus::Block, 1000);
    }
    Q_EMIT kwinMudou();
}

// ───────────────────────── Telas (kscreen-doctor, o mesmo motor das telas do KDE)

void Ajustes::lerTelas()
{
    rodar(QStringLiteral("kscreen-doctor"), {QStringLiteral("-j")}, [this](int, const QByteArray &saida) {
        const int ini = saida.indexOf('{');
        const QJsonObject raiz = QJsonDocument::fromJson(ini >= 0 ? saida.mid(ini) : saida).object();
        QVariantList telas;
        for (const QJsonValue &v : raiz.value(QStringLiteral("outputs")).toArray()) {
            const QJsonObject o = v.toObject();
            if (!o.value(QStringLiteral("connected")).toBool() || !o.value(QStringLiteral("enabled")).toBool(true)) continue;
            const QString nome = o.value(QStringLiteral("name")).toString();
            const QString atual = o.value(QStringLiteral("currentModeId")).toVariant().toString();
            QVariantList modos;
            QVariantMap modoAtual;
            for (const QJsonValue &mv : o.value(QStringLiteral("modes")).toArray()) {
                const QJsonObject m = mv.toObject();
                const QJsonObject sz = m.value(QStringLiteral("size")).toObject();
                QVariantMap md{{QStringLiteral("id"), m.value(QStringLiteral("id")).toVariant().toString()},
                               {QStringLiteral("larg"), sz.value(QStringLiteral("width")).toInt()},
                               {QStringLiteral("alt"), sz.value(QStringLiteral("height")).toInt()},
                               {QStringLiteral("hz"), qRound(m.value(QStringLiteral("refreshRate")).toDouble())}};
                if (md[QStringLiteral("id")].toString() == atual) modoAtual = md;
                modos << md;
            }
            const bool interna = nome.startsWith(QLatin1String("eDP")) || nome.startsWith(QLatin1String("LVDS")) || nome.startsWith(QLatin1String("DSI"));
            const int rot = o.value(QStringLiteral("rotation")).toInt(1);
            // tamanho físico (mm), quando a tela informa: vira a diagonal em polegadas ("15,6\"")
            const QJsonObject mm = o.value(QStringLiteral("sizeMM")).toObject();
            const double diag = std::hypot(mm.value(QStringLiteral("width")).toDouble(), mm.value(QStringLiteral("height")).toDouble()) / 25.4;
            const QString polegadas = diag >= 7 ? QString::number(diag, 'f', 1).replace(QLatin1Char('.'), QLatin1Char(',')) + QLatin1Char('"') : QString();
            telas << QVariantMap{{QStringLiteral("nome"), nome},
                                 {QStringLiteral("rotulo"), interna ? QStringLiteral("Tela do notebook") : (nome.startsWith(QLatin1String("Virtual")) ? QStringLiteral("Tela") : QStringLiteral("Monitor"))},
                                 {QStringLiteral("modos"), modos},
                                 {QStringLiteral("polegadas"), polegadas},
                                 {QStringLiteral("larg"), modoAtual.value(QStringLiteral("larg"))},
                                 {QStringLiteral("alt"), modoAtual.value(QStringLiteral("alt"))},
                                 {QStringLiteral("hz"), modoAtual.value(QStringLiteral("hz"))},
                                 {QStringLiteral("escala"), o.value(QStringLiteral("scale")).toDouble(1)},
                                 {QStringLiteral("rotacao"), rot == 2 ? QStringLiteral("left") : rot == 4 ? QStringLiteral("inverted") : rot == 8 ? QStringLiteral("right") : QStringLiteral("none")}};
        }
        m_telas = telas;
        Q_EMIT telasMudou();
    });
}

void Ajustes::definirResolucao(const QString &tela, const QString &modo)
{
    rodar(QStringLiteral("kscreen-doctor"), {QStringLiteral("output.%1.mode.%2").arg(tela, modo)}, [this](int, const QByteArray &) { lerTelas(); });
}

void Ajustes::definirEscala(const QString &tela, qreal escala)
{
    rodar(QStringLiteral("kscreen-doctor"), {QStringLiteral("output.%1.scale.%2").arg(tela, QString::number(escala, 'g', 4))}, [this](int, const QByteArray &) { lerTelas(); });
}

void Ajustes::definirRotacao(const QString &tela, const QString &rotacao)
{
    rodar(QStringLiteral("kscreen-doctor"), {QStringLiteral("output.%1.rotation.%2").arg(tela, rotacao)}, [this](int, const QByteArray &) { lerTelas(); });
}

bool Ajustes::luzNoturna() const
{
    return kwinrc()->group(QStringLiteral("NightColor")).readEntry("Active", false);
}

int Ajustes::temperatura() const
{
    return kwinrc()->group(QStringLiteral("NightColor")).readEntry("NightTemperature", 4500);
}

QString Ajustes::luz() const
{
    const KConfigGroup g = kwinrc()->group(QStringLiteral("NightColor"));
    if (!g.readEntry("Active", false)) return QStringLiteral("desligada");
    return g.readEntry("Mode", QString()) == QLatin1String("Times") ? QStringLiteral("noite") : QStringLiteral("sempre");
}

void Ajustes::definirLuz(const QString &modo)
{
    KConfigGroup g = kwinrc()->group(QStringLiteral("NightColor"));
    const auto f = KConfig::Persistent | KConfig::Notify;
    g.writeEntry("Active", modo != QLatin1String("desligada"), f);
    if (modo == QLatin1String("noite")) {
        g.writeEntry("Mode", QStringLiteral("Times"), f);
        g.writeEntry("EveningBeginFixed", QStringLiteral("1900"), f);
        g.writeEntry("MorningBeginFixed", QStringLiteral("0700"), f);
        g.writeEntry("TransitionTime", 30, f);
    } else if (modo == QLatin1String("sempre")) {
        g.writeEntry("Mode", QStringLiteral("Constant"), f);
    }
    avisarKWin();
}

bool Ajustes::dinamicas() const
{
    return kwinrc()->group(QStringLiteral("Plugins")).readEntry("athena_areasEnabled", true);
}

void Ajustes::definirDinamicas(bool sim)
{
    kwinrc()->group(QStringLiteral("Plugins")).writeEntry("athena_areasEnabled", sim, KConfig::Persistent | KConfig::Notify);
    kwinrc()->group(QStringLiteral("Effect-athena_visao")).writeEntry("Dinamicas", sim, KConfig::Persistent | KConfig::Notify);     // o "Nova área" da visão geral
    avisarKWin();
}

bool Ajustes::kcmExiste(const QString &kcm) const
{
    if (kcm.isEmpty()) return false;
    for (const QString &base : QCoreApplication::libraryPaths())
        for (const char *sub : {"/plasma/kcms/systemsettings/", "/plasma/kcms/systemsettings_qwidgets/"})
            if (QFile::exists(base + QLatin1String(sub) + kcm + QStringLiteral(".so"))) return true;
    return false;
}

void Ajustes::editarAreaDeTrabalho(bool adicionarWidgets)
{
    const QString svc = QStringLiteral("org.kde.plasmashell"), obj = QStringLiteral("/PlasmaShell");
    if (adicionarWidgets) {
        QDBusConnection::sessionBus().asyncCall(QDBusMessage::createMethodCall(svc, obj, QStringLiteral("org.kde.PlasmaShell"), QStringLiteral("toggleWidgetExplorer")));
        return;
    }
    auto m = QDBusMessage::createMethodCall(svc, obj, QStringLiteral("org.freedesktop.DBus.Properties"), QStringLiteral("Set"));
    m << QStringLiteral("org.kde.PlasmaShell") << QStringLiteral("editMode") << QVariant::fromValue(QDBusVariant(true));
    QDBusConnection::sessionBus().asyncCall(m);
}

void Ajustes::abrirKcm(const QString &kcm)
{
    QProcess::startDetached(QStringLiteral("systemsettings"), kcm.isEmpty() ? QStringList() : QStringList{kcm});
}

void Ajustes::definirLuzNoturna(bool sim)
{
    KConfigGroup g = kwinrc()->group(QStringLiteral("NightColor"));
    g.writeEntry("Active", sim, KConfig::Persistent | KConfig::Notify);
    g.writeEntry("Mode", QStringLiteral("Constant"), KConfig::Persistent | KConfig::Notify);   // sempre ligada enquanto estiver ativa
    avisarKWin();
}

void Ajustes::definirTemperatura(int kelvin)
{
    kwinrc()->group(QStringLiteral("NightColor")).writeEntry("NightTemperature", qBound(2500, kelvin, 6000), KConfig::Persistent | KConfig::Notify);
    avisarKWin();
}

// ───────────────────────── Som (wpctl, do WirePlumber/PipeWire)

void Ajustes::lerSom()
{
    rodar(QStringLiteral("wpctl"), {QStringLiteral("status")}, [this](int, const QByteArray &saida) {
        // seções "Sinks:" (saídas) e "Sources:" (entradas) do bloco Audio
        QVariantList saidas, entradas;
        QVariantList *alvo = nullptr;
        bool audio = false;
        static const QRegularExpression item(QStringLiteral("^[\\s│├└─]*(\\*)?\\s*(\\d+)\\.\\s+(.+?)\\s*(\\[vol:.*\\])?$"));
        for (const QString &l0 : QString::fromUtf8(saida).split(QLatin1Char('\n'))) {
            const QString l = l0;
            if (l.startsWith(QLatin1String("Audio"))) { audio = true; continue; }
            if (l.startsWith(QLatin1String("Video")) || l.startsWith(QLatin1String("Settings"))) audio = false;
            if (!audio) continue;
            if (l.contains(QLatin1String("Sinks:"))) { alvo = &saidas; continue; }
            if (l.contains(QLatin1String("Sources:"))) { alvo = &entradas; continue; }
            if (l.contains(QLatin1String("Devices:")) || l.contains(QLatin1String("Filters:")) || l.contains(QLatin1String("Streams:"))) { alvo = nullptr; continue; }
            if (!alvo) continue;
            const auto m = item.match(l);
            if (!m.hasMatch()) continue;
            *alvo << QVariantMap{{QStringLiteral("id"), m.captured(2).toInt()}, {QStringLiteral("nome"), m.captured(3).trimmed()},
                                 {QStringLiteral("padrao"), !m.captured(1).isEmpty()}};
        }
        m_saidas = saidas;
        m_entradas = entradas;
        Q_EMIT somMudou();
    });
    static const QRegularExpression vol(QStringLiteral("Volume:\\s*([0-9.]+)"));
    rodar(QStringLiteral("wpctl"), {QStringLiteral("get-volume"), QStringLiteral("@DEFAULT_AUDIO_SINK@")}, [this](int c, const QByteArray &s) {
        if (c != 0) return;
        const QString t = QString::fromUtf8(s);
        m_volume = vol.match(t).captured(1).toDouble();
        m_mudo = t.contains(QLatin1String("MUTED"));
        Q_EMIT somMudou();
    });
    rodar(QStringLiteral("wpctl"), {QStringLiteral("get-volume"), QStringLiteral("@DEFAULT_AUDIO_SOURCE@")}, [this](int c, const QByteArray &s) {
        if (c != 0) return;
        m_volumeMic = vol.match(QString::fromUtf8(s)).captured(1).toDouble();
        Q_EMIT somMudou();
    });
}

void Ajustes::definirVolume(qreal v)
{
    m_volume = qBound(0.0, v, 1.0);
    rodar(QStringLiteral("wpctl"), {QStringLiteral("set-volume"), QStringLiteral("@DEFAULT_AUDIO_SINK@"), QString::number(m_volume, 'f', 2)});
    Q_EMIT somMudou();
}

void Ajustes::definirMudo(bool sim)
{
    m_mudo = sim;
    rodar(QStringLiteral("wpctl"), {QStringLiteral("set-mute"), QStringLiteral("@DEFAULT_AUDIO_SINK@"), sim ? QStringLiteral("1") : QStringLiteral("0")});
    Q_EMIT somMudou();
}

void Ajustes::definirSaida(int id)
{
    rodar(QStringLiteral("wpctl"), {QStringLiteral("set-default"), QString::number(id)}, [this](int, const QByteArray &) { lerSom(); });
}

void Ajustes::definirVolumeMic(qreal v)
{
    m_volumeMic = qBound(0.0, v, 1.0);
    rodar(QStringLiteral("wpctl"), {QStringLiteral("set-volume"), QStringLiteral("@DEFAULT_AUDIO_SOURCE@"), QString::number(m_volumeMic, 'f', 2)});
    Q_EMIT somMudou();
}

void Ajustes::definirEntrada(int id)
{
    definirSaida(id);   // set-default serve para os dois lados
}
