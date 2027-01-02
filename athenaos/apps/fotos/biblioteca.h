#pragma once
// A biblioteca de fotos: acha as fotos e vídeos das pastas da pessoa, guarda favoritas e álbuns, manda para a
// Lixeira e traz de volta, acha repetidas e monta as lembranças. Tudo no próprio computador, sem internet.
#include <QHash>
#include <QJsonObject>
#include <QObject>
#include <QThreadPool>
#include <QTimer>
#include <QUrl>
#include <QVariant>
#include <atomic>
#include <memory>
#include <vector>
#include "foto.h"

class QFileSystemWatcher;

class Biblioteca : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool podeDesfazer READ podeDesfazer NOTIFY desfazerMudou)       // há fotos apagadas agora há pouco para trazer de volta
    Q_PROPERTY(int zoomGuardado READ zoomGuardado WRITE guardarZoom CONSTANT)
    Q_PROPERTY(int nFotos READ nFotos NOTIFY mudou)
    Q_PROPERTY(int nVideos READ nVideos NOTIFY mudou)
    Q_PROPERTY(bool lendo READ lendo NOTIFY lendoMudou)
    Q_PROPERTY(bool pronta READ pronta NOTIFY lendoMudou)
    Q_PROPERTY(QVariantList albuns READ albuns NOTIFY mudou)
    Q_PROPERTY(QVariantList pastas READ pastas NOTIFY mudou)
    Q_PROPERTY(int nApagadas READ nApagadas NOTIFY mudou)
    Q_PROPERTY(int versao READ versao NOTIFY mudou)
    Q_PROPERTY(QVariantList repetidas READ repetidas NOTIFY repetidasMudou)
    Q_PROPERTY(int procurando READ procurando NOTIFY repetidasMudou)     // 0–100 enquanto procura; -1 = parado
public:
    explicit Biblioteca(QObject *pai = nullptr);
    ~Biblioteca() override;

    int nFotos() const { return m_nFotos; }
    int nVideos() const { return m_nVideos; }
    bool lendo() const { return m_lendo; }
    bool pronta() const { return m_pronta; }
    int versao() const { return m_versao; }
    int nApagadas() const { return m_apagadas.size(); }
    QVariantList albuns() const;
    QVariantList pastas() const;
    QVariantList repetidas() const { return m_repetidas; }
    int procurando() const { return m_procurando; }

    const Foto &foto(int id) const { static const Foto nada; return id >= 0 && id < int(m_fotos.size()) ? m_fotos[id] : nada; }
    std::vector<int> ids(const QString &vista, const QString &busca) const;      // na ordem em que aparecem
    bool favorita(int id) const { return m_favoritas.contains(foto(id).caminho); }

    int zoomGuardado() const;                            // athenarc [Fotos] Zoom
    void guardarZoom(int n);
    Q_INVOKABLE void comecar();                         // lê o índice guardado e procura o que mudou
    Q_INVOKABLE void atualizar();
    Q_INVOKABLE QVariantMap dados(int id) const;
    Q_INVOKABLE QVariantMap detalhes(int id) const;     // o painel de informações (EXIF, cores)
    Q_INVOKABLE void favoritar(const QList<int> &ids, bool sim);
    Q_INVOKABLE void apagar(const QList<int> &ids);     // vai para a Lixeira (aparece em Apagadas)
    Q_INVOKABLE void desfazerApagar();
    bool podeDesfazer() const { return !m_ultimasApagadas.isEmpty(); }
    Q_INVOKABLE void restaurar(const QList<int> &ids);
    Q_INVOKABLE void apagarDeVez(const QList<int> &ids);
    Q_INVOKABLE QString renomear(int id, const QString &nome);     // devolve o erro ("" = deu certo)
    Q_INVOKABLE bool criarAlbum(const QString &nome, const QList<int> &ids);
    Q_INVOKABLE void porNoAlbum(const QString &nome, const QList<int> &ids);
    Q_INVOKABLE void tirarDoAlbum(const QString &nome, const QList<int> &ids);
    Q_INVOKABLE bool renomearAlbum(const QString &nome, const QString &novo);
    Q_INVOKABLE void apagarAlbum(const QString &nome);
    Q_INVOKABLE void porPasta(const QUrl &pasta);
    // janela do sistema para escolher uma pasta (pelo "portal": roda fora do app). "para" volta junto na resposta
    Q_INVOKABLE void pedirPasta(const QString &titulo, const QString &botao, const QString &para);
    Q_INVOKABLE void tirarPasta(const QString &pasta);
    Q_INVOKABLE void copiar(const QList<int> &ids);
    Q_INVOKABLE void copiarPara(const QList<int> &ids, const QUrl &pasta);
    Q_INVOKABLE void enviarAoCelular(const QList<int> &ids);
    Q_INVOKABLE void enviarPorEmail(const QList<int> &ids);
    Q_INVOKABLE void mostrarNoArquivos(int id);
    Q_INVOKABLE QString paraImprimir(const QList<int> &ids);       // um PDF com uma foto por folha, virado conforme a foto ("" = não deu)
    Q_INVOKABLE void papelDeParede(int id);
    Q_INVOKABLE void verNoMapa(double lat, double lon);
    Q_INVOKABLE void abrirVideo(int id);
    Q_INVOKABLE QStringList caminhos(const QList<int> &ids) const;
    Q_INVOKABLE QVariantList enderecos(const QList<int> &ids) const;
    Q_INVOKABLE QVariantList meses(int colunas) const;       // linhas de cartões da vista Meses
    Q_INVOKABLE QVariantList anos() const;
    Q_INVOKABLE QVariantList lembrancas() const;
    Q_INVOKABLE QVariantMap lembranca(const QString &chave) const;
    Q_INVOKABLE void procurarRepetidas();
    Q_INVOKABLE void ficarComAMelhor(int grupo);             // -1 = em todos os grupos
    void exportarLembrancas() const;                         // para o widget da área de trabalho

    // arquivo aberto de fora (dois cliques no Arquivos): ele e os vizinhos da pasta
    int abrirArquivo(const QString &caminho);
    int idDe(const QString &caminho) const { return m_porCaminho.value(caminho, -1); }

    // edição: a original fica guardada e a receita permite continuar de onde parou
    struct Edicao { QString original; QJsonObject receita; };
    bool editada(const QString &caminho) const { return m_edicoes.contains(caminho); }
    Edicao edicao(const QString &caminho) const { return m_edicoes.value(caminho); }
    void guardarEdicao(const QString &caminho, const Edicao &e);
    void esquecerEdicao(const QString &caminho);
    void arquivoMudou(const QString &caminho);               // relê um arquivo (acabou de ser salvo)
    static QString pastaDados();
    static QString pastaCache();

Q_SIGNALS:
    void mudou();                 // a lista mudou (fotos novas, álbuns, apagadas…)
    void fotoMudou(int id);       // só esta (favorita, editada, nome)
    void lendoMudou();
    void repetidasMudou();
    void pastaEscolhida(const QUrl &pasta, const QString &para);
    void semPortal(const QString &titulo, const QString &para);
    void leuTudo();               // acabou de conferir todas as pastas
    void aviso(const QString &texto, bool desfazer);
    void desfazerMudou();

private Q_SLOTS:
    void respostaDoPortal(uint r, const QVariantMap &m);
private:
    QString m_pedidoPara;
    struct Leitura { std::vector<Foto> novas; QSet<QString> vistas; QStringList pastas; bool completa = true; };
    void ler();
    void receber(const std::shared_ptr<Leitura> &l, bool fim);
    void lerApagadas();
    void contar();
    void guardarDados();
    void carregarDados();
    void guardarIndice();
    bool carregarIndice();
    void acharMovidas();
    void limparMiniaturas();
    bool m_limpou = false;
    QStringList raizes() const;
    static Foto lerFoto(const QFileInfo &fi);
    static void marcar(Foto &f);
    int por(const Foto &f);
    void trocarCaminho(const QString &de, const QString &para);
    QString titulo(const std::vector<int> &ids, qint64 ini, qint64 fim) const;
    std::vector<int> capas(const std::vector<int> &ids, int n) const;
    QVariantList enderecosDe(const std::vector<int> &ids) const;
    struct Memoria { QString chave, titulo, sub, quando; std::vector<int> ids, capa; };
    const std::vector<Memoria> &memorias() const;
    std::vector<Memoria> montarMemorias() const;
    mutable std::vector<Memoria> m_memorias;
    mutable int m_memVersao = -1;
    mutable QDate m_memDia;

    std::vector<Foto> m_fotos;            // a posição é o id (não muda enquanto o app está aberto)
    QHash<QString, int> m_porCaminho;
    QHash<QString, qint64> m_favoritas;   // caminho → tamanho (para achar de novo se a pessoa mudar a foto de pasta)
    struct Album { QString nome; QStringList fotos; QHash<QString, qint64> tamanhos; };
    QList<Album> m_albuns;
    Album *album(const QString &nome);
    const Album *album(const QString &nome) const { return const_cast<Biblioteca *>(this)->album(nome); }
    QHash<QString, Edicao> m_edicoes;
    QStringList m_pastasExtras;
    struct Apagada { int id; QString original, info; qint64 quando; };
    QList<Apagada> m_apagadas;
    QList<int> m_ultimasApagadas;
    qint64 m_apagouEm = 0;
    std::vector<int> m_pastaAberta;       // fotos da pasta do arquivo aberto de fora
    QVariantList m_repetidas;
    QList<QList<int>> m_grupos;
    int m_procurando = -1;
    int m_nFotos = 0, m_nVideos = 0, m_versao = 0;
    bool m_lendo = false, m_pronta = false, m_deNovo = false, m_comecou = false, m_indiceMudou = false;
    QThreadPool m_fila;
    std::shared_ptr<std::atomic_bool> m_parar = std::make_shared<std::atomic_bool>(false);
    QFileSystemWatcher *m_vigia = nullptr;
    QTimer m_espera, m_gravar;
};
