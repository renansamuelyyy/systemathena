#include "avisos_agenda.h"
#include <QDBusConnection>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDateTime>
#include <QDir>
#include <QFileInfo>
#include <QFileSystemWatcher>
#include <QJsonDocument>
#include <QProcess>
#include <QSaveFile>
#include <QStandardPaths>
#include <QTimer>

using namespace Qt::StringLiterals;

static const auto SERVICO = u"org.freedesktop.Notifications"_s, CAMINHO = u"/org/freedesktop/Notifications"_s;

QString AvisosDaAgenda::pasta() { return QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation) + u"/athena"_s; }

AvisosDaAgenda::AvisosDaAgenda(QObject *pai) : QObject(pai)
{
    auto b = QDBusConnection::sessionBus();
    b.connect(SERVICO, CAMINHO, SERVICO, u"ActionInvoked"_s, this, SLOT(apertou(uint, QString)));
    b.connect(SERVICO, CAMINHO, SERVICO, u"NotificationClosed"_s, this, SLOT(fechou(uint, uint)));
    b.connect(SERVICO, CAMINHO, SERVICO, u"ActivationToken"_s, this, SLOT(senha(uint, QString)));
    // o índice é trocado inteiro a cada mudança no Calendário: quem avisa é a pasta
    QDir().mkpath(pasta()); auto *v = new QFileSystemWatcher({pasta()}, this); auto *t = new QTimer(this); t->setSingleShot(true); t->setInterval(400);
    connect(v, &QFileSystemWatcher::directoryChanged, t, qOverload<>(&QTimer::start));
    connect(t, &QTimer::timeout, this, [this] { const QFileInfo i(pasta() + u"/agenda.json"_s); if (i.exists() && i.lastModified().toMSecsSinceEpoch() != m_lido) Q_EMIT mudou(); });
    QFile f(pasta() + u"/avisados.json"_s);
    if (f.open(QIODevice::ReadOnly)) { const QJsonObject o = QJsonDocument::fromJson(f.readAll()).object(); for (const auto &x : o[u"ja"_s].toArray()) m_ja.insert(x.toString()); m_adiados = o[u"adiados"_s].toArray(); }
}

static QString chave(const QJsonObject &a) { return a[u"uid"_s].toString() + u'@' + QString::number(qint64(a[u"rid"_s].toDouble())) + u'@' + QString::number(qint64(a[u"quando"_s].toDouble())); }

void AvisosDaAgenda::ler()
{
    const QFileInfo i(pasta() + u"/agenda.json"_s); const qint64 t = i.exists() ? i.lastModified().toMSecsSinceEpoch() : 0;
    if (t == m_lido) return;
    m_lido = t; QFile f(i.filePath()); const QJsonObject o = f.open(QIODevice::ReadOnly) ? QJsonDocument::fromJson(f.readAll()).object() : QJsonObject();
    m_avisos = o[u"avisos"_s].toArray(); m_feito = qint64(o[u"feito"_s].toDouble()); m_assinados = o[u"assinados"_s].toBool();
    if (!t || !o.contains(u"avisos"_s)) return;
    // compromisso apagado (ou mudado de hora): o aviso dele sai da tela, e o que foi adiado não volta
    QSet<QString> valem; for (const auto &x : std::as_const(m_avisos)) valem.insert(chave(x.toObject()));
    for (auto it = m_naTela.begin(); it != m_naTela.end();) {
        if (valem.contains(chave(it.value()))) { ++it; continue; }
        auto m = QDBusMessage::createMethodCall(SERVICO, CAMINHO, SERVICO, u"CloseNotification"_s); m << it.key(); QDBusConnection::sessionBus().call(m, QDBus::NoBlock);
        m_senhas.remove(it.key()); it = m_naTela.erase(it);
    }
    QJsonArray ficam; for (const auto &x : std::as_const(m_adiados)) if (valem.contains(chave(x.toObject()))) ficam << x;
    if (ficam.size() != m_adiados.size()) { m_adiados = ficam; guardar(); }
}
void AvisosDaAgenda::guardar() const
{
    // só interessam os avisos dos últimos dias
    const qint64 limite = QDateTime::currentMSecsSinceEpoch() - 7 * 86400000ll; QJsonArray ja; for (const QString &k : m_ja) if (k.section(u'@', -1).toLongLong() > limite) ja << k;
    QDir().mkpath(pasta()); QSaveFile f(pasta() + u"/avisados.json"_s); if (f.open(QIODevice::WriteOnly)) { f.write(QJsonDocument(QJsonObject{{u"ja"_s, ja}, {u"adiados"_s, m_adiados}}).toJson(QJsonDocument::Compact)); f.commit(); }
}

qint64 AvisosDaAgenda::conferir(qint64 agora)
{
    ler(); qint64 seguinte = 0; bool mudou = false;
    const auto perto = [&](qint64 q) { if (!seguinte || q < seguinte) seguinte = q; };
    for (const auto &x : std::as_const(m_avisos)) {
        const QJsonObject a = x.toObject(); const qint64 q = qint64(a[u"quando"_s].toDouble());
        if (q > agora) { perto(q); continue; }
        // passou com o computador desligado: ainda avisa se o compromisso não começou (ou se passou há menos de 15 minutos)
        if (qint64(a[u"ini"_s].toDouble()) < agora && agora - q > 15 * 60000) continue;
        const QString k = chave(a); if (m_ja.contains(k)) continue;
        m_ja.insert(k); mudou = true; mostrar(a);
    }
    QJsonArray ficam; for (const auto &x : std::as_const(m_adiados)) { const QJsonObject a = x.toObject(); const qint64 q = qint64(a[u"adiado"_s].toDouble()); if (q <= agora) { mudou = true; if (agora - q < 6 * 3600000) mostrar(a); } else { ficam << a; perto(q); } }
    m_adiados = ficam; if (mudou) guardar();
    // o índice tem os próximos 60 dias: refaz uma vez por dia (de hora em hora se segue um calendário da internet)
    if (m_feito && agora - m_feito > (m_assinados ? 3600000ll : 86400000ll) && agora - m_pediu > 3600000ll) { m_pediu = agora; QProcess::startDetached(u"athena-calendario"_s, {u"--indice"_s}); }
    return seguinte;
}

void AvisosDaAgenda::mostrar(const QJsonObject &a)
{
    auto m = QDBusMessage::createMethodCall(SERVICO, CAMINHO, SERVICO, u"Notify"_s);
    const qint64 ini = qint64(a[u"ini"_s].toDouble()), agora = QDateTime::currentMSecsSinceEpoch();
    m << u"Calendário"_s << 0u << u"office-calendar"_s << a[u"titulo"_s].toString() << (ini < agora && !a.contains(u"adiado"_s) ? u"Já começou. "_s : QString()) + a[u"texto"_s].toString()
      << QStringList{u"default"_s, u"Abrir"_s, u"adiar"_s, u"Adiar 10 min"_s} << QVariantMap{{u"desktop-entry"_s, u"athena-calendario"_s}, {u"urgency"_s, QVariant::fromValue(uchar(1))}, {u"category"_s, u"x-athena.agenda"_s}, {u"sound-name"_s, u"message-new-instant"_s}} << 0;
    auto *v = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(m), this);
    connect(v, &QDBusPendingCallWatcher::finished, this, [this, v, a] { const QDBusPendingReply<uint> r = *v; if (!r.isError()) m_naTela.insert(r.value(), a); v->deleteLater(); });
}
void AvisosDaAgenda::senha(uint id, const QString &t) { if (m_naTela.contains(id)) m_senhas.insert(id, t); }
void AvisosDaAgenda::apertou(uint id, const QString &acao)
{
    if (!m_naTela.contains(id)) return;
    QJsonObject a = m_naTela.value(id);
    if (acao == u"adiar"_s) { a[u"adiado"_s] = double(QDateTime::currentMSecsSinceEpoch() + 10 * 60000); m_adiados << a; guardar(); return; }
    QProcess p; auto amb = QProcessEnvironment::systemEnvironment(); if (m_senhas.contains(id)) amb.insert(u"XDG_ACTIVATION_TOKEN"_s, m_senhas.value(id)); p.setProcessEnvironment(amb);
    p.setProgram(u"athena-calendario"_s); p.setArguments({u"--mostrar"_s, a[u"uid"_s].toString(), u"--quando"_s, QString::number(qint64(a[u"rid"_s].toDouble()))}); p.startDetached();
}
void AvisosDaAgenda::fechou(uint id, uint) { m_naTela.remove(id); m_senhas.remove(id); }
