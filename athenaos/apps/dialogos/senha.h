#pragma once
// Senha para permitir uma mudança no sistema. Quem confere é o próprio polkit (polkit-agent-helper-1, pelo PAM): a senha
// vai direto para ele e não passa por mais nenhum programa, não é guardada nem escrita em registro.
#include <QObject>
#include <QVariantMap>
typedef struct _PolkitAgentSession PolkitAgentSession;

class Senha : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QString erro READ erro NOTIFY mudou)
    Q_PROPERTY(bool conferindo READ conferindo NOTIFY mudou)
    Q_PROPERTY(QString pergunta READ pergunta NOTIFY mudou)      // o que o sistema quer saber (vazio = a senha)
    Q_PROPERTY(bool visivel READ visivel NOTIFY mudou)
    Q_PROPERTY(bool maiusculas READ maiusculas NOTIFY mudou)     // Caps Lock ligado (visto pela letra digitada)
public:
    explicit Senha(const QVariantMap &pedido, QObject *pai = nullptr);
    ~Senha() override;
    QString erro() const { return m_erro; }
    bool conferindo() const { return m_conferindo; }
    QString pergunta() const { return m_pergunta; }
    bool visivel() const { return m_visivel; }
    bool maiusculas() const { return m_caps; }
    bool eventFilter(QObject *o, QEvent *e) override;
    Q_INVOKABLE void responder(const QString &senha);
    Q_INVOKABLE void trocarUsuario(int i);
    Q_INVOKABLE QVariantMap quem() const;                        // título, texto e ícone de quem pede
    Q_INVOKABLE QString foto() const;
    void comecar();
    void perguntou(const QString &t, bool eco);
    void aviso(const QString &t);
    void terminou(bool certo);
Q_SIGNALS:
    void mudou();
    void errada();
    void certa();
private:
    void soltar();
    QVariantMap m_pedido; PolkitAgentSession *m_sessao = nullptr;
    QString m_erro, m_pergunta, m_guardada; bool m_conferindo = false, m_visivel = false, m_esperando = false, m_caps = false; int m_usuario = 0;
};
