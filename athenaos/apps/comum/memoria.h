#pragma once
// Memória dos apps da Athena: duas reservas do glibc bastam para um app de janela (o padrão cria uma por linha de
// execução), e a memória que só serviu para abrir a janela volta para o sistema depois que ela aparece e sempre
// que a janela sai da frente.
#include <QGuiApplication>
#include <QTimer>
#include <malloc.h>
#include "vigia.h"

inline const int athenaReservasDeMemoria = mallopt(M_ARENA_MAX, 2);

inline void aliviarMemoria(QGuiApplication &app)
{
    vigiar(app);
    QTimer::singleShot(4000, [] { malloc_trim(0); });
    QObject::connect(&app, &QGuiApplication::applicationStateChanged, &app, [](Qt::ApplicationState e) {
        if (e != Qt::ApplicationActive) malloc_trim(0);
    });
}
