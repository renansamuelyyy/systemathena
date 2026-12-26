// Contas online: Nextcloud. A pessoa entra na página do próprio servidor, no navegador dela; o servidor devolve uma permissão
// só para a Athena (uma "senha de app"), que fica no cofre do sistema. A senha da pessoa nunca passa por aqui.
#pragma once
#include <QNetworkAccessManager>
#include <QObject>
#include <QTimer>
#include <QUrl>
#include <QVariant>

class Contas : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool esperando READ esperando NOTIFY esperandoMudou)       // a página do servidor está aberta no navegador
public:
    explicit Contas(QObject *pai = nullptr);
    bool esperando() const { return m_volta.isActive(); }
    Q_INVOKABLE QVariantList lista() const;                               // [{id, nome, texto, arquivos, url}]
    Q_INVOKABLE void entrar(const QString &servidor);                     // responde em abriu(), depois entrou()
    Q_INVOKABLE void desistir();
    Q_INVOKABLE void noArquivos(const QString &id, bool sim);
    Q_INVOKABLE void abrir(const QString &id);
    Q_INVOKABLE void sair(const QString &id);
Q_SIGNALS:
    void mudou();
    void esperandoMudou();
    void abriu();
    void entrou(const QString &erro);
private:
    void pedirLogin(const QUrl &base, bool tentarSemS);
    void perguntar();
    void guardar(const QUrl &servidor, const QString &login, const QString &senha);
    QNetworkAccessManager m_rede;
    QTimer m_volta;
    QUrl m_onde; QByteArray m_ficha; int m_vezes = 0;
};
