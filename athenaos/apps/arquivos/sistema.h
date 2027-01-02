#pragma once
#include "../comum/hora.h"
#include <KConfigWatcher>

#include <QColor>
#include <QHash>
#include <QObject>
#include <QUrl>
#include <QVariant>

class QWindow;

// Tudo o que o Arquivos faz no sistema: abrir, copiar, mover, lixeira, renomear, desfazer, dispositivos,
// etiquetas, tema. As operações são do KIO (as mesmas do KDE): o andamento aparece nas notificações e
// conflitos (arquivo que já existe) abrem a pergunta padrão.
class Sistema : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool escuro READ escuro NOTIFY temaMudou)
    Q_PROPERTY(QColor destaque READ destaque NOTIFY temaMudou)
    Q_PROPERTY(QVariantMap lugares READ lugares CONSTANT)
    Q_PROPERTY(QVariantList nuvens READ nuvens NOTIFY nuvensMudou)          // contas de nuvem: [{id, nome, url}]
    Q_PROPERTY(QVariantList dispositivos READ dispositivos NOTIFY dispositivosMudou)
    Q_PROPERTY(QVariantList discos READ discos NOTIFY discosMudou)          // "Este computador": [{udi, nome, sub, total, livre, montado, url, cor, icone, ejetavel}]
    Q_PROPERTY(bool podeColar READ podeColar NOTIFY areaMudou)
    Q_PROPERTY(bool podeDesfazer READ podeDesfazer NOTIFY desfazerMudou)
    Q_PROPERTY(QString textoDesfazer READ textoDesfazer NOTIFY desfazerMudou)
    Q_PROPERTY(QStringList etiquetas READ etiquetas CONSTANT)

public:
    explicit Sistema(QObject *pai = nullptr);

    bool escuro() const { return m_escuro; }
    QColor destaque() const { return m_destaque; }
    QVariantMap lugares() const;
    QVariantList discos() const { return m_discos; }
    Q_INVOKABLE void lerDiscos();
    Q_INVOKABLE void destrancar(const QString &udi, const QString &senha);       // disco com senha: abre e monta
    QVariantList nuvens() const { return m_nuvens; }
    Q_INVOKABLE void lerNuvens();
    QVariantList dispositivos() const;
    bool podeColar() const;
    bool podeDesfazer() const;
    QString textoDesfazer() const;
    QStringList etiquetas() const;

    Q_INVOKABLE void abrir(const QList<QUrl> &urls);
    Q_INVOKABLE QVariantList appsPara(const QString &mime) const;      // [{id, nome, icone}]
    Q_INVOKABLE void abrirCom(const QList<QUrl> &urls, const QString &app);   // app vazio: perguntar
    Q_INVOKABLE void copiar(const QList<QUrl> &urls, bool recortar);
    Q_INVOKABLE void colar(const QUrl &destino);
    Q_INVOKABLE void soltar(const QList<QUrl> &urls, const QUrl &destino, bool copiar);
    Q_INVOKABLE void lixeira(const QList<QUrl> &urls);
    Q_INVOKABLE void apagar(const QList<QUrl> &urls);                 // de vez (pergunta antes)
    Q_INVOKABLE void esvaziarLixeira();
    void copiarTudoMeu();                            // escolhe um disco e copia as pastas da pessoa (sai por apagou())
    Q_INVOKABLE void restaurar(const QList<QUrl> &urls);
    Q_INVOKABLE void novaPasta(const QUrl &dentro);
    Q_INVOKABLE void novoDocumento(const QUrl &dentro, const QString &tipo);   // texto | documento | planilha | apresentacao
    Q_INVOKABLE bool renomear(const QUrl &url, const QString &novoNome);
    Q_INVOKABLE void duplicar(const QList<QUrl> &urls);
    Q_INVOKABLE void desfazer();
    Q_INVOKABLE void propriedades(const QList<QUrl> &urls);           // a janela Informações
    Q_INVOKABLE void mostrarNaPasta(const QList<QUrl> &urls) { pedir(urls, true); }
    Q_INVOKABLE QVariantMap etiquetasDe(const QList<QUrl> &urls) const; // {etiqueta: 1 alguns têm, 2 todos têm}
    Q_INVOKABLE void abrirTerminal(const QUrl &pasta);
    Q_INVOKABLE void enviarPorEmail(const QList<QUrl> &urls);
    Q_INVOKABLE void copiarCaminho(const QList<QUrl> &urls);
    Q_INVOKABLE void alternarEtiqueta(const QList<QUrl> &urls, const QString &etiqueta);
    Q_INVOKABLE QString corDaEtiqueta(const QString &etiqueta) const;
    Q_INVOKABLE void montar(const QString &udi);                      // e avisa com montado(url)
    Q_INVOKABLE void ejetar(const QString &udi);
    Q_INVOKABLE QUrl paraUrl(const QString &texto) const;             // "~/x", "/x", "trash:/"...
    Q_INVOKABLE bool existe(const QUrl &url) const;
    Q_INVOKABLE bool temAlgo(const QUrl &url) const;

    // janela do Arquivos (sombra do desenho, mover e redimensionar sem barra de título)
    Q_INVOKABLE void preparar(QWindow *janela);
    Q_INVOKABLE void moverJanela(QWindow *janela);
    Q_INVOKABLE void redimensionar(QWindow *janela, int bordas);

    // FileManager1 (pedido de outros apps: "mostrar na pasta") e novas janelas
    void pedir(const QList<QUrl> &urls, bool selecionar, int especial = 0);      // especial: 1 o que fazer com o .zip ou programa, 2 compactar

    // arquivos compactados e programas baixados (athena-compactados / athena-programas)
    Q_INVOKABLE void analisar(const QUrl &url);                       // → analisado(url, {tipo, nome, forma})
    Q_INVOKABLE int extrair(const QUrl &arquivo, const QUrl &destino, const QString &senha, bool dentro);
    Q_INVOKABLE int compactar(const QList<QUrl> &urls, const QString &nome, const QString &forma, const QString &senha);
    Q_INVOKABLE void infoPrograma(const QUrl &url);                   // → programaInfo(url, {nome, forma, tamanho, icone, loja, origem})
    Q_INVOKABLE int instalarPrograma(const QUrl &url);
    Q_INVOKABLE void abrirPrograma(const QUrl &url);
    Q_INVOKABLE bool podeVirarApp(const QUrl &url) const;             // programa extraído: .desktop, pasta com programa ou executável
    Q_INVOKABLE void adicionarAosApps(const QUrl &url);               // → recado("… está no menu de apps")
    Q_INVOKABLE void abrirNaLoja(const QString &appId);
    Q_INVOKABLE void cancelar(int id);
    Q_INVOKABLE QUrl pastaDentro(const QUrl &arquivo) const;          // onde o "ver por dentro" extrai
    Q_INVOKABLE QVariant lembrado(const QString &chave, const QVariant &padrao) const;      // athenarc [Arquivos]
    Q_INVOKABLE void lembrar(const QString &chave, const QVariant &valor);
    Q_INVOKABLE QString formatoHora() const { return Hora::formato(); }
    Q_INVOKABLE QString tamanhoBonito(qint64 bytes) const;

Q_SIGNALS:
    void temaMudou();
    void dispositivosMudou();
    void discosMudou();
    void senhaErrada(const QString &udi);
    void nuvensMudou();
    void areaMudou();
    void desfazerMudou();
    void criado(const QUrl &url);                  // pasta nova pronta (para renomear em seguida)
    void montado(const QUrl &url);
    void etiquetasMudaram();
    void novaJanela(const QUrl &url, const QList<QUrl> &selecionar, int especial);
    void informacoes(const QList<QUrl> &urls);
    void analisado(const QUrl &url, const QVariantMap &info);
    void programaInfo(const QUrl &url, const QVariantMap &info);
    // tarefa: estado rodando | pronto | erro | senha | senha_errada; resultado = pasta/arquivo/app criado; passo (instalar)
    void tarefa(int id, const QString &tipo, const QString &titulo, int pct, int passo, const QString &estado, const QString &resultado);
    void erro(const QString &texto);
    void apagou();                                  // o apagar terminou (ou a pessoa desistiu)
    void recado(const QString &texto);

private:
    bool pastaExiste(const QUrl &d, const QString &fim = QStringLiteral("Nada foi movido nem copiado."));
    void apagarDeVez(const QStringList &caminhos, const QList<QUrl> &avisar, bool lixeiraToda);
    void lerTema();
    void lerDispositivos();
    QUrl nomeLivre(const QUrl &dentro, const QString &base, const QString &extensao) const;

    bool m_escuro = false;
    QColor m_destaque;
    QVariantList m_dispositivos, m_nuvens; QVariantList m_discos; QStringList m_tentei; bool m_pediDisco = false;
    KConfigWatcher::Ptr m_globais, m_athena;
    QHash<QWindow *, class Janela *> m_janelas;
    int rodar(const QString &tipo, const QString &titulo, const QStringList &args, const QString &senha);
    QHash<int, class QProcess *> m_tarefas;
    int m_proximaTarefa = 1;
};
