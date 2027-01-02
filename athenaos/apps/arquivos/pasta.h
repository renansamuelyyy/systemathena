#pragma once
#include <KCoreDirLister>
#include <KDirWatch>
#include <KFileItem>

#include <QAbstractListModel>
#include <QCollator>
#include <QRegularExpression>
#include <QSet>
#include <QTimer>
#include <QUrl>
#include <QFutureWatcher>

// Conteúdo de uma pasta (lista do KIO, que acompanha as mudanças no disco sozinha) já em ordem, com busca,
// itens ocultos e seleção. A seleção fica guardada pelo endereço de cada item, então sobrevive às mudanças.
class Pasta : public QAbstractListModel
{
    Q_OBJECT
    Q_PROPERTY(QUrl url READ url WRITE setUrl NOTIFY urlMudou)
    Q_PROPERTY(QString titulo READ titulo NOTIFY urlMudou)
    Q_PROPERTY(QVariantList migalhas READ migalhas NOTIFY urlMudou)          // [{nome, url}] da raiz até aqui
    Q_PROPERTY(bool lixeira READ lixeira NOTIFY urlMudou)
    Q_PROPERTY(bool local READ local NOTIFY urlMudou)
    Q_PROPERTY(QString filtro READ filtro WRITE setFiltro NOTIFY filtroMudou)
    Q_PROPERTY(bool ocultos READ ocultos WRITE setOcultos NOTIFY ocultosMudou)
    Q_PROPERTY(int ordem READ ordem WRITE setOrdem NOTIFY ordemMudou)        // 0 nome, 1 data, 2 tamanho, 3 tipo
    Q_PROPERTY(bool carregando READ carregando NOTIFY carregandoMudou)
    Q_PROPERTY(int contagem READ rowCount NOTIFY contagemMudou)
    Q_PROPERTY(int selecionados READ selecionados NOTIFY selecaoMudou)
    Q_PROPERTY(int atual READ atual WRITE setAtual NOTIFY atualMudou)        // item com o foco do teclado
    Q_PROPERTY(QString erro READ erro NOTIFY erroMudou)
    Q_PROPERTY(QString espacoLivre READ espacoLivre NOTIFY espacoMudou)
    Q_PROPERTY(QStringList aceita READ aceita WRITE setAceita NOTIFY aceitaMudou)   // "*.jpg", "image/*"… vazio = tudo
    Q_PROPERTY(bool soPastas MEMBER m_soPastas NOTIFY aceitaMudou)

public:
    enum Papel {
        Nome = Qt::UserRole + 1, Url, Caminho, Icone, EhPasta, EhImagem, Tipo, Tamanho, Modificado,
        Selecionado, Oculto, Etiquetas, Link, EhVideo
    };
    Q_ENUM(Papel)

    // o KIO ainda avisa "limpou" enquanto é destruído, e aí a lista já não existe: era isso que derrubava a janela ao fechar
    ~Pasta() override { m_lister.disconnect(this); m_lister.stop(); }
    explicit Pasta(QObject *pai = nullptr);

    int rowCount(const QModelIndex &pai = QModelIndex()) const override;
    QVariant data(const QModelIndex &indice, int papel) const override;
    QHash<int, QByteArray> roleNames() const override;

    QUrl url() const { return m_url; }
    void setUrl(const QUrl &url);
    QString titulo() const;
    QVariantList migalhas() const;
    bool lixeira() const { return m_url.scheme() == QLatin1String("trash"); }
    bool local() const { return m_url.isLocalFile(); }
    QString filtro() const { return m_filtro; }
    void setFiltro(const QString &f);
    bool ocultos() const { return m_ocultos; }
    void setOcultos(bool o);
    int ordem() const { return m_ordem; }
    void setOrdem(int o);
    bool carregando() const { return m_carregando; }
    int selecionados() const { return m_selecao.size(); }
    int atual() const { return m_atual; }
    void setAtual(int i);
    QString erro() const { return m_erro; }
    QString espacoLivre() const { return m_espaco; }
    QStringList aceita() const { return m_aceita; }
    void setAceita(const QStringList &a);

    // modo: 0 só este, 1 liga/desliga (Ctrl), 2 faixa desde o último (Shift), 3 acrescenta sem tirar
    Q_INVOKABLE void selecionar(int i, int modo = 0);
    Q_INVOKABLE void selecionarTudo();
    Q_INVOKABLE void limparSelecao();
    Q_INVOKABLE void selecionarIndices(const QList<int> &indices, bool somar);   // laço de seleção
    Q_INVOKABLE void selecionarUrls(const QList<QUrl> &urls);
    Q_INVOKABLE QList<QUrl> urlsSelecionadas() const;
    Q_INVOKABLE QStringList textoSelecionadas() const;                           // para arrastar
    Q_INVOKABLE QVariantMap item(int i) const;
    Q_INVOKABLE int indiceDe(const QUrl &url) const;
    Q_INVOKABLE int indicePorInicio(const QString &texto, int depoisDe) const;   // digitar para achar
    Q_INVOKABLE void recarregar();
    Q_INVOKABLE void mostrarEtiqueta(const QString &etiqueta);   // os arquivos com a etiqueta, de qualquer pasta
    Q_INVOKABLE bool selecionado(int i) const;

Q_SIGNALS:
    void urlMudou();
    void filtroMudou();
    void ocultosMudou();
    void ordemMudou();
    void carregandoMudou();
    void contagemMudou();
    void selecaoMudou();
    void atualMudou();
    void erroMudou();
    void espacoMudou();
    void aceitaMudou();
    void listado();                 // a listagem terminou (para escolher o item a destacar)

private:
    void remontar();
    void atualizarEspaco();
    bool passa(const KFileItem &i) const;
    bool antes(const KFileItem &a, const KFileItem &b) const;

    KCoreDirLister m_lister;
    KDirWatch m_vigia;      // a própria pasta aberta: se ela for apagada (ou voltar da Lixeira), a janela diz
    QUrl m_url;
    QList<KFileItem> m_todos;
    QList<KFileItem> m_itens;
    QSet<QUrl> m_selecao;
    QUrl m_ancora;
    QString m_filtro;
    bool m_ocultos = false;
    int m_ordem = 0;
    bool m_carregando = false;
    int m_atual = -1;
    QString m_erro;
    QString m_vigiada;
    QString m_espaco;
    QStringList m_aceita, m_mimes;
    QList<QRegularExpression> m_globs;
    bool m_soPastas = false;
    QCollator m_collator;
    QTimer m_adiar;
    QFutureWatcher<QList<QUrl>> m_busca;
};
