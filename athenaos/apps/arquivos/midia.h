#pragma once
// Vídeo e música: tamanho, duração e um quadro para a miniatura, pela mesma biblioteca do Fotos (FFmpeg à parte: só entra na memória
// quando aparece um vídeo). Usado pelo Arquivos, pela janela Informações e pelas janelas de abrir e salvar.
#include "../fotos/video.h"
#include <QImage>
#include <QString>

namespace Midia
{
InfoVideo info(const QString &caminho);
QImage quadro(const QString &video, int lado);          // guardado em ~/.cache/athena/miniaturas
}
