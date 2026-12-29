#pragma once
#include <QObject>
#include <QStringList>
#include <QVariant>

// Peças comuns das páginas mais simples: ler e gravar configurações do KDE (avisando quem usa, na hora),
// propriedades e chamadas DBus, rodar programas e ler informações do sistema. Cada página escolhe o arquivo
// de quem cuida do ajuste (kwinrc, kcminputrc, plasmanotifyrc…), então nada fica guardado só aqui.
class Geral : public QObject
{
    Q_OBJECT
    Q_PROPERTY(int versao READ versao NOTIFY mudou)    // muda a cada gravação (as páginas releem)

public:
    explicit Geral(QObject *pai = nullptr);
    int versao() const { return m_versao; }

    // arquivo de configuração (nome como "kwinrc" ou caminho completo); grupos aninhados em lista
    Q_INVOKABLE QVariant ler(const QString &arquivo, const QStringList &grupos, const QString &chave, const QVariant &padrao) const;
    Q_INVOKABLE void gravar(const QString &arquivo, const QStringList &grupos, const QString &chave, const QVariant &valor);
    Q_INVOKABLE void apagar(const QString &arquivo, const QStringList &grupos, const QString &chave);
    Q_INVOKABLE QStringList subgrupos(const QString &arquivo, const QStringList &grupos) const;

    // ajustes que dá para achar pela busca: {pagina, nome, palavras} de /usr/share/athena/ajustes.txt
    Q_INVOKABLE QVariantList indice() const;
    // data e hora à mão (com o acerto pela internet desligado): vazio se deu certo, ou o que dizer
    Q_INVOKABLE QString acertarRelogio(int ano, int mes, int dia, int hora, int minuto);
    // DBus (sistema = barramento do sistema). gravarDbus converte o valor para o tipo que a propriedade já tem
    Q_INVOKABLE QVariant lerDbus(bool sistema, const QString &servico, const QString &caminho, const QString &interface, const QString &prop) const;
    Q_INVOKABLE bool gravarDbus(bool sistema, const QString &servico, const QString &caminho, const QString &interface, const QString &prop, const QVariant &valor);
    Q_INVOKABLE QVariant chamarDbus(bool sistema, const QString &servico, const QString &caminho, const QString &interface, const QString &metodo, const QVariantList &args, int espera = 3000);
    Q_INVOKABLE void sinalDbus(const QString &caminho, const QString &interface, const QString &nome);

    // programas: "agora" espera (até 3 s) e devolve a saída; "rodar" não espera e avisa em terminou(id, codigo, saida)
    Q_INVOKABLE QString agora(const QString &programa, const QStringList &args) const;
    Q_INVOKABLE void rodar(const QString &id, const QString &programa, const QStringList &args);
    Q_INVOKABLE void abrirPrograma(const QString &programa, const QStringList &args);
    Q_INVOKABLE bool existePrograma(const QString &programa) const;
    Q_INVOKABLE QString lerArquivo(const QString &caminho) const;
    Q_INVOKABLE bool escreverArquivo(const QString &caminho, const QString &texto);
    Q_INVOKABLE bool apagarArquivo(const QString &caminho);
    Q_INVOKABLE QString iconeDoArquivo(const QString &nome) const;      // pelo nome, sem abrir
    Q_INVOKABLE QString pastaConfig() const;   // ~/.config
    Q_INVOKABLE QString pastaDados() const;    // ~/.local/share

    // KWin
    Q_INVOKABLE void efeitoKWin(const QString &efeito, bool ligado);   // grava em kwinrc e liga/desliga na hora
    Q_INVOKABLE void reconfigurarKWin();

    // Apps padrão (KApplicationTrader) e apps que abrem com o sistema
    Q_INVOKABLE QVariantList appsPara(const QString &mime) const;      // [{id, nome, icone}]
    Q_INVOKABLE QString padraoPara(const QString &mime) const;
    Q_INVOKABLE void definirPadrao(const QStringList &mimes, const QString &app);
    Q_INVOKABLE QVariantList inicioAutomatico() const;                 // [{id, nome, icone, ligado}]
    Q_INVOKABLE void definirInicioAutomatico(const QString &id, bool ligado);

    // Busca (KRunner): os módulos de busca instalados
    Q_INVOKABLE void esquecerBuscas();

    // Notificações: apps que já mandaram aviso
    Q_INVOKABLE QVariantList appsComAvisos() const;                    // [{id, nome, icone}]

    // Sistema
    Q_INVOKABLE QVariantMap sobre() const;

Q_SIGNALS:
    void mudou();
    void terminou(const QString &id, int codigo, const QString &saida);

private:
    int m_versao = 0;
};
