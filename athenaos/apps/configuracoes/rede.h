// Rede: cabo (IP, DNS, internet limitada), VPN (arquivo ou dados digitados) e proxy.
// O que está valendo é lido do NetworkManager; as mudanças vão pelo nmcli, que guarda as senhas onde elas já estão.
#pragma once
#include <QObject>
#include <QProcess>
#include <QTimer>
#include <QUrl>
#include <QVariant>
#include <functional>

class Rede : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool ligada READ ligada NOTIFY mudou)
public:
    explicit Rede(QObject *pai = nullptr);
    bool ligada() const;
    Q_INVOKABLE void comecar();                          // passa a acompanhar o NetworkManager (só a página de rede precisa)
    Q_INVOKABLE void ligarTudo(bool sim);

    // cabo: [{id, nome, texto, ligado, pode, conexao}]
    Q_INVOKABLE QVariantList cabos();
    Q_INVOKABLE void ligarCabo(const QString &id, bool sim);

    // endereço de uma conexão (cabo ou Wi-Fi), pelo uuid
    Q_INVOKABLE QVariantMap endereco(const QString &conexao);                                  // {fixo, ip, mascara, roteador, dns, limitada}
    Q_INVOKABLE QVariantMap conferir(const QVariantMap &e) const;                              // campo → o que está errado
    Q_INVOKABLE void aplicar(const QString &conexao, const QVariantMap &e);                    // responde em aplicou()
    Q_INVOKABLE QString uuidDoWifi(const QString &rede) const;                                 // a conexão guardada com esse nome de rede

    Q_INVOKABLE void entrarWifi(const QString &placa, const QString &antena, const QString &nome, const QString &senha, bool wep);      // rede nova da lista
    Q_INVOKABLE void entrarTrabalho(const QString &placa, const QString &antena, const QString &nome);         // escola ou trabalho: uma janela pede o usuário e a senha
    Q_INVOKABLE void entrarEscondida(const QString &rede, const QString &senha);                 // responde em entrou()

    // VPN: [{id, nome, tipo, servidor, ligada, texto, sozinha, usuario}]
    Q_INVOKABLE QVariantList vpns();
    Q_INVOKABLE void ligarVpn(const QString &id, bool sim);
    Q_INVOKABLE void vpnSozinha(const QString &id, bool sim);
    Q_INVOKABLE void tirarVpn(const QString &id);
    Q_INVOKABLE void mudarLogin(const QString &id, const QString &usuario, const QString &senha);      // responde em vpnPronta()
    Q_INVOKABLE QVariantMap olharVpn(const QUrl &arquivo) const;                               // {tipo, nome, servidor, login, erro}
    Q_INVOKABLE void importarVpn(const QUrl &arquivo, const QString &nome, const QString &usuario, const QString &senha);
    Q_INVOKABLE void criarVpn(const QVariantMap &d);
    Q_INVOKABLE QVariantMap conferirVpn(const QVariantMap &d) const;

    // proxy: {modo 0 não, 1 automático, 2 manual; script, servidor, porta, socks, fora}
    Q_INVOKABLE QVariantMap proxy() const;
    Q_INVOKABLE void definirProxy(const QVariantMap &p);

Q_SIGNALS:
    void mudou();
    void aplicou(const QString &conexao, const QString &erro);
    void entrou(const QString &erro);
    void vpnPronta(const QString &erro);
    void aviso(const QString &onde, const QString &texto);       // algo não deu certo ("vpn:<uuid>", "cabo:<id>")

private:
    void ouvir();
    void nmcli(const QStringList &args, const std::function<void(bool, const QString &)> &fim, const QByteArray &entrada = {});
    void terminarVpn(bool ok, const QString &saida, const QString &nome, const QString &usuario, const QString &segredos);
    QTimer m_juntar;
    bool m_ouvindo = false;
    QHash<QString, QString> m_falhas;            // VPN que não ligou → por quê
};
