#pragma once
// Cofre forte (senha + chave física, chip do PC, código de recuperação, cofre escondido, senha de pânico, cópia de
// segurança, treino da senha). O trabalho pesado (Argon2, chip, toques na chave, encher o arquivo) roda fora da linha
// da tela; o resultado volta pelo sinal "resultado". Senhas e chaves nunca vão para registro, arquivo ou rede.
#include <QObject>
#include <QTimer>
#include <QVariant>

class Cofres;

class Fortes : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool temChip READ temChip CONSTANT)
    Q_PROPERTY(bool temFido READ temFido CONSTANT)
    Q_PROPERTY(QVariantList discos READ discos NOTIFY discosMudaram)          // pendrives e HDs externos montados
    Q_PROPERTY(QVariantList chavesFido READ chavesFido NOTIFY discosMudaram)  // chaves de segurança conectadas
    Q_PROPERTY(bool ocupado READ ocupado NOTIFY ocupadoMudou)
    Q_PROPERTY(QString etapa READ etapa NOTIFY ocupadoMudou)                   // "Preparando o cofre… 40%"
public:
    explicit Fortes(Cofres *cofres, QObject *pai = nullptr);
    bool temChip() const;
    bool temFido() const;
    QVariantList discos() const { return m_discos; }
    QVariantList chavesFido() const { return m_fido; }
    bool ocupado() const { return m_ocupado; }
    QString etapa() const { return m_etapa; }

    Q_INVOKABLE QString codigoNovo();                       // código de recuperação para a tela de criação
    Q_INVOKABLE QString grupo(const QString &codigo, int i); // i-ésimo grupo (para conferir)
    Q_INVOKABLE int forca(const QString &senha);             // 0..4
    Q_INVOKABLE bool parecidas(const QString &a, const QString &b);

    // chaves: [{tipo: "pendrive", raiz, nome} | {tipo: "fido", dispositivo, nome}]
    Q_INVOKABLE void criar(const QString &nome, const QString &senha, int tamanhoGB, bool chip, const QVariantList &chaves, const QString &codigo);
    Q_INVOKABLE void destrancar(const QString &id, const QString &senha);
    Q_INVOKABLE void destrancarComCodigo(const QString &id, const QString &codigo);
    Q_INVOKABLE void refazer(const QString &id, const QString &codigo, const QString &senhaNova, bool chip, const QVariantList &chaves);
    Q_INVOKABLE void trancar(const QString &id, bool forcar);
    Q_INVOKABLE QVariantList presentes(const QString &id);   // chaves cadastradas que estão conectadas agora
    Q_INVOKABLE int tentativas(const QString &id);          // pelo chip; -1 sem chip
    Q_INVOKABLE QVariantMap detalhes(const QString &id);

    Q_INVOKABLE void adicionarChave(const QString &id, const QString &senha, const QVariantMap &chave);
    Q_INVOKABLE void removerChave(const QString &id, const QString &chave);
    Q_INVOKABLE void mudarChip(const QString &id, const QString &senha, bool ligar);
    Q_INVOKABLE void definirPanico(const QString &id, const QString &senha, const QString &senhaPanico);
    Q_INVOKABLE void desligarPanico(const QString &id);
    Q_INVOKABLE void configurarEscondido(const QString &id, const QString &senha, const QString &senhaEscondida);
    Q_INVOKABLE void novoCodigoRecuperacao(const QString &id, const QString &senha);
    Q_INVOKABLE void treinar(const QString &id, const QString &senha);
    Q_INVOKABLE void definirCopia(const QString &id, const QString &raiz, const QString &nome);
    Q_INVOKABLE void copiarAgora(const QString &id);
    Q_INVOKABLE void ajustar(const QString &id, const QString &chave, const QVariant &valor);
    Q_INVOKABLE bool imprimir(const QString &codigo, const QString &nomeCofre);
    Q_INVOKABLE void apagar(const QString &id);
    Q_INVOKABLE bool treinoPendente(const QString &id);

Q_SIGNALS:
    void discosMudaram();
    void ocupadoMudou();
    void tocarChave();   // a chave de segurança está esperando um toque
    // acao: "criar", "destrancar", "codigo", "refazer", "trancar", "chave", "chip", "panico", "escondido",
    //       "novoCodigo", "treino", "copia", "apagar". dado: id do cofre, código novo ou mensagem de erro
    void resultado(const QString &acao, bool ok, const QString &dado);

private:
    void setOcupado(bool o, const QString &etapa = QString());
    void setEtapa(const QString &e);
    void lerDiscos();
    void emSegundoPlano(const QString &acao, std::function<QPair<bool, QString>()> trabalho);
    void vigiar();

    Cofres *m_cofres;
    QVariantList m_discos, m_fido;
    QTimer m_olharDiscos;
    bool m_ocupado = false;
    QString m_etapa;
};
