#pragma once
// Acervo do Música: as músicas das pastas da pessoa (lidas das etiquetas dos arquivos), os álbuns, os artistas, as curtidas e as listas.
// O que foi lido fica guardado, então abrir de novo é na hora; uma leitura por trás acha só o que mudou.
#include <QAbstractListModel>
#include <QColor>
#include <QFileSystemWatcher>
#include <QHash>
#include <QMutex>
#include <QObject>
#include <QSet>
#include <QTimer>
#include <QUrl>
#include <QVariantMap>
#include <atomic>

struct Faixa {
    QString caminho, titulo, artista, artistaAlbum, album, genero, chave;   // chave: a do álbum (vazia = música solta)
    int ano = 0, numero = 0, disco = 0, segundos = 0, vezes = 0; qint64 mexida = 0, tamanho = 0, chegou = 0, ouvida = 0; bool fora = false, curtida = false;
};
struct Album { QString chave, nome, artista; int ano = 0; qint64 chegou = 0, ouvido = 0; QList<int> faixas; };

class Acervo : public QObject
{
    Q_OBJECT
    Q_PROPERTY(int versao READ versao NOTIFY mudou)
    Q_PROPERTY(int total READ total NOTIFY mudou)
    Q_PROPERTY(int curtidas READ curtidas NOTIFY mudou)
    Q_PROPERTY(bool lendo READ lendo NOTIFY lendoMudou)
    Q_PROPERTY(int lidas READ lidas NOTIFY lendoMudou)
    Q_PROPERTY(QVariantList listas READ listas NOTIFY listasMudaram)
    Q_PROPERTY(QStringList pastas READ pastas NOTIFY mudou)
public:
    explicit Acervo(QObject *pai = nullptr);
    ~Acervo() override;
    static QString raiz(); static QString pastaPadrao();
    int versao() const { return m_versao; }
    int total() const { return m_total; }
    int curtidas() const { return int(m_curtidas.size()); }
    bool lendo() const { return m_lendo; }
    int lidas() const { return m_lidas; }
    QVariantList listas() const;
    QStringList pastas() const { return m_pastas; }

    const Faixa *faixa(int id) const { return id >= 0 && id < m_f.size() ? &m_f[id] : nullptr; }
    int idDe(const QString &caminho) const { return m_por.value(caminho, -1); }
    int idOuFora(const QString &caminho);                                        // um arquivo de fora das pastas também toca
    QList<int> origem(const QString &o) const;                                   // "todas", "album:…", "artista:…", "lista:…", "curtidas", "pasta:…", "ouvidas", "busca:…"
    QString caminhoDaCapa(const QString &capa) const;                            // um arquivo de onde tirar a capa
    void tocou(int id, const QString &origem);

    Q_INVOKABLE QVariantMap mapa(int id) const;
    Q_INVOKABLE QVariantList albuns(const QString &ordem = QStringLiteral("nome"), const QString &artista = {}, int quantos = 0) const;
    Q_INVOKABLE QVariantMap album(const QString &chave) const;
    Q_INVOKABLE QVariantList artistas() const;
    Q_INVOKABLE QVariantMap buscar(const QString &texto) const;                  // {albuns, artistas}
    Q_INVOKABLE QVariantMap continuar() const;                                   // o que a pessoa ouviu por último
    Q_INVOKABLE QVariantMap pasta(const QString &caminho) const;                 // {nome, caminho, migalhas, dentro}
    Q_INVOKABLE QColor corDaCapa(const QString &capa) const;
    Q_INVOKABLE QString capaDe(const QString &origem) const;
    Q_INVOKABLE QString tempo(const QString &origem) const;                      // "12 músicas, 48 minutos"

    Q_INVOKABLE void curtir(int id);
    Q_INVOKABLE QString novaLista(const QString &nome, const QVariantList &ids = {});
    Q_INVOKABLE void porNaLista(const QString &nome, const QVariantList &ids);
    Q_INVOKABLE void tirarDaLista(const QString &nome, int linha);
    Q_INVOKABLE void moverNaLista(const QString &nome, int de, int para);
    Q_INVOKABLE bool mudarNomeDaLista(const QString &nome, const QString &novo);
    Q_INVOKABLE void apagarLista(const QString &nome);
    Q_INVOKABLE void desfazer();
    Q_INVOKABLE QString trazerLista(const QUrl &u);
    Q_INVOKABLE void porPasta(const QUrl &u);
    Q_INVOKABLE void tirarPasta(const QString &p);
    Q_INVOKABLE void ler();
    Q_INVOKABLE void mostrarNaPasta(int id) const;
    Q_INVOKABLE void abrirPastaDeMusicas() const;
    Q_INVOKABLE bool corrigir(int id, const QVariantMap &d);
    Q_INVOKABLE void paraLixeira(int id);
    static bool ehMusica(const QString &nome);
    static QString chaveDaCapa(const Faixa &f);

Q_SIGNALS:
    void mudou();
    void lendoMudou();
    void listasMudaram();
    void curtiu(int id);
    void aviso(const QString &texto, bool desfazer);
    void sumiu(const QStringList &caminhos);

private:
    struct Lista { QString nome; QStringList caminhos; };
    static Faixa lerArquivo(const QString &caminho, qint64 mexida, qint64 tamanho);
    void arrumar();                                   // álbuns, artistas e números, depois de ler
    void juntar(const QList<Faixa> &novas, const QSet<QString> &existem, const QStringList &dirs);
    void guardar() const; void carregar(); void guardarDados() const;
    void lerListas(); bool gravarLista(const Lista &l) const; Lista *lista(const QString &nome); const Lista *lista(const QString &n) const { return const_cast<Acervo *>(this)->lista(n); }
    static QString arquivoDaLista(const QString &nome);
    QVariantMap mapaAlbum(const Album &a) const;

    QList<Faixa> m_f; QHash<QString, int> m_por; QHash<QString, Album> m_albuns; QHash<QString, QList<int>> m_artistas; QHash<QString, QString> m_capas; mutable QMutex m_travaCapas;
    QStringList m_pastas, m_curtidas; QList<Lista> m_listas; Lista m_apagada; QVariantMap m_ultimo;
    int m_versao = 0, m_total = 0; bool m_lendo = false, m_deNovo = false, m_primeira = false; std::atomic<int> m_lidas{0}; std::atomic<bool> m_parar{false};
    QFileSystemWatcher m_vigia; QTimer m_esperar, m_salvar, m_andamento;
};

// as linhas de uma lista na tela
class Tocador;
class Faixas : public QAbstractListModel
{
    Q_OBJECT
    Q_PROPERTY(QString origem READ origem WRITE setOrigem NOTIFY origemMudou)
    Q_PROPERTY(QString ordem READ ordem WRITE setOrdem NOTIFY ordemMudou)
    Q_PROPERTY(bool contrario READ contrario WRITE setContrario NOTIFY ordemMudou)
    Q_PROPERTY(int limite MEMBER m_limite NOTIFY origemMudou)
    Q_PROPERTY(int contagem READ rowCount NOTIFY contagemMudou)
public:
    enum Papel { Fid = Qt::UserRole + 1, Titulo, Artista, NomeAlbum, Chave, Capa, Tempo, Curtida, Numero, Disco, Caminho };
    explicit Faixas(QObject *pai = nullptr);
    static Acervo *acervo; static Tocador *tocador;
    int rowCount(const QModelIndex &p = {}) const override { return p.isValid() ? 0 : int(m_ids.size()); }
    QVariant data(const QModelIndex &i, int r) const override;
    QHash<int, QByteArray> roleNames() const override;
    QString origem() const { return m_origem; }
    void setOrigem(const QString &o) { if (o == m_origem) return; m_origem = o; Q_EMIT origemMudou(); refazer(); }
    QString ordem() const { return m_ordem; }
    void setOrdem(const QString &o) { if (o == m_ordem) return; m_ordem = o; Q_EMIT ordemMudou(); refazer(); }
    bool contrario() const { return m_contrario; }
    void setContrario(bool c) { if (c == m_contrario) return; m_contrario = c; Q_EMIT ordemMudou(); refazer(); }
    Q_INVOKABLE QVariantList ids() const { QVariantList l; l.reserve(m_ids.size()); for (int i : m_ids) l << i; return l; }
    Q_INVOKABLE int linhaDe(int id) const { return int(m_ids.indexOf(id)); }
    Q_INVOKABLE void mover(int de, int para);
Q_SIGNALS:
    void origemMudou();
    void ordemMudou();
    void contagemMudou();
private:
    void refazer();
    QList<int> m_ids; QString m_origem, m_ordem; bool m_contrario = false, m_movendo = false; int m_limite = 0;
};
