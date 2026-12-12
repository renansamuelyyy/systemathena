// libathena-poster: tira o primeiro quadro de um vídeo (a imagem do papel animado enquanto ele não toca).
// Fica numa biblioteca à parte para as Configurações abrirem sem carregar o Qt Multimedia.
#include <QImage>
#include <QMediaPlayer>
#include <QTimer>
#include <QUrl>
#include <QVideoFrame>
#include <QVideoSink>
#include <functional>
#include <memory>

extern "C" Q_DECL_EXPORT void athena_poster_video(QObject *pai, const QString &video, const std::function<void(const QImage &)> &pronto)
{
    auto *player = new QMediaPlayer(pai);
    auto *sink = new QVideoSink(player);
    player->setVideoSink(sink);
    auto feito = std::make_shared<bool>(false);
    auto terminar = [player, feito, pronto](const QImage &img) {
        if (*feito) return;
        *feito = true;
        player->stop();
        player->deleteLater();
        pronto(img);
    };
    QObject::connect(sink, &QVideoSink::videoFrameChanged, player, [terminar](const QVideoFrame &q) {
        if (q.isValid()) terminar(q.toImage());
    });
    QObject::connect(player, &QMediaPlayer::errorOccurred, player, [terminar] { terminar({}); });
    QTimer::singleShot(8000, player, [terminar] { terminar({}); });
    player->setSource(QUrl::fromLocalFile(video));
    player->play();
}
