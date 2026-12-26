// Criptografia da Athena OS: cofres de arquivos trancados com senha (gocryptfs).
#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include "base.h"
#include "cofres.h"
#include "fortes.h"
#include "vigia.h"
#include "rastros.h"
int rodarTesteForte(int argc, char **argv);   // teste.cpp (SOMENTE TESTE)
int rodarTesteAbrir(int argc, char **argv, bool abrir);
#include <cstring>
#include "janela.h"

int main(int argc, char *argv[])
{
    // sem janela: só vigia os cofres fortes abertos
    for (int i = 1; i < argc; ++i)
        if (!std::strcmp(argv[i], "--vigia")) return rodarVigia(argc, argv);
    // SOMENTE TESTE: percorre o cofre forte de ponta a ponta (sem janela)
    for (int i = 1; i < argc; ++i)
        if (!std::strcmp(argv[i], "--teste-forte")) return rodarTesteForte(argc, argv);
        else if (!std::strcmp(argv[i], "--teste-destrancar")) return rodarTesteAbrir(argc, argv, true);
        else if (!std::strcmp(argv[i], "--teste-trancar")) return rodarTesteAbrir(argc, argv, false);
        else if (!std::strcmp(argv[i], "--teste-rastros") && i + 1 < argc) {
            QCoreApplication app(argc, argv);
            limparRastrosAgora(QString::fromLocal8Bit(argv[i + 1]));
            return 0;
        }
    QGuiApplication app(argc, argv);
    Aparencia aparencia;
    Janela janela;
    Cofres cofres;
    Fortes fortes(&cofres);
    QQmlApplicationEngine engine;       // por último: sai antes do que a interface usa
    prepararApp(app, engine, QStringLiteral("Athena.Criptografia"), &aparencia, QStringLiteral("athena-criptografia"), QStringLiteral("Criptografia"));
    engine.rootContext()->setContextProperty(QStringLiteral("Janela"), &janela);
    engine.rootContext()->setContextProperty(QStringLiteral("Cofres"), &cofres);
    engine.rootContext()->setContextProperty(QStringLiteral("Fortes"), &fortes);
    // abrir já num cofre / numa tela (usado pelos testes e por atalhos): --escolher <id> --ajustes --codigo --novo <passo>
    QVariantMap inicio;
    const QStringList a = app.arguments();
    if (a.indexOf(QStringLiteral("--escolher")) > 0) inicio.insert(QStringLiteral("escolher"), a.value(a.indexOf(QStringLiteral("--escolher")) + 1));
    if (a.contains(QStringLiteral("--ajustes"))) inicio.insert(QStringLiteral("ajustes"), true);
    if (a.contains(QStringLiteral("--codigo"))) inicio.insert(QStringLiteral("codigo"), true);
    if (a.indexOf(QStringLiteral("--novo")) > 0) inicio.insert(QStringLiteral("novo"), a.value(a.indexOf(QStringLiteral("--novo")) + 1).toInt());
    engine.rootContext()->setContextProperty(QStringLiteral("Inicio"), inicio);
    QObject::connect(&engine, &QQmlApplicationEngine::objectCreationFailed, &app, [] { QCoreApplication::exit(1); }, Qt::QueuedConnection);
    engine.loadFromModule("Athena.Criptografia", "Main");
    return app.exec();
}
