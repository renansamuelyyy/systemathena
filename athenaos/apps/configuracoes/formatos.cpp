#include "formatos.h"
#include <KConfigGroup>
#include <KSharedConfig>
#include <QDateTime>
#include <QFile>
#include <QJsonArray>
#include <QJsonDocument>
#include <QLocale>
#include <QProcess>
#include <QStandardPaths>
#include <QTimeZone>
#include <algorithm>
#include <locale.h>

namespace {
const QList<QPair<QString, QString>> IDIOMAS{{QStringLiteral("pt_BR"), QStringLiteral("Português do Brasil")}, {QStringLiteral("en_US"), QStringLiteral("Inglês (Estados Unidos)")}, {QStringLiteral("es"), QStringLiteral("Espanhol")}, {QStringLiteral("pt"), QStringLiteral("Português de Portugal")},
    {QStringLiteral("fr"), QStringLiteral("Francês")}, {QStringLiteral("de"), QStringLiteral("Alemão")}, {QStringLiteral("it"), QStringLiteral("Italiano")}, {QStringLiteral("en_GB"), QStringLiteral("Inglês (Reino Unido)")}, {QStringLiteral("ja"), QStringLiteral("Japonês")}, {QStringLiteral("ko"), QStringLiteral("Coreano")},
    {QStringLiteral("zh_CN"), QStringLiteral("Chinês simplificado")}, {QStringLiteral("ru"), QStringLiteral("Russo")}, {QStringLiteral("ar"), QStringLiteral("Árabe")}, {QStringLiteral("nl"), QStringLiteral("Holandês")}, {QStringLiteral("pl"), QStringLiteral("Polonês")}, {QStringLiteral("tr"), QStringLiteral("Turco")}, {QStringLiteral("uk"), QStringLiteral("Ucraniano")}};
const QList<QPair<QString, QString>> REGIOES{{QStringLiteral("pt_BR"), QStringLiteral("Brasil")}, {QStringLiteral("pt_PT"), QStringLiteral("Portugal")}, {QStringLiteral("en_US"), QStringLiteral("Estados Unidos")}, {QStringLiteral("en_GB"), QStringLiteral("Reino Unido")}, {QStringLiteral("es_ES"), QStringLiteral("Espanha")}, {QStringLiteral("es_MX"), QStringLiteral("México")},
    {QStringLiteral("es_AR"), QStringLiteral("Argentina")}, {QStringLiteral("fr_FR"), QStringLiteral("França")}, {QStringLiteral("de_DE"), QStringLiteral("Alemanha")}, {QStringLiteral("it_IT"), QStringLiteral("Itália")}, {QStringLiteral("ja_JP"), QStringLiteral("Japão")}};
const char *LCS[] = {"LC_NUMERIC", "LC_TIME", "LC_MONETARY", "LC_MEASUREMENT", "LC_PAPER", "LC_ADDRESS", "LC_NAME", "LC_TELEPHONE"};
KSharedConfig::Ptr rc() { auto c = KSharedConfig::openConfig(QStringLiteral("plasma-localerc")); c->reparseConfiguration(); return c; }
QString limpo(QString s) { s = s.toLower().normalized(QString::NormalizationForm_D); s.removeIf([](QChar c) { return c.category() == QChar::Mark_NonSpacing; }); return s; }
bool temNoSistema(const QString &r) { locale_t l = newlocale(LC_ALL_MASK, (r + QStringLiteral(".UTF-8")).toUtf8().constData(), nullptr); if (!l) return false; freelocale(l); return true; }
}

Formatos::Formatos(QObject *pai) : QObject(pai) { m_inicioIdioma = qEnvironmentVariable("LANGUAGE"); m_inicioRegiao = qEnvironmentVariable("LC_MONETARY", qEnvironmentVariable("LC_ALL", QStringLiteral("pt_BR"))).section(QLatin1Char('.'), 0, 0); }

QStringList Formatos::idiomas() const
{
    const QString l = rc()->group(QStringLiteral("Translations")).readEntry("LANGUAGE", QString());
    QStringList r; for (const QString &x : l.split(QLatin1Char(':'), Qt::SkipEmptyParts)) if (!nomeIdioma(x).isEmpty()) r << x;
    if (!r.contains(QLatin1String("pt_BR"))) r << QStringLiteral("pt_BR");
    return r;
}
QString Formatos::regiao() const { return rc()->group(QStringLiteral("Formats")).readEntry("LC_MONETARY", QStringLiteral("pt_BR.UTF-8")).section(QLatin1Char('.'), 0, 0); }
bool Formatos::faltaEntrar() const
{
    const QString i = idiomas().first(), antes = m_inicioIdioma.section(QLatin1Char(':'), 0, 0);
    return i != (antes.isEmpty() ? QStringLiteral("pt_BR") : antes) || regiao() != (m_inicioRegiao.isEmpty() ? QStringLiteral("pt_BR") : m_inicioRegiao);
}
void Formatos::definirIdiomas(const QStringList &l)
{
    auto c = rc(); KConfigGroup g = c->group(QStringLiteral("Translations")); g.writeEntry("LANGUAGE", l.join(QLatin1Char(':'))); c->sync();
    // os apps da Loja (Flatpak) baixam as traduções à parte: pede as destes idiomas na próxima atualização deles
    QStringList f; for (const QString &x : l) { const QString s = x.section(QLatin1Char('_'), 0, 0); if (!f.contains(s)) f << s; }
    if (!f.contains(QLatin1String("en"))) f << QStringLiteral("en");
    if (!QStandardPaths::findExecutable(QStringLiteral("flatpak")).isEmpty()) QProcess::startDetached(QStringLiteral("flatpak"), {QStringLiteral("config"), QStringLiteral("--user"), QStringLiteral("--set"), QStringLiteral("languages"), f.join(QLatin1Char(';'))});
    Q_EMIT mudou();
}
void Formatos::definirRegiao(const QString &r)
{
    auto c = rc(); KConfigGroup g = c->group(QStringLiteral("Formats"));
    g.writeEntry("LANG", "pt_BR.UTF-8");
    for (const char *k : LCS) g.writeEntry(k, r + QStringLiteral(".UTF-8"));
    c->sync(); Q_EMIT mudou();
}
QVariantList Formatos::todosIdiomas() const { QVariantList r; for (const auto &p : IDIOMAS) r << QVariantMap{{QStringLiteral("codigo"), p.first}, {QStringLiteral("nome"), p.second}}; return r; }
QVariantList Formatos::todasRegioes() const { QVariantList r; for (const auto &p : REGIOES) if (p.first == QLatin1String("pt_BR") || temNoSistema(p.first)) r << QVariantMap{{QStringLiteral("codigo"), p.first}, {QStringLiteral("nome"), p.second}}; return r; }
QString Formatos::nomeIdioma(const QString &c) const { for (const auto &p : IDIOMAS) if (p.first == c) return p.second; return {}; }

QVariantMap Formatos::exemplos(const QString &regiao, bool vq) const
{
    const QLocale l(regiao); const QDateTime a = QDateTime::currentDateTime();
    const bool imperial = l.measurementSystem() == QLocale::ImperialUSSystem, ingles = l.measurementSystem() == QLocale::ImperialUKSystem;
    QString hora = l.toString(a.time(), QLocale::ShortFormat);
    if (regiao == QLatin1String("pt_BR")) hora = l.toString(a.time(), vq ? QStringLiteral("HH:mm") : QStringLiteral("h:mm AP"));
    QString dinheiro = l.toCurrencyString(1234.56); dinheiro.replace(QChar(0xA0), QLatin1Char(' '));
    return {{QStringLiteral("data"), l.toString(a.date(), QStringLiteral("dddd")).section(QLatin1Char('-'), 0, 0) + QStringLiteral(", ") + l.toString(a.date(), l.dateFormat(QLocale::ShortFormat).contains(QLatin1String("yyyy")) ? l.dateFormat(QLocale::ShortFormat) : l.dateFormat(QLocale::ShortFormat).replace(QLatin1String("yy"), QLatin1String("yyyy")))},
            {QStringLiteral("hora"), hora}, {QStringLiteral("dinheiro"), dinheiro},
            {QStringLiteral("medidas"), imperial ? QStringLiteral("milhas, °F, Carta") : ingles ? QStringLiteral("milhas, °C, A4") : QStringLiteral("km, °C, A4")}};
}

QVariantList Formatos::cidades(const QString &busca, const QString &atual) const
{
    if (m_cidades.isEmpty()) {
        QFile f(QStringLiteral(":/qt/qml/Athena/Configuracoes/listas/cidades.json"));
        if (f.open(QIODevice::ReadOnly)) for (const QJsonValue &v : QJsonDocument::fromJson(f.readAll()).array()) { const QJsonArray a = v.toArray(); m_cidades << QStringList{a.at(0).toString(), a.at(1).toString(), a.at(2).toString(), limpo(a.at(0).toString()), limpo(a.at(1).toString())}; }
    }
    QVariantList r; const QString b = limpo(busca.trimmed());
    const auto por = [&](const QStringList &c) { r << QVariantMap{{QStringLiteral("cidade"), c.at(0)}, {QStringLiteral("lugar"), c.at(1)}, {QStringLiteral("zona"), c.at(2)}}; };
    if (b.isEmpty()) {
        // a de agora e uma cidade de cada hora do Brasil
        const auto achar = [&](const QString &z, const QString &nome) { for (const QStringList &c : m_cidades) if (c.at(2) == z && (nome.isEmpty() || c.at(0) == nome)) { por(c); return true; } return false; };
        const QHash<QString, QString> nomes{{QStringLiteral("America/Sao_Paulo"), QStringLiteral("São Paulo")}, {QStringLiteral("America/Belem"), QStringLiteral("Belém")}, {QStringLiteral("America/Bahia"), QStringLiteral("Salvador")}, {QStringLiteral("America/Fortaleza"), QStringLiteral("Fortaleza")}};
        if (!achar(atual, nomes.value(atual)) && !atual.isEmpty()) r << QVariantMap{{QStringLiteral("cidade"), QString(atual.section(QLatin1Char('/'), -1)).replace(QLatin1Char('_'), QLatin1Char(' '))}, {QStringLiteral("lugar"), atual.section(QLatin1Char('/'), 0, 0)}, {QStringLiteral("zona"), atual}};
        for (const char *z : {"America/Sao_Paulo", "America/Manaus", "America/Rio_Branco", "America/Noronha"}) if (atual != QLatin1String(z)) achar(QLatin1String(z), nomes.value(QLatin1String(z)));
        return r;
    }
    for (int volta = 0; volta < 3 && r.size() < 8; ++volta)         // começa pelo nome; depois no meio do nome; depois pelo lugar
        for (const QStringList &c : m_cidades) {
            const bool a = c.at(3).startsWith(b), m = !a && c.at(3).contains(b), l = !a && !m && c.at(4).contains(b);
            if ((volta == 0 && a) || (volta == 1 && m) || (volta == 2 && l)) { por(c); if (r.size() >= 8) break; }
        }
    return r;
}
QString Formatos::horaEm(const QString &zona, bool vq) const { return QLocale(QLocale::Portuguese, QLocale::Brazil).toString(QDateTime::currentDateTime().toTimeZone(QTimeZone(zona.toUtf8())).time(), vq ? QStringLiteral("HH:mm") : QStringLiteral("h:mm AP")); }
