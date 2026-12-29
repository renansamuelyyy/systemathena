#pragma once
// Cópia de segurança (página "Cópia de segurança"): conversa com /usr/libexec/athena/athena-copia, que responde em linhas JSON.
#include <KConfigGroup>
#include <KConfigWatcher>
#include <KSharedConfig>
#include <QJSValue>
#include <QJsonDocument>
#include <QJsonObject>
#include <QObject>
#include <QPointer>
#include <QProcess>
#include <QTimer>
#include <QVariant>
#include <functional>
#include <memory>

class Copia : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QVariantMap estado READ estado NOTIFY mudou)      // escolhido, nome, tipo, ligado, livre, ultima, ocupa, versoes, quando, guardar, trancada, pastas, falha
    Q_PROPERTY(QVariantList discos READ discos NOTIFY discosMudaram)
    Q_PROPERTY(bool copiando READ copiando NOTIFY andou)
    Q_PROPERTY(double pct READ pct NOTIFY andou)
    Q_PROPERTY(QString fazendo READ fazendo NOTIFY andou)
    Q_PROPERTY(bool ocupada READ ocupada NOTIFY andou)            // um pedido qualquer em andamento
public:
    explicit Copia(QObject *pai = nullptr) : QObject(pai)
    {
        // a cópia sozinha terminou enquanto a página está aberta
        m_v = KConfigWatcher::create(KSharedConfig::openConfig(QStringLiteral("athenarc"))); connect(m_v.data(), &KConfigWatcher::configChanged, this, [this](const KConfigGroup &g) { if (g.name() == QLatin1String("Copia") && !m_copiando) ler(true); });
    }
    ~Copia() override { if (m_p) m_p->disconnect(); }           // a cópia em andamento continua, mesmo fechando as Configurações
    QVariantMap estado() const { return m_e; }
    QVariantList discos() const { return m_d; }
    bool copiando() const { return m_copiando; }
    double pct() const { return m_pct; }
    QString fazendo() const { return m_fazendo; }
    bool ocupada() const { return m_pedidos > 0; }
    Q_INVOKABLE void ler(bool rapido) { pedir(rapido ? QStringList{QStringLiteral("estado"), QStringLiteral("--rapido")} : QStringList{QStringLiteral("estado")}, {}, [this](const QVariantMap &r) { if (r.isEmpty() || r.contains(QStringLiteral("erro"))) return; m_e = r; Q_EMIT mudou(); }, false); }
    Q_INVOKABLE void lerDiscos() { pedir({QStringLiteral("discos")}, {}, [this](const QVariantMap &r) { const QVariantList l = r.value(QStringLiteral("discos")).toList(); if (l != m_d) { m_d = l; Q_EMIT discosMudaram(); } }, false); }
    // comando qualquer do athena-copia; fn recebe a última resposta
    Q_INVOKABLE void fazer(const QStringList &a, const QString &senha, const QJSValue &fn) { pedir(a, senha, [this, fn](const QVariantMap &r) { QJSValue f = fn; if (auto *e = qjsEngine(this); e && f.isCallable()) if (const QJSValue v = f.call({e->toScriptValue(r)}); v.isError()) qWarning("copia: %s, linha %d", qPrintable(v.toString()), v.property(QStringLiteral("lineNumber")).toInt()); }, true); }
    Q_INVOKABLE void definir(const QString &chave, const QVariant &veio)
    {
        const QVariant v = veio.userType() == qMetaTypeId<QJSValue>() ? veio.value<QJSValue>().toVariant() : veio;       // (uma lista do QML chega embrulhada)
        auto c = KSharedConfig::openConfig(QStringLiteral("athenarc")); KConfigGroup g = c->group(QStringLiteral("Copia"));
        if (v.typeId() == QMetaType::QVariantList || v.typeId() == QMetaType::QStringList) g.writeEntry(chave, v.toStringList()); else g.writeEntry(chave, v.toString()); g.sync();
        if (chave == QLatin1String("Quando")) QProcess::startDetached(programa(), {QStringLiteral("relogio"), v.toString()}); ler(true);
    }
    Q_INVOKABLE void copiar(const QJSValue &fn)
    {
        if (m_copiando) return; m_copiando = true; m_pct = 0; m_fazendo = QStringLiteral("vendo o que mudou"); Q_EMIT andou();
        auto *p = new QProcess; m_p = p; p->setProcessChannelMode(QProcess::ForwardedErrorChannel); auto ultimo = std::make_shared<QVariantMap>();
        connect(p, &QProcess::readyReadStandardOutput, this, [this, p, ultimo] { while (p->canReadLine()) { *ultimo = QJsonDocument::fromJson(p->readLine()).object().toVariantMap(); if (!ultimo->contains(QStringLiteral("pct"))) continue; m_pct = ultimo->value(QStringLiteral("pct")).toDouble();
            const QString a = ultimo->value(QStringLiteral("arquivo")).toString(); m_fazendo = ultimo->value(QStringLiteral("arrumando")).toBool() ? QStringLiteral("tirando as versões antigas") : a.isEmpty() ? QStringLiteral("vendo o que mudou") : a; Q_EMIT andou(); } });
        connect(p, &QProcess::finished, this, [this, p, fn, ultimo] { p->deleteLater(); m_copiando = false; m_pct = 0; Q_EMIT andou(); ler(false); QVariantMap r = *ultimo; if (m_parei) r = {{QStringLiteral("parou"), true}}; m_parei = false; QJSValue f = fn; if (auto *e = qjsEngine(this); e && f.isCallable()) f.call({e->toScriptValue(r)}); });
        p->start(programa(), {QStringLiteral("copiar")});
    }
    Q_INVOKABLE void parar() { if (m_p && m_copiando) { m_parei = true; QProcess::startDetached(QStringLiteral("pkill"), {QStringLiteral("-INT"), QStringLiteral("-P"), QString::number(m_p->processId()), QStringLiteral("restic")}); } }
Q_SIGNALS:
    void mudou();
    void discosMudaram();
    void andou();
private:
    static QString programa() { return qEnvironmentVariable("ATHENA_COPIA", QStringLiteral("/usr/libexec/athena/athena-copia")); }
    void pedir(const QStringList &a, const QString &senha, const std::function<void(const QVariantMap &)> &feito, bool conta)
    {
        auto *p = new QProcess(this); p->setProcessChannelMode(QProcess::ForwardedErrorChannel); if (conta) { ++m_pedidos; Q_EMIT andou(); }
        const auto fim = [this, p, feito, conta] { const QList<QByteArray> l = p->readAllStandardOutput().trimmed().split('\n'); p->deleteLater(); if (conta) { --m_pedidos; Q_EMIT andou(); } feito(QJsonDocument::fromJson(l.last()).object().toVariantMap()); };
        connect(p, &QProcess::finished, this, fim); connect(p, &QProcess::errorOccurred, this, [fim](QProcess::ProcessError e) { if (e == QProcess::FailedToStart) fim(); });
        p->start(programa(), a); p->write(senha.toUtf8()); p->closeWriteChannel();
    }
    QVariantMap m_e; QVariantList m_d; bool m_copiando = false, m_parei = false; double m_pct = 0; QString m_fazendo; int m_pedidos = 0; QPointer<QProcess> m_p; KConfigWatcher::Ptr m_v;
};
