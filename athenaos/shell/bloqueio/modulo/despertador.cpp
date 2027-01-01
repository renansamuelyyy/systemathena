#include "despertador.h"
#include "../../../apps/comum/hora.h"
#include <KConfigGroup>
#include <QDateTime>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QProcess>

namespace
{
// próximo horário de um alarme a partir de "depois" (dias: 0 = domingo … 6 = sábado; vazio = uma vez só)
QDateTime proximo(const QJsonObject &a, const QDateTime &depois)
{
    const QTime hora(a.value(QStringLiteral("h")).toInt(), a.value(QStringLiteral("m")).toInt());
    const QJsonArray dias = a.value(QStringLiteral("dias")).toArray();
    for (int i = 0; i < 8; ++i) {
        const QDate d = depois.date().addDays(i);
        const QDateTime quando(d, hora);
        if (quando <= depois) continue;
        if (dias.isEmpty()) return quando;
        const int semana = d.dayOfWeek() % 7;   // Qt: 1 = segunda … 7 = domingo
        for (const auto &x : dias)
            if (x.toInt() == semana) return quando;
    }
    return {};
}
}

Despertador::Despertador(QObject *pai)
    : QObject(pai)
    , m_cfg(KSharedConfig::openConfig(QStringLiteral("athena-relogiorc"), KConfig::SimpleConfig))
{
    m_vigia = KConfigWatcher::create(m_cfg);
    connect(m_vigia.data(), &KConfigWatcher::configChanged, this, [this] { m_cfg->reparseConfiguration(); conferir(); });
    m_timer.setSingleShot(true);
    m_timer.setTimerType(Qt::PreciseTimer);
    connect(&m_timer, &QTimer::timeout, this, &Despertador::conferir);
    connect(&m_agenda, &AvisosDaAgenda::mudou, this, &Despertador::conferir);
    conferir();
}

void Despertador::conferir()
{
    m_cfg->reparseConfiguration();
    const QDateTime agora = QDateTime::currentDateTime();
    const qint64 agoraMs = agora.toMSecsSinceEpoch();
    // a última vez que conferiu: o que venceu entre ela e agora (mesmo com o computador suspenso) toca agora,
    // se não passou de 10 min; mais atrasado que isso não toca (a pessoa já perdeu o horário)
    const qint64 desde = std::max<qint64>(m_conferido > 0 ? m_conferido : agoraMs - 1000, agoraMs - 10 * 60 * 1000);
    qint64 seguinte = agoraMs + 30 * 1000;
    bool mudou = false;

    // alarmes
    KConfigGroup ga = m_cfg->group(QStringLiteral("Alarmes"));
    QJsonArray alarmes = QJsonDocument::fromJson(ga.readEntry("Lista", QStringLiteral("[]")).toUtf8()).array();
    const QDateTime base = QDateTime::fromMSecsSinceEpoch(desde);
    for (int i = 0; i < alarmes.size(); ++i) {
        QJsonObject a = alarmes[i].toObject();
        if (!a.value(QStringLiteral("ligado")).toBool(true)) continue;
        const QDateTime q = proximo(a, base);
        if (!q.isValid()) continue;
        const qint64 qm = q.toMSecsSinceEpoch();
        if (qm <= agoraMs) {
            tocar(QStringLiteral("alarme"), a.value(QStringLiteral("id")).toString(), a.value(QStringLiteral("nome")).toString(),
                  q.toString(Hora::formato()));
            if (a.value(QStringLiteral("dias")).toArray().isEmpty()) {   // uma vez só: desliga depois de tocar
                a.insert(QStringLiteral("ligado"), false);
                alarmes[i] = a;
                mudou = true;
            } else {
                const QDateTime n = proximo(a, agora);
                if (n.isValid()) seguinte = std::min(seguinte, n.toMSecsSinceEpoch());
            }
        } else seguinte = std::min(seguinte, qm);
    }
    if (mudou) ga.writeEntry("Lista", QString::fromUtf8(QJsonDocument(alarmes).toJson(QJsonDocument::Compact)), KConfig::Notify);

    // timer
    KConfigGroup gt = m_cfg->group(QStringLiteral("Timer"));
    const qint64 fim = gt.readEntry("Fim", qint64(0));
    if (fim > 0) {
        if (fim <= agoraMs) {
            gt.writeEntry("Fim", qint64(0), KConfig::Notify);
            gt.writeEntry("Restante", qint64(0), KConfig::Notify);
            if (fim >= desde) tocar(QStringLiteral("timer"), QString(), gt.readEntry("Rotulo", QString()), QString());
        } else seguinte = std::min(seguinte, fim);
    }

    // "Adiar" de um alarme que tocou
    KConfigGroup gd = m_cfg->group(QStringLiteral("Adiados"));
    QJsonArray adiados = QJsonDocument::fromJson(gd.readEntry("Lista", QStringLiteral("[]")).toUtf8()).array();
    QJsonArray ficam;
    for (const auto &x : std::as_const(adiados)) {
        const QJsonObject a = x.toObject();
        const qint64 f = qint64(a.value(QStringLiteral("fim")).toDouble());
        if (f <= agoraMs) {
            if (f >= desde) tocar(QStringLiteral("alarme"), a.value(QStringLiteral("id")).toString(), a.value(QStringLiteral("nome")).toString(),
                                  QDateTime::fromMSecsSinceEpoch(f).toString(Hora::formato()));
        } else { ficam.append(a); seguinte = std::min(seguinte, f); }
    }
    if (ficam.size() != adiados.size()) gd.writeEntry("Lista", QString::fromUtf8(QJsonDocument(ficam).toJson(QJsonDocument::Compact)), KConfig::Notify);

    // compromissos do Calendário
    if (const qint64 q = m_agenda.conferir(agoraMs); q > 0) seguinte = std::min(seguinte, q);

    m_conferido = agoraMs;
    if (mudou || (fim > 0 && fim <= agoraMs) || ficam.size() != adiados.size()) m_cfg->sync();
    m_timer.start(int(std::clamp<qint64>(seguinte - QDateTime::currentMSecsSinceEpoch(), 50, 30 * 1000)));
}

void Despertador::tocar(const QString &tipo, const QString &id, const QString &nome, const QString &hora)
{
    QProcess::startDetached(QStringLiteral("athena-relogio"), {QStringLiteral("--tocar"), tipo, QStringLiteral("--id"), id,
                                                               QStringLiteral("--nome"), nome, QStringLiteral("--hora"), hora});
}
