#pragma once
#include <QFileSystemWatcher>
#include <QImage>
#include <QObject>
#include <QTimer>
#include <QUrl>
#include <QVariant>
#include <atomic>
#include <memory>

// O que a janela Informações mostra de um arquivo, de uma pasta ou de vários itens (desenho "Bloco 4", prancha 2), e o que
// dá para mudar nela: nome, etiquetas (Sistema), app que abre, quem pode mexer. Contar uma pasta grande, valer para o que
// está dentro e conferir o arquivo acontecem fora da tela principal e param se a janela fechar.
class Detalhes : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QList<QUrl> urls READ urls WRITE setUrls NOTIFY mudou)
    Q_PROPERTY(QVariantMap d READ d NOTIFY mudou)                      // o que não depende de contar
    Q_PROPERTY(QVariantMap conta READ conta NOTIFY contaMudou)         // {pronta, tamanho, resumo, partes: [{nome, texto, parte, cor}]}
    Q_PROPERTY(QVariantMap app READ app NOTIFY appMudou)               // {id, nome, icone} ou vazio
    Q_PROPERTY(QVariantMap acesso READ acesso NOTIFY acessoMudou)      // {mostra, dono, eu, outros, nota, programa}: 0 não abre, 1 só ver, 2 ver e mudar, -1 varia
    Q_PROPERTY(QVariantMap dentro READ dentro NOTIFY dentroMudou)      // {estado: ""|rodando|pronto, itens}
    Q_PROPERTY(QVariantMap prova READ prova NOTIFY provaMudou)         // {estado: ""|lendo|pronto|erro, parte, codigo, igual: ""|sim|nao|invalido}
public:
    static QImage quadro(const QString &video, int lado);
    explicit Detalhes(QObject *pai = nullptr);
    ~Detalhes() override;

    QList<QUrl> urls() const { return m_urls; }
    void setUrls(const QList<QUrl> &u);
    QVariantMap d() const { return m_d; }
    QVariantMap conta() const { return m_conta; }
    QVariantMap app() const { return m_app; }
    QVariantMap acesso() const { return m_acesso; }
    QVariantMap dentro() const { return m_dentro; }
    QVariantMap prova() const { return m_prova; }

    Q_INVOKABLE void renomear(const QString &nome);
    Q_INVOKABLE void definirApp(const QString &id);                    // o app que passa a abrir este tipo
    Q_INVOKABLE void escolherApp();                                    // "Outro app…": a janela Abrir com
    Q_INVOKABLE void definirAcesso(bool outros, int nivel);
    Q_INVOKABLE void definirPrograma(bool pode);
    Q_INVOKABLE void valerDentro();
    Q_INVOKABLE void conferir(const QString &codigo);                  // compara com o código que o site mostra (vazio: só calcula)
    Q_INVOKABLE void copiarCodigo();

Q_SIGNALS:
    void mudou();
    void contaMudou();
    void appMudou();
    void acessoMudou();
    void dentroMudou();
    void provaMudou();
    void erro(const QString &texto);
    void sumiu();                                                      // todos os itens foram apagados ou movidos

private:
    void ler();
    void lerApp();
    void lerAcesso();
    void contar();
    void parar();
    QStringList caminhos() const;

    QList<QUrl> m_urls;
    QVariantMap m_d, m_conta, m_app, m_acesso, m_dentro, m_prova;
    QString m_mime;
    QFileSystemWatcher m_vigia;
    QTimer m_reler;
    using Freio = std::shared_ptr<std::atomic_bool>;
    Freio m_contagem, m_aplicacao, m_leitura;
};
