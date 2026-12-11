#include "relogio.h"
#include <algorithm>
#include <QDataStream>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLocale>
#include <QStandardPaths>
#include <QTimeZone>
#include <QUrl>
#include <QUuid>
#include <cmath>

namespace
{
QJsonArray lerLista(const KConfigGroup &g, const char *chave)
{
    return QJsonDocument::fromJson(g.readEntry(chave, QStringLiteral("[]")).toUtf8()).array();
}
QString json(const QJsonArray &a) { return QString::fromUtf8(QJsonDocument(a).toJson(QJsonDocument::Compact)); }

QDateTime proximoHorario(const QVariantMap &a, const QDateTime &depois)
{
    const QTime hora(a.value(QStringLiteral("h")).toInt(), a.value(QStringLiteral("m")).toInt());
    const QVariantList dias = a.value(QStringLiteral("dias")).toList();
    for (int i = 0; i < 8; ++i) {
        const QDate d = depois.date().addDays(i);
        const QDateTime q(d, hora);
        if (q <= depois) continue;
        if (dias.isEmpty()) return q;
        for (const QVariant &x : dias)
            if (x.toInt() == d.dayOfWeek() % 7) return q;
    }
    return {};
}

// nome da cidade a partir do fuso ("America/Sao_Paulo" → "São Paulo"), com os nomes em português mais comuns
QString cidadeDe(const QString &zona)
{
    static const QHash<QString, QString> pt = {
        {QStringLiteral("America/Sao_Paulo"), QStringLiteral("São Paulo")}, {QStringLiteral("America/New_York"), QStringLiteral("Nova York")},
        {QStringLiteral("Europe/London"), QStringLiteral("Londres")}, {QStringLiteral("Europe/Lisbon"), QStringLiteral("Lisboa")},
        {QStringLiteral("Europe/Paris"), QStringLiteral("Paris")}, {QStringLiteral("Europe/Berlin"), QStringLiteral("Berlim")},
        {QStringLiteral("Europe/Rome"), QStringLiteral("Roma")}, {QStringLiteral("Europe/Madrid"), QStringLiteral("Madri")},
        {QStringLiteral("Europe/Moscow"), QStringLiteral("Moscou")}, {QStringLiteral("Asia/Tokyo"), QStringLiteral("Tóquio")},
        {QStringLiteral("Asia/Shanghai"), QStringLiteral("Xangai")}, {QStringLiteral("Asia/Dubai"), QStringLiteral("Dubai")},
        {QStringLiteral("Asia/Seoul"), QStringLiteral("Seul")}, {QStringLiteral("Asia/Singapore"), QStringLiteral("Singapura")},
        {QStringLiteral("Asia/Kolkata"), QStringLiteral("Nova Délhi")}, {QStringLiteral("Australia/Sydney"), QStringLiteral("Sydney")},
        {QStringLiteral("America/Los_Angeles"), QStringLiteral("Los Angeles")}, {QStringLiteral("America/Mexico_City"), QStringLiteral("Cidade do México")},
        {QStringLiteral("America/Argentina/Buenos_Aires"), QStringLiteral("Buenos Aires")}, {QStringLiteral("America/Santiago"), QStringLiteral("Santiago")},
        {QStringLiteral("America/Bogota"), QStringLiteral("Bogotá")}, {QStringLiteral("America/Lima"), QStringLiteral("Lima")},
        {QStringLiteral("America/Manaus"), QStringLiteral("Manaus")}, {QStringLiteral("America/Recife"), QStringLiteral("Recife")},
        {QStringLiteral("America/Fortaleza"), QStringLiteral("Fortaleza")}, {QStringLiteral("America/Belem"), QStringLiteral("Belém")},
        {QStringLiteral("America/Cuiaba"), QStringLiteral("Cuiabá")}, {QStringLiteral("America/Noronha"), QStringLiteral("Fernando de Noronha")},
        {QStringLiteral("America/Rio_Branco"), QStringLiteral("Rio Branco")}, {QStringLiteral("America/Bahia"), QStringLiteral("Salvador")},
        {QStringLiteral("America/Toronto"), QStringLiteral("Toronto")}, {QStringLiteral("America/Chicago"), QStringLiteral("Chicago")},
        {QStringLiteral("Africa/Johannesburg"), QStringLiteral("Joanesburgo")}, {QStringLiteral("Africa/Cairo"), QStringLiteral("Cairo")},
        {QStringLiteral("Africa/Luanda"), QStringLiteral("Luanda")}, {QStringLiteral("Africa/Maputo"), QStringLiteral("Maputo")},
        {QStringLiteral("Pacific/Auckland"), QStringLiteral("Auckland")}, {QStringLiteral("Asia/Hong_Kong"), QStringLiteral("Hong Kong")}};
    if (pt.contains(zona)) return pt.value(zona);
    return zona.section(QLatin1Char('/'), -1).replace(QLatin1Char('_'), QLatin1Char(' '));
}

QString regiaoDe(const QString &zona)
{
    const QTimeZone z(zona.toUtf8());
    const QLocale br(QLocale::Portuguese, QLocale::Brazil);
    QString pais = z.isValid() && z.territory() != QLocale::AnyTerritory ? QLocale::territoryToString(z.territory()) : QString();
    static const QHash<QString, QString> paises = {
        {QStringLiteral("Brazil"), QStringLiteral("Brasil")}, {QStringLiteral("United States"), QStringLiteral("Estados Unidos")},
        {QStringLiteral("United Kingdom"), QStringLiteral("Reino Unido")}, {QStringLiteral("Portugal"), QStringLiteral("Portugal")},
        {QStringLiteral("France"), QStringLiteral("França")}, {QStringLiteral("Germany"), QStringLiteral("Alemanha")},
        {QStringLiteral("Italy"), QStringLiteral("Itália")}, {QStringLiteral("Spain"), QStringLiteral("Espanha")},
        {QStringLiteral("Japan"), QStringLiteral("Japão")}, {QStringLiteral("China"), QStringLiteral("China")},
        {QStringLiteral("Argentina"), QStringLiteral("Argentina")}, {QStringLiteral("Mexico"), QStringLiteral("México")},
        {QStringLiteral("Canada"), QStringLiteral("Canadá")}, {QStringLiteral("Australia"), QStringLiteral("Austrália")},
        {QStringLiteral("Russia"), QStringLiteral("Rússia")}, {QStringLiteral("India"), QStringLiteral("Índia")},
        {QStringLiteral("South Korea"), QStringLiteral("Coreia do Sul")}, {QStringLiteral("United Arab Emirates"), QStringLiteral("Emirados Árabes")},
        {QStringLiteral("South Africa"), QStringLiteral("África do Sul")}, {QStringLiteral("Egypt"), QStringLiteral("Egito")},
        {QStringLiteral("Angola"), QStringLiteral("Angola")}, {QStringLiteral("Mozambique"), QStringLiteral("Moçambique")},
        {QStringLiteral("Chile"), QStringLiteral("Chile")}, {QStringLiteral("Colombia"), QStringLiteral("Colômbia")},
        {QStringLiteral("Peru"), QStringLiteral("Peru")}, {QStringLiteral("New Zealand"), QStringLiteral("Nova Zelândia")},
        {QStringLiteral("Singapore"), QStringLiteral("Singapura")}, {QStringLiteral("Netherlands"), QStringLiteral("Holanda")}};
    Q_UNUSED(br)
    return paises.value(pais, pais);
}
}

Relogio::Relogio(QObject *pai)
    : QObject(pai)
    , m_cfg(KSharedConfig::openConfig(QStringLiteral("athena-relogiorc"), KConfig::SimpleConfig))
{
    m_vigia = KConfigWatcher::create(m_cfg);
    connect(m_vigia.data(), &KConfigWatcher::configChanged, this, [this](const KConfigGroup &g) {
        m_cfg->reparseConfiguration();
        if (g.name() == QLatin1String("Alarmes")) lerAlarmes();
        else if (g.name() == QLatin1String("Timer")) Q_EMIT timerMudou();
        else if (g.name() == QLatin1String("Cronometro")) Q_EMIT cronometroMudou();
        else if (g.name() == QLatin1String("Mundo")) montarCidades();
    });
    // "amanhã às 06:30" vira "hoje" na virada do dia
    m_minuto.setInterval(60 * 1000);
    connect(&m_minuto, &QTimer::timeout, this, &Relogio::lerAlarmes);
    m_minuto.start();
    m_segundo.setInterval(1000);
    connect(&m_segundo, &QTimer::timeout, this, &Relogio::montarCidades);
    lerAlarmes();
}

KConfigGroup Relogio::grupo(const QString &nome) const { return m_cfg->group(nome); }
void Relogio::gravar() { m_cfg->sync(); }
double Relogio::agora() const { return double(QDateTime::currentMSecsSinceEpoch()); }

QString Relogio::textoDias(const QVariantList &dias) const
{
    if (dias.isEmpty()) return QStringLiteral("uma vez");
    QList<int> d;
    for (const QVariant &x : dias) d.append(x.toInt());
    std::sort(d.begin(), d.end());
    if (d.size() == 7) return QStringLiteral("todo dia");
    if (d == QList<int>{1, 2, 3, 4, 5}) return QStringLiteral("seg a sex");
    if (d == QList<int>{0, 6}) return QStringLiteral("sáb e dom");
    static const QStringList nomes = {QStringLiteral("dom"), QStringLiteral("seg"), QStringLiteral("ter"), QStringLiteral("qua"),
                                      QStringLiteral("qui"), QStringLiteral("sex"), QStringLiteral("sáb")};
    QStringList r;
    // de segunda a domingo, como no calendário brasileiro
    for (int k : {1, 2, 3, 4, 5, 6, 0})
        if (d.contains(k)) r.append(nomes[k]);
    if (r.size() == 1) return r.first();
    const QString ultimo = r.takeLast();
    return r.join(QStringLiteral(", ")) + QStringLiteral(" e ") + ultimo;
}

void Relogio::lerAlarmes()
{
    const QJsonArray l = lerLista(grupo(QStringLiteral("Alarmes")), "Lista");
    QVariantList r;
    const QDateTime agora = QDateTime::currentDateTime();
    QDateTime melhor;
    for (const auto &x : l) {
        QVariantMap a = x.toObject().toVariantMap();
        const bool ligado = a.value(QStringLiteral("ligado"), true).toBool();
        a.insert(QStringLiteral("ligado"), ligado);
        a.insert(QStringLiteral("hora"), QTime(a.value(QStringLiteral("h")).toInt(), a.value(QStringLiteral("m")).toInt()).toString(QStringLiteral("HH:mm")));
        QString dias = textoDias(a.value(QStringLiteral("dias")).toList());
        const QDateTime q = proximoHorario(a, agora);
        if (a.value(QStringLiteral("dias")).toList().isEmpty() && q.isValid())
            dias = q.date() == agora.date() ? QStringLiteral("só hoje") : QStringLiteral("só amanhã");
        a.insert(QStringLiteral("diasTexto"), dias);
        if (ligado && q.isValid() && (!melhor.isValid() || q < melhor)) melhor = q;
        r.append(a);
    }
    std::sort(r.begin(), r.end(), [](const QVariant &x, const QVariant &y) {
        const QVariantMap a = x.toMap(), b = y.toMap();
        return a.value(QStringLiteral("h")).toInt() * 60 + a.value(QStringLiteral("m")).toInt() < b.value(QStringLiteral("h")).toInt() * 60 + b.value(QStringLiteral("m")).toInt();
    });
    m_alarmes = r;
    if (!melhor.isValid()) m_proximo.clear();
    else {
        const qint64 dias = agora.date().daysTo(melhor.date());
        const QString quando = dias == 0 ? QStringLiteral("hoje") : dias == 1 ? QStringLiteral("amanhã")
            : QLocale(QLocale::Portuguese, QLocale::Brazil).dayName(melhor.date().dayOfWeek(), QLocale::LongFormat);
        m_proximo = QStringLiteral("O próximo alarme toca %1 às %2, mesmo com a tela bloqueada").arg(quando, melhor.toString(QStringLiteral("HH:mm")));
    }
    Q_EMIT alarmesMudou();
}

void Relogio::salvarAlarme(const QVariantMap &novo)
{
    KConfigGroup g = grupo(QStringLiteral("Alarmes"));
    QJsonArray l = lerLista(g, "Lista");
    QJsonObject o = QJsonObject::fromVariantMap(novo);
    o.remove(QStringLiteral("hora"));
    o.remove(QStringLiteral("diasTexto"));
    if (!o.contains(QStringLiteral("ligado"))) o.insert(QStringLiteral("ligado"), true);
    QString id = o.value(QStringLiteral("id")).toString();
    bool achou = false;
    if (!id.isEmpty())
        for (int i = 0; i < l.size(); ++i)
            if (l[i].toObject().value(QStringLiteral("id")).toString() == id) { l[i] = o; achou = true; break; }
    if (!achou) {
        if (id.isEmpty()) o.insert(QStringLiteral("id"), QUuid::createUuid().toString(QUuid::WithoutBraces).left(8));
        l.append(o);
    }
    g.writeEntry("Lista", json(l), KConfig::Notify);
    gravar();
    lerAlarmes();
}

void Relogio::apagarAlarme(const QString &id)
{
    KConfigGroup g = grupo(QStringLiteral("Alarmes"));
    QJsonArray l = lerLista(g, "Lista"), r;
    for (const auto &x : l)
        if (x.toObject().value(QStringLiteral("id")).toString() != id) r.append(x);
    g.writeEntry("Lista", json(r), KConfig::Notify);
    gravar();
    lerAlarmes();
}

void Relogio::ligarAlarme(const QString &id, bool ligado)
{
    KConfigGroup g = grupo(QStringLiteral("Alarmes"));
    QJsonArray l = lerLista(g, "Lista");
    for (int i = 0; i < l.size(); ++i) {
        QJsonObject o = l[i].toObject();
        if (o.value(QStringLiteral("id")).toString() == id) { o.insert(QStringLiteral("ligado"), ligado); l[i] = o; }
    }
    g.writeEntry("Lista", json(l), KConfig::Notify);
    gravar();
    lerAlarmes();
}

// ───────── timer: "Fim" (hora em que acaba) enquanto roda; "Restante" enquanto pausado
QVariantMap Relogio::timer() const
{
    const KConfigGroup g = grupo(QStringLiteral("Timer"));
    const qint64 fim = g.readEntry("Fim", qint64(0)), restante = g.readEntry("Restante", qint64(0));
    const QString estado = fim > QDateTime::currentMSecsSinceEpoch() ? QStringLiteral("rodando") : restante > 0 ? QStringLiteral("pausado") : QStringLiteral("parado");
    return {{QStringLiteral("estado"), estado}, {QStringLiteral("fim"), double(fim)}, {QStringLiteral("restante"), double(restante)},
            {QStringLiteral("duracao"), double(g.readEntry("Duracao", qint64(5 * 60 * 1000)))}, {QStringLiteral("rotulo"), g.readEntry("Rotulo", QString())}};
}

void Relogio::iniciarTimer(int segundos, const QString &rotulo)
{
    KConfigGroup g = grupo(QStringLiteral("Timer"));
    g.writeEntry("Duracao", qint64(segundos) * 1000, KConfig::Notify);
    g.writeEntry("Fim", QDateTime::currentMSecsSinceEpoch() + qint64(segundos) * 1000, KConfig::Notify);
    g.writeEntry("Restante", qint64(0), KConfig::Notify);
    g.writeEntry("Rotulo", rotulo, KConfig::Notify);
    gravar();
    Q_EMIT timerMudou();
}

void Relogio::pausarTimer()
{
    KConfigGroup g = grupo(QStringLiteral("Timer"));
    const qint64 fim = g.readEntry("Fim", qint64(0));
    g.writeEntry("Restante", std::max<qint64>(0, fim - QDateTime::currentMSecsSinceEpoch()), KConfig::Notify);
    g.writeEntry("Fim", qint64(0), KConfig::Notify);
    gravar();
    Q_EMIT timerMudou();
}

void Relogio::continuarTimer()
{
    KConfigGroup g = grupo(QStringLiteral("Timer"));
    const qint64 restante = g.readEntry("Restante", qint64(0));
    if (restante <= 0) return;
    g.writeEntry("Fim", QDateTime::currentMSecsSinceEpoch() + restante, KConfig::Notify);
    g.writeEntry("Restante", qint64(0), KConfig::Notify);
    gravar();
    Q_EMIT timerMudou();
}

void Relogio::cancelarTimer()
{
    KConfigGroup g = grupo(QStringLiteral("Timer"));
    g.writeEntry("Fim", qint64(0), KConfig::Notify);
    g.writeEntry("Restante", qint64(0), KConfig::Notify);
    gravar();
    Q_EMIT timerMudou();
}

// ───────── cronômetro: "Inicio" enquanto roda; "Acumulado" do que já contou; "Voltas" (tempo total de cada volta)
QVariantMap Relogio::cronometro() const
{
    const KConfigGroup g = grupo(QStringLiteral("Cronometro"));
    QVariantList voltas;
    for (const auto &v : lerLista(g, "Voltas")) voltas.append(v.toDouble());
    return {{QStringLiteral("inicio"), double(g.readEntry("Inicio", qint64(0)))}, {QStringLiteral("acumulado"), double(g.readEntry("Acumulado", qint64(0)))},
            {QStringLiteral("voltas"), voltas}};
}

void Relogio::iniciarCronometro()
{
    KConfigGroup g = grupo(QStringLiteral("Cronometro"));
    if (g.readEntry("Inicio", qint64(0)) > 0) return;
    g.writeEntry("Inicio", QDateTime::currentMSecsSinceEpoch(), KConfig::Notify);
    gravar();
    Q_EMIT cronometroMudou();
}

void Relogio::pausarCronometro()
{
    KConfigGroup g = grupo(QStringLiteral("Cronometro"));
    const qint64 inicio = g.readEntry("Inicio", qint64(0));
    if (inicio <= 0) return;
    g.writeEntry("Acumulado", g.readEntry("Acumulado", qint64(0)) + QDateTime::currentMSecsSinceEpoch() - inicio, KConfig::Notify);
    g.writeEntry("Inicio", qint64(0), KConfig::Notify);
    gravar();
    Q_EMIT cronometroMudou();
}

void Relogio::voltaCronometro()
{
    KConfigGroup g = grupo(QStringLiteral("Cronometro"));
    const qint64 inicio = g.readEntry("Inicio", qint64(0));
    const qint64 total = g.readEntry("Acumulado", qint64(0)) + (inicio > 0 ? QDateTime::currentMSecsSinceEpoch() - inicio : 0);
    QJsonArray v = lerLista(g, "Voltas");
    v.append(double(total));
    g.writeEntry("Voltas", json(v), KConfig::Notify);
    gravar();
    Q_EMIT cronometroMudou();
}

void Relogio::zerarCronometro()
{
    m_cfg->deleteGroup(QStringLiteral("Cronometro"), KConfig::Notify);
    gravar();
    Q_EMIT cronometroMudou();
}

// ───────── relógio mundial
void Relogio::setVerMundo(bool v)
{
    if (v == m_verMundo) return;
    m_verMundo = v;
    if (v) { montarCidades(); m_segundo.start(); }
    else m_segundo.stop();
}

void Relogio::montarCidades()
{
    QStringList zonas;
    for (const auto &z : lerLista(grupo(QStringLiteral("Mundo")), "Cidades")) zonas.append(z.toString());
    const QDateTime agora = QDateTime::currentDateTime();
    const QString local = QString::fromUtf8(QTimeZone::systemTimeZoneId());
    QVariantList r;
    auto item = [&](const QString &zona, bool daqui) {
        const QTimeZone tz(zona.toUtf8());
        if (!tz.isValid()) return;
        const QDateTime la = agora.toTimeZone(tz);
        const int dif = (tz.offsetFromUtc(agora) - agora.offsetFromUtc()) / 60;   // minutos
        const qint64 dias = agora.date().daysTo(la.date());
        QString dia = dias == 0 ? QStringLiteral("Hoje") : dias == 1 ? QStringLiteral("Amanhã") : QStringLiteral("Ontem");
        QString d;
        if (daqui) d = QStringLiteral("aqui");
        else if (dif == 0) d = QStringLiteral("mesma hora");
        else {
            const int h = std::abs(dif) / 60, m = std::abs(dif) % 60;
            d = (dif > 0 ? QStringLiteral("+") : QStringLiteral("−")) + QString::number(h) + (m ? QStringLiteral(":%1").arg(m, 2, 10, QLatin1Char('0')) : QString()) + QStringLiteral(" h");
        }
        r.append(QVariantMap{{QStringLiteral("zona"), zona}, {QStringLiteral("cidade"), cidadeDe(zona)}, {QStringLiteral("hora"), la.toString(QStringLiteral("HH:mm"))},
                             {QStringLiteral("detalhe"), dia + QStringLiteral(", ") + d}, {QStringLiteral("daqui"), daqui},
                             {QStringLiteral("noite"), la.time().hour() < 6 || la.time().hour() >= 19}});
    };
    item(local.isEmpty() ? QStringLiteral("UTC") : local, true);
    for (const QString &z : std::as_const(zonas))
        if (z != local) item(z, false);
    m_cidades = r;
    Q_EMIT cidadesMudou();
}

QVariantList Relogio::zonas(const QString &busca) const
{
    auto chave = [](QString s) {
        s = s.normalized(QString::NormalizationForm_D);
        QString r;
        for (const QChar c : std::as_const(s))
            if (c.category() != QChar::Mark_NonSpacing) r.append(c.toLower());
        return r;
    };
    const QString b = chave(busca.trimmed());
    QVariantList r;
    for (const QByteArray &id : QTimeZone::availableTimeZoneIds()) {
        const QString z = QString::fromUtf8(id);
        if (!z.contains(QLatin1Char('/')) || z.startsWith(QLatin1String("Etc/")) || z.startsWith(QLatin1String("SystemV/"))) continue;
        const QString cidade = cidadeDe(z), regiao = regiaoDe(z);
        if (!b.isEmpty() && !chave(cidade + QLatin1Char(' ') + regiao + QLatin1Char(' ') + z).contains(b)) continue;
        r.append(QVariantMap{{QStringLiteral("zona"), z}, {QStringLiteral("cidade"), cidade}, {QStringLiteral("regiao"), regiao}});
        if (r.size() >= 60) break;
    }
    return r;
}

void Relogio::adicionarCidade(const QString &zona)
{
    KConfigGroup g = grupo(QStringLiteral("Mundo"));
    QJsonArray l = lerLista(g, "Cidades");
    for (const auto &x : std::as_const(l))
        if (x.toString() == zona) return;
    l.append(zona);
    g.writeEntry("Cidades", json(l), KConfig::Notify);
    gravar();
    montarCidades();
}

void Relogio::removerCidade(const QString &zona)
{
    KConfigGroup g = grupo(QStringLiteral("Mundo"));
    QJsonArray l = lerLista(g, "Cidades"), r;
    for (const auto &x : std::as_const(l))
        if (x.toString() != zona) r.append(x);
    g.writeEntry("Cidades", json(r), KConfig::Notify);
    gravar();
    montarCidades();
}

void Relogio::adiar(const QString &id, const QString &nome, int minutos)
{
    KConfigGroup g = grupo(QStringLiteral("Adiados"));
    QJsonArray l = lerLista(g, "Lista");
    l.append(QJsonObject{{QStringLiteral("id"), id}, {QStringLiteral("nome"), nome},
                         {QStringLiteral("fim"), double(QDateTime::currentMSecsSinceEpoch() + qint64(minutos) * 60 * 1000)}});
    g.writeEntry("Lista", json(l), KConfig::Notify);
    gravar();
}

// ───────── som
Toque::Toque(QObject *pai) : QObject(pai)
{
    const QString pasta = QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation) + QStringLiteral("/athena");
    QDir().mkpath(pasta);
    const QString arquivo = pasta + QStringLiteral("/alarme-v1.wav");
    if (!QFile::exists(arquivo)) {
        // 3 notas (Mi, Sol, Dó, como um carrilhão), cada uma com harmônicos que somem devagar; 2,4 s no total
        const int taxa = 44100;
        const double notas[3] = {1318.51, 1567.98, 2093.0};
        const double inicio[3] = {0.0, 0.22, 0.44};
        const int n = int(2.4 * taxa);
        QByteArray pcm(n * 2, 0);
        auto *s = reinterpret_cast<qint16 *>(pcm.data());
        for (int i = 0; i < n; ++i) {
            const double t = double(i) / taxa;
            double v = 0;
            for (int k = 0; k < 3; ++k) {
                const double u = t - inicio[k];
                if (u < 0) continue;
                const double ataque = std::min(1.0, u / 0.004);
                const double env = ataque * std::exp(-u * 3.2);
                v += env * (std::sin(2 * M_PI * notas[k] * u) + 0.32 * std::sin(2 * M_PI * notas[k] * 2.0 * u) * std::exp(-u * 4)
                            + 0.12 * std::sin(2 * M_PI * notas[k] * 3.01 * u) * std::exp(-u * 6));
            }
            s[i] = qint16(std::clamp(v * 0.28, -1.0, 1.0) * 32767);
        }
        QFile f(arquivo);
        if (f.open(QIODevice::WriteOnly)) {
            QDataStream d(&f);
            d.setByteOrder(QDataStream::LittleEndian);
            f.write("RIFF");
            d << quint32(36 + pcm.size());
            f.write("WAVEfmt ");
            d << quint32(16) << quint16(1) << quint16(1) << quint32(taxa) << quint32(taxa * 2) << quint16(2) << quint16(16);
            f.write("data");
            d << quint32(pcm.size());
            f.write(pcm);
        }
    }
    m_som.setSource(QUrl::fromLocalFile(arquivo));
    m_som.setLoopCount(QSoundEffect::Infinite);
    m_som.setVolume(float(m_volume));
    m_subir.setInterval(1000);
    connect(&m_subir, &QTimer::timeout, this, [this] {
        m_volume = std::min(1.0, m_volume + 0.025);
        m_som.setVolume(float(m_volume));
        if (m_volume >= 1.0) m_subir.stop();
    });
}

void Toque::tocar()
{
    m_volume = .25;
    m_som.setVolume(float(m_volume));
    m_som.play();
    m_subir.start();
}

void Toque::parar()
{
    m_subir.stop();
    m_som.stop();
}
