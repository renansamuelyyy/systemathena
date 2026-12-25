#pragma once
// As capas: a que vem dentro da música, a imagem da pasta do álbum ou, sem nenhuma, um desenho nosso (sempre o mesmo para o mesmo álbum).
// Ficam prontas em ~/.cache/athena/capas. Para o QML: image://capa/<capa>?r=<cantos>&l=<largura no desenho>, já com os cantos redondos.
#include <QColor>
#include <QQuickAsyncImageProvider>
#include <QQuickImageProvider>

class Acervo;
class Capas : public QQuickImageProvider
{
public:
    Capas() : QQuickImageProvider(QQuickImageProvider::Image, QQmlImageProviderBase::ForceAsynchronousImageLoading) {}
    QImage requestImage(const QString &id, QSize *t, const QSize &pedido) override;
    static Acervo *acervo;
    static QString arquivo(const QString &capa);     // caminho da capa pronta (faz se ainda não existe)
    static void esquecer(const QString &capa);
    static QColor cor(const QString &capa);          // a cor dela, para a sombra
private:
    static QImage procurar(const QString &musica);
    static QImage inventar(const QString &capa);
};
