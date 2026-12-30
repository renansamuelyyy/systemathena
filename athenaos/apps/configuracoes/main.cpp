// Configurações da Athena OS — app nativo (C++/QML). Cada ajuste mexe direto na configuração do sistema
// (KDE/KWin/PipeWire): nada fica rodando por trás depois que a janela fecha.
#include <QUrl>
#include <QFileInfo>
#include <QApplication>
#include <QCommandLineParser>
#include <QFont>
#include <QQmlApplicationEngine>
#include "../comum/calendario_vivo.h"
#include "../comum/memoria.h"
#include "../comum/uso.h"
#include <QQmlContext>
#include <QIcon>
#include <QImageReader>
#include <QPainter>
#include <QQuickImageProvider>
#include <QQuickWindow>

#include "../comum/abrir_salvar.h"
#include "ajustes.h"
#include "cartoes.h"
#include "copia.h"
#include "conta.h"
#include "contas.h"
#include "energia.h"
#include "atalhos.h"
#include "formatos.h"
#include "geral.h"
#include "impressoras.h"
#include "janela.h"
#include "permissoes.h"
#include "rede.h"
#include "semfio.h"

// ícones do tema pelo nome (image://icone/<nome>), pedidos no tamanho em que aparecem
class IconeDoTema : public QQuickImageProvider
{
public:
    IconeDoTema() : QQuickImageProvider(QQuickImageProvider::Pixmap) {}
    QPixmap requestPixmap(const QString &id, QSize *size, const QSize &pedido) override
    {
        const QSize alvo = pedido.isValid() && !pedido.isEmpty() ? pedido : QSize(128, 128);
        if (CalendarioVivo::ehCalendario(id)) {        // o Calendário mostra o dia de hoje em todo lugar
            const QPixmap c = CalendarioVivo::icone(alvo);
            if (!c.isNull()) { if (size) *size = c.size(); return c; }
        }
        QIcon i = QIcon::fromTheme(id);
        if (i.isNull()) i = QIcon::fromTheme(QStringLiteral("application-x-executable"));
        QPixmap p = i.pixmap(alvo, 1.0);
        if (p.size() != alvo) p = p.scaled(alvo, Qt::KeepAspectRatio, Qt::SmoothTransformation);
        if (size) *size = p.size();
        return p;
    }
};

// ícones do desenho já pintados na cor pedida (image://simbolo/<nome>/<rrggbb ou aarrggbb>):
// uma imagem pequena em vez de um efeito de GPU por ícone
class SimboloPintado : public QQuickImageProvider
{
public:
    SimboloPintado() : QQuickImageProvider(QQuickImageProvider::Image) {}
    QImage requestImage(const QString &id, QSize *size, const QSize &pedido) override
    {
        const QString nome = id.section(QLatin1Char('/'), 0, 0);
        const QColor cor = QColor::fromString(QLatin1Char('#') + id.section(QLatin1Char('/'), 1, 1));
        const QSize alvo = pedido.isValid() && !pedido.isEmpty() ? pedido : QSize(32, 32);
        QImageReader leitor(QStringLiteral(":/qt/qml/Athena/Configuracoes/icones/%1.svg").arg(nome));
        leitor.setScaledSize(alvo);
        QImage img = leitor.read().convertToFormat(QImage::Format_ARGB32_Premultiplied);
        if (img.isNull()) { img = QImage(alvo, QImage::Format_ARGB32_Premultiplied); img.fill(Qt::transparent); }
        QPainter p(&img);
        p.setCompositionMode(QPainter::CompositionMode_SourceIn);
        p.fillRect(img.rect(), cor.isValid() ? cor : QColor(Qt::black));
        p.end();
        if (size) *size = img.size();
        return img;
    }
};

int main(int argc, char *argv[])
{
    QApplication app(argc, argv);   // QApplication: o seletor de arquivos nativo do KDE precisa dela
    aliviarMemoria(app);
    app.setApplicationName(QStringLiteral("athena-configuracoes"));
    app.setApplicationDisplayName(QStringLiteral("Configurações"));
    app.setDesktopFileName(QStringLiteral("athena-configuracoes"));
    app.setOrganizationName(QStringLiteral("Athena OS"));
    QFont f(QStringLiteral("Inter"));
    f.setPixelSize(13);
    app.setFont(f);

    QCommandLineParser args;
    args.addHelpOption();
    QCommandLineOption pagina(QStringLiteral("pagina"), QStringLiteral("Página que abre primeiro."), QStringLiteral("nome"));
    args.addOption(pagina);
    // abre já com "Ajustar a foto" desta imagem (o mesmo que escolher a foto em Sistema; usado pelo teste)
    QCommandLineOption ajustarFoto(QStringLiteral("ajustar-foto"), QStringLiteral("Abre o ajuste da foto da conta com esta imagem."), QStringLiteral("arquivo"));
    args.addOption(ajustarFoto);
    args.addPositionalArgument(QStringLiteral("pagina"), QStringLiteral("Página que abre primeiro (o mesmo que --pagina)."));
    args.process(app);
    QString inicial = args.value(pagina);
    if (inicial.isEmpty() && !args.positionalArguments().isEmpty()) inicial = args.positionalArguments().first();

    Ajustes ajustes;
    Janela janela;
    Energia energia;
    Atalhos atalhos;
    Formatos formatos;
    Rede rede;
    SemFio semFio;
    Impressoras impressoras;
    Permissoes permissoes;
    Conta conta;
    Contas contas;
    Geral geral;
    Cartoes cartoes;
    Copia copia;
    QQmlApplicationEngine engine;           // por último: some antes dos objetos que as páginas usam
    engine.addImageProvider(QStringLiteral("icone"), new IconeDoTema);
    engine.addImageProvider(QStringLiteral("simbolo"), new SimboloPintado);
    engine.rootContext()->setContextProperty(QStringLiteral("Ajustes"), &ajustes);
    engine.rootContext()->setContextProperty(QStringLiteral("Energia"), &energia);
    engine.rootContext()->setContextProperty(QStringLiteral("Atalhos"), &atalhos);
    engine.rootContext()->setContextProperty(QStringLiteral("Formatos"), &formatos);
    engine.rootContext()->setContextProperty(QStringLiteral("Rede"), &rede);
    engine.rootContext()->setContextProperty(QStringLiteral("SemFio"), &semFio);
    engine.rootContext()->setContextProperty(QStringLiteral("Impressoras"), &impressoras);
    engine.rootContext()->setContextProperty(QStringLiteral("Permissoes"), &permissoes);
    engine.rootContext()->setContextProperty(QStringLiteral("Conta"), &conta);
    engine.rootContext()->setContextProperty(QStringLiteral("Contas"), &contas);
    engine.rootContext()->setContextProperty(QStringLiteral("Geral"), &geral);
    engine.rootContext()->setContextProperty(QStringLiteral("Cartoes"), &cartoes);
    engine.rootContext()->setContextProperty(QStringLiteral("Copia"), &copia);
    engine.rootContext()->setContextProperty(QStringLiteral("Janela"), &janela);
    engine.rootContext()->setContextProperty(QStringLiteral("AbrirSalvar"), new AbrirSalvar(&engine));
    ligarUso(&engine);
    engine.rootContext()->setContextProperty(QStringLiteral("paginaInicial"), inicial);
    engine.rootContext()->setContextProperty(QStringLiteral("fotoInicial"),
        args.isSet(ajustarFoto) ? QUrl::fromLocalFile(QFileInfo(args.value(ajustarFoto)).absoluteFilePath()) : QUrl());
    QObject::connect(&engine, &QQmlApplicationEngine::objectCreationFailed, &app, [] { QCoreApplication::exit(1); }, Qt::QueuedConnection);
    engine.loadFromModule("Athena.Configuracoes", "Main");
    return app.exec();
}
