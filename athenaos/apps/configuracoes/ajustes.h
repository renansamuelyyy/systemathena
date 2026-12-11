#pragma once
#include <QColor>
#include <functional>
#include <QObject>
#include <QUrl>
#include <QVariantList>

#include <KConfigWatcher>

class QProcess;

// Tudo o que as páginas leem e mudam. Cada ajuste vai para o arquivo de configuração de quem cuida dele
// (kdeglobals, kwinrc, athenarc…) e o sistema é avisado na hora; nada fica guardado só aqui.
class Ajustes : public QObject
{
    Q_OBJECT
    // Aparência
    Q_PROPERTY(bool escuro READ escuro NOTIFY temaMudou)
    Q_PROPERTY(QString modo READ modo NOTIFY temaMudou)                   // claro, escuro, auto
    Q_PROPERTY(QColor destaque READ destaque NOTIFY temaMudou)
    Q_PROPERTY(QString estiloIcones READ estiloIcones NOTIFY temaMudou)   // vidro, plano
    Q_PROPERTY(bool iconesGrafite READ iconesGrafite NOTIFY temaMudou)    // no escuro, ícones de fundo grafite
    Q_PROPERTY(QString papel READ papel NOTIFY papelMudou)
    Q_PROPERTY(QVariantList papeis READ papeis NOTIFY papelMudou)
    Q_PROPERTY(int papelAjuste READ papelAjuste NOTIFY papelMudou)             // 0 preencher, 1 ajustar, 2 esticar, 3 centralizar, 4 lado a lado
    Q_PROPERTY(bool papelBloqueio READ papelBloqueio NOTIFY papelMudou)        // usar também na tela de bloqueio
    Q_PROPERTY(bool papelCadaHora READ papelCadaHora NOTIFY papelMudou)        // trocar sozinho a cada hora
    // papel animado (athena-bloqueiorc [Vivo]): saída ao desbloquear, animar na área de trabalho, reduzir movimento
    Q_PROPERTY(QString vivoSaida READ vivoSaida NOTIFY vivoMudou)
    Q_PROPERTY(bool vivoNaArea READ vivoNaArea NOTIFY vivoMudou)
    Q_PROPERTY(bool vivoReduzir READ vivoReduzir NOTIFY vivoMudou)
    Q_PROPERTY(bool adicionandoVideo READ adicionandoVideo NOTIFY vivoMudou)
    // conta da pessoa (Sistema): nome e a foto escolhida (vazia = a foto padrão anônima)
    Q_PROPERTY(QString nomeConta READ nomeConta CONSTANT)
    Q_PROPERTY(QUrl fotoConta READ fotoConta NOTIFY fotoMudou)
    // Doca e área de trabalho
    Q_PROPERTY(bool iconesAnimados READ iconesAnimados NOTIFY docaMudou)
    Q_PROPERTY(QVariantList appsDaDoca READ appsDaDoca NOTIFY docaMudou)
    // Multitarefa
    Q_PROPERTY(bool cantoAtivo READ cantoAtivo NOTIFY kwinMudou)
    Q_PROPERTY(bool encaixar READ encaixar NOTIFY kwinMudou)
    Q_PROPERTY(int areas READ areas NOTIFY kwinMudou)
    // Telas
    Q_PROPERTY(QVariantList telas READ telas NOTIFY telasMudou)
    Q_PROPERTY(bool luzNoturna READ luzNoturna NOTIFY kwinMudou)
    Q_PROPERTY(int temperatura READ temperatura NOTIFY kwinMudou)
    Q_PROPERTY(QString luz READ luz NOTIFY kwinMudou)
    Q_PROPERTY(bool dinamicas READ dinamicas NOTIFY kwinMudou)
    // Som
    Q_PROPERTY(qreal volume READ volume NOTIFY somMudou)
    Q_PROPERTY(bool mudo READ mudo NOTIFY somMudou)
    Q_PROPERTY(QVariantList saidas READ saidas NOTIFY somMudou)
    Q_PROPERTY(qreal volumeMic READ volumeMic NOTIFY somMudou)
    Q_PROPERTY(QVariantList entradas READ entradas NOTIFY somMudou)

public:
    explicit Ajustes(QObject *pai = nullptr);

    bool escuro() const { return m_escuro; }
    QString modo() const;
    QColor destaque() const { return m_destaque; }
    QString estiloIcones() const;
    bool iconesGrafite() const;
    QString papel() const { return m_papel; }
    QVariantList papeis() const { return m_papeis; }
    int papelAjuste() const { return m_ajuste; }
    bool papelBloqueio() const;
    bool papelCadaHora() const { return m_cadaHora; }
    QString vivoSaida() const;
    bool vivoNaArea() const;
    bool vivoReduzir() const;
    bool adicionandoVideo() const { return m_adicionandoVideo; }
    QString nomeConta() const;
    QUrl fotoConta() const;
    bool iconesAnimados() const;
    QVariantList appsDaDoca() const;
    bool cantoAtivo() const;
    bool encaixar() const;
    int areas() const;
    QVariantList telas() const { return m_telas; }
    bool luzNoturna() const;
    int temperatura() const;
    qreal volume() const { return m_volume; }
    bool mudo() const { return m_mudo; }
    QVariantList saidas() const { return m_saidas; }
    qreal volumeMic() const { return m_volumeMic; }
    QVariantList entradas() const { return m_entradas; }

    Q_INVOKABLE void definirModo(const QString &modo);
    Q_INVOKABLE void definirDestaque(const QColor &cor);
    Q_INVOKABLE void definirEstiloIcones(const QString &estilo);
    Q_INVOKABLE void definirIconesGrafite(bool sim);
    Q_INVOKABLE void definirPapel(const QString &caminho);
    Q_INVOKABLE void adicionarPapel(const QUrl &arquivo);
    Q_INVOKABLE void adicionarVideo(const QUrl &arquivo);
    // recorte em frações da imagem: centro (cx, cy) e lado (fração da largura)
    Q_INVOKABLE void salvarFoto(const QUrl &arquivo, qreal cx, qreal cy, qreal lado);
    Q_INVOKABLE void usarFotoPadrao();
    Q_INVOKABLE void definirVivoSaida(const QString &saida);
    Q_INVOKABLE void definirVivoNaArea(bool sim);
    Q_INVOKABLE void definirVivoReduzir(bool sim);
    Q_INVOKABLE void definirAjustePapel(int indice);
    Q_INVOKABLE void definirPapelBloqueio(bool sim);
    Q_INVOKABLE void definirPapelCadaHora(bool sim);
    QString luz() const;                              // desligada, sempre, noite
    Q_INVOKABLE void definirLuz(const QString &modo);
    bool dinamicas() const;                           // áreas de trabalho dinâmicas
    Q_INVOKABLE void definirDinamicas(bool sim);
    Q_INVOKABLE bool kcmExiste(const QString &kcm) const;
    Q_INVOKABLE void abrirKcm(const QString &kcm);
    // área de trabalho: entrar no modo de edição (mover/apagar widgets) ou abrir a lista para adicionar
    Q_INVOKABLE void editarAreaDeTrabalho(bool adicionarWidgets);

    Q_INVOKABLE void definirIconesAnimados(bool sim);
    Q_INVOKABLE void definirIconeApp(const QString &app, const QString &arquivo);   // "" = o do tema
    Q_INVOKABLE void iconeDeImagem(const QString &app, const QUrl &imagem);       // foto da pessoa no molde

    Q_INVOKABLE void definirCantoAtivo(bool sim);
    Q_INVOKABLE void definirEncaixar(bool sim);
    Q_INVOKABLE void definirAreas(int n);

    Q_INVOKABLE void lerTelas();
    Q_INVOKABLE void definirResolucao(const QString &tela, const QString &modo);
    Q_INVOKABLE void definirEscala(const QString &tela, qreal escala);
    Q_INVOKABLE void definirRotacao(const QString &tela, const QString &rotacao);
    Q_INVOKABLE void definirLuzNoturna(bool sim);
    Q_INVOKABLE void definirTemperatura(int kelvin);

    Q_INVOKABLE void lerSom();
    Q_INVOKABLE void definirVolume(qreal v);
    Q_INVOKABLE void definirMudo(bool sim);
    Q_INVOKABLE void definirSaida(int id);
    Q_INVOKABLE void definirVolumeMic(qreal v);
    Q_INVOKABLE void definirEntrada(int id);

Q_SIGNALS:
    void temaMudou();
    void papelMudou();
    void vivoMudou();
    void fotoMudou();
    void docaMudou();
    void kwinMudou();
    void telasMudou();
    void somMudou();
    void aviso(const QString &texto);

private:
    void lerTema();
    void lerPapeis();
    void aplicarTema();
    void avisarKWin();
    void avisarDoca();
    void scriptPlasma(const QString &js);
    void papelNoBloqueio();
    void rodar(const QString &programa, const QStringList &args, std::function<void(int, const QByteArray &)> fim = {});

    bool m_escuro = false;
    QColor m_destaque;
    QString m_papel;
    QVariantList m_papeis, m_telas, m_saidas, m_entradas;
    qreal m_volume = 0, m_volumeMic = 0;
    bool m_mudo = false;
    int m_ajuste = 0;
    bool m_cadaHora = false;
    bool m_adicionandoVideo = false;
    qint64 m_fotoVersao = 0;
    void iconeDaConta(const QString &arquivo);
    KConfigWatcher::Ptr m_vivo;
    KConfigWatcher::Ptr m_globais, m_kwin, m_athena;
};
