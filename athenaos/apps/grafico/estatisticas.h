#pragma once
#include <QHash>
#include <QObject>
#include <QTimer>
#include <QVariant>
#include "amostra.h"

// Estatísticas do Gráfico: os números de agora (lidos a cada segundo enquanto a janela está aberta) e as
// séries do período escolhido (o histórico de 6 h que a área de trabalho guarda + as leituras desta janela).
class Estatisticas : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QVariantMap agora READ agora NOTIFY agoraMudou)
    Q_PROPERTY(QVariantMap series READ series NOTIFY seriesMudou)          // {cpu:[], mem:[], temp:[], rx:[], tx:[], leitura:[], escrita:[], bateria:[], inicio: 0..1}
    Q_PROPERTY(int periodo READ periodo WRITE setPeriodo NOTIFY seriesMudou)  // segundos
    Q_PROPERTY(QVariantMap info READ info NOTIFY infoMudou)
    Q_PROPERTY(QVariantList processos READ processos NOTIFY processosMudou)
    Q_PROPERTY(bool verProcessos READ verProcessos WRITE setVerProcessos NOTIFY processosMudou)
public:
    explicit Estatisticas(QObject *pai = nullptr);

    QVariantMap agora() const { return m_agora; }
    QVariantMap series() const { return m_series; }
    int periodo() const { return m_periodo; }
    void setPeriodo(int s);
    QVariantMap info() const { return m_info; }
    QVariantList processos() const { return m_processos; }
    bool verProcessos() const { return m_verProcessos; }
    void setVerProcessos(bool v);
    Q_INVOKABLE double lerSensor(const QString &arquivo) const;   // °C (-1 se não deu)

Q_SIGNALS:
    void agoraMudou();
    void seriesMudou();
    void infoMudou();
    void processosMudou();

private:
    void ler();
    void montarSeries();
    void lerInfo();
    void lerProcessos();

    Amostra::Leitor m_leitor;
    QList<Amostra::Registro> m_recentes;     // leituras desta janela (a cada segundo)
    QTimer m_timer;
    QVariantMap m_agora, m_series, m_info;
    QVariantList m_processos;
    int m_periodo = 30 * 60;
    int m_ciclo = 0;
    bool m_verProcessos = false;
    QHash<int, quint64> m_cpuProc;
    quint64 m_cpuTotalAnterior = 0;
};
