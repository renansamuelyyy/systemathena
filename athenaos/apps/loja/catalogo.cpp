#include "catalogo.h"
#include <QDateTime>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QLocale>
#include <QRegularExpression>
#include <QSqlQuery>
#include <QStandardPaths>
#include <QUrl>
#include <cmath>
#include "medidas.h"

using namespace Qt::StringLiterals;
static const QString LINHA = u"a.id, a.nome, a.resumo, a.ingles, a.icone, a.debian, a.pop, a.desktop, a.ref"_s;

QString Catalogo::doSistema() { return u"/usr/share/athena/loja/catalogo.db"_s; }
QString Catalogo::daPessoa() { return QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation) + u"/athena/loja/catalogo.db"_s; }
Catalogo::Catalogo(QObject *pai) : QObject(pai) { abrir(); }

void Catalogo::abrir()
{
    struct Um { QString c; qint64 feito = 0; int versao = 0; }; QList<Um> l{{doSistema()}, {daPessoa()}}; static int vez = 0;
    for (Um &u : l) { if (!QFile::exists(u.c)) continue; const QString n = u"olhar%1"_s.arg(++vez); { auto db = QSqlDatabase::addDatabase(u"QSQLITE"_s, n); db.setDatabaseName(u.c); db.setConnectOptions(u"QSQLITE_OPEN_READONLY"_s); if (db.open()) { QSqlQuery q(db); q.exec(u"SELECT chave, valor FROM meta"_s); while (q.next()) { if (q.value(0) == "feito"_L1) u.feito = q.value(1).toLongLong(); else if (q.value(0) == "versao"_L1) u.versao = q.value(1).toInt(); } } } QSqlDatabase::removeDatabase(n); }
    const Um *m = nullptr; for (const Um &u : l) if (u.versao == 1 && (!m || u.feito > m->feito)) m = &u;
    const QString velha = m_db.connectionName(); m_db = QSqlDatabase(); if (!velha.isEmpty()) QSqlDatabase::removeDatabase(velha);
    m_pronto = false; m_total = 0; m_flathub.clear();
    if (m) {
        m_db = QSqlDatabase::addDatabase(u"QSQLITE"_s, u"catalogo%1"_s.arg(++vez)); m_db.setDatabaseName(m->c); m_db.setConnectOptions(u"QSQLITE_OPEN_READONLY"_s); m_pronto = m_db.open();
        QSqlQuery q(m_db); q.exec(u"PRAGMA cache_size=-1500"_s); q.exec(u"SELECT chave, valor FROM meta"_s); while (q.next()) { if (q.value(0) == "apps"_L1) m_total = q.value(1).toInt(); else if (q.value(0) == "flathub"_L1) m_flathub = q.value(1).toString(); }
    }
    ++m_versao; Q_EMIT mudou();
}

// ícone: o da Athena, se ela tem um para o app; senão, o do catálogo
QString Catalogo::icone(const QString &nome, bool debian) const
{
    if (nome.startsWith("tema:"_L1)) return u"image://icone/"_s + nome.mid(5);
    if (!debian) {
        if (QFile::exists(u"/usr/share/icons/Athena/128x128/apps/%1.png"_s.arg(nome))) return u"image://icone/"_s + nome;
        for (const char *t : {"128x128", "64x64"}) { const QString c = u"/var/lib/flatpak/appstream/flathub/x86_64/active/icons/%1/%2.png"_s.arg(QLatin1String(t), nome); if (QFile::exists(c)) return QUrl::fromLocalFile(c).toString(); }
        return {};      // sem perguntar ao tema: ele demora muito para dizer que não tem
    }
    for (const char *t : {"128x128", "64x64", "48x48"}) { const QString c = u"/var/lib/swcatalog/icons/%1/%2/%3"_s.arg(nome.section(u'/', 0, 0), QLatin1String(t), nome.section(u'/', 1)); if (QFile::exists(c)) return QUrl::fromLocalFile(c).toString(); } return {};
}
QVariantMap Catalogo::linhaDe(const QSqlQuery &q) const { return {{u"id"_s, q.value(0)}, {u"nome"_s, q.value(1)}, {u"resumo"_s, q.value(2)}, {u"ingles"_s, (q.value(3).toInt() & 1) == 1}, {u"resumoIngles"_s, (q.value(3).toInt() & 2) == 2}, {u"icone"_s, icone(q.value(4).toString(), q.value(5).toBool())}, {u"debian"_s, q.value(5).toBool()}, {u"pop"_s, q.value(6)}, {u"desktop"_s, q.value(7)}, {u"ref"_s, q.value(8)}}; }

QVariantMap Catalogo::linha(const QString &id) const { QSqlQuery q(m_db); q.prepare(u"SELECT "_s + LINHA + u" FROM app a WHERE a.id=?"_s); q.addBindValue(id); return q.exec() && q.next() ? linhaDe(q) : QVariantMap(); }
QVariantList Catalogo::porIds(const QStringList &ids) const { QVariantList l; for (const QString &i : ids) if (const QVariantMap m = linha(i); !m.isEmpty()) l << m; return l; }

QVariantMap Catalogo::ficha(const QString &id) const
{
    QSqlQuery q(m_db); q.prepare(u"SELECT "_s + LINHA + u", a.descricao, a.autor, a.livre, a.secao, a.sub, a.telas, a.versao, a.data, a.novidades, a.sitio, a.doar, a.pt, a.dinheiro, a.nota, a.votos, a.verificado, a.licenca, a.base FROM app a WHERE a.id=?"_s); q.addBindValue(id); if (!q.exec() || !q.next()) return {};
    QVariantMap m = linhaDe(q); int k = 9; for (const char *c : {"descricao", "autor", "livre", "secao", "sub", "telas", "versao", "data", "novidades", "sitio", "doar", "pt", "dinheiro", "nota", "votos", "verificado", "licenca", "base"}) m[QLatin1String(c)] = q.value(k++);
    m[u"telas"_s] = QJsonDocument::fromJson(m[u"telas"_s].toString().toUtf8()).array().toVariantList();
    const qint64 d = m[u"data"_s].toLongLong(); if (d > 0) { const QDate dia = QDateTime::fromSecsSinceEpoch(d).date(); QString mes = QLocale(QLocale::Portuguese, QLocale::Brazil).monthName(dia.month()); mes[0] = mes[0].toUpper(); m[u"quando"_s] = dia.year() == QDate::currentDate().year() ? mes : u"%1 de %2"_s.arg(mes).arg(dia.year()); }
    if (m[u"livre"_s].toInt() == 0 && m[u"licenca"_s].toString().isEmpty()) m[u"livre"_s] = -1;      // catálogo antigo: sem licença escrita não quer dizer fechado
    if (m[u"debian"_s].toBool()) { QSqlQuery t(m_db); t.prepare(u"SELECT baixa, ocupa FROM pacote WHERE ref=?"_s); t.addBindValue(m[u"ref"_s]); if (t.exec() && t.next()) { m[u"baixa"_s] = t.value(0).toDouble(); m[u"ocupa"_s] = t.value(1).toDouble(); } }
    m[u"memoria"_s] = memoriaMedida(id); return m;
}

QVariantList Catalogo::lista(const QString &secao, const QString &sub, const QString &ordem, int limite) const
{
    QString s = u"SELECT "_s + LINHA + u" FROM app a WHERE a.fora=0"_s; if (!secao.isEmpty()) s += u" AND a.secao=:s"_s; if (!sub.isEmpty()) s += u" AND a.sub=:b"_s;
    s += ordem == "nota"_L1 ? u" AND a.votos>=20 ORDER BY (a.nota*a.votos+3.6*60)/(a.votos+60) DESC"_s : ordem == "nome"_L1 ? u" ORDER BY a.nome COLLATE NOCASE"_s : ordem == "novos"_L1 ? u" ORDER BY a.data DESC"_s : u" ORDER BY a.pop DESC, a.votos DESC"_s; s += u" LIMIT :l"_s;
    QSqlQuery q(m_db); q.setForwardOnly(true); q.prepare(s); if (!secao.isEmpty()) q.bindValue(u":s"_s, secao); if (!sub.isEmpty()) q.bindValue(u":b"_s, sub); q.bindValue(u":l"_s, limite); QVariantList l; if (q.exec()) while (q.next()) l << linhaDe(q); return l;
}
QVariantList Catalogo::partes(const QString &secao) const { QSqlQuery q(m_db); q.prepare(u"SELECT sub, count(*), sum(pop) t FROM app WHERE fora=0 AND secao=? GROUP BY sub ORDER BY sub LIKE 'Mais%' OR sub='Utilidades', t DESC"_s); q.addBindValue(secao); QVariantList l; if (q.exec()) while (q.next()) l << QVariantMap{{u"nome"_s, q.value(0)}, {u"quantos"_s, q.value(1)}}; return l; }
QVariantList Catalogo::queAbrem(const QString &tipo) const { QSqlQuery q(m_db); q.prepare(u"SELECT "_s + LINHA + u" FROM app a JOIN tipo t ON t.n=a.n WHERE t.mime=? ORDER BY a.debian, a.fora, a.pop DESC LIMIT 60"_s); q.addBindValue(tipo); QVariantList l; if (q.exec()) while (q.next()) l << linhaDe(q); return l; }
QString Catalogo::idDoDesktop(const QString &d) const { QSqlQuery q(m_db); q.prepare(u"SELECT id FROM app WHERE desktop=? LIMIT 1"_s); q.addBindValue(d); return q.exec() && q.next() ? q.value(0).toString() : QString(); }

QVariantList Catalogo::procurar(const QString &texto, int limite) const
{
    static const QSet<QString> SOLTAS{u"de"_s, u"do"_s, u"da"_s, u"dos"_s, u"das"_s, u"o"_s, u"a"_s, u"os"_s, u"as"_s, u"para"_s, u"pra"_s, u"com"_s, u"e"_s, u"em"_s, u"um"_s, u"uma"_s, u"app"_s, u"programa"_s, u"aplicativo"_s, u"que"_s, u"no"_s, u"na"_s};
    QStringList p; for (QString w : texto.toLower().split(QRegularExpression(u"[^\\w+#.]+"_s, QRegularExpression::UseUnicodePropertiesOption), Qt::SkipEmptyParts)) { w.remove(u'"'); if (!w.isEmpty()) p << w; }
    QStringList uteis; for (const QString &w : std::as_const(p)) if (!SOLTAS.contains(w)) uteis << w; if (uteis.isEmpty()) uteis = p; if (uteis.isEmpty()) return {};
    auto termo = [](const QString &w) { QString r = w; if (r.size() > 4 && r.endsWith(u's')) r.chop(1); return u"\""_s + r + u"\"*"_s; };      // "jogos" acha "jogo"
    QVariantList l; QSet<QString> ja; const bool soIguais = !parecidoCom(texto).isEmpty();      // "photoshop": só os que fazem mesmo o trabalho dele
    auto busca = [&](const QString &liga) {
        QStringList t; for (const QString &w : std::as_const(uteis)) t << termo(w); QSqlQuery q(m_db); q.setForwardOnly(true);
        q.prepare(u"SELECT "_s + LINHA + u", bm25(busca, 12, 6, 4, 1) b, a.fora FROM busca JOIN app a ON a.n=busca.rowid WHERE busca MATCH ? ORDER BY b - 1.5*ln(1+a.pop) - 100*(lower(a.nome)=?) - 6*(lower(a.nome) LIKE ? || ' %') + 5*(a.fora AND NOT a.debian) LIMIT ?"_s); q.addBindValue(t.join(liga)); q.addBindValue(texto.trimmed().toLower()); q.addBindValue(texto.trimmed().toLower()); q.addBindValue(limite);
        if (!q.exec()) { q.prepare(u"SELECT "_s + LINHA + u" FROM busca JOIN app a ON a.n=busca.rowid WHERE busca MATCH ? ORDER BY bm25(busca, 12, 6, 4, 1) LIMIT ?"_s); q.addBindValue(t.join(liga)); q.addBindValue(limite); q.exec(); }
        double melhor = 0; while (q.next() && l.size() < limite) { const double b = q.value(9).toDouble(); melhor = qMin(melhor, b); if (soIguais && b > melhor * .65) continue; const QString i = q.value(0).toString(); if (!ja.contains(i)) { ja.insert(i); l << linhaDe(q); } }
    };
    busca(u" AND "_s); if (l.size() < 3 && uteis.size() > 1) busca(u" OR "_s); return l;
}

// programas que as pessoas procuram e que só existem para Windows ou Mac: a busca mostra os que fazem o mesmo
QVariantMap Catalogo::parecidoCom(const QString &texto) const
{
    static const QList<std::pair<QString, QString>> L{{u"photoshop"_s, u"Photoshop"_s}, {u"illustrator"_s, u"Illustrator"_s}, {u"corel"_s, u"CorelDRAW"_s}, {u"premiere"_s, u"Premiere"_s}, {u"lightroom"_s, u"Lightroom"_s}, {u"indesign"_s, u"InDesign"_s}, {u"after effects"_s, u"After Effects"_s}, {u"autocad"_s, u"AutoCAD"_s}, {u"solidworks"_s, u"SolidWorks"_s}, {u"microsoft office"_s, u"Microsoft Office"_s}, {u"word"_s, u"Word"_s}, {u"excel"_s, u"Excel"_s}, {u"powerpoint"_s, u"PowerPoint"_s}, {u"outlook"_s, u"Outlook"_s}, {u"winrar"_s, u"WinRAR"_s}, {u"utorrent"_s, u"uTorrent"_s}, {u"notepad++"_s, u"Notepad++"_s}, {u"capcut"_s, u"CapCut"_s}, {u"itunes"_s, u"iTunes"_s}, {u"ccleaner"_s, u"CCleaner"_s}, {u"rufus"_s, u"Rufus"_s}, {u"teamviewer"_s, u"TeamViewer"_s}, {u"fl studio"_s, u"FL Studio"_s}, {u"whatsapp"_s, u"WhatsApp"_s}, {u"virtualbox"_s, u"VirtualBox"_s}, {u"matlab"_s, u"MATLAB"_s}, {u"spss"_s, u"SPSS"_s}, {u"valorant"_s, u"Valorant"_s}, {u"fortnite"_s, u"Fortnite"_s}, {u"league of legends"_s, u"League of Legends"_s}, {u"free fire"_s, u"Free Fire"_s}, {u"sony vegas"_s, u"Vegas"_s}, {u"idm"_s, u"Internet Download Manager"_s}};
    static const QSet<QString> SEM_IGUAL{u"Valorant"_s, u"Fortnite"_s, u"League of Legends"_s, u"Free Fire"_s};     // usam um antitrapaça que não aceita Linux
    const QString t = texto.trimmed().toLower(); if (t.size() < 3) return {};
    for (const auto &[k, n] : L) if (t == k || (k.size() > 4 && k.startsWith(t) && t.size() >= k.size() - 2)) return {{u"nome"_s, n}, {u"jogo"_s, SEM_IGUAL.contains(n)}, {u"zap"_s, n == "WhatsApp"_L1}};
    return {};
}
