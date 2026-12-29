/*
    Doca da Athena OS (widget do Plasma). A janela da doca é uma camada do Wayland presa embaixo,
    criada aqui dentro do plasmashell. Medidas do desenho (1920 × 1080 a 100%): ícones 54 px, 4 px entre eles,
    padding 5/6/3, ponto 4 px, cantos 22 px, 10 px da borda de baixo.
    SPDX-FileCopyrightText: 2026 Athena OS
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include <KConfigGroup>
#include <KConfigWatcher>
#include "guarda_area.h"
#include "../../apps/comum/calendario_vivo.h"
#include "copiados.h"
#include "guarda_usb.h"
#include <KDesktopFile>
#include <KSharedConfig>
#include <KPluginFactory>
#include <KWindowEffects>
#include <LayerShellQt/Window>
#include <Plasma/Applet>
#include <Plasma/Containment>
#include <Plasma/Corona>
#include <QDBusConnection>
#include <QDir>
#include <QDirIterator>
#include <QFile>
#include <QIcon>
#include <malloc.h>
#include <QImage>
#include <QTimer>
#include <QPainter>
#include <QtMath>
#include <QPainterPath>
#include <QQmlEngine>
#include <QQuickImageProvider>
#include <QQuickItem>
#include <QQuickWindow>
#include <QRegion>
#include <QSet>
#include <QFileSystemWatcher>
#include <QFileInfo>
#include <QProcess>
#include "miniaturas.h"
#include "../barra/sair.h"
#include <QStandardPaths>
#include <QUrl>
#include <QGuiApplication>
#include <QImageReader>
#include <QScreen>

namespace
{
QString arquivoDoApp(const QString &pedido)
{
    // os apps fixos chegam do Plasma com o nome do arquivo ("org.kde.kcalc.desktop"), as janelas às vezes só com o id
    const QString id = pedido.endsWith(QLatin1String(".desktop")) ? pedido.chopped(8) : pedido;
    if (id.isEmpty()) return {};
    const QString direto = QStandardPaths::locate(QStandardPaths::ApplicationsLocation, id + QStringLiteral(".desktop"));
    if (!direto.isEmpty()) return direto;
    // app numa subpasta (ex.: os programas do Windows em wine/Programs/<pasta>/): o id é o caminho com "-" no lugar de "/"
    for (const QString &base : QStandardPaths::standardLocations(QStandardPaths::ApplicationsLocation)) {
        QDirIterator it(base, {QStringLiteral("*.desktop")}, QDir::Files, QDirIterator::Subdirectories);
        while (it.hasNext()) {
            const QString arq = it.next();
            QString rel = QDir(base).relativeFilePath(arq);
            rel.chop(8);
            if (rel.contains(QLatin1Char('/')) && rel.replace(QLatin1Char('/'), QLatin1Char('-')) == id) return arq;
        }
    }
    return {};
}

// arquivo .desktop → id do app, se ele (ou um de mesmo nome) for um app do menu; vazio se for um programa solto
QString idDoArquivo(const QString &arq)
{
    const QFileInfo f(arq);
    if (f.suffix() != QLatin1String("desktop")) return {};
    for (const QString &base : QStandardPaths::standardLocations(QStandardPaths::ApplicationsLocation)) {
        for (const QString &c : {f.absoluteFilePath(), f.canonicalFilePath()}) {
            if (!c.startsWith(base + QLatin1Char('/'))) continue;
            QString rel = QDir(base).relativeFilePath(c);
            rel.chop(8);
            return rel.replace(QLatin1Char('/'), QLatin1Char('-'));
        }
    }
    return QStandardPaths::locate(QStandardPaths::ApplicationsLocation, f.fileName()).isEmpty() ? QString() : f.completeBaseName();
}

// ícone que não está no tema mas foi instalado em hicolor (ex.: o que o Wine tira de um programa do Windows):
// o maior PNG com esse nome nas pastas de ícones
QString iconeSolto(const QString &nome)
{
    QString melhor; int maior = 0;
    for (const QString &base : QStandardPaths::locateAll(QStandardPaths::GenericDataLocation, QStringLiteral("icons/hicolor"), QStandardPaths::LocateDirectory)) {
        for (const QString &tam : QDir(base).entryList(QDir::Dirs | QDir::NoDotAndDotDot)) {
            const QString f = base + QLatin1Char('/') + tam + QStringLiteral("/apps/") + nome + QStringLiteral(".png");
            const int t = tam.section(QLatin1Char('x'), 0, 0).toInt();
            if (t > maior && QFile::exists(f)) { maior = t; melhor = f; }
        }
    }
    return melhor;
}
}

// Ícone pelo id do app (.desktop → Icon=). Pede no dobro do tamanho e reduz com filtro suave:
// os 54 px do desenho saem nítidos, sem ampliar o de 48 px.
static QString pastaDaLixeira() { return QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + QStringLiteral("/Trash/files"); }
static bool lixeiraCheia()
{
    return !QDir(pastaDaLixeira()).isEmpty(QDir::AllEntries | QDir::NoDotAndDotDot | QDir::Hidden | QDir::System);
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

class IconeApp : public QQuickImageProvider
{
public:
    IconeApp() : QQuickImageProvider(QQuickImageProvider::Pixmap) {}
    QPixmap requestPixmap(const QString &id, QSize *size, const QSize &pedido) override
    {
        const QSize alvo = pedido.isValid() && !pedido.isEmpty() ? pedido : QSize(54, 54);
        const QString app = id.section(QLatin1Char('#'), 0, 0);
        QString nome = app;
        const QString arq = arquivoDoApp(app);
        if (!arq.isEmpty()) {
            const QString i = KDesktopFile(arq).readIcon();
            if (!i.isEmpty()) nome = i;
        }
        // lixeira com alguma coisa dentro: o ícone de lixeira cheia (o tema decide o desenho)
        if ((app.contains(QLatin1String("athena-lixeira")) || arq.endsWith(QLatin1String("/athena-lixeira.desktop"))) && lixeiraCheia())
            nome = QStringLiteral("user-trash-full");
        // o Calendário mostra o dia de hoje (menos se a pessoa escolheu outro ícone para ele)
        if (CalendarioVivo::ehCalendario(nome)) {
            const QPixmap c = CalendarioVivo::icone(alvo);
            if (!c.isNull()) { if (size) *size = c.size(); return c; }
        }
        // ícone instalado pela pessoa (ex.: programas do Windows) vem direto do maior PNG dele: nítido no tamanho da Athena
        QIcon icone;
        if (!nome.startsWith(QLatin1Char('/'))) {
            const QString f = iconeSolto(nome);
            if (f.startsWith(QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation))) icone = QIcon(f);
        }
        if (icone.isNull()) icone = nome.startsWith(QLatin1Char('/')) ? QIcon(nome) : QIcon::fromTheme(nome);
        if (icone.isNull() && !nome.startsWith(QLatin1Char('/'))) { const QString f = iconeSolto(nome); if (!f.isEmpty()) icone = QIcon(f); }
        if (icone.isNull()) icone = QIcon::fromTheme(QStringLiteral("application-x-executable"));
        QPixmap p = icone.pixmap(alvo * 2, 1.0);
        if (p.size() != alvo) p = p.scaled(alvo, Qt::KeepAspectRatio, Qt::SmoothTransformation);
        if (size) *size = p.size();
        return p;
    }
};

// o dia de hoje e o de ontem, só o texto, para o motion do Calendário (a página que vira)
class DataMotion : public QQuickImageProvider
{
public:
    DataMotion() : QQuickImageProvider(QQuickImageProvider::Image) {}
    QImage requestImage(const QString &id, QSize *size, const QSize &pedido) override
    {
        const int l = pedido.width() > 0 ? pedido.width() : 62;
        const QImage im = CalendarioVivo::texto(l, QDate::currentDate().addDays(id.startsWith(QLatin1String("ontem")) ? -1 : 0));
        if (size) *size = im.size();
        return im;
    }
};

// Fundo do menu de apps, como no desenho: o papel de parede "cover" numa caixa 80 px maior que a tela
// em cada lado, ampliado 1,06×, com blur(46px) e saturate(1.5). O desfoque é feito em 1/8 da resolução
// (desvio de 46/8 px) e ampliado de volta: o mesmo resultado visual, em poucos milissegundos.
class FundoApps : public QQuickImageProvider
{
public:
    FundoApps() : QQuickImageProvider(QQuickImageProvider::Image) {}
    QImage requestImage(const QString &id, QSize *size, const QSize &) override
    {
        // id: "<largura>x<altura>/<caminho do arquivo>"
        const int barra = id.indexOf(QLatin1Char('/'));
        const QStringList wh = id.left(barra).split(QLatin1Char('x'));
        const QString arq = id.mid(barra);
        const int W = wh.value(0).toInt(), H = wh.value(1).toInt();
        QImage org(arq);
        if (org.isNull() || W <= 0 || H <= 0) return {};
        const int k = 8;
        const double cx = (W + 160) * 1.06, cy = (H + 160) * 1.06;          // caixa ampliada
        const double esc = qMax(cx / org.width(), cy / org.height());          // background-size: cover
        const int w = qCeil(W / double(k)) + 2 * 24, h = qCeil(H / double(k)) + 2 * 24;   // tela + margem para o desfoque
        QImage pq(w, h, QImage::Format_RGB32);
        {
            QPainter p(&pq);
            p.setRenderHint(QPainter::SmoothPixmapTransform);
            // centro da imagem no centro da tela
            const double s = esc / k;
            const QSizeF tam(org.width() * s, org.height() * s);
            p.drawImage(QRectF(QPointF(w / 2.0 - tam.width() / 2, h / 2.0 - tam.height() / 2), tam), org);
        }
        borrar(pq, 46.0 / k);
        saturar(pq, 1.5);
        QImage tela = pq.copy(24, 24, w - 48, h - 48).scaled(W, H, Qt::IgnoreAspectRatio, Qt::SmoothTransformation);
        if (size) *size = tela.size();
        return tela;
    }

private:
    static void borrar(QImage &img, double sigma)
    {
        const int r = qCeil(sigma * 3);
        QList<double> nucleo(2 * r + 1);
        double soma = 0;
        for (int i = -r; i <= r; ++i) soma += nucleo[i + r] = qExp(-(i * i) / (2 * sigma * sigma));
        for (double &v : nucleo) v /= soma;
        const int w = img.width(), h = img.height();
        QImage tmp(img.size(), QImage::Format_RGB32);
        auto passo = [&](const QImage &de, QImage &para, bool horizontal) {
            for (int y = 0; y < h; ++y) {
                QRgb *dst = reinterpret_cast<QRgb *>(para.scanLine(y));
                for (int x = 0; x < w; ++x) {
                    double rr = 0, gg = 0, bb = 0;
                    for (int i = -r; i <= r; ++i) {
                        const int xx = horizontal ? qBound(0, x + i, w - 1) : x, yy = horizontal ? y : qBound(0, y + i, h - 1);
                        const QRgb c = reinterpret_cast<const QRgb *>(de.constScanLine(yy))[xx];
                        const double n = nucleo[i + r];
                        rr += qRed(c) * n; gg += qGreen(c) * n; bb += qBlue(c) * n;
                    }
                    dst[x] = qRgb(qRound(rr), qRound(gg), qRound(bb));
                }
            }
        };
        passo(img, tmp, true);
        passo(tmp, img, false);
    }
    // saturate() do CSS (matriz de luminância Rec. 709, a mesma do filtro do navegador)
    static void saturar(QImage &img, double s)
    {
        const double a = 0.2126, b = 0.7152, c = 0.0722;
        for (int y = 0; y < img.height(); ++y) {
            QRgb *l = reinterpret_cast<QRgb *>(img.scanLine(y));
            for (int x = 0; x < img.width(); ++x) {
                const double R = qRed(l[x]), G = qGreen(l[x]), B = qBlue(l[x]);
                const double r2 = (a + (1 - a) * s) * R + (b - b * s) * G + (c - c * s) * B;
                const double g2 = (a - a * s) * R + (b + (1 - b) * s) * G + (c - c * s) * B;
                const double b2 = (a - a * s) * R + (b - b * s) * G + (c + (1 - c) * s) * B;
                l[x] = qRgb(qBound(0, qRound(r2), 255), qBound(0, qRound(g2), 255), qBound(0, qRound(b2), 255));
            }
        }
    }
};

// pelo D-Bus da sessão (org.athena.Doca /org/athena/Doca): pede o motion de um app na doca, sem abrir o app.
// Serve para testes e para outros pedaços da Athena (ex.: um app aberto por outro caminho).
class MotionsDBus : public QObject
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.athena.Doca")
public:
    using QObject::QObject;
public Q_SLOTS:
    Q_SCRIPTABLE void TocarMotion(const QString &app) { Q_EMIT pedido(app); }
    // ícones animados (motion) ou simples (toque de zoom); o mesmo que o item "Ícones animados" do menu da doca
    Q_SCRIPTABLE void DefinirIconesAnimados(bool sim) { Q_EMIT iconesAnimados(sim); }
    // as Configurações trocaram o ícone de algum app: relê os ícones
    Q_SCRIPTABLE void RecarregarIcones() { Q_EMIT recarregar(); }
    // o que está fixo na doca, e pôr ou tirar um item (Configurações › Doca: a Lixeira e os Downloads não aparecem no menu de apps)
    Q_SCRIPTABLE QStringList Fixados() const { return fixados; }
    Q_SCRIPTABLE void Fixar(const QString &id, bool sim) { Q_EMIT fixar(id, sim); }
Q_SIGNALS:
    void fixar(const QString &id, bool sim);
    void recarregar();
    void pedido(const QString &app);
    void iconesAnimados(bool sim);
public:
    QStringList fixados;
};

class Doca : public Plasma::Applet
{
    Q_OBJECT
    Q_PROPERTY(QStringList padrao READ padrao CONSTANT)
    // estilo de ícones Clássico (Configurações › Aparência): só os apps com ícone clássico ficam na doca e na
    // primeira parte do menu de apps; os outros vão para uma parte separada e só aparecem na doca abertos
    Q_PROPERTY(bool classico READ classico NOTIFY classicoMudou)
    Q_PROPERTY(QObject *miniaturas READ miniaturas CONSTANT)      // fotos das janelas abertas
    Q_PROPERTY(QStringList fixados READ fixados WRITE porFixados NOTIFY fixadosMudaram)
    Q_PROPERTY(bool lixeiraCheia READ lixeiraEstaCheia NOTIFY lixeiraMudou)

public:
    Doca(QObject *parent, const KPluginMetaData &data, const QVariantList &args)
        : Plasma::Applet(parent, data, args)
    {
        auto *dbus = m_dbus = new MotionsDBus(this);
        connect(dbus, &MotionsDBus::fixar, this, [this](const QString &id, bool sim) { if (sim) Q_EMIT fixarPedido(id, -1); else Q_EMIT tirarPedido(id); });
        connect(dbus, &MotionsDBus::pedido, this, &Doca::pedidoMotion);
        connect(dbus, &MotionsDBus::iconesAnimados, this, &Doca::pedidoIconesAnimados);
        // relê agora e de novo dali a pouco: ao trocar o tema de ícones, o KDE pode ainda estar com o tema anterior neste instante
        connect(dbus, &MotionsDBus::recarregar, this, [this] { Q_EMIT pedidoRecarregar(); QTimer::singleShot(1200, this, &Doca::pedidoRecarregar); });
        connect(dbus, &MotionsDBus::recarregar, this, &Doca::lerClassico);
        lerClassico();
        // a lixeira troca de ícone sozinha quando enche ou esvazia
        QDir().mkpath(pastaDaLixeira());
        m_lixeira.addPath(pastaDaLixeira());
        m_cheia = lixeiraCheia();
        connect(&m_lixeira, &QFileSystemWatcher::directoryChanged, this, [this] {
            const bool c = lixeiraCheia();
            if (c != m_cheia) { m_cheia = c; Q_EMIT lixeiraMudou(); }
        });
        // a escolha de estilo nas Configurações vale na hora (sem reiniciar a área de trabalho)
        m_vigia = KConfigWatcher::create(KSharedConfig::openConfig(QStringLiteral("athenarc")));
        connect(m_vigia.data(), &KConfigWatcher::configChanged, this, [this](const KConfigGroup &g) {
            if (g.name() == QLatin1String("Aparencia")) lerClassico();
        });
        auto bus = QDBusConnection::sessionBus();
        if (bus.registerObject(QStringLiteral("/org/athena/Doca"), dbus, QDBusConnection::ExportScriptableSlots)) {
            bus.registerService(QStringLiteral("org.athena.Doca"));
            new CalendarioVivo::Virada([this] { Q_EMIT diaMudou(); gravarCalendario(); }, this);   // o ícone do Calendário vira à meia-noite
            QTimer::singleShot(4000, this, &Doca::gravarCalendario);
            connect(dbus, &MotionsDBus::recarregar, this, [this] { QTimer::singleShot(1300, this, &Doca::gravarCalendario); });
            new GuardaArea(this);   // uma só (a primeira doca): esvaziar a área de transferência
            // e o que foi copiado (Meta+V pede a lista e manda colar por aqui)
            bus.registerObject(QStringLiteral("/org/athena/Copiados"), new Copiados(this), QDBusConnection::ExportScriptableSlots);
            new GuardaUsb(this);    // e o aviso "Liberar?" dos aparelhos USB novos
            // o que serviu só para montar a área de trabalho volta para o sistema (o alocador guardava 40 a 60 MB à toa)
            for (int s : {15, 40}) QTimer::singleShot(s * 1000, this, [] { malloc_trim(0); });
        }
    }

    // o ícone com o dia de hoje num arquivo, para quem não consegue pedir a imagem daqui (a visão geral roda dentro do KWin)
    void gravarCalendario()
    {
        const QString p = QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation) + QStringLiteral("/athena");
        QDir().mkpath(p);
        const QPixmap c = CalendarioVivo::icone(QSize(96, 96));
        if (c.isNull()) QFile::remove(p + QStringLiteral("/calendario.png")); else c.save(p + QStringLiteral("/calendario.png"));
    }

Q_SIGNALS:
    void classicoMudou();
    void diaMudou();
    void lixeiraMudou();
    void pedidoMotion(const QString &app);
    void pedidoIconesAnimados(bool sim);
    void pedidoRecarregar();
    void fixarPedido(const QString &id, int posicao);
    void tirarPedido(const QString &id);
    void fixadosMudaram();

public:

    // ordem do desenho; entram só os apps instalados (nada de ícone que não abre)
    QStringList padrao() const
    {
        static const char *ordem[] = {"athena-arquivos", "org.kde.falkon", "firefox-esr", "firefox", "athena-musica", "athena-fotos",
                                      "org.kde.haruna", "athena-calendario", "athena-notas", "athena-calculadora", "athena-terminal",
                                      "athena-loja", "athena-monitor", "athena-configuracoes", "discord", "torbrowser",
                                      "athena-downloads", "athena-lixeira"};
        QStringList r;
        for (const char *id : ordem) {
            if (!arquivoDoApp(QString::fromLatin1(id)).isEmpty()) r << QStringLiteral("applications:%1.desktop").arg(QString::fromLatin1(id));
        }
        return r;
    }

    // doca guardada de antes (pendrive com persistência, atualização): os apps do KDE que viraram apps da Athena seguem no mesmo lugar
    Q_INVOKABLE QStringList atualizar(const QStringList &l) const
    {
        static const QHash<QString, QString> novos{{QStringLiteral("org.kde.elisa"), QStringLiteral("athena-musica")}, {QStringLiteral("org.kde.merkuro.calendar"), QStringLiteral("athena-calendario")}, {QStringLiteral("org.kde.knotes"), QStringLiteral("athena-notas")}, {QStringLiteral("org.kde.marknote"), QStringLiteral("athena-notas")},
            {QStringLiteral("org.kde.kcalc"), QStringLiteral("athena-calculadora")}, {QStringLiteral("org.kde.konsole"), QStringLiteral("athena-terminal")}, {QStringLiteral("org.kde.plasma-systemmonitor"), QStringLiteral("athena-monitor")}, {QStringLiteral("org.kde.kwrite"), QStringLiteral("athena-editor")}, {QStringLiteral("org.kde.okular"), QStringLiteral("athena-leitor")}, {QStringLiteral("org.kde.discover"), QStringLiteral("athena-loja")}};
        QStringList r;
        for (const QString &x : l) {
            QString id = x; id.remove(QStringLiteral("applications:")); if (id.endsWith(QLatin1String(".desktop"))) id.chop(8);
            const QString n = novos.value(id), u = !n.isEmpty() && arquivoDoApp(id).isEmpty() && !arquivoDoApp(n).isEmpty() ? QStringLiteral("applications:%1.desktop").arg(n) : x;
            if (!r.contains(u)) r << u;
        }
        return r;
    }

    Q_INVOKABLE bool conhecido(const QString &id) const { return !arquivoDoApp(id).isEmpty(); }
    // ícone do tema da Athena: a sombra já vem no desenho. Os outros (Loja, programas baixados) ganham a sombra na doca
    Q_INVOKABLE bool comSombra(const QString &id) const
    {
        const QString arq = arquivoDoApp(id);
        QString nome = arq.isEmpty() ? QString() : KDesktopFile(arq).readIcon();
        if (nome.isEmpty() || nome.startsWith(QLatin1Char('/'))) return false;
        for (const char *onde : {"apps", "places"})
            if (QFile::exists(QStringLiteral("/usr/share/icons/Athena/64x64/%1/%2.png").arg(QLatin1String(onde), nome))) return true;
        return false;
    }

    // programas baixados instalados pelo Arquivos (athena-programas): pasta deles, desinstalar, mostrar no Arquivos
    Q_INVOKABLE QString pastaDoPrograma(const QString &id) const
    {
        if (!id.startsWith(QLatin1String("athena-programa-"))) return {};
        const QString d = arquivoDoApp(id);
        return d.isEmpty() ? QString() : KDesktopFile(d).desktopGroup().readEntry("X-Athena-Programa");
    }
    Q_INVOKABLE bool programaNovo(const QString &id) const
    {
        if (pastaDoPrograma(id).isEmpty()) return false;
        return !KDesktopFile(arquivoDoApp(id)).desktopGroup().readEntry("X-Athena-Aberto", false);
    }
    Q_INVOKABLE void marcarAberto(const QString &id)
    {
        if (pastaDoPrograma(id).isEmpty()) return;
        KDesktopFile f(arquivoDoApp(id));
        f.desktopGroup().writeEntry("X-Athena-Aberto", true);
        f.sync();
    }
    // dá para desinstalar? Tudo o que a pessoa instalou (Loja, .deb, ~/Programas); o que veio com a Athena, não
    Q_INVOKABLE bool podeDesinstalar(const QString &id) const
    {
        const QString d = arquivoDoApp(id);
        if (d.isEmpty() || registrado(id)) return false;
        if (!pastaDoPrograma(id).isEmpty() || d.contains(QLatin1String("/flatpak/"))) return true;
        static const QSet<QString> daAthena = [] {
            QSet<QString> s; QFile f(QStringLiteral("/usr/share/athena/apps-da-athena.txt"));
            if (f.open(QIODevice::ReadOnly)) for (const QByteArray &l : f.readAll().split('\n')) if (!l.trimmed().isEmpty()) s.insert(QString::fromUtf8(l.trimmed()));
            return s;
        }();
        return d.startsWith(QLatin1String("/usr/share/applications/")) && !daAthena.isEmpty() && !daAthena.contains(QFileInfo(d).fileName());
    }
    Q_INVOKABLE void desinstalarApp(const QString &id)
    {
        if (podeDesinstalar(id)) QProcess::startDetached(QStringLiteral("athena-programas"), {QStringLiteral("remover"), arquivoDoApp(id)});
    }
    // atalho que o próprio programa criou para si (alguns AppImage), quando ele já está no menu: não aparece duas vezes
    Q_INVOKABLE bool repetido(const QString &id) const
    {
        const QString minhas = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + QStringLiteral("/applications/");
        if (id.startsWith(QLatin1String("athena-programa-"))) return false;
        const QString d = arquivoDoApp(id);
        if (!d.startsWith(minhas)) return false;
        const QString prog = QDir::homePath() + QStringLiteral("/Programas/");
        const QString ex = KDesktopFile(d).desktopGroup().readEntry("Exec");
        const int i = ex.indexOf(prog);
        if (i < 0) return false;
        const QString pasta = prog + ex.mid(i + prog.size()).section(QLatin1Char('/'), 0, 0);
        for (const QString &f : QDir(minhas).entryList({QStringLiteral("athena-programa-*.desktop")}, QDir::Files))
            if (KDesktopFile(minhas + f).desktopGroup().readEntry("X-Athena-Programa") == pasta) return true;
        return false;
    }
    Q_INVOKABLE void desinstalarPrograma(const QString &id)
    {
        if (!pastaDoPrograma(id).isEmpty()) QProcess::startDetached(QStringLiteral("athena-programas"), {QStringLiteral("desinstalar"), id});
    }
    Q_INVOKABLE void mostrarNoArquivos(const QString &pasta)
    {
        if (!pasta.isEmpty()) QProcess::startDetached(QStringLiteral("athena-arquivos"), {pasta});
    }

    // ── arrastar e soltar ──
    // o que está sendo trazido é um programa (para fixar) ou são arquivos (para abrir com um app, mover, jogar fora)?
    Q_INVOKABLE bool saoProgramas(const QList<QUrl> &urls) const
    {
        for (const QUrl &u : urls) {
            if (u.scheme() == QLatin1String("applications")) continue;
            if (!u.isLocalFile()) return false;
            const QFileInfo f(u.toLocalFile());
            if (f.suffix() == QLatin1String("desktop") || f.suffix().compare(QLatin1String("AppImage"), Qt::CaseInsensitive) == 0) continue;
            if (f.isDir() && (!QDir(f.absoluteFilePath()).entryList({QStringLiteral("*.desktop")}, QDir::Files).isEmpty()
                              || QFileInfo(f.absoluteFilePath() + QLatin1Char('/') + f.fileName()).isExecutable())) continue;
            return false;
        }
        return !urls.isEmpty();
    }
    // id do app de cada coisa solta na doca; o que ainda não é um app do menu (ex.: o Tor extraído) é registrado antes
    Q_INVOKABLE void fixarSoltos(const QList<QUrl> &urls, int posicao)
    {
        for (const QUrl &u : urls) {
            if (u.scheme() == QLatin1String("applications")) { Q_EMIT fixarPedido(u.path().remove(QStringLiteral(".desktop")), posicao); continue; }
            const QString arq = u.toLocalFile(), id = idDoArquivo(arq);
            if (!id.isEmpty()) { Q_EMIT fixarPedido(id, posicao); continue; }
            auto *p = new QProcess(this);
            connect(p, &QProcess::finished, this, [this, p, posicao] {
                for (const QByteArray &l : p->readAllStandardOutput().split('\n'))
                    if (l.startsWith("PRONTO ")) Q_EMIT fixarPedido(QString::fromUtf8(l.mid(7)).trimmed(), posicao);
                p->deleteLater();
            });
            p->start(QStringLiteral("athena-programas"), {QStringLiteral("registrar"), arq});
        }
    }
    // arquivos soltos na Lixeira ou em Downloads (um app do sistema não vai para a lixeira)
    Q_INVOKABLE void levarPara(const QList<QUrl> &urls, const QString &lugar)
    {
        QStringList a{QStringLiteral("--noninteractive"), QStringLiteral("move")};
        for (const QUrl &u : urls) if (u.isLocalFile() && idDoArquivo(u.toLocalFile()).isEmpty()) a << u.toString(QUrl::FullyEncoded);
        if (a.size() == 2) return;
        a << (lugar == QLatin1String("lixeira") ? QStringLiteral("trash:/")
                                                : QUrl::fromLocalFile(QStandardPaths::writableLocation(QStandardPaths::DownloadLocation)).toString(QUrl::FullyEncoded));
        QProcess::startDetached(QStringLiteral("kioclient"), a);
    }
    Q_INVOKABLE QString enderecoDoApp(const QString &id) const
    {
        const QString a = arquivoDoApp(id);
        return a.isEmpty() ? QString() : QUrl::fromLocalFile(a).toString(QUrl::FullyEncoded);
    }
    // atalho do app na área de trabalho (um link: se o app for atualizado, o atalho acompanha)
    Q_INVOKABLE bool naAreaDeTrabalho(const QString &id) const
    {
        const QString a = arquivoDoApp(id), d = QStandardPaths::writableLocation(QStandardPaths::DesktopLocation);
        return !a.isEmpty() && QDir().mkpath(d) && (QFileInfo(d + QLatin1Char('/') + QFileInfo(a).fileName()).isSymLink() || QFile::link(a, d + QLatin1Char('/') + QFileInfo(a).fileName()));
    }
    // programa registrado de onde estava (não foi copiado para ~/Programas): tirar só tira do menu
    Q_INVOKABLE bool registrado(const QString &id) const
    {
        const QString d = id.startsWith(QLatin1String("athena-programa-")) ? arquivoDoApp(id) : QString();
        return !d.isEmpty() && !KDesktopFile(d).desktopGroup().readEntry("X-Athena-Registrado").isEmpty();
    }
    Q_INVOKABLE void tirarDosApps(const QString &id) { if (registrado(id)) QProcess::startDetached(QStringLiteral("athena-programas"), {QStringLiteral("desinstalar"), id}); }
    // enquanto um app é levado do menu para fora, o menu some e deixa passar o mouse para a doca e a área de trabalho
    // (a janela não pode fechar ainda: é dela que o arrasto saiu)
    Q_INVOKABLE void deixarPassar(QQuickWindow *w, bool sim) const { if (w) w->setMask(sim ? QRegion(0, 0, 1, 1) : QRegion()); }

    bool classico() const { return m_classico; }
    bool lixeiraEstaCheia() const { return m_cheia; }
    void lerClassico()
    {
        KSharedConfig::Ptr rc = KSharedConfig::openConfig(QStringLiteral("athenarc"));
        rc->reparseConfiguration();
        const bool c = rc->group(QStringLiteral("Aparencia")).readEntry("Icones", QString()) == QLatin1String("classico");
        if (m_nomesClassicos.isEmpty()) {
            QFile f(QStringLiteral("/usr/share/athena/icones-classicos.txt"));
            if (f.open(QIODevice::ReadOnly))
                for (const QByteArray &l : f.readAll().split('\n'))
                    if (!l.trimmed().isEmpty()) m_nomesClassicos.insert(QString::fromUtf8(l.trimmed()));
        }
        if (c != m_classico) { m_classico = c; Q_EMIT classicoMudou(); }
    }
    // o app tem ícone clássico? (o ícone do .desktop está na lista; ícone escolhido pela pessoa não conta)
    Q_INVOKABLE bool temClassico(const QString &appId) const
    {
        QString id = appId;
        if (id.endsWith(QLatin1String(".desktop"))) id.chop(8);
        const QString arq = arquivoDoApp(id);
        const QString icone = arq.isEmpty() ? id : KDesktopFile(arq).readIcon();
        return m_nomesClassicos.contains(icone) || m_nomesClassicos.contains(id);
    }
    // tema de ícones escuro (Athena Escuro): alguns ícones trocam para a versão de fundo grafite
    // ícone escolhido pela pessoa (arquivo próprio no .desktop): o motion não combina com ele, vai o zoom
    Q_INVOKABLE bool iconeProprio(const QString &id) const
    {
        const QString arq = arquivoDoApp(id);
        return !arq.isEmpty() && KDesktopFile(arq).readIcon().startsWith(QLatin1Char('/'));
    }
    // as Configurações leem daqui se os ícones estão animados
    Q_INVOKABLE void anotarAnimados(bool sim)
    {
        KConfigGroup g(KSharedConfig::openConfig(QStringLiteral("athenarc")), QStringLiteral("Doca"));
        if (g.readEntry("IconesAnimados", !sim) == sim) return;
        g.writeEntry("IconesAnimados", sim, KConfig::Persistent | KConfig::Notify);
        g.sync();
    }
    // depois de fechar o menu de apps: a memória das páginas dele volta para o sistema
    // o que foi digitado no menu de apps vai para a busca do computador inteiro (arquivos, ajustes, contas, ações)
    // desligar, reiniciar, suspender, bloquear e sair, achados pela busca do menu de apps
    QStringList fixados() const { return m_dbus ? m_dbus->fixados : QStringList(); }
    void porFixados(const QStringList &l) { if (!m_dbus || m_dbus->fixados == l) return; m_dbus->fixados = l; Q_EMIT fixadosMudaram(); }
    Q_INVOKABLE void sessao(const QString &o) const { Sair::fazer(o); }
    Q_INVOKABLE void esvaziarLixeira() const { QProcess::startDetached(QStringLiteral("athena-arquivos"), {QStringLiteral("--esvaziar")}); }      // pergunta antes, como no Arquivos
    Q_INVOKABLE void buscarTudo(const QString &t) const { QDBusMessage m = QDBusMessage::createMethodCall(QStringLiteral("org.kde.krunner"), QStringLiteral("/App"), QStringLiteral("org.kde.krunner.App"), QStringLiteral("query")); m << t; QDBusConnection::sessionBus().send(m); }
    Q_INVOKABLE void aliviar() { QTimer::singleShot(3000, this, [] { malloc_trim(0); }); }
    Q_INVOKABLE bool iconesEscuros() const { return QIcon::themeName().contains(QLatin1String("Grafite")); }

    // janela de camada: presa embaixo, acima das janelas, sem pegar o teclado
    Q_INVOKABLE void preparar(QQuickWindow *w, int reserva)
    {
        if (!w) return;
        if (auto *e = qmlEngine(w); e && !e->imageProvider(QStringLiteral("athena-app"))) {
            e->addImageProvider(QStringLiteral("athena-app"), new IconeApp);
            e->addImageProvider(QStringLiteral("athena-janela"), new ImagemJanela);
            e->addImageProvider(QStringLiteral("athena-fundo"), new FundoApps);
            e->addImageProvider(QStringLiteral("athena-data"), new DataMotion);
        }
        auto *c = LayerShellQt::Window::get(w);
        c->setLayer(LayerShellQt::Window::LayerTop);
        c->setAnchors(LayerShellQt::Window::AnchorBottom);
        c->setExclusiveZone(reserva);
        c->setKeyboardInteractivity(LayerShellQt::Window::KeyboardInteractivityNone);
        c->setScope(QStringLiteral("athena-doca"));
    }

    // menu de apps: tela inteira, por cima da barra, recebe o teclado (para a busca)
    Q_INVOKABLE void prepararApps(QQuickWindow *w)
    {
        if (!w) return;
        auto *c = LayerShellQt::Window::get(w);
        c->setLayer(LayerShellQt::Window::LayerTop);
        c->setAnchors(LayerShellQt::Window::Anchors(LayerShellQt::Window::AnchorTop | LayerShellQt::Window::AnchorBottom
                                                    | LayerShellQt::Window::AnchorLeft | LayerShellQt::Window::AnchorRight));
        c->setExclusiveZone(-1);
        c->setKeyboardInteractivity(LayerShellQt::Window::KeyboardInteractivityExclusive);
        c->setScope(QStringLiteral("athena-apps"));
    }

    // a doca fica por cima do menu de apps enquanto ele está aberto (como no desenho)
    Q_INVOKABLE void doca_porCima(QQuickWindow *w, bool sim)
    {
        if (w) LayerShellQt::Window::get(w)->setLayer(sim ? LayerShellQt::Window::LayerOverlay : LayerShellQt::Window::LayerTop);
    }

    // papel de parede atual da área de trabalho (arquivo da versão clara ou escura), lido da memória do plasmashell
    Q_INVOKABLE QString papelDeParede(bool escuro) const
    {
        QString img;
        if (containment() && containment()->corona()) {
            const auto conts = containment()->corona()->containments();
            for (Plasma::Containment *c : conts) {
                if (c->containmentType() != Plasma::Containment::Desktop || c->wallpaperPlugin() != QLatin1String("org.kde.image")) continue;
                img = c->config().group(QStringLiteral("Wallpaper")).group(QStringLiteral("org.kde.image")).group(QStringLiteral("General")).readEntry("Image");
                if (!img.isEmpty()) break;
            }
        }
        if (img.startsWith(QLatin1String("file://"))) img = QUrl(img).toLocalFile();
        if (img.isEmpty()) img = QStringLiteral("/usr/share/wallpapers/AthenaPoste/");
        if (QFileInfo(img).isDir()) {
            // pacote de papel de parede: a imagem do tamanho da tela, da pasta certa (clara ou escura)
            return imagemParaTela(img + (escuro && QDir(img + QStringLiteral("/contents/images_dark")).exists() ? QStringLiteral("/contents/images_dark") : QStringLiteral("/contents/images")));
        }
        return img;
    }

    // só a caixa da doca recebe clique, desfoque e saturação (blur 24 px + saturate 1.8 do desenho);
    // a sombra em volta deixa o clique passar para o que está atrás
    Q_INVOKABLE void forma(QQuickWindow *w, const QRectF &caixa, qreal raio)
    {
        if (!w) return;
        QPainterPath p;
        p.addRoundedRect(caixa, raio, raio);
        const QRegion r(p.toFillPolygon().toPolygon());
        w->setMask(r);
        KWindowEffects::enableBlurBehind(w, true, r);
        KWindowEffects::enableBackgroundContrast(w, true, 1.0, 1.0, 1.8, r);
    }

    QObject *miniaturas() const { return m_miniaturas; }

private:
    MotionsDBus *m_dbus = nullptr;
    Miniaturas *m_miniaturas = new Miniaturas(this);
    bool m_classico = false;
    QSet<QString> m_nomesClassicos;
    KConfigWatcher::Ptr m_vigia;
    QFileSystemWatcher m_lixeira;
    bool m_cheia = false;
};

K_PLUGIN_CLASS(Doca)

#include "doca.moc"
