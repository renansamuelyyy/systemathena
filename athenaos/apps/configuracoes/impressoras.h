// Impressoras: as filas do CUPS (documentos, tinta, papel, frente e verso, cor), as que estão por perto e adicionar.
// Tudo que fala com o serviço de impressão roda fora da linha principal: impressora desligada demora a responder.
#pragma once
#include <QObject>
#include <QVariant>
#include <functional>

class Impressoras : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QVariantList lista READ lista NOTIFY mudou)          // [{id, nome, texto, padrao, parada, problema, tinta, trabalhos, papeis, papel, duplex, temDuplex, pb, temCor}]
    Q_PROPERTY(bool leu READ leu NOTIFY mudou)
    Q_PROPERTY(QVariantList perto READ perto NOTIFY pertoMudou)     // [{id, nome, texto, uri, modelo, deviceId}]
    Q_PROPERTY(bool procurando READ procurando NOTIFY pertoMudou)
public:
    using QObject::QObject;
    ~Impressoras() override;
    QVariantList lista() const { return m_lista; }
    bool leu() const { return m_leu; }
    QVariantList perto() const { return m_perto; }
    bool procurando() const { return m_procurando; }
    Q_INVOKABLE bool tem() const;
    Q_INVOKABLE void ler();
    Q_INVOKABLE void procurar();
    Q_INVOKABLE void adicionar(const QVariantMap &qual);                                // responde em adicionou()
    Q_INVOKABLE void olharEndereco(const QString &endereco);                            // responde em achou()
    Q_INVOKABLE void usarSempre(const QString &id);
    Q_INVOKABLE void opcao(const QString &id, const QString &chave, const QString &valor);
    Q_INVOKABLE void cancelar(const QString &id, int trabalho);
    Q_INVOKABLE void pausar(const QString &id, bool sim);
    Q_INVOKABLE void tirar(const QString &id);
    Q_INVOKABLE void teste(const QString &id);
Q_SIGNALS:
    void mudou();
    void pertoMudou();
    void adicionou(const QString &id, const QString &erro);
    void achou(const QString &endereco, const QVariantMap &impressora);
    void aviso(const QString &id, const QString &texto);
private:
    void juntar(const QVariantList &l, bool fim);
    void fora(const std::function<void()> &f, bool mudar = false);
    QVariantList m_lista, m_perto, m_brutas; bool m_leu = false, m_lendo = false, m_procurando = false; int m_ped = 0, m_mudando = 0;
};
