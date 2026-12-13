#pragma once
#include <QObject>
#include <QTimer>
#include <QVariant>
#include <KSharedConfig>

// Cofres: pastas trancadas com senha (gocryptfs). Os arquivos ficam embaralhados em
// ~/.local/share/athena/cofres/<id>; destrancado, o cofre aparece em ~/Cofres/<nome>.
// A senha vai direto para o gocryptfs (pela entrada padrão): não fica guardada, nem em registro.
class Cofres : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QVariantList lista READ lista NOTIFY mudou)
    Q_PROPERTY(bool ocupado READ ocupado NOTIFY ocupadoMudou)
    Q_PROPERTY(bool temGocryptfs READ temGocryptfs CONSTANT)
public:
    explicit Cofres(QObject *pai = nullptr);
    QVariantList lista() const { return m_lista; }
    bool ocupado() const { return m_ocupado; }
    bool temGocryptfs() const;

    Q_INVOKABLE void criar(const QString &nome, const QString &senha);
    Q_INVOKABLE void destrancar(const QString &id, const QString &senha);
    Q_INVOKABLE void trancar(const QString &id);
    Q_INVOKABLE void abrir(const QString &id);
    Q_INVOKABLE void apagar(const QString &id);
    Q_INVOKABLE void trancarApos(const QString &id, int minutos);

    // usados pelo cofre forte
    QVariantMap cofre(const QString &id) const;
    void recarregar() { ler(); }
    bool existeNome(const QString &nome) const;
    void adicionar(const QVariantMap &c);
    void atualizar(const QString &id, const QVariantMap &campos);
    void remover(const QString &id);
    void anotarAberto(const QString &id, const QString &chave);   // "-" = trancou
    static QString arquivoAbertos();

Q_SIGNALS:
    void mudou();
    void ocupadoMudou();
    void resultado(const QString &acao, bool ok, const QString &mensagem);   // "criar", "destrancar", "trancar", "apagar"

private:
    void ler();
    void gravarLista(const QVariantList &l);
    void rodarComSenha(const QStringList &args, const QString &senha, std::function<void(int, const QString &)> fim);
    void setOcupado(bool o) { if (o != m_ocupado) { m_ocupado = o; Q_EMIT ocupadoMudou(); } }
    static QString pastaCifrada(const QString &id);
    static QString pastaAberta(const QString &nome);

    KSharedConfig::Ptr m_cfg;
    QVariantList m_lista;
    QTimer m_conferir;
    bool m_ocupado = false;
    QString m_montagens;
};
