#pragma once
// App travado: o botão vermelho é desenhado pelo próprio app, então um app que travou não tem como se fechar por ele. Uma linha
// à parte olha se a principal continua batendo; se parar por uns 15 segundos, abre o aviso "parou de responder" da Athena (o mesmo do
// KWin), e fecha o aviso sozinha se o app voltar. Custa uma acordada a cada poucos segundos.
#include <QFileInfo>
#include <QGuiApplication>
#include <QTimer>
#include <QWindow>
#include <atomic>
#include <csignal>
#include <spawn.h>
#include <string>
#include <sys/wait.h>
#include <thread>
#include <time.h>
#include <unistd.h>

extern char **environ;
inline std::atomic<long> athenaBatida{0};
inline std::atomic<bool> athenaTemJanela{false};
inline long athenaSegundos() { timespec t; clock_gettime(CLOCK_MONOTONIC, &t); return t.tv_sec; }      // não conta o tempo com o computador suspenso

inline void vigiar(QGuiApplication &app)
{
    static const char *const AVISO = "/usr/libexec/athena/athena-dialogo"; const std::string eu = QFileInfo(QCoreApplication::applicationFilePath()).fileName().toStdString();
    if (eu.rfind("athena-", 0) != 0 || eu == "athena-dialogo" || access(AVISO, X_OK) != 0) return;
    auto *t = new QTimer(&app); t->setTimerType(Qt::VeryCoarseTimer); athenaBatida = athenaSegundos();
    QObject::connect(t, &QTimer::timeout, t, [] { bool j = false; const auto l = QGuiApplication::topLevelWindows(); for (const QWindow *w : l) j = j || w->isVisible(); athenaTemJanela = j; athenaBatida = athenaSegundos(); }); t->start(3000);
    std::thread([eu] {
        sigset_t todos; sigfillset(&todos); pthread_sigmask(SIG_BLOCK, &todos, nullptr);
        pid_t aviso = 0; int seguidas = 0; long perguntou = 0;
        for (;;) {
            sleep(4); const long parado = athenaSegundos() - athenaBatida.load();
            if (aviso > 0 && waitpid(aviso, nullptr, WNOHANG) == aviso) { aviso = 0; perguntou = athenaSegundos(); }      // a pessoa escolheu esperar
            if (parado < 9) { seguidas = 0; perguntou = 0; if (aviso > 0) { kill(aviso, SIGTERM); waitpid(aviso, nullptr, 0); aviso = 0; } continue; }
            if (++seguidas < 2 || aviso > 0 || !athenaTemJanela.load() || (perguntou && athenaSegundos() - perguntou < 40)) continue;
            const std::string pid = std::to_string(getpid()); const char *a[] = {AVISO, "--pid", pid.c_str(), "--windowname", eu.c_str(), "--applicationname", eu.c_str(), nullptr};
            posix_spawnattr_t at; posix_spawnattr_init(&at); sigset_t nenhum; sigemptyset(&nenhum); posix_spawnattr_setsigmask(&at, &nenhum); posix_spawnattr_setflags(&at, POSIX_SPAWN_SETSIGMASK);
            if (posix_spawn(&aviso, AVISO, nullptr, &at, const_cast<char *const *>(a), environ) != 0) aviso = 0; posix_spawnattr_destroy(&at);
        }
    }).detach();
}
