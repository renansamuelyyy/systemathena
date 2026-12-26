// Câmera da Athena OS (desenho "O que faltava", pranchas 1 a 3): foto e vídeo pela webcam, contagem de 3 ou 10 s,
// espelhar. Fotos em Imagens/Câmera, vídeos em Vídeos/Câmera.
#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QDateTime>
#include <QDesktopServices>
#include <QDir>
#include <QStandardPaths>
#include <QUrl>
#include "base.h"
#include "janela.h"

class Pastas : public QObject
{
    Q_OBJECT
public:
    using QObject::QObject;
    // "Foto 21-12-2026 14h02m05.jpg" (nunca repete: os segundos mudam a cada clique, e se repetir ganha " (2)")
    Q_INVOKABLE QString novaFoto() const { return novo(QStandardPaths::PicturesLocation, QStringLiteral("Foto"), QStringLiteral("jpg")); }
    Q_INVOKABLE QString novoVideo() const { return novo(QStandardPaths::MoviesLocation, QStringLiteral("Vídeo"), QStringLiteral("mp4")); }
    Q_INVOKABLE void abrir(const QString &arquivo) const { QDesktopServices::openUrl(QUrl::fromLocalFile(arquivo)); }
    Q_INVOKABLE QString ultima() const
    {
        QString melhor; QDateTime quando;
        for (auto onde : {QStandardPaths::PicturesLocation, QStandardPaths::MoviesLocation}) {
            const QDir d(QStandardPaths::writableLocation(onde) + QStringLiteral("/Câmera"));
            for (const QFileInfo &f : d.entryInfoList(QDir::Files, QDir::Time))
                if (!quando.isValid() || f.lastModified() > quando) { quando = f.lastModified(); melhor = f.absoluteFilePath(); break; }
        }
        return melhor;
    }
private:
    static QString novo(QStandardPaths::StandardLocation onde, const QString &nome, const QString &ext)
    {
        const QString pasta = QStandardPaths::writableLocation(onde) + QStringLiteral("/Câmera");
        QDir().mkpath(pasta);
        const QString base = pasta + QLatin1Char('/') + nome + QLatin1Char(' ') + QDateTime::currentDateTime().toString(QStringLiteral("dd-MM-yyyy HH'h'mm'm'ss"));
        QString c = base + QLatin1Char('.') + ext;
        for (int n = 2; QFile::exists(c); ++n) c = base + QStringLiteral(" (%1).").arg(n) + ext;
        return c;
    }
};

int main(int argc, char *argv[])
{
    QGuiApplication app(argc, argv);
    Aparencia aparencia;
    Janela janela;
    Pastas pastas;
    QQmlApplicationEngine engine;       // por último: sai antes do que a interface usa
    prepararApp(app, engine, QStringLiteral("Athena.Camera"), &aparencia, QStringLiteral("athena-camera-app"), QStringLiteral("Câmera"));
    engine.rootContext()->setContextProperty(QStringLiteral("Janela"), &janela);
    engine.rootContext()->setContextProperty(QStringLiteral("Pastas"), &pastas);
    QObject::connect(&engine, &QQmlApplicationEngine::objectCreationFailed, &app, [] { QCoreApplication::exit(1); }, Qt::QueuedConnection);
    engine.loadFromModule("Athena.Camera", "Main");
    return app.exec();
}
#include "main.moc"
