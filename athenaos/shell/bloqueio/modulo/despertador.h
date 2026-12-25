#pragma once
#include <QObject>
#include <QTimer>
#include <QtQml/qqmlregistration.h>
#include <KConfigWatcher>
#include <KSharedConfig>
#include "avisos_agenda.h"

// Alarmes e timer do app Relógio (e os avisos do Calendário, em avisos_agenda.h): tocam com o Relógio fechado e com a tela bloqueada. Roda dentro da área de
// trabalho (sem processo a mais): lê athena-relogiorc, espera até o próximo horário e, na hora, abre o Relógio
// no modo "tocando" (athena-relogio --tocar). Confere de novo a cada 30 s porque o relógio do computador pode
// mudar (fuso, ajuste da hora, volta da suspensão).
class Despertador : public QObject
{
    Q_OBJECT
    QML_ELEMENT
public:
    explicit Despertador(QObject *pai = nullptr);

private:
    void conferir();
    void tocar(const QString &tipo, const QString &id, const QString &nome, const QString &hora);
    KSharedConfig::Ptr m_cfg;
    KConfigWatcher::Ptr m_vigia;
    QTimer m_timer;
    qint64 m_conferido = 0;
    AvisosDaAgenda m_agenda;
};
