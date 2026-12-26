#pragma once
#include <QKeySequence>
#include <QObject>
#include <QVariant>
#include <memory>

class KKeySequenceRecorder;
class QWindow;

// Atalhos do teclado que valem em todo o sistema. Quem guarda e escuta é o serviço de atalhos do KWin (org.kde.kglobalaccel);
// aqui fica a lista com nomes claros, a gravação de uma combinação nova e o que fazer quando ela já é de outro.
class Atalhos : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QVariantList grupos READ grupos NOTIFY mudou)          // [{titulo, itens: [{id, nome, icone, teclas, mudado}]}]
    Q_PROPERTY(bool gravando READ gravando NOTIFY gravandoMudou)
    Q_PROPERTY(QString parcial READ parcial NOTIFY parcialMudou)       // o que já está apertado enquanto grava: "Meta+Shift+"
public:
    explicit Atalhos(QObject *pai = nullptr);
    ~Atalhos() override;
    QVariantList grupos();
    bool gravando() const;
    QString parcial() const;
    Q_INVOKABLE void gravar(QWindow *janela);                          // espera a combinação; o sistema não reage a ela enquanto isso
    Q_INVOKABLE void parar();
    // tenta usar: {ok} ou {dono, donoIcone, donoId} quando já é de outro, ou {recusa: "por quê"}
    Q_INVOKABLE QVariantMap usar(const QString &id, const QString &teclas);
    Q_INVOKABLE void tomar(const QString &id, const QString &teclas);  // tira de quem tinha e usa
    Q_INVOKABLE void tirar(const QString &id);
    Q_INVOKABLE void voltar(const QString &id);
    Q_INVOKABLE void voltarTudo();
    Q_INVOKABLE void adicionarApp(const QString &desktop);             // um app instalado entra na lista
    Q_INVOKABLE QVariantList appsParaAdicionar();
Q_SIGNALS:
    void mudou();
    void gravandoMudou();
    void parcialMudou();
    void gravou(const QString &teclas);
private:
    struct Acao { QString componente, unica, nome, icone, grupo; QList<QKeySequence> padrao; };
    void montar();
    const Acao *achar(const QString &id) const;
    static QStringList endereco(const Acao &a);
    QList<QKeySequence> teclas(const Acao &a) const;
    void definir(const Acao &a, const QList<QKeySequence> &l);
    QList<Acao> m_acoes;
    std::unique_ptr<KKeySequenceRecorder> m_gravador;
};
