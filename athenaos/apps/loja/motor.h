#pragma once
// O motor da Loja: instala, atualiza e tira apps do Flathub (libflatpak), do Debian (PackageKit) e os .deb/baixados à mão.
// Um trabalho de cada vez, em ordem; quem demora roda fora da linha da janela.
#include <QDateTime>
#include <QFileSystemWatcher>
#include <QHash>
#include <QObject>
#include <QSet>
#include <QThread>
#include <QThreadPool>
#include <QTimer>
#include <QVariantMap>
#include <atomic>
#include <functional>
#include <memory>

class Catalogo;
typedef struct _GCancellable GCancellable;
class Pacotes;

struct Trabalho {
    QString id, nome, icone, tipo;              // tipo: instalar, atualizar, tirar, sistema
    QString estado = QStringLiteral("fila");    // fila, preparando, baixando, instalando, tirando
    QStringList refs; bool debian = false, dados = false; double parte = 0; qint64 baixado = 0, total = 0; double porSegundo = 0; qint64 marca = 0, baixadoMarca = 0;
    GCancellable *parar = nullptr; bool cancelado = false;
};
struct Instalado { QString id, ref, versao, nome, icone, desktop, de; qint64 tamanho = 0; bool dePessoa = false; };      // de: flathub, debian, programa

class Motor : public QObject
{
    Q_OBJECT
    Q_PROPERTY(int pulso READ pulso NOTIFY andou)                   // muda a cada passo de um trabalho
    Q_PROPERTY(int mudancas READ mudancas NOTIFY mudou)             // muda quando um app entra, sai ou dá erro
    Q_PROPERTY(QVariantList trabalhos READ trabalhos NOTIFY mudou)
    Q_PROPERTY(QVariantList instalados READ instalados NOTIFY mudou)
    Q_PROPERTY(QVariantList atualizacoes READ atualizacoes NOTIFY atualizacoesMudaram)
    Q_PROPERTY(int quantasAtualizacoes READ quantasAtualizacoes NOTIFY atualizacoesMudaram)
    Q_PROPERTY(bool procurando READ procurando NOTIFY atualizacoesMudaram)
    Q_PROPERTY(bool esperandoRede READ esperandoRede NOTIFY atualizacoesMudaram)      // internet limitada: não procurou sozinha
    Q_PROPERTY(QString erroAoProcurar READ erroAoProcurar NOTIFY atualizacoesMudaram)
    Q_PROPERTY(QDateTime procurouEm READ procurouEm NOTIFY atualizacoesMudaram)
    Q_PROPERTY(bool pedeReiniciar READ pedeReiniciar NOTIFY atualizacoesMudaram)
    Q_PROPERTY(bool ligado READ ligado NOTIFY discoMudou)           // tem internet
    Q_PROPERTY(double livre READ livre NOTIFY discoMudou)
    Q_PROPERTY(double cabe READ cabe NOTIFY discoMudou)
    Q_PROPERTY(bool aoVivo READ aoVivo CONSTANT)                    // no pendrive sem guardar: o que for instalado some ao desligar
    Q_PROPERTY(QString onde READ onde CONSTANT)                     // "no SSD", "no pendrive", "nesta sessão"
    Q_PROPERTY(bool atualizandoCatalogo READ atualizandoCatalogo NOTIFY catalogoAndou)
public:
    explicit Motor(Catalogo *c, QObject *pai = nullptr); ~Motor() override;
    int pulso() const { return m_pulso; } int mudancas() const { return m_mudancas; } QVariantList trabalhos() const; QVariantList instalados() const; QVariantList atualizacoes() const { return m_atualizacoes; } int quantasAtualizacoes() const { return m_atualizacoes.isEmpty() && m_guardadas > 0 && !m_procurouAgora ? m_guardadas : int(m_atualizacoes.size()); }
    bool procurando() const { return m_procurando > 0; } QString erroAoProcurar() const { return m_erroProcura; } QDateTime procurouEm() const { return m_procurouEm; } bool pedeReiniciar() const { return m_reiniciar; } bool ligado() const; bool limitada() const; bool esperandoRede() const { return m_esperandoRede; } double livre() const { return m_livre; } double cabe() const { return m_cabe; } bool aoVivo() const { return m_aoVivo; } QString onde() const { return m_onde; } bool atualizandoCatalogo() const { return m_catalogoAndando; }
    bool trabalhando() const { return !m_fila.isEmpty(); }

    Q_INVOKABLE QVariantMap estado(const QString &id) const;        // {instalado, estado, parte, baixado, total, falta, erro}
    Q_INVOKABLE void instalar(const QString &id);
    Q_INVOKABLE void cancelar(const QString &id);
    Q_INVOKABLE void tirar(const QString &id, bool dados);          // dados: apaga também o que o app guardou
    Q_INVOKABLE void abrir(const QString &id);
    Q_INVOKABLE void atualizar(const QString &id);
    Q_INVOKABLE void atualizarTudo();
    Q_INVOKABLE void procurarAtualizacoes(bool agora);
    Q_INVOKABLE void olhar(const QString &id);                      // tamanho e permissões de verdade; responde em "olhou"
    Q_INVOKABLE void esquecerErro(const QString &id) { if (m_erros.remove(id)) { ++m_mudancas; Q_EMIT mudou(); } }
    Q_INVOKABLE void tamanhoDosDados(const QString &id);            // responde em "dadosDe"
    Q_INVOKABLE void abrirPermissoes(); Q_INVOKABLE void reiniciar(); Q_INVOKABLE void guardarNoPendrive(); Q_INVOKABLE void abrirSite(const QString &u);
    Q_INVOKABLE void renovarCatalogo(bool agora);
Q_SIGNALS:
    void andou(); void mudou(); void atualizacoesMudaram(); void discoMudou(); void catalogoAndou();
    void olhou(const QString &id, const QVariantMap &o); void dadosDe(const QString &id, double bytes); void terminou(const QString &id, const QString &nome, const QString &tipo, bool deuCerto, const QString &erro); void vazia(); void aviso(const QString &t);
private:
    void rever(); void medirDisco(); void proximo(); void acordado(bool sim); void rodarFlatpak(std::shared_ptr<Trabalho> t); void rodarDebian(std::shared_ptr<Trabalho> t); void rodarPrograma(std::shared_ptr<Trabalho> t); void fim(std::shared_ptr<Trabalho> t, const QString &erro); void juntarAtualizacoes(); void entrar(std::shared_ptr<Trabalho> t); void ligarPacotes(); void baixarListas();
    uint m_acordado = 0; bool m_acordar = false, m_pedindo = false;
    std::shared_ptr<Trabalho> achar(const QString &id) const;
    Catalogo *m_cat; QList<std::shared_ptr<Trabalho>> m_fila; QHash<QString, Instalado> m_inst; QHash<QString, QString> m_erros; QHash<QString, QVariantMap> m_olhados; QSet<QString> m_deFabrica;
    bool m_esperandoRede = false;
    QThreadPool m_um, m_vista; QFileSystemWatcher m_vigia; QTimer m_espera, m_disco; QVariantList m_atualizacoes, m_attFlatpak, m_attSistema; QStringList m_pacotesNovos; QString m_erroProcura, m_onde; QDateTime m_procurouEm; Pacotes *m_pk = nullptr; QThread m_linhaPk; std::shared_ptr<Trabalho> m_doPk;
    int m_pulso = 0, m_mudancas = 0, m_procurando = 0, m_guardadas = 0, m_vez = 0; bool m_procurouAgora = false, m_reiniciar = false, m_aoVivo = false, m_catalogoAndando = false; double m_livre = 0, m_cabe = 0; std::atomic<bool> m_saindo = false;
};
