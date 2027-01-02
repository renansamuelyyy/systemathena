#pragma once
// As notas no disco: um arquivo Markdown por nota em ~/.local/share/athena/notas (as pastas são pastas de verdade) e os
// anexos (fotos, desenhos, gravações) em .anexos. Nota trancada: arquivo ".trancada", cifrado com a senha das notas
// (Argon2id + AES-256-GCM), com os anexos dentro; o texto dela nunca fica aberto no disco.
#include <QFileSystemWatcher>
#include <QHash>
#include <QImage>
#include <QMutex>
#include <QObject>
#include <QSet>
#include <QTimer>
#include <functional>
#include "../comum/resumo_nota.h"
#include <QVariantList>

struct NotaInfo {
    QString id;              // caminho dentro da pasta das notas: "Casa/Levar para a praia.md"
    QString titulo, trecho, foto, pasta, compara;
    bool fixada = false, trancada = false; int tarefas = 0; qint64 quando = 0;
};

class Notas : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QVariantList lista READ lista NOTIFY listaMudou)
    Q_PROPERTY(QVariantMap contas READ contas NOTIFY listaMudou)
    Q_PROPERTY(QStringList pastas READ pastas NOTIFY listaMudou)
    Q_PROPERTY(QString vista READ vista WRITE setVista NOTIFY listaMudou)       // todas, fixadas, tarefas, trancadas ou pasta:<nome>
    Q_PROPERTY(QString busca READ busca WRITE setBusca NOTIFY listaMudou)
    Q_PROPERTY(QString aberta READ aberta NOTIFY abertaMudou)                   // id da nota aberta ("" = nenhuma)
    Q_PROPERTY(QVariantMap info READ info NOTIFY abertaMudou)
    Q_PROPERTY(bool pedeSenha READ pedeSenha NOTIFY abertaMudou)                // trancada e ainda fechada
    Q_PROPERTY(bool temSenha READ temSenha NOTIFY abertaMudou)
    Q_PROPERTY(bool destrancadas READ destrancadas NOTIFY abertaMudou)
    Q_PROPERTY(bool ocupada READ ocupada NOTIFY ocupadaMudou)
public:
    explicit Notas(QObject *pai = nullptr);
    ~Notas() override;
    static QString raiz();
    static QString pastaAnexos() { return raiz() + QStringLiteral("/.anexos"); }

    QVariantList lista() const { return m_lista; }
    QVariantMap contas() const { return m_contas; }
    QStringList pastas() const { return m_pastas; }
    QString vista() const { return m_vista; }
    void setVista(const QString &v);
    QString busca() const { return m_busca; }
    void setBusca(const QString &b);
    QString aberta() const { return m_aberta; }
    QVariantMap info() const;
    bool pedeSenha() const { return m_pedeSenha; }
    bool temSenha() const;
    bool destrancadas() const { return !m_chave.isEmpty(); }
    bool ocupada() const { return m_ocupada; }

    Q_INVOKABLE void nova();
    Q_INVOKABLE void abrir(const QString &id);
    Q_INVOKABLE bool abrirCaminho(const QString &caminho);        // vindo da Busca
    Q_INVOKABLE void guardar(const QString &markdown, const QString &titulo);
    Q_INVOKABLE void renomearArquivo();                          // o arquivo ganha o nome do título (ao sair da nota)
    Q_INVOKABLE void apagar(const QString &id);
    Q_INVOKABLE void desfazerApagar();
    Q_INVOKABLE void fixar(const QString &id);
    Q_INVOKABLE void mover(const QString &id, const QString &pasta);
    Q_INVOKABLE QString duplicar(const QString &id);
    Q_INVOKABLE bool novaPasta(const QString &nome);
    Q_INVOKABLE bool renomearPasta(const QString &de, const QString &para);
    Q_INVOKABLE void apagarPasta(const QString &nome);           // as notas dela vão para fora, nada se perde

    Q_INVOKABLE void criarSenha(const QString &senha);
    Q_INVOKABLE void destrancar(const QString &senha);
    Q_INVOKABLE void trancar(const QString &id);
    Q_INVOKABLE void tirarTranca(const QString &id);
    Q_INVOKABLE void trocarSenha(const QString &velha, const QString &nova);
    Q_INVOKABLE void fecharTrancadas();

    Q_INVOKABLE QString guardarFoto(const QUrl &arquivo);        // devolve o nome do anexo
    Q_INVOKABLE QString guardarFotoColada();
    Q_INVOKABLE QString guardarAnexo(const QString &caminho, bool mover);
    Q_INVOKABLE QString guardarDesenho(const QString &json, const QString &nomeVelho);
    Q_INVOKABLE QString lerDesenho(const QString &nome) const;
    Q_INVOKABLE QString caminhoDoAnexo(const QString &nome);     // para tocar ou abrir por fora (das trancadas, uma cópia na memória)
    Q_INVOKABLE bool ehFoto(const QUrl &u) const;
    Q_INVOKABLE void abrirAnexo(const QString &nome);
    Q_INVOKABLE void copiarNota(const QString &markdown, const QString &texto);   // texto para qualquer app, e a nota inteira para colar em outra
    Q_INVOKABLE void copiar(const QString &texto) const;
    Q_INVOKABLE QVariantMap areaDeTransferencia();         // { foto: bool, arquivos: [...], texto: "" }
    Q_INVOKABLE QVariantMap trazer(const QUrl &de);     // { vieram, iguais, trancadas, falhou }
    Q_INVOKABLE void desfazerTrazer();
    QString trazerFotos(const QString &t, const QString &pasta, QStringList *vieram, int *faltam);
    Q_INVOKABLE bool exportarPdf(const QUrl &para);
    Q_INVOKABLE QString paraImprimir();                // o PDF da nota aberta, na memória da sessão ("" = não deu)
    Q_INVOKABLE bool exportarMarkdown(const QUrl &para);
    Q_INVOKABLE void enviarAoCelular(const QString &texto);
    Q_INVOKABLE void enviarPorEmail(const QString &titulo, const QString &texto);
    Q_INVOKABLE bool temCelular() const;
    Q_INVOKABLE QString quando(double ms) const;
    Q_INVOKABLE QString agoraHaPouco() const;
    QImage foto(const QString &nome, const QSize &alvo, bool escuro = false) const;   // de onde estiver (disco ou nota trancada aberta)

Q_SIGNALS:
    void listaMudou();
    void abertaMudou();
    void ocupadaMudou();
    void carregar(const QString &markdown, bool nova);
    void aviso(const QString &texto, bool desfazer);
    void senhaErrada();
    void destrancou();
    void mudouPorFora();

private:
    bool escreverPdf(const QString &c);
    void ler();
    NotaInfo lerNota(const QString &caminho, const QString &pasta) const;
    static NotaInfo resumir(const QString &markdown, NotaInfo n);
    void filtrar();
    QVariantMap comoMapa(const NotaInfo &n) const;
    const NotaInfo *achar(const QString &id) const;
    QString nomeLivre(const QString &pasta, const QString &titulo, const QString &ext, const QString &menos = {}) const;
    QByteArray lerArquivo(const QString &id) const;
    bool gravar(const QString &caminho, const QByteArray &dado, qint64 quando = 0);
    QByteArray fechar(const QString &markdown, const QString &titulo, const QHash<QString, QByteArray> &anexos, bool fixada) const;
    bool abrirFechada(const QByteArray &arquivo, QString *markdown, QHash<QString, QByteArray> *anexos) const;
    QString trazerAnexos(QString markdown, const QJsonObject &de);
    static QStringList anexosDe(const QString &markdown);
    void sumirCom(const QString &caminho) const;
    void comChave(const QString &senha, const QByteArray &sal, std::function<void(QByteArray)> depois);
    void faxina();
    void importar();
    void ocupar(bool s) { if (s != m_ocupada) { m_ocupada = s; Q_EMIT ocupadaMudou(); } }

    QList<NotaInfo> m_notas; QVariantList m_lista; QVariantMap m_contas; QStringList m_pastas;
    QString m_vista = QStringLiteral("todas"), m_busca, m_aberta, m_textoAberto;
    bool m_pedeSenha = false, m_ocupada = false, m_abertaTrancada = false;
    QByteArray m_chave;                                          // só na memória, some 5 minutos depois do último uso
    QHash<QString, QByteArray> m_anexos;                         // os da nota trancada aberta
    mutable QMutex m_trava;
    QTimer m_reler, m_esquecer; QFileSystemWatcher m_vigia; qint64 m_gravei = 0, m_guardadaEm = 0;
    struct Apagada { QString id, lixo; QByteArray dado; qint64 quando = 0; };
    QList<Apagada> m_apagadas; qint64 m_apagouEm = 0;             // para o desfazer
    QHash<QString, QByteArray> m_trazidas; bool m_trouxeSenha = false;      // caminho → selo do texto ("" = pasta nova)
};
