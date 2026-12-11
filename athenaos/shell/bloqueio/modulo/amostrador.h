#pragma once
#include <QObject>
#include <QTimer>
#include <QtQml/qqmlregistration.h>
#include "amostra.h"

// Guarda o histórico das estatísticas (6 h, uma leitura a cada 5 s) para o app Gráfico mostrar o que aconteceu
// antes de ele abrir. Roda dentro da área de trabalho: uma leitura de /proc a cada 5 s, gravada num arquivo da
// memória (não do disco).
class Amostrador : public QObject
{
    Q_OBJECT
    QML_ELEMENT
public:
    explicit Amostrador(QObject *pai = nullptr);
    ~Amostrador() override;

private:
    void amostrar();
    Amostra::Leitor m_leitor;
    QTimer m_timer;
    int m_fd = -1;
    quint32 m_escritos = 0;
};
