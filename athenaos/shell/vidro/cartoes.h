#pragma once
// O que os widgets e o painel do relógio mostram: os últimos avisos, os compromissos e a máquina (processador, memória, temperatura).
// Tudo lido de arquivos que já existem (o histórico dos avisos, o índice do Calendário, /proc): nenhum programa a mais.
#include "../../apps/comum/cor_do_app.h"
#include "../barra/temperatura.h"
#include "vidro.h"
#include <algorithm>
#include <QDir>
#include <QFile>
#include <QFileSystemWatcher>
#include <QIcon>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLocale>
#include <QProcess>
#include <QSet>
#include <QStandardPaths>
#include <QTimeZone>

// vigia um arquivo que pode ainda não existir, e que é trocado inteiro quando muda
class ArquivoVigiado : public QObject
{
    Q_OBJECT
public:
    ArquivoVigiado(const QString &arq, QObject *pai) : QObject(pai), m_arq(arq)
    {
        QDir().mkpath(QFileInfo(arq).absolutePath());
        m_espera.setSingleShot(true); m_espera.setInterval(200);
        connect(&m_espera, &QTimer::timeout, this, [this] { const QFileInfo f(m_arq); const qint64 t = f.exists() ? f.lastModified().toMSecsSinceEpoch() ^ f.size() : 0; if (f.exists() && !m_v.files().contains(m_arq)) m_v.addPath(m_arq); if (t != m_t) { m_t = t; Q_EMIT mudou(); } });
        m_v.addPath(QFileInfo(arq).absolutePath()); if (QFile::exists(arq)) m_v.addPath(arq);
        const QFileInfo f(arq); m_t = f.exists() ? f.lastModified().toMSecsSinceEpoch() ^ f.size() : 0;
        for (auto s : {&QFileSystemWatcher::fileChanged, &QFileSystemWatcher::directoryChanged}) connect(&m_v, s, &m_espera, qOverload<>(&QTimer::start));
    }
Q_SIGNALS:
    void mudou();
private:
    QString m_arq; QFileSystemWatcher m_v; QTimer m_espera; qint64 m_t = 0;
};

class UltimosAvisos : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(int quantos MEMBER m_quantos NOTIFY quantosMudou)
    Q_PROPERTY(QVariantList lista READ lista NOTIFY mudou)
public:
    explicit UltimosAvisos(QObject *pai = nullptr) : QObject(pai)
    {
        for (const QString &a : {QStringLiteral("avisos.jsonl"), QStringLiteral("avisos-lidos.json")}) connect(new ArquivoVigiado(pasta() + a, this), &ArquivoVigiado::mudou, this, &UltimosAvisos::ler);
        connect(this, &UltimosAvisos::quantosMudou, this, &UltimosAvisos::ler);
        ler();
    }
    QVariantList lista() const { return m_lista; }
    // leva ao arquivo, à página ou ao app de que o aviso fala, e marca como lido (quem sabe fazer isso é o Mensagens)
    Q_INVOKABLE void abrir(const QString &id) const { QProcess::startDetached(QStringLiteral("athena-mensagens"), {QStringLiteral("--abrir"), id}); }
    Q_INVOKABLE void ler()
    {
        QSet<QString> fora; QVariantList l;
        if (QFile e(pasta() + QStringLiteral("avisos-lidos.json")); e.open(QIODevice::ReadOnly)) for (const auto &x : QJsonDocument::fromJson(e.readAll()).object().value(QLatin1String("apagados")).toArray()) fora.insert(x.toString());
        if (QFile f(pasta() + QStringLiteral("avisos.jsonl")); f.open(QIODevice::ReadOnly)) {
            if (f.size() > 131072) { f.seek(f.size() - 131072); f.readLine(); }       // os mais novos ficam no fim
            const QList<QByteArray> linhas = f.readAll().split('\n'); const QDate hoje = QDate::currentDate(); const QLocale br(QLocale::Portuguese, QLocale::Brazil);
            for (auto it = linhas.crbegin(); it != linhas.crend() && l.size() < m_quantos; ++it) {
                const QJsonObject o = QJsonDocument::fromJson(*it).object(); const QString id = o.value(QLatin1String("id")).toString();
                if (o.isEmpty() || fora.contains(id)) continue;
                const QString nome = o.value(QLatin1String("nome")).toString(), titulo = o.value(QLatin1String("titulo")).toString(), texto = o.value(QLatin1String("texto")).toString(), ic = o.value(QLatin1String("icone")).toString();
                const QDateTime t = QDateTime::fromMSecsSinceEpoch(qint64(o.value(QLatin1String("t")).toDouble())); const qint64 dias = t.date().daysTo(hoje);
                const bool tem = o.value(QLatin1String("cat")).toString() == QLatin1String("app") && !ic.isEmpty() && (ic.startsWith(QLatin1Char('/')) ? QFile::exists(ic) : QIcon::hasThemeIcon(ic));
                l << QVariantMap{{QStringLiteral("id"), id}, {QStringLiteral("nome"), nome}, {QStringLiteral("titulo"), titulo.isEmpty() ? texto : titulo}, {QStringLiteral("texto"), titulo.isEmpty() ? nome : QString(texto).replace(QLatin1Char('\n'), QLatin1Char(' '))},
                                 {QStringLiteral("icone"), tem ? ic : QString()}, {QStringLiteral("letra"), inicialDoApp(nome)}, {QStringLiteral("cor"), corDoApp(nome)}, {QStringLiteral("hoje"), dias == 0}, {QStringLiteral("t"), t},
                                 {QStringLiteral("dia"), dias == 0 ? QString() : dias == 1 ? QStringLiteral("ontem") : br.toString(t.date(), QStringLiteral("d 'de' MMM")).remove(QLatin1Char('.'))}};
            }
        }
        if (l != m_lista) { m_lista = l; Q_EMIT mudou(); }
    }
Q_SIGNALS:
    void quantosMudou();
    void mudou();
private:
    static QString pasta() { return QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + QStringLiteral("/athena/"); }
    int m_quantos = 3; QVariantList m_lista;
};

// os compromissos, pelo índice que o Calendário deixa pronto (~/.cache/athena/agenda.json)
class Compromissos : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(int versao READ versao NOTIFY mudou)
public:
    explicit Compromissos(QObject *pai = nullptr) : QObject(pai) { connect(new ArquivoVigiado(arquivo(), this), &ArquivoVigiado::mudou, this, [this] { ler(); ++m_versao; Q_EMIT mudou(); }); ler(); }
    int versao() const { return m_versao; }
    // dia → cores dos calendários que têm algo nele (até três)
    Q_INVOKABLE QVariantMap doMes(int ano, int mes) const
    {
        QHash<int, QStringList> r; const QDate a(ano, mes, 1), b = a.addMonths(1).addDays(-1);
        for (const Item &i : m_l) for (QDate d = qMax(i.ini, a); d <= qMin(i.fim, b); d = d.addDays(1)) if (auto &c = r[d.day()]; c.size() < 3 && !c.contains(i.cor)) c << i.cor;
        QVariantMap m; for (auto it = r.cbegin(); it != r.cend(); ++it) m[QString::number(it.key())] = it.value(); return m;
    }
    Q_INVOKABLE QVariantList doDia(const QDateTime &quando) const
    {
        const QDate d = quando.date(); QVariantList r;
        for (const Item &i : m_l) if (i.ini <= d && d <= i.fim) r << i.mapa;
        std::stable_sort(r.begin(), r.end(), [](const QVariant &x, const QVariant &y) { const QVariantMap a = x.toMap(), b = y.toMap(); const bool p = a.value(QStringLiteral("diaTodo")).toBool(), q = b.value(QStringLiteral("diaTodo")).toBool(); return p != q ? p : a.value(QStringLiteral("ini")).toDateTime() < b.value(QStringLiteral("ini")).toDateTime(); });
        return r;
    }
Q_SIGNALS:
    void mudou();
private:
    struct Item { QDate ini, fim; QString cor; QVariantMap mapa; };
    static QString arquivo() { return QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation) + QStringLiteral("/athena/agenda.json"); }
    void ler()
    {
        m_l.clear(); QFile f(arquivo());
        if (!f.open(QIODevice::ReadOnly)) { if (QFileInfo::exists(QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + QStringLiteral("/athena/calendario"))) QProcess::startDetached(QStringLiteral("athena-calendario"), {QStringLiteral("--indice")}); return; }
        for (const auto &x : QJsonDocument::fromJson(f.readAll()).object().value(QLatin1String("eventos")).toArray()) {
            const QJsonObject o = x.toObject(); const auto ms = [&o](const char *k) { return qint64(o.value(QLatin1String(k)).toDouble()); };
            const QDateTime a = QDateTime::fromMSecsSinceEpoch(ms("ini")), b = QDateTime::fromMSecsSinceEpoch(ms("fim")); const bool todo = o.value(QLatin1String("diaTodo")).toBool();
            Item i; i.ini = a.date(); i.fim = todo ? b.date() : b > a ? b.addMSecs(-1).date() : a.date(); i.cor = o.value(QLatin1String("cor")).toString();
            i.mapa = {{QStringLiteral("uid"), o.value(QLatin1String("uid")).toString()}, {QStringLiteral("rid"), QString::number(ms("rid"))}, {QStringLiteral("titulo"), o.value(QLatin1String("titulo")).toString()}, {QStringLiteral("onde"), o.value(QLatin1String("onde")).toString()}, {QStringLiteral("cor"), i.cor}, {QStringLiteral("ini"), a}, {QStringLiteral("fim"), b}, {QStringLiteral("diaTodo"), todo}};
            m_l << i;
        }
    }
    QList<Item> m_l; int m_versao = 0;
};

// a hora em outra cidade, pelo fuso dela
class Fusos : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON
public:
    using QObject::QObject;
    Q_INVOKABLE int minutosDoDia(const QString &fuso, const QDateTime &agora) const { const QTimeZone z(fuso.toLatin1()); if (!z.isValid()) return -1; const QTime t = agora.toTimeZone(z).time(); return t.hour() * 60 + t.minute(); }
    Q_INVOKABLE int diferenca(const QString &fuso, const QDateTime &agora) const { const QTimeZone z(fuso.toLatin1()); return z.isValid() ? (z.offsetFromUtc(agora) - agora.offsetFromUtc()) / 60 : 0; }
};

// processador, memória e temperatura, a cada 3 s e só enquanto alguém olha
class Maquina : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(bool ativa MEMBER m_ativa NOTIFY ativaMudou)
    Q_PROPERTY(int processador READ processador NOTIFY mudou)         // 0 a 100
    Q_PROPERTY(int memoria READ memoria NOTIFY mudou)
    Q_PROPERTY(QString memoriaUsada READ memoriaUsada NOTIFY mudou)
    Q_PROPERTY(int temperatura READ temperatura NOTIFY mudou)         // °C, -1 se a máquina não diz
public:
    explicit Maquina(QObject *pai = nullptr) : QObject(pai)
    {
        m_relogio.setInterval(4000); connect(&m_relogio, &QTimer::timeout, this, &Maquina::ler);
        connect(this, &Maquina::ativaMudou, this, [this] { if (m_ativa) { ler(); QTimer::singleShot(600, this, &Maquina::ler); m_relogio.start(); } else m_relogio.stop(); });
    }
    int processador() const { return m_cpu; }
    int memoria() const { return m_mem; }
    QString memoriaUsada() const { return m_usada; }
    int temperatura() const { return m_temp.cpu(); }
Q_SIGNALS:
    void ativaMudou();
    void mudou();
private:
    void ler()
    {
        QFile s(QStringLiteral("/proc/stat")), m(QStringLiteral("/proc/meminfo"));
        if (s.open(QIODevice::ReadOnly)) {
            const QList<QByteArray> p = s.readLine().simplified().split(' '); quint64 tudo = 0, parado = 0;
            for (int i = 1; i < p.size() && i <= 8; ++i) { const quint64 v = p[i].toULongLong(); tudo += v; if (i == 4 || i == 5) parado += v; }
            if (m_tudo && tudo > m_tudo) m_cpu = qBound(0, qRound(100.0 * (1 - double(parado - m_parado) / double(tudo - m_tudo))), 100);
            m_tudo = tudo; m_parado = parado;
        }
        if (m.open(QIODevice::ReadOnly)) {
            qint64 total = 0, livre = 0; for (const QByteArray &l : m.readAll().split('\n')) { if (l.startsWith("MemTotal:")) total = l.simplified().split(' ').value(1).toLongLong(); else if (l.startsWith("MemAvailable:")) livre = l.simplified().split(' ').value(1).toLongLong(); }
            if (total > 0) { m_mem = qRound(100.0 * (total - livre) / total); m_usada = QLocale(QLocale::Portuguese, QLocale::Brazil).toString((total - livre) / 1048576.0, 'f', 1) + QStringLiteral(" GB"); }
        }
        Q_EMIT mudou();
    }
    Temperatura m_temp; QTimer m_relogio; bool m_ativa = false; quint64 m_tudo = 0, m_parado = 0; int m_cpu = 0, m_mem = 0; QString m_usada;
};
