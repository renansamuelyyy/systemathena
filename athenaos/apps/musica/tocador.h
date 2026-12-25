#pragma once
// Tocador do Música: a fila, o som (libmpv, sem pausa entre uma música e outra), a letra e o controle pelas teclas de mídia, pela
// Central e pela tela de bloqueio (MPRIS).
#include <QElapsedTimer>
#include <QObject>
#include <QTimer>
#include <QVariantList>
#include "acervo.h"

struct mpv_handle;

class Tocador : public QObject
{
    Q_OBJECT
    Q_PROPERTY(int atual READ atual NOTIFY atualMudou)
    Q_PROPERTY(QVariantMap faixa READ faixa NOTIFY atualMudou)
    Q_PROPERTY(int indice READ indice NOTIFY filaMudou)
    Q_PROPERTY(int naFila READ naFila NOTIFY filaMudou)
    Q_PROPERTY(QString origem READ origem NOTIFY atualMudou)
    Q_PROPERTY(bool tocando READ tocando NOTIFY tocandoMudou)
    Q_PROPERTY(double posicao READ posicao NOTIFY posicaoMudou)
    Q_PROPERTY(double duracao READ duracao NOTIFY posicaoMudou)
    Q_PROPERTY(int volume READ volume WRITE setVolume NOTIFY volumeMudou)
    Q_PROPERTY(bool mudo READ mudo WRITE setMudo NOTIFY volumeMudou)
    Q_PROPERTY(bool misturar READ misturar WRITE setMisturar NOTIFY modoMudou)
    Q_PROPERTY(int repetir READ repetir WRITE setRepetir NOTIFY modoMudou)          // 0 não, 1 a fila, 2 esta música
    Q_PROPERTY(bool igualar READ igualar WRITE setIgualar NOTIFY modoMudou)          // volume parecido entre as músicas
    Q_PROPERTY(QVariantList letra READ letra NOTIFY letraMudou)                      // [{t (s, -1 sem tempo), texto}]
    Q_PROPERTY(int linhaDaLetra READ linhaDaLetra NOTIFY linhaMudou)
    Q_PROPERTY(int paraEm READ paraEm NOTIFY modoMudou)                              // minutos que faltam para parar sozinho (0 = desligado, -1 = no fim desta)
    Q_PROPERTY(bool temAnterior READ temAnterior NOTIFY filaMudou)
    Q_PROPERTY(bool temProxima READ temProxima NOTIFY filaMudou)
public:
    explicit Tocador(Acervo *a, QObject *pai = nullptr);
    ~Tocador() override;
    int atual() const { return m_i >= 0 && m_i < m_fila.size() ? m_fila[m_i] : -1; }
    QVariantMap faixa() const { return m_a->mapa(atual()); }
    int indice() const { return m_i; }
    int naFila() const { return int(m_fila.size()); }
    const QList<int> &fila() const { return m_fila; }
    QString origem() const { return m_origem; }
    bool tocando() const { return m_tocando; }
    double posicao() const { return m_pos; }
    double duracao() const;
    int volume() const { return m_volume; } void setVolume(int v);
    bool mudo() const { return m_mudo; } void setMudo(bool m);
    bool misturar() const { return m_misturar; } void setMisturar(bool m);
    int repetir() const { return m_repetir; } void setRepetir(int r);
    bool igualar() const { return m_igualar; } void setIgualar(bool i);
    QVariantList letra() const { return m_letra; }
    int linhaDaLetra() const { return m_linha; }
    int paraEm() const { return m_noFim ? -1 : m_parar.isActive() ? qMax(1, int(m_parar.remainingTime() + 59999) / 60000) : 0; }
    bool temAnterior() const { return m_i > 0 || (m_repetir == 1 && m_fila.size() > 1) || m_i == 0; }
    bool temProxima() const { return m_i + 1 < m_fila.size() || (m_repetir == 1 && !m_fila.isEmpty()); }

    Q_INVOKABLE void tocar(const QVariantList &ids, int indice, const QString &origem);
    Q_INVOKABLE void tocarMisturado(const QVariantList &ids, const QString &origem);
    Q_INVOKABLE void tocarArquivos(const QStringList &caminhos);
    Q_INVOKABLE void continuarDe(const QString &origem, int id);                     // de onde parou: retoma a fila guardada se é a mesma
    Q_INVOKABLE void emSeguida(const QVariantList &ids);
    Q_INVOKABLE void porNoFim(const QVariantList &ids);
    Q_INVOKABLE void tocarOuPausar();
    Q_INVOKABLE void tocarAgora() { if (!m_tocando) tocarOuPausar(); }
    Q_INVOKABLE void pausar() { if (m_tocando) tocarOuPausar(); }
    Q_INVOKABLE void proxima();
    Q_INVOKABLE void anterior();
    Q_INVOKABLE void buscar(double segundos);
    Q_INVOKABLE void irPara(int linha);
    Q_INVOKABLE void tirarDaFila(int linha);
    Q_INVOKABLE void limparFila();
    void moverNaFila(int de, int para);
    Q_INVOKABLE void pararDaquiA(int minutos);
    Q_INVOKABLE void guardarEstado();

Q_SIGNALS:
    void atualMudou();
    void filaMudou();
    void tocandoMudou();
    void posicaoMudou();
    void pulou();                       // a posição mudou de uma vez (para o MPRIS)
    void volumeMudou();
    void modoMudou();
    void letraMudou();
    void linhaMudou();
    void aviso(const QString &texto);
    void mostrar();                     // pedido de fora para trazer a janela
    void sair();

private:
    bool ligar();                       // o mpv só entra na memória quando algo vai tocar
    void eventos();
    void carregar(double de = 0);       // começa a música da vez
    void prepararProxima();             // deixa a próxima na agulha
    int seguinte() const;
    void trocou(bool contar = true);    // a música da vez mudou
    void lerLetra(); void acharLinha();
    void restaurar();
    void mandar(const QStringList &c); void por(const char *nome, const char *valor);
    Acervo *m_a; mpv_handle *m_mpv = nullptr;
    QList<int> m_fila, m_original; QString m_origem; int m_i = -1, m_volume = 80, m_repetir = 0, m_linha = -1, m_erros = 0; bool m_tocando = false, m_mudo = false, m_misturar = false, m_igualar = false, m_noFim = false, m_carregada = false;
    double m_pos = 0, m_dur = 0; qint64 m_idAtual = -1, m_idProx = -1; int m_prox = -1; bool m_contada = false;
    QVariantList m_letra; QTimer m_relogio, m_parar, m_salvar;
};
