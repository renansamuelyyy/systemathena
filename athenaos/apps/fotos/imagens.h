#pragma once
// As imagens do app, sempre no tamanho em que aparecem: miniaturas (guardadas em disco), a foto inteira e a luz
// de fundo (a própria foto, bem desfocada).
#include <QImage>
#include <QQuickAsyncImageProvider>
#include <QSize>
#include <QThreadPool>
#include <QVariantList>
#include "foto.h"

// lê uma imagem já virada para o lado certo; "cabe" limita o tamanho (vazio = inteira)
QImage lerImagem(const QString &caminho, const QSize &cabe = {});
// miniatura de até 512 px, do cache ou feita agora
QImage miniatura(const QString &caminho, qint64 mtime, bool video);
quint32 tomDaFoto(const QImage &img);             // vermelho, verde, azul e colorido médios (um byte cada)
quint64 impressao(const QImage &img);             // 64 pontos claro/escuro, para comparar fotos
QVariantList coresDaFoto(const Foto &f);          // [{cor, peso}] as cinco cores principais
QImage desfocar(const QImage &img, int raio);

QString enderecoMini(const Foto &f);              // image://mini/…
QString enderecoGrande(const Foto &f);            // image://foto/…

// image://mini/<v|f>/<mtime>/<caminho>, image://foto/<raio>/<mtime>/<caminho>, image://luz/<v|f>/<mtime>/<caminho>
class Imagens : public QQuickAsyncImageProvider
{
public:
    enum Tipo { Mini, Grande, Luz };
    explicit Imagens(Tipo t);
    ~Imagens() override;
    QQuickImageResponse *requestImageResponse(const QString &id, const QSize &tamanho) override;
private:
    Tipo m_tipo;
    QThreadPool m_fila;
};
// cantos arredondados por cima da foto, na cor do fundo: image://cantos/<rrggbb>/<raio>
class Cantos : public QQuickImageProvider
{
public:
    Cantos() : QQuickImageProvider(QQuickImageProvider::Image) {}
    QImage requestImage(const QString &id, QSize *size, const QSize &pedido) override;
};
