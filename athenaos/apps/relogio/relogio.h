#pragma once
#include <QObject>
#include <QSoundEffect>
#include <QTimer>
#include <QVariant>
#include <KConfigGroup>
#include <KConfigWatcher>
#include <KSharedConfig>

// Relógio: alarmes, timer, cronômetro e relógio mundial, guardados em athena-relogiorc. Quem toca na hora é a
// área de trabalho (Despertador), mesmo com este app fechado; o timer e o cronômetro guardam a hora de início,
// então continuam contando com a janela fechada.
class Relogio : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QVariantList alarmes READ alarmes NOTIFY alarmesMudou)
    Q_PROPERTY(QString proximo READ proximo NOTIFY alarmesMudou)
    Q_PROPERTY(QVariantMap timer READ timer NOTIFY timerMudou)
    Q_PROPERTY(QVariantMap cronometro READ cronometro NOTIFY cronometroMudou)
    Q_PROPERTY(QVariantList cidades READ cidades NOTIFY cidadesMudou)
    Q_PROPERTY(bool verMundo READ verMundo WRITE setVerMundo NOTIFY cidadesMudou)
public:
    explicit Relogio(QObject *pai = nullptr);

    QVariantList alarmes() const { return m_alarmes; }
    QString proximo() const { return m_proximo; }
    QVariantMap timer() const;
    QVariantMap cronometro() const;
    QVariantList cidades() const { return m_cidades; }
    bool verMundo() const { return m_verMundo; }
    void setVerMundo(bool v);

    Q_INVOKABLE double agora() const;
    // alarmes
    Q_INVOKABLE void salvarAlarme(const QVariantMap &a);        // sem "id": novo
    Q_INVOKABLE void apagarAlarme(const QString &id);
    Q_INVOKABLE void ligarAlarme(const QString &id, bool ligado);
    Q_INVOKABLE QString textoDias(const QVariantList &dias) const;
    // timer
    Q_INVOKABLE void iniciarTimer(int segundos, const QString &rotulo = {});
    Q_INVOKABLE void pausarTimer();
    Q_INVOKABLE void continuarTimer();
    Q_INVOKABLE void cancelarTimer();
    // cronômetro
    Q_INVOKABLE void iniciarCronometro();
    Q_INVOKABLE void pausarCronometro();
    Q_INVOKABLE void voltaCronometro();
    Q_INVOKABLE void zerarCronometro();
    // relógio mundial
    Q_INVOKABLE QVariantList zonas(const QString &busca) const;
    Q_INVOKABLE void adicionarCidade(const QString &zona);
    Q_INVOKABLE void removerCidade(const QString &zona);
    // tocando (athena-relogio --tocar)
    Q_INVOKABLE void adiar(const QString &id, const QString &nome, int minutos);

Q_SIGNALS:
    void alarmesMudou();
    void timerMudou();
    void cronometroMudou();
    void cidadesMudou();

private:
    void lerAlarmes();
    void montarCidades();
    KConfigGroup grupo(const QString &nome) const;
    void gravar();
    KSharedConfig::Ptr m_cfg;
    KConfigWatcher::Ptr m_vigia;
    QVariantList m_alarmes, m_cidades;
    QString m_proximo;
    bool m_verMundo = false;
    QTimer m_minuto, m_segundo;
};

// Som do alarme: um carrilhão suave gerado aqui mesmo (três notas que somem devagar), repetido até parar,
// começando baixo e subindo em 30 s.
class Toque : public QObject
{
    Q_OBJECT
public:
    explicit Toque(QObject *pai = nullptr);
    Q_INVOKABLE void tocar();
    Q_INVOKABLE void parar();

private:
    QSoundEffect m_som;
    QTimer m_subir;
    double m_volume = .25;
};
