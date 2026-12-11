#pragma once
#include <QDateTime>
#include <QFileSystemWatcher>
#include <QObject>
#include <QSet>
#include <QTimer>
#include <QVariant>
#include <KConfigWatcher>
#include <KSharedConfig>

// Histórico dos avisos (gravado pela área de trabalho em ~/.local/share/athena/avisos.jsonl) e o que a pessoa
// faz com ele aqui: lido / não lido / apagado (avisos-lidos.json, só deste app), Não perturbe (o mesmo do KDE,
// plasmanotifyrc) e as escolhas por app (athena-avisosrc: desligar, pausar, mostrar na tela de descanso).
class Historico : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QString filtro READ filtro WRITE setFiltro NOTIFY mudou)
    Q_PROPERTY(QString busca READ busca WRITE setBusca NOTIFY mudou)
    Q_PROPERTY(QVariantList grupos READ grupos NOTIFY mudou)          // [{titulo, itens:[aviso…]}]
    Q_PROPERTY(QVariantMap lateral READ lateral NOTIFY mudou)         // {todas, naoLidas, hoje, apps:[], sites:[], celular:[]}
    Q_PROPERTY(QVariantMap atual READ atual NOTIFY mudou)             // o app do filtro (nome, ícone, escolhas) ou {}
    Q_PROPERTY(int naoLidasNoFiltro READ naoLidasNoFiltro NOTIFY mudou)
    Q_PROPERTY(int totalNoFiltro READ totalNoFiltro NOTIFY mudou)
    Q_PROPERTY(bool naoPerturbe READ naoPerturbe NOTIFY naoPerturbeMudou)
    Q_PROPERTY(QString naoPerturbeAte READ naoPerturbeAte NOTIFY naoPerturbeMudou)
public:
    explicit Historico(QObject *pai = nullptr);

    QString filtro() const { return m_filtro; }
    void setFiltro(const QString &f);
    QString busca() const { return m_busca; }
    void setBusca(const QString &b);
    QVariantList grupos() const { return m_grupos; }
    QVariantMap lateral() const { return m_lateral; }
    QVariantMap atual() const { return m_atual; }
    int naoLidasNoFiltro() const { return m_naoLidasNoFiltro; }
    int totalNoFiltro() const { return m_totalNoFiltro; }
    bool naoPerturbe() const;
    QString naoPerturbeAte() const;

    Q_INVOKABLE void abrir(const QString &id);
    Q_INVOKABLE void marcar(const QString &id, bool lido);
    Q_INVOKABLE void marcarTudoComoLido();
    Q_INVOKABLE void apagar(const QString &id);
    Q_INVOKABLE void definirNaoPerturbe(bool ligado);
    Q_INVOKABLE void definirEscolha(const QString &chave, const QString &campo, const QVariant &valor);
    Q_INVOKABLE void pausar(const QString &chave, const QString &ate);   // "1h" ou "amanha"; "" retoma

Q_SIGNALS:
    void mudou();
    void naoPerturbeMudou();

private:
    void carregar();
    void lerEstado();
    void gravarEstado();
    void montar();
    QVariantMap escolhas(const QString &chave) const;
    bool lido(const QVariantMap &a) const;

    QString m_filtro = QStringLiteral("todas");
    QString m_busca;
    QList<QVariantMap> m_todos;          // do mais novo para o mais velho
    qint64 m_lidoAte = 0;
    QSet<QString> m_lidos, m_naoLidos, m_apagados;
    QVariantList m_grupos;
    QVariantMap m_lateral, m_atual;
    int m_naoLidasNoFiltro = 0, m_totalNoFiltro = 0;
    QFileSystemWatcher m_vigiaArquivo;
    QTimer m_atrasar, m_minuto;
    KSharedConfig::Ptr m_avisosrc, m_plasma;
    KConfigWatcher::Ptr m_vigiaAvisos, m_vigiaPlasma;
};
