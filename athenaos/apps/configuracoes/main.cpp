// Configurações da Athena OS — app nativo (C++/QML). Cada ajuste mexe direto na configuração do sistema
// (KDE/KWin/PipeWire): nada fica rodando por trás depois que a janela fecha.
#include <QApplication>
#include <QCommandLineParser>
#include <QFont>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QIcon>
#include <QQuickImageProvider>
#include <QQuickWindow>

#include "ajustes.h"
#include "janela.h"

// ícones do tema pelo nome (image://icone/<nome>), pedidos no tamanho em que aparecem
class IconeDoTema : public QQuickImageProvider
{
public:
    IconeDoTema() : QQuickImageProvider(QQuickImageProvider::Pixmap) {}
    QPixmap requestPixmap(const QString &id, QSize *size, const QSize &pedido) override
    {
        const QSize alvo = pedido.isValid() && !pedido.isEmpty() ? pedido : QSize(128, 128);
        QIcon i = QIcon::fromTheme(id);
        if (i.isNull()) i = QIcon::fromTheme(QStringLiteral("application-x-executable"));
        QPixmap p = i.pixmap(alvo, 1.0);
        if (p.size() != alvo) p = p.scaled(alvo, Qt::KeepAspectRatio, Qt::SmoothTransformation);
        if (size) *size = p.size();
        return p;
    }
};

int main(int argc, char *argv[])
{
    QApplication app(argc, argv);   // QApplication: o seletor de arquivos nativo do KDE precisa dela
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
    args.addPositionalArgument(QStringLiteral("pagina"), QStringLiteral("Página que abre primeiro (o mesmo que --pagina)."));
    args.process(app);
    QString inicial = args.value(pagina);
    if (inicial.isEmpty() && !args.positionalArguments().isEmpty()) inicial = args.positionalArguments().first();

    Ajustes ajustes;
    Janela janela;
    QQmlApplicationEngine engine;
    engine.addImageProvider(QStringLiteral("icone"), new IconeDoTema);
    engine.rootContext()->setContextProperty(QStringLiteral("Ajustes"), &ajustes);
    engine.rootContext()->setContextProperty(QStringLiteral("Janela"), &janela);
    engine.rootContext()->setContextProperty(QStringLiteral("paginaInicial"), inicial);
    QObject::connect(&engine, &QQmlApplicationEngine::objectCreationFailed, &app, [] { QCoreApplication::exit(1); }, Qt::QueuedConnection);
    engine.loadFromModule("Athena.Configuracoes", "Main");
    return app.exec();
}
