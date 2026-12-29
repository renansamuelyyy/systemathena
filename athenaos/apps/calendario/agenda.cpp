#include "agenda.h"
#include "../comum/hora.h"
#include <KCalendarCore/Alarm>
#include <KCalendarCore/Attendee>
#include <KCalendarCore/ICalFormat>
#include <KCalendarCore/OccurrenceIterator>
#include <KCalendarCore/Recurrence>
#include <QBitArray>
#include <QCryptographicHash>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLocale>
#include <QRegularExpression>
#include <QSaveFile>
#include <QSettings>
#include <QStandardPaths>
#include <QUuid>
using namespace KCalendarCore;

static const QLocale br(QLocale::Portuguese, QLocale::Brazil);
static constexpr int SEM_AVISO = 1 << 30;
static QString q(const char *t) { return QString::fromUtf8(t); }
static QDateTime deMs(qint64 ms) { return QDateTime::fromMSecsSinceEpoch(ms); }
static QString hora(const QTime &t) { return Hora::vinteQuatro() ? t.toString(q("H:mm")) : t.toString(q("h:mm AP")); }
static QString as(const QTime &t) { return (t.hour() == 1 ? q("à ") : q("às ")) + hora(t); }
static QString das(const QTime &t) { return (t.hour() == 1 ? q("da ") : q("das ")) + hora(t); }
// dias entre o começo da semana (domingo, ou segunda se a pessoa preferir) e o dia
static int antesDe(const QDate &d) { return Hora::semanaSegunda() ? d.dayOfWeek() - 1 : d.dayOfWeek() % 7; }
static QString semana(const QDate &d) { QString s = br.dayName(d.dayOfWeek()); return s.section(QLatin1Char('-'), 0, 0); }
static QString diaLongo(const QDate &d) { return semana(d) + q(", ") + QString::number(d.day()) + q(" de ") + br.monthName(d.month()) + (d.year() == QDate::currentDate().year() ? QString() : q(" de ") + QString::number(d.year())); }

QString Agenda::raiz() { return QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + q("/athena/calendario"); }

Agenda::Agenda(QObject *pai, bool soIndice) : QObject(pai)
{
    CalFormat::setApplication(q("Calendario da Athena OS"), q("-//Athena OS//Calendario//PT"));
    QDir().mkpath(raiz());
    if (!QFileInfo::exists(raiz() + q("/calendarios.json"))) primeiraVez();
    ler();
    if (soIndice) return;
    m_ler.setSingleShot(true); m_ler.setInterval(400);
    connect(&m_ler, &QTimer::timeout, this, [this] { if (QDateTime::currentMSecsSinceEpoch() - m_gravei < 900) return; ler(); depois(); });
    m_vigia.addPath(raiz()); connect(&m_vigia, &QFileSystemWatcher::directoryChanged, this, [this] { m_ler.start(); });
    // "Faltam 4 horas", a linha de agora e o dia que virou
    auto *dia = new QDate(QDate::currentDate()); connect(this, &QObject::destroyed, [dia] { delete dia; });
    connect(&m_minuto, &QTimer::timeout, this, [this, dia] { if (*dia != QDate::currentDate()) { *dia = QDate::currentDate(); ++m_versao; Q_EMIT mudou(); } Q_EMIT seguirMudou(); });
    m_minuto.start(20000);
    m_indice.setSingleShot(true); m_indice.setInterval(250); connect(&m_indice, &QTimer::timeout, this, &Agenda::gravarIndice); m_indice.start();
    QTimer::singleShot(1500, this, [this] { atualizarAssinados(false); });
}

// ─── arquivos
Calend *Agenda::cal(const QString &id) { for (Calend &c : m_cals) if (c.id == id) return &c; return nullptr; }
Calend *Agenda::donoDe(const QString &uid) { for (Calend &c : m_cals) if (c.cal && c.cal->event(uid)) return &c; return nullptr; }

void Agenda::primeiraVez()
{
    m_cals = {{q("pessoal"), q("Pessoal"), q("local"), {}, QColor(q("#3478F6"))}, {q("familia"), q("Família"), q("local"), {}, QColor(q("#34A853"))}, {q("trabalho"), q("Trabalho"), q("local"), {}, QColor(q("#8B5CF6"))},
              {q("feriados"), q("Feriados do Brasil"), q("feriados"), {}, QColor(q("#D92D20"))}};
    // os compromissos do calendário antigo (o do KDE) vêm junto
    QStringList antigos; const QString conf = QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation), dados = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation);
    for (const QFileInfo &f : QDir(conf).entryInfoList({q("akonadi_ical_resource_*rc")}, QDir::Files)) { QSettings s(f.absoluteFilePath(), QSettings::IniFormat); for (const char *k : {"General/Path", "Path"}) if (const QString p = s.value(q(k)).toString().replace(q("$HOME"), QDir::homePath()); !p.isEmpty()) antigos << (p.startsWith(q("file://")) ? QUrl(p).toLocalFile() : p); }
    for (const QString &p : {dados + q("/apps/korganizer"), dados + q("/korganizer")}) for (const QFileInfo &f : QDir(p).entryInfoList({q("*.ics")}, QDir::Files)) antigos << f.absoluteFilePath();
    antigos.removeDuplicates();
    gravarLista();
    for (const QString &a : std::as_const(antigos)) if (QFileInfo::exists(a)) importar(QUrl::fromLocalFile(a), q("pessoal"));
}
void Agenda::ler()
{
    QFile f(raiz() + q("/calendarios.json")); if (!f.open(QIODevice::ReadOnly)) return;
    QList<Calend> novos;
    for (const auto &x : QJsonDocument::fromJson(f.readAll()).array()) {
        const QJsonObject o = x.toObject(); Calend c; c.id = o[q("id")].toString(); c.nome = o[q("nome")].toString(); c.tipo = o[q("tipo")].toString(); c.url = o[q("url")].toString();
        c.cor = QColor(o[q("cor")].toString()); c.visivel = o[q("visivel")].toBool(true); c.quando = qint64(o[q("quando")].toDouble());
        if (c.id.isEmpty() || c.id.contains(QLatin1Char('/'))) continue;
        if (const Calend *v = cal(c.id)) { c.cal = v->cal; c.texto = v->texto; }
        if (c.tipo != q("feriados")) lerArquivo(c);
        novos << c;
    }
    m_cals = novos;
}
void Agenda::lerArquivo(Calend &c)
{
    QFile f(raiz() + QLatin1Char('/') + c.id + q(".ics")); const QByteArray t = f.open(QIODevice::ReadOnly) ? f.readAll() : QByteArray();
    if (c.cal && t == c.texto) return;
    c.texto = t; c.cal = MemoryCalendar::Ptr(new MemoryCalendar(QTimeZone::systemTimeZone()));
    if (!t.isEmpty()) { ICalFormat i; if (!i.fromRawString(c.cal, t)) qWarning().noquote() << "athena-calendario: não consegui ler" << f.fileName(); }
}
bool Agenda::gravar(Calend &c)
{
    ICalFormat f; const QByteArray t = f.toString(c.cal).toUtf8();
    m_gravei = QDateTime::currentMSecsSinceEpoch();
    QSaveFile a(raiz() + QLatin1Char('/') + c.id + q(".ics")); if (!a.open(QIODevice::WriteOnly)) { Q_EMIT aviso(q("Não consegui guardar. O disco está cheio?"), false); return false; }
    a.write(t); if (!a.commit()) { Q_EMIT aviso(q("Não consegui guardar. O disco está cheio?"), false); return false; }
    c.texto = t; return true;
}
void Agenda::gravarLista() const
{
    QJsonArray a; for (const Calend &c : m_cals) { QJsonObject o{{q("id"), c.id}, {q("nome"), c.nome}, {q("tipo"), c.tipo}, {q("cor"), c.cor.name()}, {q("visivel"), c.visivel}}; if (!c.url.isEmpty()) { o[q("url")] = c.url; o[q("quando")] = double(c.quando); } a << o; }
    const_cast<Agenda *>(this)->m_gravei = QDateTime::currentMSecsSinceEpoch();
    QSaveFile f(raiz() + q("/calendarios.json")); if (f.open(QIODevice::WriteOnly)) { f.setPermissions(QFile::ReadOwner | QFile::WriteOwner); f.write(QJsonDocument(a).toJson()); f.commit(); }
}
void Agenda::depois() { ++m_versao; Q_EMIT mudou(); Q_EMIT seguirMudou(); m_indice.start(); }
void Agenda::lembrarDe(const QStringList &ids)
{
    QList<QPair<QString, QByteArray>> l; for (const QString &i : ids) if (const Calend *c = cal(i); c && !std::any_of(l.cbegin(), l.cend(), [&](const auto &x) { return x.first == i; })) l << qMakePair(i, c->texto);
    m_desfazer << l; if (m_desfazer.size() > 30) m_desfazer.removeFirst();
}
void Agenda::desfazer()
{
    if (m_desfazer.isEmpty()) return;
    for (const auto &[id, t] : m_desfazer.takeLast()) if (Calend *c = cal(id)) {
        m_gravei = QDateTime::currentMSecsSinceEpoch(); QSaveFile a(raiz() + QLatin1Char('/') + id + q(".ics")); if (a.open(QIODevice::WriteOnly)) { a.write(t); a.commit(); }
        c->texto = QByteArray(1, '\0'); lerArquivo(*c);
    }
    depois();
}

// ─── feriados nacionais (os fixos e os que andam com a Páscoa)
QList<Ocorrencia> Agenda::feriados(int ano)
{
    const int a = ano % 19, b = ano / 100, c = ano % 100, d = b / 4, e = b % 4, f = (b + 8) / 25, g = (b - f + 1) / 3, h = (19 * a + b - d - g + 15) % 30, i = c / 4, k = c % 4, l = (32 + 2 * e + 2 * i - h - k) % 7, m = (a + 11 * h + 22 * l) / 451;
    const QDate p(ano, (h + l - 7 * m + 114) / 31, (h + l - 7 * m + 114) % 31 + 1);
    QList<Ocorrencia> r;
    const auto por = [&](const QDate &dia, const char *n, bool ponto = false) { Ocorrencia o; o.uid = q("feriado:") + dia.toString(Qt::ISODate); o.cal = q("feriados"); o.titulo = q(n); o.ini = dia.startOfDay(); o.fim = dia.startOfDay(); o.rid = o.ini; o.diaTodo = true; o.ponto = ponto; r << o; };
    por({ano, 1, 1}, "Ano-novo"); por(p.addDays(-48), "Carnaval", true); por(p.addDays(-47), "Carnaval", true); por(p.addDays(-46), "Quarta-feira de Cinzas", true); por(p.addDays(-2), "Sexta-feira Santa"); por(p, "Páscoa", true);
    por({ano, 4, 21}, "Tiradentes"); por({ano, 5, 1}, "Dia do Trabalho"); por(p.addDays(60), "Corpus Christi", true); por({ano, 9, 7}, "Independência do Brasil"); por({ano, 10, 12}, "Nossa Senhora Aparecida"); por({ano, 11, 2}, "Finados");
    por({ano, 11, 15}, "Proclamação da República"); if (ano >= 2024) por({ano, 11, 20}, "Consciência Negra"); por({ano, 12, 25}, "Natal");
    return r;
}

// ─── o que acontece entre duas datas
QList<Ocorrencia> Agenda::ocorrencias(const QDateTime &de, const QDateTime &ate, bool todos) const
{
    QList<Ocorrencia> r;
    for (const Calend &c : m_cals) {
        if (!c.visivel && !todos) continue;
        if (c.tipo == q("feriados")) {
            for (int a = de.date().year(); a <= ate.date().year(); ++a) { if (!m_feriados.contains(a)) m_feriados.insert(a, feriados(a)); for (Ocorrencia o : m_feriados.value(a)) if (o.ini.date() >= de.date() && o.ini < ate) { o.cor = c.cor; r << o; } }
            continue;
        }
        if (!c.cal) continue;
        // começa antes: um compromisso de vários dias que já estava acontecendo também entra
        for (OccurrenceIterator it(*c.cal, de.addDays(-62), ate); it.hasNext();) {
            it.next(); const Ev ev = it.incidence().dynamicCast<Event>(); if (!ev || ev->status() == Incidence::StatusCanceled) continue;
            Ocorrencia o; o.ev = ev; o.uid = ev->uid(); o.cal = c.id; o.diaTodo = ev->allDay(); o.repete = ev->recurs() || ev->hasRecurrenceId();
            o.ini = o.diaTodo ? it.occurrenceStartDate().date().startOfDay() : it.occurrenceStartDate().toLocalTime();
            o.fim = o.diaTodo ? o.ini.date().addDays(ev->dtStart().date().daysTo(ev->dtEnd().date())).startOfDay() : o.ini.addSecs(ev->dtStart().secsTo(ev->dtEnd()));
            if (o.fim < o.ini) o.fim = o.ini;
            if (o.ini >= ate || (o.diaTodo ? o.fim.date() < de.date() : o.fim <= de && !(o.fim == o.ini && o.ini >= de))) continue;
            o.rid = it.recurrenceId().isValid() ? it.recurrenceId() : it.occurrenceStartDate(); if (o.diaTodo) o.rid = o.rid.date().startOfDay();
            o.titulo = ev->summary().simplified(); if (o.titulo.isEmpty()) o.titulo = q("Sem título"); o.onde = ev->location().simplified(); const QColor k(ev->color()); o.cor = k.isValid() ? k : c.cor;
            r << o;
        }
    }
    std::stable_sort(r.begin(), r.end(), [](const Ocorrencia &a, const Ocorrencia &b) { return a.ini.date() != b.ini.date() ? a.ini.date() < b.ini.date() : a.diaTodo != b.diaTodo ? a.diaTodo : a.ini != b.ini ? a.ini < b.ini : a.titulo.localeAwareCompare(b.titulo) < 0; });
    return r;
}
QVariantMap Agenda::mapa(const Ocorrencia &o) const
{
    return {{q("uid"), o.uid}, {q("rid"), o.rid.toMSecsSinceEpoch()}, {q("titulo"), o.titulo}, {q("cor"), o.cor}, {q("ini"), o.ini.toMSecsSinceEpoch()}, {q("fim"), o.fim.toMSecsSinceEpoch()}, {q("diaTodo"), o.diaTodo}, {q("onde"), o.onde}, {q("repete"), o.repete},
            {q("hora"), o.diaTodo ? QString() : hora(o.ini.time())}, {q("horaFim"), o.diaTodo ? QString() : hora(o.fim.time())}, {q("fixo"), !cal(o.cal) || cal(o.cal)->tipo != q("local")}};
}
static QDate ultimoDia(const Ocorrencia &o) { return o.diaTodo ? o.fim.date() : o.fim > o.ini && o.fim.time() <= QTime(5, 0) && o.ini.date().daysTo(o.fim.date()) == 1 ? o.ini.date() : o.fim.time() == QTime(0, 0) && o.fim > o.ini ? o.fim.date().addDays(-1) : o.fim.date(); }   // uma festa que acaba às 1:00 é do dia em que começou

QVariantList Agenda::mes(int ano, int m) const
{
    const QDate um(ano, m, 1), de = um.addDays(-antesDe(um)); const int casas = (antesDe(um) + um.daysInMonth() + 6) / 7 * 7;
    QHash<QDate, QVariantList> por; for (const Ocorrencia &o : ocorrencias(de.startOfDay(), de.addDays(casas).startOfDay())) for (QDate d = qMax(o.ini.date(), de), u = ultimoDia(o); d <= u && d < de.addDays(casas); d = d.addDays(1)) { QVariantMap x = mapa(o); if (d != o.ini.date()) x[q("hora")] = QString(); por[d] << x; }
    QVariantList r; for (int i = 0; i < casas; ++i) { const QDate d = de.addDays(i); r << QVariantMap{{q("data"), d.startOfDay().toMSecsSinceEpoch()}, {q("dia"), d.day()}, {q("fora"), d.month() != m}, {q("hoje"), d == hoje()}, {q("eventos"), por.value(d)}}; }
    return r;
}
QVariantList Agenda::dias(const QDateTime &desde, int n) const
{
    const QDate inicio = desde.toLocalTime().date();
    const auto todas = ocorrencias(inicio.startOfDay(), inicio.addDays(n).startOfDay()); QVariantList r;
    for (int i = 0; i < n; ++i) {
        const QDate d = inicio.addDays(i); const QDateTime a = d.startOfDay(), z = d.addDays(1).startOfDay(); QVariantList inteiros;
        struct Bloco { QVariantMap m; double de, ate; int col = 0, cols = 1; }; QList<Bloco> bl;
        for (const Ocorrencia &o : todas) {
            if (o.diaTodo || o.ini.secsTo(o.fim) >= 86400) { if (o.ini.date() <= d && o.fim >= a && (o.diaTodo || o.fim > a)) inteiros << mapa(o); continue; }
            if (o.ini >= z || o.fim < a || (o.fim == a && o.ini < a)) continue;
            Bloco b; b.m = mapa(o); b.de = o.ini < a ? 0 : o.ini.time().hour() + o.ini.time().minute() / 60.; b.ate = o.fim >= z ? 24 : o.fim.time().hour() + o.fim.time().minute() / 60.; b.m[q("vemDeOntem")] = o.ini < a; b.m[q("vaiAmanha")] = o.fim > z; bl << b;
        }
        // os que acontecem ao mesmo tempo dividem a largura (cada um ocupa pelo menos meia hora na tela)
        std::stable_sort(bl.begin(), bl.end(), [](const Bloco &x, const Bloco &y) { return x.de != y.de ? x.de < y.de : x.ate > y.ate; });
        for (qsizetype k = 0; k < bl.size();) {
            qsizetype f = k; double fim = 0; QList<double> cols;
            while (f < bl.size() && (f == k || bl[f].de < fim)) { const double ate = qMax(bl[f].ate, bl[f].de + .5); int c = 0; while (c < cols.size() && cols[c] > bl[f].de) ++c; if (c == cols.size()) cols << ate; else cols[c] = ate; bl[f].col = c; fim = qMax(fim, ate); ++f; }
            for (; k < f; ++k) bl[k].cols = int(cols.size());
        }
        QVariantList ev; for (Bloco &b : bl) { b.m[q("de")] = b.de; b.m[q("ate")] = b.ate; b.m[q("coluna")] = b.col; b.m[q("colunas")] = b.cols; ev << b.m; }
        r << QVariantMap{{q("data"), a.toMSecsSinceEpoch()}, {q("dia"), d.day()}, {q("semana"), semana(d)}, {q("hoje"), d == hoje()}, {q("inteiros"), inteiros}, {q("eventos"), ev}};
    }
    return r;
}
QVariantMap Agenda::diasCheios(int ano) const
{
    QVariantMap r; for (const Ocorrencia &o : ocorrencias(QDate(ano, 1, 1).startOfDay(), QDate(ano + 1, 1, 1).startOfDay())) for (QDate d = o.ini.date(), u = ultimoDia(o); d <= u && d.year() <= ano; d = d.addDays(1)) { const QString k = d.toString(Qt::ISODate); if (!r.contains(k)) r[k] = o.cor; }
    return r;
}
QString Agenda::porExtenso(qint64 i, qint64 f, bool todo) const
{
    const QDateTime a = deMs(i), z = deMs(f);
    if (todo) return a.date() == z.date() ? diaLongo(a.date()) + q(", o dia inteiro") : diaLongo(a.date()) + q(" até ") + diaLongo(z.date());
    if (a == z) return diaLongo(a.date()) + q(", ") + as(a.time());
    if (a.secsTo(z) < 86400) return diaLongo(a.date()) + q(", ") + das(a.time()) + QLatin1Char(' ') + as(z.time());
    return diaLongo(a.date()) + q(", ") + as(a.time()) + q(" até ") + diaLongo(z.date()) + q(", ") + as(z.time());
}
QVariantMap Agenda::evento(const QString &uid, qint64 rid) const
{
    const QDateTime r = deMs(rid);
    for (const Ocorrencia &o : ocorrencias(r.addDays(-400), r.addDays(400), true)) if (o.uid == uid && o.rid.toMSecsSinceEpoch() == rid) {
        QVariantMap m = mapa(o); const Calend *c = cal(o.cal); m[q("cal")] = o.cal; m[q("calNome")] = c ? c->nome : QString(); m[q("quando")] = porExtenso(o.ini.toMSecsSinceEpoch(), o.fim.toMSecsSinceEpoch(), o.diaTodo);
        if (!o.ev) { m[q("notas")] = o.ponto ? q("Ponto facultativo ou data comemorativa") : q("Feriado nacional"); m[q("avisoMin")] = SEM_AVISO; return m; }
        QStringList g; for (const Attendee &a : o.ev->attendees()) g << (a.name().isEmpty() ? a.email() : a.name()); g << o.ev->customProperty("ATHENA", "PESSOAS").split(QLatin1Char('|'), Qt::SkipEmptyParts);
        m[q("pessoas")] = g; m[q("quem")] = g.size() <= 3 ? (g.size() > 1 ? QStringList(g.mid(0, g.size() - 1)).join(q(", ")) + q(" e ") + g.last() : g.join(QString())) : g[0] + q(", ") + g[1] + q(" e mais ") + QString::number(g.size() - 2);
        m[q("notas")] = o.ev->descriptionIsRich() ? QString(o.ev->description()).remove(QRegularExpression(q("<[^>]*>"))) : o.ev->description(); m[q("corPropria")] = QColor(o.ev->color()).isValid();
        int av = SEM_AVISO; for (const Alarm::Ptr &al : o.ev->alarms()) if (al->enabled() && al->hasStartOffset()) av = int(-al->startOffset().asSeconds() / 60);
        m[q("avisoMin")] = av; const Calend *dono = cal(o.cal); const Ev mestre = dono->cal->event(uid); m[q("repetir")] = comoRepete(mestre ? mestre : o.ev); m[q("url")] = o.ev->url();
        return m;
    }
    return {};
}
QVariantMap Agenda::achar(const QString &uid) const
{
    const QDateTime agora = QDateTime::currentDateTime(); QVariantMap r;
    for (const Ocorrencia &o : ocorrencias(agora.addDays(-3700), agora.addDays(3700), true)) if (o.uid == uid) { r = mapa(o); if (o.fim >= agora) break; }
    return r;
}
QVariantMap Agenda::aSeguir() const
{
    const QDateTime agora = QDateTime::currentDateTime(); Ocorrencia m; bool tem = false;
    // o próximo com hora; se em 60 dias não há nenhum, o próximo de dia inteiro
    for (const Ocorrencia &o : ocorrencias(agora, agora.addDays(60))) { if (o.fim < agora && !(o.diaTodo && o.fim.date() >= agora.date())) continue; if (!o.diaTodo) { m = o; tem = true; break; } if (!tem) { m = o; tem = true; } }
    if (!tem) return {};
    const int d = int(agora.date().daysTo(m.ini.date())); const QString dia = d <= 0 ? q("Hoje") : d == 1 ? q("Amanhã") : [&] { QString s = diaLongo(m.ini.date()); s[0] = s[0].toUpper(); return s; }();
    const auto n = [](qint64 v, const char *um, const char *muitos) { return (v == 1 ? q("Falta 1 ") + q(um) : q("Faltam %1 ").arg(v) + q(muitos)); };
    QString t; const qint64 s = agora.secsTo(m.ini);
    if (m.diaTodo) t = dia + q(", o dia inteiro") + (d > 1 ? q(". ") + n(d, "dia", "dias") : QString());
    else if (s <= 0) t = q("Acontecendo agora, até ") + as(m.fim.time());
    else t = dia + QLatin1Char(' ') + as(m.ini.time()) + (m.onde.isEmpty() ? QString() : q(", ") + m.onde.section(QLatin1Char('\n'), 0, 0).left(60)) + q(". ") + (s <= 3540 ? n((s + 59) / 60, "minuto", "minutos") : s < 86400 ? n(qRound64(s / 3600.), "hora", "horas") : n(d, "dia", "dias"));
    QVariantMap r = mapa(m); r[q("texto")] = t; return r;
}

// ─── mexer
QVariantMap Agenda::comoRepete(const Ev &ev)
{
    if (!ev->recurs()) return {{q("tipo"), q("nao")}, {q("ate"), 0}};
    const Recurrence *r = ev->recurrence(); QString t = q("outra"); QVariantList dias; const int f = r->frequency();
    if (r->rRules().size() == 1) switch (r->recurrenceType()) {
    case Recurrence::rDaily: if (f == 1) t = q("dia"); break;
    case Recurrence::rWeekly: { const QBitArray d = r->days(); const int n = int(d.count(true)); bool util = n == 5; for (int i = 0; i < 5; ++i) util &= d.testBit(i); if (f == 1 && util) t = q("util"); else if (n <= 1) t = f == 1 ? q("semana") : f == 2 ? q("quinzena") : t; else if (f == 1) { t = q("dias"); for (int i = 0; i < 7; ++i) if (d.testBit((i + 6) % 7)) dias << i; } break; }     // dias: 0 = domingo
    case Recurrence::rMonthlyDay: if (f == 1) t = q("mes"); break;
    case Recurrence::rMonthlyPos: if (f == 1) t = q("mesSemana"); break;
    case Recurrence::rYearlyMonth: case Recurrence::rYearlyDay: if (f == 1) t = q("ano"); break;
    default: break;
    }
    const QDateTime fim = r->duration() == -1 ? QDateTime() : r->endDateTime();
    QVariantMap m{{q("tipo"), t}, {q("ate"), fim.isValid() ? fim.toLocalTime().date().startOfDay().toMSecsSinceEpoch() : 0}}; if (!dias.isEmpty()) m[q("dias")] = dias; return m;
}
void Agenda::repetir(const Ev &ev, const QVariantMap &m)
{
    const QString t = m.value(q("tipo")).toString(); if (t == q("outra")) return;       // regra de fora, que esta tela não monta: fica como veio
    ev->clearRecurrence(); if (t.isEmpty() || t == q("nao")) return;
    Recurrence *r = ev->recurrence(); const QDate d = ev->dtStart().toLocalTime().date();
    if (t == q("dia")) r->setDaily(1);
    else if (t == q("util")) { QBitArray b(7); for (int i = 0; i < 5; ++i) b.setBit(i); r->setWeekly(1, b); }
    else if (t == q("dias")) { QBitArray b(7); for (const QVariant &x : m.value(q("dias")).toList()) b.setBit((x.toInt() + 6) % 7); if (!b.count(true)) b.setBit(d.dayOfWeek() - 1); r->setWeekly(1, b); }
    else if (t == q("semana") || t == q("quinzena")) { QBitArray b(7); b.setBit(d.dayOfWeek() - 1); r->setWeekly(t == q("semana") ? 1 : 2, b); }
    else if (t == q("mes")) { r->setMonthly(1); r->addMonthlyDate(short(d.day())); }
    else if (t == q("mesSemana")) { r->setMonthly(1); const int pos = (d.day() - 1) / 7 + 1; r->addMonthlyPos(short(pos == 5 ? -1 : pos), ushort(d.dayOfWeek())); }
    else if (t == q("ano")) { r->setYearly(1); r->addYearlyMonth(short(d.month())); }
    if (const qint64 ate = m.value(q("ate")).toLongLong(); ate > 0) { const QDate f = deMs(ate).date(); if (ev->allDay()) r->setEndDate(f); else r->setEndDateTime(f.endOfDay()); }
}
void Agenda::preencher(const Ev &ev, const QVariantMap &e)
{
    const bool todo = e.value(q("diaTodo")).toBool(); QDateTime a = deMs(e.value(q("ini")).toLongLong()), z = deMs(e.value(q("fim")).toLongLong()); if (z < a) z = a;
    ev->setAllDay(todo); if (todo) { ev->setDtStart(a.date().startOfDay()); ev->setDtEnd(z.date().startOfDay()); } else { const QTimeZone tz = QTimeZone::systemTimeZone(); ev->setDtStart(a.toTimeZone(tz)); ev->setDtEnd(z.toTimeZone(tz)); }
    if (e.contains(q("titulo"))) ev->setSummary(e.value(q("titulo")).toString().simplified());
    if (e.contains(q("onde"))) ev->setLocation(e.value(q("onde")).toString().simplified());
    if (e.contains(q("notas"))) ev->setDescription(e.value(q("notas")).toString(), false);
    if (e.contains(q("corPropria"))) ev->setColor(e.value(q("corPropria")).toBool() ? e.value(q("cor")).value<QColor>().name() : QString());
    if (e.contains(q("pessoas"))) {
        const QStringList l = e.value(q("pessoas")).toStringList(); Attendee::List fica; QStringList soNome; const auto tinha = ev->attendees();
        for (const QString &n0 : l) { const QString n = n0.simplified(); if (n.isEmpty()) continue; bool achou = false; for (const Attendee &x : tinha) if (x.name() == n || x.email() == n) { fica << x; achou = true; break; } if (!achou) { if (n.contains(QLatin1Char('@'))) fica << Attendee(QString(), n); else soNome << QString(n).remove(QLatin1Char('|')); } }     // quem não tem e-mail não cabe no ATTENDEE do .ics: vai numa linha nossa
        ev->setAttendees(fica); if (soNome.isEmpty()) ev->removeCustomProperty("ATHENA", "PESSOAS"); else ev->setCustomProperty("ATHENA", "PESSOAS", soNome.join(QLatin1Char('|')));
    }
    if (e.contains(q("avisoMin"))) { ev->clearAlarms(); const int m = e.value(q("avisoMin")).toInt(); if (m < SEM_AVISO) { Alarm::Ptr al = ev->newAlarm(); al->setDisplayAlarm(ev->summary()); al->setStartOffset(Duration(-m * 60)); al->setEnabled(true); } }
}
static Event::Ptr copia(const Event::Ptr &e) { Event::Ptr n(static_cast<Event *>(e->clone())); n->setUid(QUuid::createUuid().toString(QUuid::WithoutBraces)); n->setRecurrenceId({}); n->setCreated(QDateTime::currentDateTimeUtc()); return n; }

// as vezes tiradas da série continuam tiradas quando ela muda de hora ou de dia
struct Tiradas { QList<QDateTime> horas; QList<QDate> dias; QDateTime inicio; };
static Tiradas tiradas(const Event::Ptr &e, const QDateTime &desde = {})
{
    Tiradas t; t.inicio = desde.isValid() ? desde : e->dtStart(); if (!e->recurs()) return t;
    for (const QDateTime &d : e->recurrence()->exDateTimes()) if (!desde.isValid() || d >= desde) t.horas << d;
    for (const QDate &d : e->recurrence()->exDates()) if (!desde.isValid() || d >= desde.date()) t.dias << d;
    return t;
}
static void tirar(const Event::Ptr &e, const Tiradas &t)
{
    if (!e->recurs()) return;
    const qint64 anda = t.inicio.msecsTo(e->dtStart()); const qint64 dias = t.inicio.toLocalTime().date().daysTo(e->dtStart().toLocalTime().date());
    for (const QDateTime &d : t.horas) if (!e->recurrence()->exDateTimes().contains(d.addMSecs(anda))) { if (e->allDay()) e->recurrence()->addExDate(d.toLocalTime().date().addDays(dias)); else e->recurrence()->addExDateTime(d.addMSecs(anda)); }
    for (const QDate &d : t.dias) if (!e->recurrence()->exDates().contains(d.addDays(dias))) e->recurrence()->addExDate(d.addDays(dias));
}

bool Agenda::guardar(const QVariantMap &e, const QString &alcance)
{
    Calend *para = cal(e.value(q("cal")).toString()); if (!para || para->tipo != q("local")) { para = nullptr; for (Calend &c : m_cals) if (c.tipo == q("local")) { para = &c; break; } if (!para) { novoCalendario(q("Pessoal"), QColor(q("#3478F6"))); para = &m_cals.last(); } }
    const QString uid = e.value(q("uid")).toString(); Calend *de = uid.isEmpty() ? nullptr : donoDe(uid);
    if (!uid.isEmpty() && (!de || de->tipo != q("local"))) return false;
    lembrarDe(de ? QStringList{para->id, de->id} : QStringList{para->id});
    if (!de) { Ev n(new Event); n->setUid(QUuid::createUuid().toString(QUuid::WithoutBraces)); preencher(n, e); repetir(n, e.value(q("repetir")).toMap()); para->cal->addEvent(n); const bool ok = gravar(*para); depois(); return ok; }
    const Ev m = de->cal->event(uid); QDateTime rid = deMs(e.value(q("rid")).toLongLong()); const bool repete = m->recurs();
    const QDateTime primeira = m->allDay() ? m->dtStart().date().startOfDay() : m->dtStart(); const QString al = repete ? alcance : q("todos");
    if (al == q("este")) {
        // esta vez sai da série e vira um compromisso só dela
        const Ev ex = de->cal->event(uid, m->allDay() ? rid : rid.toTimeZone(m->dtStart().timeZone())); Ev n = copia(ex ? ex : m); n->clearRecurrence(); preencher(n, e);
        if (ex) de->cal->deleteEvent(ex); m->startUpdates(); if (m->allDay()) m->recurrence()->addExDate(rid.date()); else m->recurrence()->addExDateTime(rid.toTimeZone(m->dtStart().timeZone())); m->endUpdates(); para->cal->addEvent(n);
    } else if (al == q("seguintes") && rid > primeira) {
        const Tiradas ti = tiradas(m, rid); Ev n = copia(m); QVariantMap r = e.contains(q("repetir")) ? e.value(q("repetir")).toMap() : comoRepete(m); preencher(n, e);
        if (r.value(q("tipo")).toString() == q("outra")) { if (m->recurrence()->duration() > 0) { const QDateTime f = m->recurrence()->endDateTime(); n->recurrence()->setEndDateTime(f); } } else { repetir(n, r); tirar(n, ti); }
        m->startUpdates(); if (m->allDay()) m->recurrence()->setEndDate(rid.date().addDays(-1)); else m->recurrence()->setEndDateTime(rid.addSecs(-1)); m->endUpdates();
        for (const Incidence::Ptr &x : de->cal->instances(m)) if (x->recurrenceId() >= rid) de->cal->deleteIncidence(x);
        para->cal->addEvent(n);
    } else {
        // todas: a mudança de dia e de hora vale a partir da primeira
        QVariantMap k = e; if (repete) { const qint64 anda = e.value(q("ini")).toLongLong() - rid.toMSecsSinceEpoch(), dura = e.value(q("fim")).toLongLong() - e.value(q("ini")).toLongLong(); QDateTime a = primeira.toLocalTime(); if (e.value(q("diaTodo")).toBool()) { a = a.date().addDays(rid.date().daysTo(deMs(e.value(q("ini")).toLongLong()).date())).startOfDay(); k[q("ini")] = a.toMSecsSinceEpoch(); k[q("fim")] = a.addDays(qRound64(dura / 86400000.)).toMSecsSinceEpoch(); } else if (m->allDay()) { const QDateTime x = deMs(e.value(q("ini")).toLongLong()); a = QDateTime(a.date().addDays(rid.date().daysTo(x.date())), x.time()); k[q("ini")] = a.toMSecsSinceEpoch(); k[q("fim")] = a.toMSecsSinceEpoch() + dura; } else { a = a.addMSecs(anda); k[q("ini")] = a.toMSecsSinceEpoch(); k[q("fim")] = a.toMSecsSinceEpoch() + dura; } }
        const bool mudouHora = repete && k.value(q("ini")).toLongLong() != primeira.toMSecsSinceEpoch(); const QVariantMap antes = comoRepete(m); const Tiradas ti = tiradas(m); const QDateTime era = m->dtStart(); const auto vezes = de->cal->instances(m);
        m->startUpdates(); preencher(m, k);
        if (e.contains(q("repetir")) && (e.value(q("repetir")).toMap() != antes || mudouHora)) repetir(m, e.value(q("repetir")).toMap());
        else if (mudouHora && antes.value(q("tipo")).toString() != q("outra")) repetir(m, antes);
        if (mudouHora) { tirar(m, ti); for (const Incidence::Ptr &x : vezes) x->setRecurrenceId(x->recurrenceId().addMSecs(era.msecsTo(m->dtStart()))); }
        m->endUpdates();
        if (para != de) { Ev n(static_cast<Event *>(m->clone())); de->cal->deleteEventInstances(m); de->cal->deleteEvent(m); para->cal->addEvent(n); }
    }
    bool ok = gravar(*para); if (de != para) ok &= gravar(*de);
    depois(); return ok;
}
void Agenda::mover(const QString &uid, qint64 rid, qint64 ini, qint64 fim, bool todo, const QString &alcance)
{
    const Calend *c = donoDe(uid); if (!c || c->tipo != q("local")) return;
    guardar({{q("uid"), uid}, {q("rid"), rid}, {q("ini"), ini}, {q("fim"), fim}, {q("diaTodo"), todo}, {q("cal"), c->id}}, alcance);
}
void Agenda::apagar(const QString &uid, qint64 r, const QString &alcance)
{
    Calend *c = donoDe(uid); if (!c || c->tipo != q("local")) return;
    lembrarDe({c->id}); const Ev m = c->cal->event(uid); const QDateTime rid = deMs(r), primeira = m->allDay() ? m->dtStart().date().startOfDay() : m->dtStart();
    if (m->recurs() && alcance == q("este")) { if (const Ev ex = c->cal->event(uid, m->allDay() ? rid : rid.toTimeZone(m->dtStart().timeZone()))) c->cal->deleteEvent(ex); m->startUpdates(); if (m->allDay()) m->recurrence()->addExDate(rid.date()); else m->recurrence()->addExDateTime(rid.toTimeZone(m->dtStart().timeZone())); m->endUpdates(); }
    else if (m->recurs() && alcance == q("seguintes") && rid > primeira) { m->startUpdates(); if (m->allDay()) m->recurrence()->setEndDate(rid.date().addDays(-1)); else m->recurrence()->setEndDateTime(rid.addSecs(-1)); m->endUpdates(); for (const Incidence::Ptr &x : c->cal->instances(m)) if (x->recurrenceId() >= rid) c->cal->deleteIncidence(x); }
    else { c->cal->deleteEventInstances(m); c->cal->deleteEvent(m); }
    gravar(*c); depois(); Q_EMIT aviso(q("Compromisso apagado"), true);
}

// ─── calendários
QVariantList Agenda::calendarios() const { QVariantList r; for (const Calend &c : m_cals) r << QVariantMap{{q("id"), c.id}, {q("nome"), c.nome}, {q("cor"), c.cor}, {q("visivel"), c.visivel}, {q("tipo"), c.tipo}, {q("url"), c.url}}; return r; }
QString Agenda::novoCalendario(const QString &nome, const QColor &cor)
{
    Calend c; c.id = QUuid::createUuid().toString(QUuid::Id128).left(12); c.nome = nome.simplified(); c.cor = cor; c.tipo = q("local"); c.cal = MemoryCalendar::Ptr(new MemoryCalendar(QTimeZone::systemTimeZone()));
    qsizetype i = m_cals.size(); for (qsizetype k = 0; k < m_cals.size(); ++k) if (m_cals[k].tipo == q("feriados")) { i = k; break; }      // os feriados ficam por último
    m_cals.insert(i, c); gravarLista(); depois(); return c.id;
}
void Agenda::mudarCalendario(const QString &id, const QString &nome, const QColor &cor) { if (Calend *c = cal(id)) { if (!nome.simplified().isEmpty()) c->nome = nome.simplified(); c->cor = cor; gravarLista(); depois(); } }
void Agenda::apagarCalendario(const QString &id)
{
    for (qsizetype i = 0; i < m_cals.size(); ++i) if (m_cals[i].id == id) {
        const QString f = raiz() + QLatin1Char('/') + id + q(".ics"), l = raiz() + QLatin1Char('/') + m_cals[i].nome.simplified().replace(QLatin1Char('/'), QLatin1Char('-')) + q(".ics");
        if (m_cals[i].tipo == q("local") && QFile::exists(f)) { QFile::rename(f, l); QFile::moveToTrash(l); } else QFile::remove(f);       // vai para a Lixeira com o nome dele
        m_cals.removeAt(i); m_desfazer.clear(); gravarLista(); depois(); return;
    }
}
void Agenda::mostrar(const QString &id, bool sim) { if (Calend *c = cal(id); c && c->visivel != sim) { c->visivel = sim; gravarLista(); depois(); } }
void Agenda::soEste(const QString &id) { bool so = true; for (const Calend &c : std::as_const(m_cals)) so &= c.visivel == (c.id == id); for (Calend &c : m_cals) c.visivel = so || c.id == id; gravarLista(); depois(); }

static MemoryCalendar::Ptr lerIcs(const QByteArray &t) { MemoryCalendar::Ptr m(new MemoryCalendar(QTimeZone::systemTimeZone())); ICalFormat f; return f.fromRawString(m, t) ? m : MemoryCalendar::Ptr(); }
static QByteArray conteudo(const QString &c) { QFile f(c); return f.open(QIODevice::ReadOnly) && f.size() < 64 * 1024 * 1024 ? f.readAll() : QByteArray(); }
QVariantMap Agenda::olharArquivo(const QUrl &u) const
{
    const auto m = lerIcs(conteudo(u.toLocalFile())); if (!m) return {};
    const auto l = m->rawEvents(); QString p; for (const Ev &e : l) if (!e->hasRecurrenceId()) { p = e->summary(); break; }
    return {{q("quantos"), int(l.size())}, {q("nome"), QFileInfo(u.toLocalFile()).completeBaseName()}, {q("primeiro"), p}};
}
int Agenda::importar(const QUrl &u, const QString &id)
{
    if (m_cals.isEmpty() || (cal(id) && !cal(id)->cal)) { for (Calend &c : m_cals) if (c.tipo != q("feriados") && !c.cal) lerArquivo(c); }
    Calend *c = cal(id); const auto m = lerIcs(conteudo(u.toLocalFile())); if (!c || !m || !c->cal) return -1;
    lembrarDe({id}); int n = 0;
    for (const Ev &e : m->rawEvents()) { if (const Ev v = c->cal->event(e->uid(), e->recurrenceId())) c->cal->deleteEvent(v); if (c->cal->addEvent(Ev(static_cast<Event *>(e->clone())))) ++n; }
    if (n) { gravar(*c); depois(); }
    return n;
}
bool Agenda::exportar(const QString &id, const QUrl &u)
{
    const Calend *c = cal(id); QSaveFile f(u.toLocalFile()); if (!c || !c->cal || !f.open(QIODevice::WriteOnly)) { Q_EMIT aviso(q("Não consegui guardar ali"), false); return false; }
    ICalFormat i; f.write(i.toString(c->cal).toUtf8()); const bool ok = f.commit(); Q_EMIT aviso(ok ? q("Guardado em ") + QFileInfo(u.toLocalFile()).dir().dirName() : q("Não consegui guardar ali"), false); return ok;
}
bool Agenda::assinar(const QString &e, const QString &nome, const QColor &cor)
{
    QString u = e.trimmed(); if (u.startsWith(q("webcal://"))) u = q("https://") + u.mid(9); const QUrl url(u); if (!url.isValid() || !(url.scheme() == q("https") || url.scheme() == q("http")) || url.host().isEmpty()) return false;
    const QString id = novoCalendario(nome.isEmpty() ? url.host() : nome, cor); Calend *c = cal(id); c->tipo = q("assinado"); c->url = u; gravarLista(); baixar(id); return true;
}
void Agenda::atualizarAssinados(bool ja) { const qint64 agora = QDateTime::currentMSecsSinceEpoch(); for (const Calend &c : std::as_const(m_cals)) if (c.tipo == q("assinado") && (ja || agora - c.quando > 3600 * 1000)) baixar(c.id); }
void Agenda::baixar(const QString &id)
{
    const Calend *c = cal(id); if (!c) return;
    // o endereço vai pela entrada padrão, não na linha de comando (o do Google é secreto)
    auto *p = new QProcess(this); ++m_baixando; Q_EMIT buscandoMudou(); const bool primeira = c->quando == 0;
    connect(p, &QProcess::finished, this, [this, p, id, primeira](int cod) {
        p->deleteLater(); --m_baixando; Q_EMIT buscandoMudou(); Calend *c = cal(id); if (!c) return; const QByteArray t = p->readAllStandardOutput();
        if (cod != 0 || !lerIcs(t)) { if (primeira) Q_EMIT aviso(cod != 0 ? q("Não consegui baixar esse calendário. Confira o endereço e a internet") : q("Esse endereço não é de um calendário (.ics)"), false); return; }
        m_gravei = QDateTime::currentMSecsSinceEpoch(); QSaveFile f(raiz() + QLatin1Char('/') + id + q(".ics")); if (f.open(QIODevice::WriteOnly)) { f.setPermissions(QFile::ReadOwner | QFile::WriteOwner); f.write(t); f.commit(); }
        c->quando = QDateTime::currentMSecsSinceEpoch(); lerArquivo(*c); gravarLista(); depois();
    });
    connect(p, &QProcess::errorOccurred, this, [this, p](QProcess::ProcessError e) { if (e == QProcess::FailedToStart) { p->deleteLater(); --m_baixando; Q_EMIT buscandoMudou(); Q_EMIT aviso(q("Não consegui baixar esse calendário: falta o programa curl"), false); } });
    p->start(q("curl"), {q("-fsSL"), q("--max-time"), q("40"), q("--max-filesize"), q("50000000"), q("--proto"), q("=https,http"), q("-K"), q("-")});
    p->write("url = \"" + QString(c->url).replace(QLatin1Char('\\'), q("\\\\")).replace(QLatin1Char('"'), q("\\\"")).toUtf8() + "\"\n"); p->closeWriteChannel();
}

// ─── o índice que a Busca e o despertador leem
void Agenda::gravarIndice() const
{
    const QDateTime agora = QDateTime::currentDateTime(); QJsonArray ev, av;
    // (a Busca acha "dentista" mesmo depois da consulta)
    const QDateTime desde(QDate(agora.date().year(), agora.date().month(), 1).addMonths(-1), QTime(0, 0));      // do começo do mês passado em diante vai tudo (o relógio da barra mostra o mês)
    // de antes disso, no último ano, só a última vez de cada um
    { QHash<QString, QJsonObject> velhos; for (const Ocorrencia &o : ocorrencias(agora.addDays(-365), desde)) if (o.ev) velhos[o.uid] = QJsonObject{{q("uid"), o.uid}, {q("rid"), double(o.rid.toMSecsSinceEpoch())}, {q("ini"), double(o.ini.toMSecsSinceEpoch())}, {q("fim"), double(o.fim.toMSecsSinceEpoch())}, {q("diaTodo"), o.diaTodo}, {q("titulo"), o.titulo}, {q("onde"), o.onde}, {q("cor"), o.cor.name()}}; for (const QJsonObject &o : std::as_const(velhos)) if (ev.size() < 1000) ev << o; }
    for (const Ocorrencia &o : ocorrencias(desde, agora.addDays(400), true)) {
        const Calend *c = cal(o.cal);
        if (c && c->visivel && ev.size() < 4000) ev << QJsonObject{{q("uid"), o.uid}, {q("rid"), double(o.rid.toMSecsSinceEpoch())}, {q("ini"), double(o.ini.toMSecsSinceEpoch())}, {q("fim"), double(o.fim.toMSecsSinceEpoch())}, {q("diaTodo"), o.diaTodo}, {q("titulo"), o.titulo}, {q("onde"), o.onde}, {q("cor"), o.cor.name()}, {q("cal"), c->nome}};
        if (!o.ev) continue;
        for (const Alarm::Ptr &a : o.ev->alarms()) {
            if (!a->enabled()) continue; const QDateTime quando = a->hasStartOffset() ? o.ini.addSecs(a->startOffset().asSeconds()) : a->hasEndOffset() ? o.fim.addSecs(a->endOffset().asSeconds()) : a->time();
            if (quando < agora.addDays(-2) || quando > agora.addDays(60) || av.size() > 1000) continue;
            const QDate d = o.ini.date(); const int f = int(quando.date().daysTo(d)); QString t = (f == 0 ? q("Hoje") : f == 1 ? q("Amanhã") : [&] { QString s = diaLongo(d); s[0] = s[0].toUpper(); return s; }()) + (o.diaTodo ? QString() : QLatin1Char(' ') + as(o.ini.time()));
            if (!o.onde.isEmpty()) t += q(", ") + o.onde;
            av << QJsonObject{{q("quando"), double(quando.toMSecsSinceEpoch())}, {q("uid"), o.uid}, {q("rid"), double(o.rid.toMSecsSinceEpoch())}, {q("ini"), double(o.ini.toMSecsSinceEpoch())}, {q("titulo"), o.titulo}, {q("texto"), t}};
        }
    }
    bool ass = false; for (const Calend &c : m_cals) ass |= c.tipo == q("assinado");
    const QString p = QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation) + q("/athena"); QDir().mkpath(p);
    QSaveFile f(p + q("/agenda.json")); if (f.open(QIODevice::WriteOnly)) { f.setPermissions(QFile::ReadOwner | QFile::WriteOwner); f.write(QJsonDocument(QJsonObject{{q("feito"), double(agora.toMSecsSinceEpoch())}, {q("assinados"), ass}, {q("eventos"), ev}, {q("avisos"), av}}).toJson(QJsonDocument::Compact)); f.commit(); }
}
