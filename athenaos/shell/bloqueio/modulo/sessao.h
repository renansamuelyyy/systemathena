#pragma once
#include <QHash>
#include <QObject>
#include <QPointer>
#include <QVariant>
#include <QtQml/qqmlregistration.h>
#include <KConfigWatcher>
#include <KSharedConfig>

class QScreen;
class QVideoSink;
namespace KScreen { class Dpms; }

// Estado da sessão para a tela de bloqueio e o papel de parede animado.
// A tela de bloqueio (kscreenlocker_greet) e a área de trabalho (plasmashell) são programas diferentes: o que um
// precisa saber do outro passa pelo arquivo athena-bloqueiorc (com aviso de mudança do próprio KDE, sem ficar lendo).
class Sessao : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON
    Q_PROPERTY(bool bloqueada READ bloqueada NOTIFY bloqueadaMudou)
    Q_PROPERTY(bool telaLigada READ telaLigada NOTIFY telaLigadaMudou)
    Q_PROPERTY(QString pastaCache READ pastaCache CONSTANT)
    Q_PROPERTY(QString pastaDados READ pastaDados CONSTANT)   // ~/.local/share/athena
public:
    explicit Sessao(QObject *pai = nullptr);

    bool bloqueada() const { return m_bloqueada; }
    bool telaLigada() const { return m_telaLigada; }
    QString pastaCache() const;
    QString pastaDados() const;

    // relógio de parede em ms (o mesmo nos dois programas)
    Q_INVOKABLE double agora() const;
    // estado compartilhado (grupo/chave em athena-bloqueiorc)
    Q_INVOKABLE QVariant ler(const QString &grupo, const QString &chave, const QVariant &padrao = {}) const;
    Q_INVOKABLE void gravar(const QString &grupo, const QVariantMap &valores);
    Q_INVOKABLE void apagarGrupo(const QString &grupo);
    // guarda o quadro que o vídeo mostra agora (PNG, sem perda) — vira a imagem de partida da próxima vez
    Q_INVOKABLE void guardarQuadro(QObject *saidaDeVideo, const QString &caminho, const QString &grupo, const QVariantMap &valores);
    // quão claro é o papel de parede em cada pedaço (retângulos em fração da tela). Responde em fundoMedido, de 0 a 1
    Q_INVOKABLE void medirFundo(QObject *papel, const QVariantList &pedacos);
    Q_INVOKABLE bool existe(const QString &caminho) const;
    // pergunta agora ao sistema (sem depender do aviso de mudança ter chegado)
    Q_INVOKABLE bool consultarBloqueio();
    Q_INVOKABLE QString primeiroArquivo(const QString &pasta, const QStringList &filtros) const;

Q_SIGNALS:
    void bloqueadaMudou();
    void telaLigadaMudou();
    void mudou(const QString &grupo);
    void fundoMedido(const QVariantList &claridade);
    void quadroGuardado(const QString &caminho);

private Q_SLOTS:
    void estadoDoBloqueio(bool ativo);

private:
    void atualizarTela();
    bool m_bloqueada = false;
    bool m_telaLigada = true;
    KSharedConfig::Ptr m_cfg;
    KConfigWatcher::Ptr m_vigia;
    KScreen::Dpms *m_dpms = nullptr;
    QHash<QScreen *, bool> m_telas;
};
