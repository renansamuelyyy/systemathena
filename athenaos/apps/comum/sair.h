#pragma once
// Sair de vez (Emoji, Copiados, gravar a tela): termina o laço na hora (sem a negociação de fechar janelas do
// QGuiApplication::quit) e, se algo travar ao desmontar, o processo sai sozinho em 3 s. Nada fica rodando à toa.
#include <QCoreApplication>
#include <chrono>
#include <cstdio>
#include <thread>
#include <unistd.h>

inline void sairDeVez(const char *quem, const char *motivo)
{
    static bool saindo = false;
    if (saindo) return;
    saindo = true;
    fprintf(stderr, "%s: saindo (%s)\n", quem, motivo);
    std::thread([] { std::this_thread::sleep_for(std::chrono::seconds(3)); _exit(0); }).detach();
    QCoreApplication::exit(0);
}
