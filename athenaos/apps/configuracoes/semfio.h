// Bluetooth além do que o BlueZ já dá pronto ao QML: qualidade do som do fone, mandar e receber arquivos
#pragma once
#include <QObject>
#include <QUrl>
#include <QVariant>

class SemFio : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QVariantMap som READ som NOTIFY somMudou)                  // endereço → está em "chamada"? (só fones que têm os dois jeitos)
    Q_PROPERTY(QVariantMap enviando READ enviando NOTIFY enviandoMudou)   // endereço → "Mandando foto.jpg, 40%"
public:
    using QObject::QObject;
    QVariantMap som() const { return m_som; }
    QVariantMap enviando() const { return m_enviando; }
    Q_INVOKABLE void verSom();
    Q_INVOKABLE void definirSom(const QString &endereco, bool chamada);
    Q_INVOKABLE void mandar(const QString &endereco, const QList<QUrl> &arquivos);      // responde em mandou()
    // receber: modo 0 perguntar, 1 dos meus aparelhos sem perguntar, 2 nunca
    Q_INVOKABLE bool recebe() const;                                                    // tem o programa que recebe?
    Q_INVOKABLE int modoReceber() const;
    Q_INVOKABLE void definirModoReceber(int modo);
    Q_INVOKABLE QUrl pasta() const;
    Q_INVOKABLE void definirPasta(const QUrl &p);
    Q_INVOKABLE bool recebeSempre(const QString &endereco) const;                       // "Receber sempre deste aparelho", marcado no cartão
    Q_INVOKABLE void definirRecebeSempre(const QString &endereco, bool sim);
Q_SIGNALS:
    void somMudou();
    void enviandoMudou();
    void mandou(const QString &endereco, const QString &erro);
private Q_SLOTS:
    void transferencia(const QString &interface, const QVariantMap &mudou, const QStringList &);
private:
    void proximo();
    void acabou(const QString &erro);
    void dizer(const QString &t);
    QVariantMap m_som, m_enviando;
    QHash<QString, QStringList> m_perfis;        // endereço → {cartão, perfil de música, perfil de chamada}
    QString m_para, m_sessao, m_arquivo, m_caminho; QStringList m_fila; qulonglong m_tamanho = 0;
};
