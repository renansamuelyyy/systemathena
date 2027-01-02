/*
    Barra do topo da Athena OS: marca, app ativo, menu global, estado e relógio num só widget.
    A parte do menu global (abrir o QMenu do app, trocar de menu passando o mouse, setas do teclado)
    vem do widget appmenu do Plasma:
    SPDX-FileCopyrightText: 2016 Kai Uwe Broulik <kde@privat.broulik.de>
    SPDX-FileCopyrightText: 2026 Athena OS
    SPDX-License-Identifier: GPL-2.0-only OR GPL-3.0-only OR LicenseRef-KDE-Accepted-GPL
*/
#include <malloc.h>
#include <KConfigGroup>
#include <KConfigWatcher>
#include <KGlobalAccel>
#include <KPluginFactory>
#include <KSharedConfig>
#include <KWindowEffects>
#include <LayerShellQt/Window>
#include <KWindowSystem>
#include <Plasma/Applet>
#include <QAbstractItemModel>
#include <QAction>
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusMessage>
#include <QProcess>
#include "../../apps/comum/menus.h"
#include <QStandardPaths>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QKeyEvent>
#include <QMenu>
#include <QMouseEvent>
#include <QPainterPath>
#include <QPointer>
#include <QRegion>
#include <QQuickItem>
#include <QQuickWindow>
#include <QScreen>
#include <QTimer>
#include "../../apps/comum/delegado.h"
#include "busca.h"
#include "economia.h"
#include "gravacao.h"
#include "partilha.h"
#include "sair.h"
#include "senharede.h"
#include "receber.h"
#include "informacoes.h"
#include "fora.h"
#include "rede.h"
#include "removiveis.h"
#include "teclado.h"
#include "temperatura.h"
#include "uso.h"
#include <Plasma/Containment>
#include <Plasma/Corona>
#include <QDBusContext>
#include <QDBusServiceWatcher>
#include <QSet>
#include <QDir>
#include <QDateTime>
#include <QFile>
#include <QFileInfo>
#include <QImageReader>
#include <QUrl>
#include <pwd.h>
#include <unistd.h>

// pelo D-Bus da sessão (org.athena.Barra /org/athena/Barra): as Configurações avisam na hora que o papel de parede mudou
// (o Plasma só grava a configuração alguns segundos depois; sem o aviso a cor do texto da barra mudaria com atraso)
class BarraDBus : public QObject, protected QDBusContext
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.athena.Barra")
public:
    explicit BarraDBus(QObject *p) : QObject(p)
    {
        m_vigia.setConnection(QDBusConnection::sessionBus()); m_vigia.setWatchMode(QDBusServiceWatcher::WatchForUnregistration);
        connect(&m_vigia, &QDBusServiceWatcher::serviceUnregistered, this, [this](const QString &s) { m_vigia.removeWatchedService(s); m_segredos.remove(s); m_dialogos.remove(s); Q_EMIT dialogos(!m_dialogos.isEmpty()); if (m_olham.remove(s)) Q_EMIT olhar(!m_olham.isEmpty()); });
    }
    bool temDialogo() const { return !m_dialogos.isEmpty(); }
    bool comSegredo() const { return !m_segredos.isEmpty(); }
public Q_SLOTS:
    Q_SCRIPTABLE void PapelMudou(const QString &caminho) { Q_EMIT papel(caminho); }
    // aviso das teclas que o Plasma não mostra (tipo: camera-ligada, camera-desligada, print; texto: o caminho do print)
    Q_SCRIPTABLE void Indicador(const QString &tipo, const QString &texto) { Q_EMIT indicador(tipo, texto); }
    // F8 / Meta+P: escolher tela (abre; se já estiver aberta, passa para a próxima opção)
    Q_SCRIPTABLE void Telas() { Q_EMIT telas(); }
    // uma janela do sistema (abrir, salvar, senha…) vai aparecer: até ela sumir, a barra continua com o nome do app que a pediu
    Q_SCRIPTABLE void Dialogo() { if (!calledFromDBus()) return; const QString s = message().service(); m_dialogos.insert(s); m_vigia.addWatchedService(s); Q_EMIT dialogos(true); }
    Q_SCRIPTABLE void Segredo(bool sim) { if (!calledFromDBus()) return; const QString s = message().service(); if (sim && m_dialogos.contains(s)) m_segredos.insert(s); else m_segredos.remove(s); }      // uma senha pela metade
    // a tela de desligar quer saber que documentos têm mudanças sem salvar (a resposta vem pelo sinal SemSalvar, e de novo a cada mudança)
    Q_SCRIPTABLE void VigiarSemSalvar() { if (!calledFromDBus()) return; const QString s = message().service(); m_olham.insert(s); m_vigia.addWatchedService(s); Q_EMIT olhar(true); }
    Q_SCRIPTABLE void AtivarJanela(const QString &chave) { Q_EMIT ativar(chave); }
Q_SIGNALS:
    Q_SCRIPTABLE void SemSalvar(const QString &lista);
    Q_SCRIPTABLE void NoVazio();            // clicaram na área de trabalho, na barra ou na doca (a senha do Wi-Fi, ainda vazia, fecha com isso)
    void olhar(bool sim);
    void ativar(const QString &chave);
    void dialogos(bool abertos);
    void papel(const QString &caminho);
    void indicador(const QString &tipo, const QString &texto);
    void telas();
private:
    QDBusServiceWatcher m_vigia; QSet<QString> m_dialogos, m_segredos, m_olham;
};

// a busca responde no lugar do KRunner (org.kde.krunner): quem já chamava por ele (digitar na área de trabalho, outros apps) abre a da Athena
class BuscaDBus : public QObject
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.kde.krunner.App")
public:
    using QObject::QObject;
public Q_SLOTS:
    Q_SCRIPTABLE void display() { Q_EMIT abrir(QString()); }
    Q_SCRIPTABLE void toggleDisplay() { Q_EMIT alternar(); }
    Q_SCRIPTABLE void displaySingleRunner(const QString &) { Q_EMIT abrir(QString()); }
    Q_SCRIPTABLE void displayWithClipboardContents() { Q_EMIT abrir(QGuiApplication::clipboard()->text(QClipboard::Selection).simplified().left(200)); }
    Q_SCRIPTABLE void query(const QString &t) { Q_EMIT digitado(t); }
    Q_SCRIPTABLE void querySingleRunner(const QString &, const QString &t) { Q_EMIT abrir(t); }
Q_SIGNALS:
    void abrir(const QString &texto);
    void alternar();
    void digitado(const QString &texto);
};

class Barra : public Plasma::Applet
{
    Q_OBJECT
    Q_PROPERTY(QAbstractItemModel *model MEMBER m_model NOTIFY modelChanged)
    Q_PROPERTY(int currentIndex READ currentIndex NOTIFY currentIndexChanged)
    Q_PROPERTY(QQuickItem *buttonGrid MEMBER m_grade NOTIFY buttonGridChanged)
    // distância entre a borda de baixo da barra e o menu que abre
    Q_PROPERTY(int folgaMenu MEMBER m_folga NOTIFY folgaMenuChanged)
    // câmera e microfone em uso (o ponto verde e o laranja ao lado do Wi-Fi)
    Q_PROPERTY(QObject *uso READ uso CONSTANT)
    // temperatura (processador e placa de vídeo), aparelhos para ejetar e layout do teclado
    Q_PROPERTY(QObject *temperatura READ temperatura CONSTANT)
    Q_PROPERTY(QObject *removiveis READ removiveis CONSTANT)
    Q_PROPERTY(QObject *teclado READ teclado CONSTANT)
    // Wi-Fi, cabo, desligado, sem internet: o símbolo da rede
    Q_PROPERTY(QObject *rede READ rede CONSTANT)
    // gravar a tela (Meta+Shift+R): o ponto vermelho com o tempo e o menu dele
    Q_PROPERTY(QObject *gravacao READ gravacao CONSTANT)
    Q_PROPERTY(QObject *partilha READ partilha CONSTANT)
    Q_PROPERTY(QObject *senhaRede READ senhaRede CONSTANT)
    // o papel de parede é escuro atrás da barra: no tema claro, texto e ícones ficam brancos (como no macOS)
    Q_PROPERTY(bool topoEscuro READ topoEscuro NOTIFY topoMudou)
    // cor de destaque escolhida em Configurações › Aparência
    Q_PROPERTY(QColor acento READ acento NOTIFY acentoMudou)
    // o que a pessoa não quer ver na barra (Configurações › Doca e área de trabalho): temperatura busca ejetar teclado data
    Q_PROPERTY(QStringList esconder READ esconder NOTIFY esconderMudou)
    Q_PROPERTY(bool dialogoAberto MEMBER m_dialogo NOTIFY dialogoMudou)
    Q_PROPERTY(bool vigiarJanelas MEMBER m_olhar NOTIFY olharMudou)

public:
    Barra(QObject *parent, const KPluginMetaData &data, const QVariantList &args)
        : Plasma::Applet(parent, data, args)
    {
        // avisa os apps que existe menu global (eles escondem a barra de menus da própria janela)
        registrar(true);
        m_uso = new UsoCameraMic(this);
        new TrocaPropriedades(this);
        auto *fora = new ClicarFora(this);
        EstiloMenus::ligar();
        new EconomiaSozinha(this);
        m_temp = new Temperatura(this);
        m_remov = new Removiveis(this);
        m_tecl = new Teclado(this);
        m_grav = new GravacaoTela(this);
        m_partilha = new PartilhaTela(this);
        m_senhaRede = new SenhaRede(this);
        auto *cartoes = new CartaoBt(this); new AgenteBt(cartoes, this); new RecebeBt(cartoes, this); new LembraBt(this);
        m_rede = new Rede(this);
        // papel de parede trocado (Configurações ou botão direito na área de trabalho): o Plasma grava a configuração
        auto *dbus = new BarraDBus(this);
        connect(dbus, &BarraDBus::papel, this, [this](const QString &c) { m_papelAvisado = c; medirTopo(); });
        connect(dbus, &BarraDBus::dialogos, this, [this](bool a) { if (a != m_dialogo) { m_dialogo = a; Q_EMIT dialogoMudou(); } });
        connect(dbus, &BarraDBus::olhar, this, [this](bool a) { if (a != m_olhar) { m_olhar = a; Q_EMIT olharMudou(); } });
        connect(dbus, &BarraDBus::ativar, this, &Barra::ativarJanela);
        connect(this, &Barra::semSalvar, dbus, &BarraDBus::SemSalvar);
        fora->noVazio = [dbus] { if (dbus->temDialogo()) Q_EMIT dbus->NoVazio(); };
        connect(dbus, &BarraDBus::telas, this, [this] { Q_EMIT pedirTelas(); });
        connect(dbus, &BarraDBus::indicador, this, [this](const QString &t, const QString &x) { Q_EMIT indicadorTexto(t, x); });
        // avisos de som, brilho, touchpad e teclado: o próprio Plasma (org.kde.osdService) avisa; o desenho é o da Athena
        QDBusConnection::sessionBus().connect(QString(), QStringLiteral("/org/kde/osdService"), QStringLiteral("org.kde.osdService"),
                                              QStringLiteral("osdProgress"), this, SLOT(osdProgresso(QString, int, int, QString)));
        QDBusConnection::sessionBus().connect(QString(), QStringLiteral("/org/kde/osdService"), QStringLiteral("org.kde.osdService"),
                                              QStringLiteral("osdText"), this, SLOT(osdTexto(QString, QString)));
        if (QDBusConnection::sessionBus().registerObject(QStringLiteral("/org/athena/Barra"), dbus, QDBusConnection::ExportScriptableSlots | QDBusConnection::ExportScriptableSignals))
            QDBusConnection::sessionBus().registerService(QStringLiteral("org.athena.Barra"));
        // Busca (Alt+Espaço): uma só, na primeira barra
        auto *b = new BuscaDBus(this);
        connect(b, &BuscaDBus::abrir, this, &Barra::pedirBusca);
        connect(b, &BuscaDBus::alternar, this, &Barra::alternarBusca);
        // (digitar na área de trabalho: com uma senha pela metade na tela, as letras não vão parar na busca, à vista de todos)
        connect(b, &BuscaDBus::digitado, this, [this, dbus](const QString &t) { if (!dbus->comSegredo()) pedirBusca(t); });
        if (QDBusConnection::sessionBus().registerObject(QStringLiteral("/App"), b, QDBusConnection::ExportScriptableSlots)) {
            QDBusConnection::sessionBus().registerService(QStringLiteral("org.kde.krunner"));
            auto *atalho = new QAction(QStringLiteral("Buscar"), this);
            atalho->setObjectName(QStringLiteral("athena-busca"));
            const QList<QKeySequence> teclas{QKeySequence(Qt::ALT | Qt::Key_Space), QKeySequence(Qt::ALT | Qt::Key_F2), QKeySequence(Qt::Key_Search)};
            KGlobalAccel::self()->setGlobalShortcut(atalho, teclas);
            // conta que já usou o KRunner: as teclas ainda eram dele no primeiro login. Uma vez só, passa para a busca
            // (depois vale o que a pessoa escolher nas Configurações, inclusive nenhuma)
            KConfigGroup g(KSharedConfig::openConfig(QStringLiteral("athenarc")), QStringLiteral("Busca"));
            if (!g.readEntry("atalhoPosto", false)) {
                KGlobalAccel::self()->setShortcut(atalho, teclas, KGlobalAccel::NoAutoloading);
                g.writeEntry("atalhoPosto", true); g.sync();
            }
            connect(atalho, &QAction::triggered, this, &Barra::alternarBusca);
        }
        Delegado::instalar();           // já existe, abrir com, deu erro: na área de trabalho também são as janelas da Athena
        lerAcento(); lerAviao(); lerEsconder();
        connect(m_rede, &Rede::aviaoAcabou, this, [] {
            KConfigGroup g(KSharedConfig::openConfig(QStringLiteral("athenarc")), QStringLiteral("Rede"));
            g.writeEntry("Aviao", false, KConfig::Persistent | KConfig::Notify); g.sync();
        });
        m_rc = KConfigWatcher::create(KSharedConfig::openConfig(QStringLiteral("athenarc")));
        connect(m_rc.data(), &KConfigWatcher::configChanged, this, [this](const KConfigGroup &g) { if (g.name() == QLatin1String("Aparencia")) lerAcento(); else if (g.name() == QLatin1String("Rede")) lerAviao(); else if (g.name() == QLatin1String("Barra")) lerEsconder(); });
        QTimer::singleShot(0, this, &Barra::ligarAoPapel);
        QTimer::singleShot(3000, this, &Barra::ligarAoPapel);   // as áreas de trabalho podem chegar depois da barra
        connect(this, &Applet::destroyedChanged, this, [](bool destruido) { registrar(!destruido); });
    }
    ~Barra() override = default;

    int currentIndex() const { return m_atual; }
    QObject *uso() const { return m_uso; }
    QObject *temperatura() const { return m_temp; }
    QObject *removiveis() const { return m_remov; }
    QObject *teclado() const { return m_tecl; }
    QObject *gravacao() const { return m_grav; }
    QObject *partilha() const { return m_partilha; }
    QObject *senhaRede() const { return m_senhaRede; }
    QObject *rede() const { return m_rede; }
    bool topoEscuro() const { return m_topoEscuro; }
    QColor acento() const { return m_acento; }
    QStringList esconder() const { return m_esconder; }
    // bloquear | suspender | reiniciar | desligar | sair | tudo (a tela de desligar, sem nada escolhido)
    Q_INVOKABLE void aliviar() { QTimer::singleShot(3000, this, [] { malloc_trim(0); }); }       // devolve ao sistema o que um painel fechado deixou
    Q_INVOKABLE void sessao(const QString &o) const { Sair::fazer(o); }
    // o alto da Central: quem está usando, a foto e há quanto tempo o computador está ligado
    Q_INVOKABLE QVariantMap pessoa() const
    {
        QString nome; if (const passwd *u = getpwuid(getuid())) { nome = QString::fromUtf8(u->pw_gecos).section(QLatin1Char(','), 0, 0).trimmed(); if (nome.isEmpty()) nome = QString::fromUtf8(u->pw_name); }
        QString foto; for (const QString &f : {QDir::homePath() + QStringLiteral("/.face.icon"), QDir::homePath() + QStringLiteral("/.face"), QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + QStringLiteral("/athena/foto-conta.png")}) if (QFileInfo(f).size() > 0) { foto = QUrl::fromLocalFile(QFileInfo(f).canonicalFilePath()).toString() + QLatin1Char('#') + QString::number(QFileInfo(f).lastModified().toSecsSinceEpoch()); break; }
        QFile f(QStringLiteral("/proc/uptime")); const int min = f.open(QIODevice::ReadOnly) ? int(f.readAll().split(' ').value(0).toDouble() / 60) : 0; const int d = min / 1440, h = min / 60 % 24, m = min % 60;
        const QString ha = d > 0 ? QStringLiteral("%1 %2").arg(d).arg(d == 1 ? QStringLiteral("dia") : QStringLiteral("dias")) + (h ? QStringLiteral(" e %1 h").arg(h) : QString()) : h > 0 ? QStringLiteral("%1 h").arg(h) + (m ? QStringLiteral(" %1 min").arg(m) : QString()) : m > 0 ? QStringLiteral("%1 min").arg(m) : QString();
        return {{QStringLiteral("nome"), nome}, {QStringLiteral("foto"), foto}, {QStringLiteral("ligado"), ha.isEmpty() ? QStringLiteral("Ligado agora há pouco") : QStringLiteral("Ligado há ") + ha}};
    }
    // o motor da busca: criado quando ela é aberta pela primeira vez
    Q_INVOKABLE QObject *motorDaBusca() { if (!m_busca) m_busca = new Busca(this); return m_busca; }

    Q_INVOKABLE void trigger(QQuickItem *ctx, int idx)
    {
        if (m_atual == idx || !m_model || !ctx || !ctx->window() || !ctx->window()->screen()) return;
        QAction *acao = m_model->data(m_model->index(idx, 0), Qt::UserRole + 2).value<QAction *>();   // AppMenuModel::ActionRole
        QMenu *menu = acao ? acao->menu() : nullptr;
        if (!menu) {
            if (acao) acao->trigger();
            return;
        }
        QTimer::singleShot(0, ctx, [ctx]() {
            if (ctx && ctx->window() && ctx->window()->mouseGrabberItem()) ctx->window()->mouseGrabberItem()->ungrabMouse();
        });
        const QRect geo = ctx->window()->screen()->availableVirtualGeometry();
        QPoint pos = ctx->window()->mapToGlobal(ctx->mapToScene(QPointF(0, 0)).toPoint());
        pos.setY(ctx->window()->mapToGlobal(QPoint(0, 0)).y() + ctx->window()->height() + m_folga);
        menu->adjustSize();
        pos = QPoint(qBound(geo.x(), pos.x(), geo.x() + geo.width() - menu->width()), qBound(geo.y(), pos.y(), geo.y() + geo.height() - menu->height()));
        menu->installEventFilter(this);
        menu->winId();
        menu->windowHandle()->setTransientParent(ctx->window());
        if (!KWindowSystem::isPlatformWayland()) menu->popup(pos);
        QMenu *antigo = m_menu;
        m_menu = menu;
        if (antigo && antigo != menu) {
            disconnect(antigo, &QMenu::aboutToHide, this, &Barra::fechou);
            antigo->hide();
            if (antigo->windowHandle()) antigo->windowHandle()->destroy();
        }
        if (KWindowSystem::isPlatformWayland()) menu->popup(pos);
        definirAtual(idx);
        connect(menu, &QMenu::aboutToHide, this, &Barra::fechou, Qt::UniqueConnection);
    }

    // janelas da barra (Central, calendário): só a caixa arredondada recebe clique, desfoque e saturação
    Q_INVOKABLE void forma(QQuickWindow *w, const QRectF &caixa, qreal raio, qreal saturacao)
    {
        if (!w) return;
        QPainterPath p;
        p.addRoundedRect(caixa, raio, raio);
        const QRegion r(p.toFillPolygon().toPolygon());
        w->setMask(r);
        KWindowEffects::enableBlurBehind(w, true, r);
        KWindowEffects::enableBackgroundContrast(w, true, 1.0, 1.0, saturacao, r);
    }

    // avisos: camada do Wayland no canto de cima à direita, sem pegar o teclado
    Q_INVOKABLE void prepararAvisos(QQuickWindow *w)
    {
        if (!w) return;
        auto *c = LayerShellQt::Window::get(w);
        c->setLayer(LayerShellQt::Window::LayerTop);
        c->setAnchors(LayerShellQt::Window::Anchors(LayerShellQt::Window::AnchorTop | LayerShellQt::Window::AnchorRight));
        c->setExclusiveZone(-1);
        c->setKeyboardInteractivity(LayerShellQt::Window::KeyboardInteractivityNone);
        c->setScope(QStringLiteral("athena-avisos"));
    }
    // aviso das teclas (som, brilho...): camada por cima de tudo, no canto de cima à direita, sem pegar o teclado nem o mouse
    Q_INVOKABLE void prepararIndicador(QQuickWindow *w)
    {
        if (!w) return;
        auto *c = LayerShellQt::Window::get(w);
        c->setLayer(LayerShellQt::Window::LayerOverlay);
        c->setAnchors(LayerShellQt::Window::Anchors(LayerShellQt::Window::AnchorTop | LayerShellQt::Window::AnchorRight));
        c->setExclusiveZone(-1);
        c->setKeyboardInteractivity(LayerShellQt::Window::KeyboardInteractivityNone);
        c->setScope(QStringLiteral("athena-indicador"));
    }
    // só o desfoque na caixa; nenhum clique (o aviso não atrapalha o que está embaixo)
    Q_INVOKABLE void formaSemToque(QQuickWindow *w, const QRectF &caixa, qreal raio)
    {
        if (!w) return;
        QPainterPath p;
        p.addRoundedRect(caixa, raio, raio);
        const QRegion r(p.toFillPolygon().toPolygon());
        w->setMask(QRegion(-1, -1, 1, 1));
        KWindowEffects::enableBlurBehind(w, true, r);
        KWindowEffects::enableBackgroundContrast(w, true, 1.0, 1.0, 1.6, r);
    }
    // vários cartões: desfoque exatamente nos cantos arredondados; clique numa área 8 px maior (botão de fechar no canto)
    Q_INVOKABLE void formaVarias(QQuickWindow *w, const QVariantList &caixas, qreal raio)
    {
        if (!w) return;
        QRegion vidro, toque;
        for (const QVariant &v : caixas) {
            const QRectF r = v.toRectF();
            QPainterPath p;
            p.addRoundedRect(r, raio, raio);
            vidro += QRegion(p.toFillPolygon().toPolygon());
            toque += r.adjusted(-8, -8, 8, 8).toAlignedRect();
        }
        w->setMask(toque.isEmpty() ? QRegion(0, 0, 1, 1) : toque);
        KWindowEffects::enableBlurBehind(w, true, vidro);
        KWindowEffects::enableBackgroundContrast(w, true, 1.0, 1.0, 1.9, vidro);
    }

    // claro ↔ escuro: esquema de cores e a variante dos ícones (Vidro ou Plano); o papel de parede troca sozinho
    Q_INVOKABLE void alternarTema()
    {
        KSharedConfig::Ptr g = KSharedConfig::openConfig(QStringLiteral("kdeglobals"));
        g->reparseConfiguration();
        const bool escuro = KConfigGroup(g, QStringLiteral("General")).readEntry("ColorScheme") == QLatin1String("AthenaEscuro");
        const QString icones = KConfigGroup(g, QStringLiteral("Icons")).readEntry("Theme", QStringLiteral("Athena"));
        const bool plano = icones.startsWith(QLatin1String("AthenaPlano"));
        const QString novosIcones = plano ? (escuro ? QStringLiteral("AthenaPlano") : QStringLiteral("AthenaPlanoEscuro"))
                                          : (escuro ? QStringLiteral("Athena") : QStringLiteral("AthenaEscuro"));
        QProcess::startDetached(QStringLiteral("plasma-apply-colorscheme"), {escuro ? QStringLiteral("AthenaClaro") : QStringLiteral("AthenaEscuro")});
        QProcess::startDetached(QStringLiteral("/usr/lib/x86_64-linux-gnu/libexec/plasma-changeicons"), {novosIcones});
    }

    // Luz noturna do KWin ligada/desligada na hora (modo constante; horários ficam nas Configurações)
    // telas ligadas (kscreen-doctor): nome, se é a do notebook, ligada, largura lógica e o nome para mostrar
    // SOMENTE TESTE: com o arquivo athena-telas-demo na pasta de execução, finge um notebook com uma TV no HDMI
    static QString arquivoDemo() { return QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation) + QStringLiteral("/athena-telas-demo"); }
    Q_INVOKABLE QVariantList saidas() const
    {
        if (QFile::exists(arquivoDemo()))
            return {QVariantMap{{QStringLiteral("nome"), QStringLiteral("eDP-1")}, {QStringLiteral("interna"), true}, {QStringLiteral("ligada"), true},
                                {QStringLiteral("largura"), 1920}, {QStringLiteral("conexao"), QStringLiteral("eDP-1")}},
                    QVariantMap{{QStringLiteral("nome"), QStringLiteral("HDMI-A-1")}, {QStringLiteral("interna"), false}, {QStringLiteral("ligada"), true},
                                {QStringLiteral("largura"), 1920}, {QStringLiteral("conexao"), QStringLiteral("TV · HDMI")}}};
        QProcess p;
        p.start(QStringLiteral("kscreen-doctor"), {QStringLiteral("-j")});
        if (!p.waitForFinished(3000)) return {};
        const QJsonArray l = QJsonDocument::fromJson(p.readAllStandardOutput()).object().value(QStringLiteral("outputs")).toArray();
        QVariantList r;
        for (const QJsonValue &v : l) {
            const QJsonObject o = v.toObject();
            if (!o.value(QStringLiteral("connected")).toBool()) continue;
            const QString nome = o.value(QStringLiteral("name")).toString();
            const QJsonValue tipo = o.value(QStringLiteral("type"));
            const bool interna = nome.startsWith(QLatin1String("eDP")) || nome.startsWith(QLatin1String("LVDS")) || nome.startsWith(QLatin1String("DSI"))
                                 || tipo.toString() == QLatin1String("Panel") || (tipo.isDouble() && tipo.toInt() == 7);
            // largura lógica do modo atual
            int larg = 0;
            const QString atual = o.value(QStringLiteral("currentModeId")).toString();
            for (const QJsonValue &m : o.value(QStringLiteral("modes")).toArray())
                if (m.toObject().value(QStringLiteral("id")).toString() == atual)
                    larg = m.toObject().value(QStringLiteral("size")).toObject().value(QStringLiteral("width")).toInt();
            const double escala = o.value(QStringLiteral("scale")).toDouble(1.0);
            if (escala > 0) larg = int(larg / escala);
            QString mostrar = nome.startsWith(QLatin1String("HDMI")) ? QStringLiteral("HDMI") : nome.startsWith(QLatin1String("DP")) ? QStringLiteral("DisplayPort")
                            : nome.startsWith(QLatin1String("USB")) ? QStringLiteral("USB-C") : nome;
            r << QVariantMap{{QStringLiteral("nome"), nome}, {QStringLiteral("interna"), interna},
                             {QStringLiteral("ligada"), o.value(QStringLiteral("enabled")).toBool()}, {QStringLiteral("largura"), larg},
                             {QStringLiteral("conexao"), mostrar}};
        }
        return r;
    }
    // modo: "so" (só esta tela), "duplicar", "estender", "outra" (só a outra tela)
    Q_INVOKABLE void aplicarTelas(const QString &modo)
    {
        if (QFile::exists(arquivoDemo())) {   // SOMENTE TESTE: anota a escolha em vez de mexer nas telas
            QFile f(arquivoDemo()); if (f.open(QIODevice::WriteOnly)) f.write(modo.toUtf8());
            return;
        }
        const QVariantList l = saidas();
        QString interna, externa; int largInterna = 1920;
        for (const QVariant &v : l) {
            const QVariantMap m = v.toMap();
            if (m.value(QStringLiteral("interna")).toBool() && interna.isEmpty()) { interna = m.value(QStringLiteral("nome")).toString(); largInterna = qMax(1, m.value(QStringLiteral("largura")).toInt()); }
            else if (!m.value(QStringLiteral("interna")).toBool() && externa.isEmpty()) externa = m.value(QStringLiteral("nome")).toString();
        }
        if (interna.isEmpty() && l.size() >= 2) { interna = l[0].toMap().value(QStringLiteral("nome")).toString(); externa = l[1].toMap().value(QStringLiteral("nome")).toString(); }
        if (interna.isEmpty() || externa.isEmpty()) return;
        const QString i = QStringLiteral("output.") + interna, e = QStringLiteral("output.") + externa;
        QStringList a;
        if (modo == QLatin1String("so")) a = {i + QStringLiteral(".enable"), e + QStringLiteral(".disable")};
        else if (modo == QLatin1String("outra")) a = {e + QStringLiteral(".enable"), i + QStringLiteral(".disable")};
        else if (modo == QLatin1String("estender")) a = {i + QStringLiteral(".enable"), e + QStringLiteral(".enable"), i + QStringLiteral(".position.0,0"),
                                                       e + QStringLiteral(".position.%1,0").arg(largInterna)};
        else if (modo == QLatin1String("duplicar")) {
            // espelhar (Plasma 6.1 em diante); se o kscreen-doctor não souber, as duas no mesmo lugar mostram o mesmo
            QProcess p;
            p.start(QStringLiteral("kscreen-doctor"), {i + QStringLiteral(".enable"), e + QStringLiteral(".enable"), e + QStringLiteral(".mirror.") + interna});
            if (p.waitForFinished(5000) && p.exitCode() == 0) return;
            a = {i + QStringLiteral(".enable"), e + QStringLiteral(".enable"), i + QStringLiteral(".position.0,0"), e + QStringLiteral(".position.0,0")};
        }
        if (!a.isEmpty()) QProcess::startDetached(QStringLiteral("kscreen-doctor"), a);
    }
    // a janela de escolher tela pega o teclado (setas, Enter, Esc, F8) enquanto está aberta
    Q_INVOKABLE void prepararTelas(QQuickWindow *w)
    {
        if (!w) return;
        auto *c = LayerShellQt::Window::get(w);
        c->setLayer(LayerShellQt::Window::LayerOverlay);
        c->setAnchors(LayerShellQt::Window::Anchors());
        c->setExclusiveZone(-1);
        c->setKeyboardInteractivity(LayerShellQt::Window::KeyboardInteractivityExclusive);
        c->setScope(QStringLiteral("athena-telas"));
    }

    Q_INVOKABLE void alternarLuzNoturna()
    {
        KSharedConfig::Ptr k = KSharedConfig::openConfig(QStringLiteral("kwinrc"));
        k->reparseConfiguration();
        luzNoturna(!k->group(QStringLiteral("NightColor")).readEntry("Active", false));
    }

    // busca: tela inteira, por cima de tudo, com o teclado
    Q_INVOKABLE void prepararBusca(QQuickWindow *w)
    {
        if (!w) return;
        if (w->screen()) w->resize(w->screen()->size());
        auto *c = LayerShellQt::Window::get(w);
        c->setLayer(LayerShellQt::Window::LayerOverlay);
        c->setAnchors(LayerShellQt::Window::Anchors(LayerShellQt::Window::AnchorTop | LayerShellQt::Window::AnchorBottom | LayerShellQt::Window::AnchorLeft | LayerShellQt::Window::AnchorRight));
        c->setExclusiveZone(-1);
        c->setKeyboardInteractivity(LayerShellQt::Window::KeyboardInteractivityExclusive);
        c->setScope(QStringLiteral("athena-busca"));
    }
    // vidro só na caixa e nas sugestões (x e largura de cada uma, dentro da fileira)
    Q_INVOKABLE void formaBusca(QQuickWindow *w, const QRectF &caixa, qreal raio, const QRectF &fileira, qreal raio2, const QVariantList &larguras)
    {
        if (!w) return;
        QPainterPath p;
        p.addRoundedRect(caixa, raio, raio);
        QRegion r(p.toFillPolygon().toPolygon());
        for (int i = 0; i + 1 < larguras.size(); i += 2) {
            QPainterPath q;
            q.addRoundedRect(QRectF(fileira.x() + larguras[i].toReal(), fileira.y(), larguras[i + 1].toReal(), fileira.height()), raio2, raio2);
            r += QRegion(q.toFillPolygon().toPolygon());
        }
        KWindowEffects::enableBlurBehind(w, true, r);
        KWindowEffects::enableBackgroundContrast(w, true, 1.0, 1.0, 1.6, r);
    }

    Q_INVOKABLE void luzNoturna(bool ligar)
    {
        KSharedConfig::Ptr k = KSharedConfig::openConfig(QStringLiteral("kwinrc"));
        KConfigGroup g(k, QStringLiteral("NightColor"));
        g.writeEntry("Active", ligar);
        if (ligar && !g.hasKey("Mode")) g.writeEntry("Mode", QStringLiteral("Constant"));
        k->sync();
        QDBusConnection::sessionBus().call(QDBusMessage::createMethodCall(QStringLiteral("org.kde.KWin"), QStringLiteral("/KWin"),
                                                                          QStringLiteral("org.kde.KWin"), QStringLiteral("reconfigure")), QDBus::NoBlock);
    }

public Q_SLOTS:
    void osdProgresso(const QString &icone, int valor, int maximo, const QString &texto) { Q_EMIT indicadorNivel(icone, valor, maximo, texto); }
    void osdTexto(const QString &icone, const QString &texto) { Q_EMIT indicadorTexto(icone, texto); }

Q_SIGNALS:
    void indicadorNivel(const QString &icone, int valor, int maximo, const QString &texto);
    void indicadorTexto(const QString &icone, const QString &texto);
    void pedirTelas();
    void pedirBusca(const QString &texto);
    void alternarBusca();
    void acentoMudou();
    void esconderMudou();
    void dialogoMudou();
    void olharMudou();
    void ativarJanela(const QString &chave);
    void semSalvar(const QString &lista);
    void modelChanged();
    void currentIndexChanged();
    void buttonGridChanged();
    void folgaMenuChanged();
    void requestActivateIndex(int index);
    void topoMudou();

protected:
    bool eventFilter(QObject *obj, QEvent *ev) override
    {
        auto *menu = qobject_cast<QMenu *>(obj);
        if (!menu) return false;
        if (ev->type() == QEvent::KeyPress) {
            auto *e = static_cast<QKeyEvent *>(ev);
            if (e->key() == Qt::Key_Left) {
                Q_EMIT requestActivateIndex(m_atual - 1);
                return true;
            }
            if (e->key() == Qt::Key_Right) {
                if (menu->activeAction() && menu->activeAction()->menu()) return false;
                Q_EMIT requestActivateIndex(m_atual + 1);
                return true;
            }
        } else if (ev->type() == QEvent::MouseMove && m_grade && m_grade->window()) {
            auto *e = static_cast<QMouseEvent *>(ev);
            const QPointF local = m_grade->mapFromScene(m_grade->window()->mapFromGlobal(e->globalPosition()));
            if (QQuickItem *item = m_grade->childAt(local.x(), local.y())) {
                bool ok = false;
                const int i = item->property("buttonIndex").toInt(&ok);
                if (ok) Q_EMIT requestActivateIndex(i);
            }
        }
        return false;
    }

private:
    void lerEsconder()
    {
        KSharedConfig::Ptr a = KSharedConfig::openConfig(QStringLiteral("athenarc")); a->reparseConfiguration();
        const QStringList l = a->group(QStringLiteral("Barra")).readEntry("Esconder", QStringList()); if (l != m_esconder) { m_esconder = l; Q_EMIT esconderMudou(); }
    }
    void lerAviao()
    {
        KSharedConfig::Ptr a = KSharedConfig::openConfig(QStringLiteral("athenarc"));
        a->reparseConfiguration();
        m_rede->definirAviao(a->group(QStringLiteral("Rede")).readEntry("Aviao", false));
    }
    void lerAcento()
    {
        KSharedConfig::Ptr a = KSharedConfig::openConfig(QStringLiteral("athenarc"));
        a->reparseConfiguration();
        const QColor c(a->group(QStringLiteral("Aparencia")).readEntry("Destaque", QStringLiteral("#3478F6")));
        const QColor n = c.isValid() ? c : QColor(0x34, 0x78, 0xF6);
        if (n != m_acento) { m_acento = n; Q_EMIT acentoMudou(); }
    }
    KConfigWatcher::Ptr m_rc;
    bool m_dialogo = false, m_olhar = false; QColor m_acento{0x34, 0x78, 0xF6};
    Busca *m_busca = nullptr; QStringList m_esconder;
    void ligarAoPapel()
    {
        if (!containment() || !containment()->corona()) return;
        Plasma::Corona *c = containment()->corona();
        if (m_corona != c) {
            m_corona = c;
            // o aviso chega antes de o papel novo estar gravado: mede um instante depois
            m_esperaPapel.setSingleShot(true);
            m_esperaPapel.setInterval(1200);
            connect(&m_esperaPapel, &QTimer::timeout, this, &Barra::medirTopo, Qt::UniqueConnection);
            connect(c, &Plasma::Corona::configSynced, this, [this] { m_papelAvisado.clear(); m_esperaPapel.start(); }, Qt::UniqueConnection);
            const auto conts = c->containments();
            for (Plasma::Containment *k : conts)
                connect(k, &Plasma::Containment::wallpaperPluginChanged, &m_esperaPapel, qOverload<>(&QTimer::start), Qt::UniqueConnection);
        }
        // segurar o dedo na barra ou na doca abria o editor de painéis do KDE, com "Excluir painel" à mão
        for (Plasma::Containment *k : c->containments()) {
            if (k->containmentType() != Plasma::Containment::Type::Panel) continue;
            QAction *a = k->internalAction(QStringLiteral("configure")); if (!a || a->property("athenaFora").toBool()) continue;
            a->setProperty("athenaFora", true); a->setEnabled(false); a->setVisible(false);
            connect(a, &QAction::enabledChanged, a, [a](bool sim) { if (sim) a->setEnabled(false); });
        }
        medirTopo();
    }
    // imagem (versão clara) do papel de parede da tela da barra
    QString papelClaro()
    {
        QString img;
        // o caminho que as Configurações avisaram vale até o Plasma gravar a configuração com ele
        if (!m_papelAvisado.isEmpty()) img = m_papelAvisado;
        else if (containment() && containment()->corona()) {
            const int tela = containment()->screen();
            const auto conts = containment()->corona()->containments();
            for (Plasma::Containment *c : conts) {
                if (c->containmentType() != Plasma::Containment::Desktop || (tela >= 0 && c->screen() != tela)) continue;
                const KConfigGroup g = c->config().group(QStringLiteral("Wallpaper")).group(c->wallpaperPlugin()).group(QStringLiteral("General"));
                img = c->wallpaperPlugin() == QLatin1String("org.athena.vivo") ? g.readEntry("Pacote", QStringLiteral("/usr/share/wallpapers/AthenaHorizonte"))
                                                                               : g.readEntry("Image", QString());
                if (!img.isEmpty()) break;
            }
        }
        if (img.startsWith(QLatin1String("file://"))) img = QUrl(img).toLocalFile();
        if (img.isEmpty()) img = QStringLiteral("/usr/share/wallpapers/AthenaPoste/");
        if (QFileInfo(img).isDir()) {
            // a miniatura do pacote (400 px, versão clara) basta para a média e abre na hora, mesmo de um papel 8K
            if (QFile::exists(img + QStringLiteral("/contents/screenshot.jpg"))) return img + QStringLiteral("/contents/screenshot.jpg");
            const auto lista = QDir(img + QStringLiteral("/contents/images")).entryInfoList(QDir::Files, QDir::Size | QDir::Reversed);
            return lista.isEmpty() ? QString() : lista.first().absoluteFilePath();
        }
        return img;
    }
    // claridade média da faixa de 30 px do topo, com o papel "preenchendo" a tela (cortado no centro, como o Plasma faz)
    void medirTopo()
    {
        const QString arq = papelClaro();
        // o Plasma grava a configuração por muitos motivos: só mede de novo se o papel mudou
        const QString chave = arq + QLatin1Char('|') + QString::number(QFileInfo(arq).lastModified().toMSecsSinceEpoch());
        if (chave == m_ultimoPapel) return;
        m_ultimoPapel = chave;
        QImageReader r(arq);
        const QSize org = r.size();
        bool escuro = m_topoEscuro;
        if (org.isValid() && !org.isEmpty()) {
            QSizeF tela(1920, 1080);
            if (containment() && containment()->corona() && containment()->screen() >= 0) {
                const QRect g = containment()->corona()->screenGeometry(containment()->screen());
                if (g.isValid()) tela = g.size();
            }
            // lê pequeno (o decodificador de JPEG já reduz ao abrir): 480 px de largura bastam para a média
            const double k = qMin(1.0, 480.0 / org.width());
            r.setScaledSize((QSizeF(org) * k).toSize());
            const QImage img = r.read().convertToFormat(QImage::Format_RGB32);
            if (!img.isNull()) {
                const double esc = qMax(tela.width() / img.width(), tela.height() / img.height());
                const double visH = tela.height() / esc, visW = tela.width() / esc;
                const double y0 = (img.height() - visH) / 2, x0 = (img.width() - visW) / 2;
                const int y1 = qBound(1, qRound(y0 + 30 / esc), img.height());
                double soma = 0; int n = 0;
                for (int y = qMax(0, qRound(y0)); y < y1; ++y) {
                    const QRgb *l = reinterpret_cast<const QRgb *>(img.constScanLine(y));
                    for (int x = qMax(0, qRound(x0)); x < qMin(img.width(), qRound(x0 + visW)); ++x) {
                        soma += 0.2126 * qRed(l[x]) + 0.7152 * qGreen(l[x]) + 0.0722 * qBlue(l[x]);
                        ++n;
                    }
                }
                // a faixa clareia 8% (rgba(255,255,255,.08)); texto preto só se o fundo ficar claro de verdade
                if (n > 0) {
                    const double media = (soma / n) * 0.92 + 255 * 0.08;
                    escuro = media < 150;
                    qWarning() << "athena-barra: topo do papel" << arq << "claridade" << qRound(media) << (escuro ? "escuro" : "claro");
                }
            }
        }
        if (escuro != m_topoEscuro) {
            m_topoEscuro = escuro;
            Q_EMIT topoMudou();
        }
    }
    void fechou() { definirAtual(-1); }
    void definirAtual(int i)
    {
        if (m_atual != i) {
            m_atual = i;
            Q_EMIT currentIndexChanged();
        }
    }
    static void registrar(bool sim)
    {
        static int refs = 0;
        const QString servico = QStringLiteral("org.kde.kappmenuview");
        auto *bus = QDBusConnection::sessionBus().interface();
        if (sim && ++refs == 1) bus->registerService(servico, QDBusConnectionInterface::QueueService, QDBusConnectionInterface::DontAllowReplacement);
        if (!sim && --refs == 0) bus->unregisterService(servico);
    }

    QPointer<QAbstractItemModel> m_model;
    QPointer<QQuickItem> m_grade;
    QPointer<QMenu> m_menu;
    int m_atual = -1;
    int m_folga = 4;
    UsoCameraMic *m_uso = nullptr;
    Temperatura *m_temp = nullptr;
    Removiveis *m_remov = nullptr;
    Teclado *m_tecl = nullptr;
    GravacaoTela *m_grav = nullptr;
    PartilhaTela *m_partilha = nullptr;
    SenhaRede *m_senhaRede = nullptr;
    Rede *m_rede = nullptr;
    QPointer<Plasma::Corona> m_corona;
    bool m_topoEscuro = false;
    QString m_ultimoPapel;
    QTimer m_esperaPapel;
    QString m_papelAvisado;
};

K_PLUGIN_CLASS(Barra)

#include "barra.moc"
