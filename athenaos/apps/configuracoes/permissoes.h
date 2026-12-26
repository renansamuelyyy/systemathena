// Permissões dos apps que vêm da Loja (Flatpak): o que cada um alcança e as pastas que vê.
// Lê o que o app pede (metadata) com o que a pessoa mudou por cima (overrides); muda pelo próprio "flatpak override".
#pragma once
#include <QObject>
#include <QUrl>
#include <QVariant>

class Permissoes : public QObject
{
    Q_OBJECT
public:
    using QObject::QObject;
    Q_INVOKABLE QVariantList apps() const;                                              // [{id, nome, icone, quantas}]
    Q_INVOKABLE QVariantMap app(const QString &id) const;                               // {internet, som, aparelhos, avisos, sozinho, pastas: [{chave, nome, icone, mudar}], mexido}
    Q_INVOKABLE void ligar(const QString &id, const QString &qual, bool sim);           // internet, som, aparelhos, avisos, sozinho
    Q_INVOKABLE void pasta(const QString &id, const QString &chave, bool mudar);        // já tem: troca entre ver e mudar
    Q_INVOKABLE void adicionarPasta(const QString &id, const QUrl &onde);
    Q_INVOKABLE void tirarPasta(const QString &id, const QString &chave);
    Q_INVOKABLE void voltar(const QString &id);
    // o que os apps já perguntaram pelas janelinhas (câmera, localização, ver a tela…) e a resposta guardada: [{app, nome, icone, o, texto, sim}]
    Q_INVOKABLE QVariantList respostas() const;
    Q_INVOKABLE void perguntarDeNovo(const QString &app, const QString &o);
Q_SIGNALS:
    void mudou();
private:
    void override(const QString &id, const QStringList &args);
};
