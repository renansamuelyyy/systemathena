#pragma once
// Vídeo da biblioteca: tamanho, duração, data e um quadro para a miniatura (FFmpeg numa biblioteca à parte).
#include <QImage>
#include <QString>

struct InfoVideo { int w = 0, h = 0; qint64 duracao = 0, data = 0; bool ok = false; };
using FnInfoVideo = void (*)(const QString &, InfoVideo *);
using FnQuadroVideo = void (*)(const QString &, int, QImage *);

InfoVideo infoVideo(const QString &caminho);                 // no app: carregam a biblioteca na primeira vez
QImage quadroVideo(const QString &caminho, int lado);
