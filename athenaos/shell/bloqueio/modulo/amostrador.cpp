#include "amostrador.h"
#include <QDir>
#include <QFileInfo>
#include <sys/stat.h>

Amostrador::Amostrador(QObject *pai) : QObject(pai)
{
    const QString caminho = Amostra::caminhoHistorico();
    QDir().mkpath(QFileInfo(caminho).absolutePath());
    m_fd = ::open(QFile::encodeName(caminho).constData(), O_RDWR | O_CREAT | O_CLOEXEC, 0600);
    if (m_fd >= 0) {
        Amostra::Cabecalho c{};
        const bool valido = ::pread(m_fd, &c, sizeof c, 0) == ssize_t(sizeof c) && std::memcmp(c.magia, "ATE1", 4) == 0
                            && c.versao == 1 && c.capacidade == Amostra::CAPACIDADE;
        if (valido) m_escritos = c.escritos;   // a área de trabalho reiniciou: continua o mesmo histórico
        else {
            if (::ftruncate(m_fd, 0) != 0) {}
            std::memcpy(c.magia, "ATE1", 4);
            c.versao = 1;
            c.capacidade = Amostra::CAPACIDADE;
            c.escritos = 0;
            c.intervaloMs = Amostra::INTERVALO_MS;
            if (::pwrite(m_fd, &c, sizeof c, 0) != ssize_t(sizeof c)) {}
        }
    }
    m_leitor.ler();   // a primeira leitura só guarda os contadores (as taxas saem da diferença)
    m_timer.setInterval(int(Amostra::INTERVALO_MS));
    m_timer.setTimerType(Qt::VeryCoarseTimer);
    connect(&m_timer, &QTimer::timeout, this, &Amostrador::amostrar);
    m_timer.start();
}

Amostrador::~Amostrador()
{
    if (m_fd >= 0) ::close(m_fd);
}

void Amostrador::amostrar()
{
    if (m_fd < 0) return;
    const Amostra::Leitura l = m_leitor.ler();
    Amostra::Registro g{};
    g.t = l.t;
    g.cpu = float(l.cpu);
    g.memUsada = float(l.memUsada);
    g.memTotal = float(l.memTotal);
    g.temp = float(l.temp);
    g.rx = float(l.rx);
    g.tx = float(l.tx);
    g.leitura = float(l.leitura);
    g.escrita = float(l.escrita);
    g.bateria = float(l.bateria);
    const off_t pos = off_t(sizeof(Amostra::Cabecalho)) + off_t(m_escritos % Amostra::CAPACIDADE) * off_t(sizeof g);
    if (::pwrite(m_fd, &g, sizeof g, pos) != ssize_t(sizeof g)) return;
    ++m_escritos;
    if (::pwrite(m_fd, &m_escritos, sizeof m_escritos, offsetof(Amostra::Cabecalho, escritos)) != ssize_t(sizeof m_escritos)) {}
}
