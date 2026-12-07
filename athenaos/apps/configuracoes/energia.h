#pragma once
#include <QObject>
#include <QStringList>
#include <QVariantMap>

// Energia: bateria (UPower), modo de energia (o do KDE, que usa o power-profiles-daemon) e os tempos de
// desligar a tela e suspender, gravados no powerdevilrc (o mesmo arquivo das Configurações avançadas).
// Os grupos são os do KDE: "AC" (na tomada) e "Battery" (na bateria).
class Energia : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool temBateria READ temBateria NOTIFY bateriaMudou)
    Q_PROPERTY(int porcentagem READ porcentagem NOTIFY bateriaMudou)
    Q_PROPERTY(bool carregando READ carregando NOTIFY bateriaMudou)
    Q_PROPERTY(QString situacao READ situacao NOTIFY bateriaMudou)          // "Carregando · 1 h 20 min para completar"
    Q_PROPERTY(QStringList modos READ modos NOTIFY modoMudou)               // power-saver, balanced, performance
    Q_PROPERTY(QString modo READ modo NOTIFY modoMudou)
    Q_PROPERTY(bool podeSuspender READ podeSuspender CONSTANT)
    Q_PROPERTY(int versao READ versao NOTIFY temposMudaram)                 // muda quando os tempos mudam

public:
    explicit Energia(QObject *pai = nullptr);

    bool temBateria() const { return m_bateria; }
    int porcentagem() const { return m_porcentagem; }
    bool carregando() const { return m_carregando; }
    QString situacao() const { return m_situacao; }
    QStringList modos() const { return m_modos; }
    QString modo() const { return m_modo; }
    bool podeSuspender() const;
    int versao() const { return m_versao; }

    Q_INVOKABLE void definirModo(const QString &modo);
    // segundos; 0 = nunca
    Q_INVOKABLE int desligarTela(const QString &perfil) const;
    Q_INVOKABLE void definirDesligarTela(const QString &perfil, int segundos);
    Q_INVOKABLE int suspender(const QString &perfil) const;
    Q_INVOKABLE void definirSuspender(const QString &perfil, int segundos);
    // ação da tampa: 0 nada, 1 suspender, 64 desligar a tela (valores do KDE)
    Q_INVOKABLE int tampa(const QString &perfil) const;
    Q_INVOKABLE void definirTampa(const QString &perfil, int acao);

Q_SIGNALS:
    void bateriaMudou();
    void modoMudou();
    void temposMudaram();

private Q_SLOTS:
    void lerBateria();
    void lerModo();

private:
    void avisarPowerdevil();

    bool m_bateria = false;
    int m_porcentagem = 0;
    bool m_carregando = false;
    QString m_situacao;
    QStringList m_modos;
    QString m_modo;
    int m_versao = 0;
};
