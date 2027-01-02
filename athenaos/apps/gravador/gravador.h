#pragma once
#include <QElapsedTimer>
#include <QObject>
#include <QPointer>
#include <QStringList>
#include <QTimer>
#include <QVariant>

class MidiaGravador;

// Gravador: grava do microfone na pasta Música › Gravações, lista as gravações, desenha a onda e toca.
// A onda de cada gravação fica guardada (~/.cache/athena/gravador) para a lista abrir na hora.
class Gravador : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QVariantList gravacoes READ gravacoes NOTIFY listaMudou)
    Q_PROPERTY(QString atual READ atual WRITE setAtual NOTIFY atualMudou)
    Q_PROPERTY(QVariantList picos READ picos NOTIFY atualMudou)
    Q_PROPERTY(bool temMicrofone READ temMicrofone NOTIFY microfoneMudou)
    Q_PROPERTY(bool gravando READ gravando NOTIFY gravandoMudou)
    Q_PROPERTY(double tempoGravando READ tempoGravando NOTIFY nivelMudou)
    Q_PROPERTY(QVariantList aoVivo READ aoVivo NOTIFY nivelMudou)
    Q_PROPERTY(bool tocando READ tocando NOTIFY reproducaoMudou)
    Q_PROPERTY(double posicao READ posicao NOTIFY reproducaoMudou)
    Q_PROPERTY(double duracao READ duracao NOTIFY reproducaoMudou)
    Q_PROPERTY(double velocidade READ velocidade NOTIFY reproducaoMudou)
    Q_PROPERTY(bool temCelular READ temCelular CONSTANT)
    Q_PROPERTY(QString pasta READ pasta CONSTANT)
public:
    explicit Gravador(QObject *pai = nullptr);
    ~Gravador() override;

    QVariantList gravacoes() const { return m_lista; }
    QString atual() const { return m_atual; }
    void setAtual(const QString &c);
    QVariantList picos() const { return m_picos; }
    bool temMicrofone() const;
    bool gravando() const { return m_gravando; }
    double tempoGravando() const { return m_gravando ? double(m_relogio.elapsed()) : 0; }
    QVariantList aoVivo() const;
    bool tocando() const;
    double posicao() const;
    double duracao() const;
    double velocidade() const;
    bool temCelular() const;
    QString pasta() const { return m_pasta; }

    Q_INVOKABLE void gravar();
    Q_INVOKABLE void pararGravacao();
    Q_INVOKABLE void tocarOuPausar();
    Q_INVOKABLE void buscar(double ms);
    Q_INVOKABLE void pular(double ms);
    Q_INVOKABLE void trocarVelocidade();
    Q_INVOKABLE bool renomear(const QString &caminho, const QString &nome);
    Q_INVOKABLE void apagar(const QString &caminho);
    Q_INVOKABLE void desfazerApagar();
    Q_INVOKABLE void mostrarNoArquivos(const QString &caminho);
    Q_INVOKABLE void copiar(const QString &caminho);
    Q_INVOKABLE void enviarAoCelular(const QString &caminho);
    // só para o teste: uma gravação de exemplo (voz sintética) quando o computador não tem microfone
    void criarExemplo(const QString &nome, double segundos);

Q_SIGNALS:
    void listaMudou();
    void atualMudou();
    void gravandoMudou();
    void nivelMudou();
    void reproducaoMudou();
    void microfoneMudou();
    void aviso(const QString &texto);
    void apagou(const QString &texto);       // com "Desfazer"

private Q_SLOTS:
    void chegouNivel(float v);
    void terminouGravacao(const QString &caminho);
    void terminouAnalise(const QString &caminho, double ms, const QList<float> &niveis);
    void deuErro(const QString &erro);

private:
    void iniciarMidia();
    void listar();
    void analisarProxima();
    void guardarAnalise(const QString &caminho, double duracaoMs, const QList<float> &niveis);
    QVariantMap analise(const QString &caminho) const;
    QString nomeNovo() const;

    QString m_pasta;
    QVariantList m_lista, m_picos;
    QString m_atual;
    QList<std::pair<QString, QString>> m_apagadas;      // onde estava, onde ficou na Lixeira
    qint64 m_apagouEm = 0;
    MidiaGravador *m_midia = nullptr;      // o som, da biblioteca carregada depois da janela
    QList<float> m_niveis;                 // um valor a cada 50 ms da gravação
    bool m_gravando = false;
    QElapsedTimer m_relogio;
    double m_duracaoGravada = 0;
    QString m_arquivoGravando;
    QStringList m_fila;                    // gravações sem onda guardada, para analisar
    QString m_analisando;
};
