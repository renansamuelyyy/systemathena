#pragma once
#include <QDBusMessage>
#include <QHash>
#include <QJsonArray>
#include <QJsonObject>
#include <QObject>
#include <QSet>

// Avisos dos compromissos do Calendário, com ele fechado: lê o índice que o Calendário deixa pronto (~/.cache/athena/agenda.json) e
// mostra o aviso na hora marcada. "Abrir" leva ao compromisso, "Adiar" repete daqui a 10 minutos. Chamado pelo Despertador.
class AvisosDaAgenda : public QObject
{
    Q_OBJECT
public:
    explicit AvisosDaAgenda(QObject *pai = nullptr);
    qint64 conferir(qint64 agora);          // devolve quando é o próximo (ms), ou 0
Q_SIGNALS:
    void mudou();                           // o Calendário refez o índice
private Q_SLOTS:
    void apertou(uint id, const QString &acao);
    void fechou(uint id, uint porque);
    void senha(uint id, const QString &token);
private:
    void ler();
    void mostrar(const QJsonObject &a);
    void guardar() const;
    static QString pasta();
    QJsonArray m_avisos, m_adiados; QSet<QString> m_ja; QHash<uint, QJsonObject> m_naTela; QHash<uint, QString> m_senhas;
    qint64 m_lido = -1, m_pediu = 0, m_feito = 0; bool m_assinados = false;
};
