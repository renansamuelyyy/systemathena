// Índice da Loja: lê o catálogo do Flathub (XML) e o do Debian (YAML), junta os textos em português da Athena, os mais
// baixados e as notas, e grava tudo num arquivo pequeno (SQLite) que a Loja abre na hora, sem carregar o catálogo na memória.
// Roda ao montar o sistema e, com a Loja aberta, quando o catálogo muda. Programa à parte: a memória que ele usa volta no fim.
#include <array>
#include <QCoreApplication>
#include <QCommandLineParser>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QProcess>
#include <QFileInfo>
#include <QHash>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRegularExpression>
#include <QSaveFile>
#include <QSet>
#include <QSqlDatabase>
#include <QSqlError>
#include <QSqlQuery>
#include <QXmlStreamReader>
#include <cmath>
#include <yaml.h>
#include <zlib.h>

class Descompactado : public QIODevice   // lê um .gz aos poucos
{
public:
    explicit Descompactado(const QString &c) { m_g = gzopen(QFile::encodeName(c).constData(), "rb"); if (m_g) { gzbuffer(m_g, 1 << 17); open(QIODevice::ReadOnly); } }
    ~Descompactado() override { if (m_g) gzclose(m_g); }
    bool isSequential() const override { return true; }
    qint64 readData(char *d, qint64 n) override { const int l = gzread(m_g, d, unsigned(qMin<qint64>(n, 1 << 20))); return l > 0 ? l : -1; }
    qint64 writeData(const char *, qint64) override { return -1; }
private:
    gzFile m_g = nullptr;
};

struct Ficha {
    QString id, nome, nomeOriginal, resumo, descricao, autor, licenca, icone, versao, novidades, sitio, doar, desktop, ref, base, palavras;
    QStringList cats, tipos; QJsonArray telas; qint64 data = 0; int pt = -1, dinheiro = 0; int livre = -1; bool ingles = false, resumoIngles = false, debian = false, verificado = false, adulto = false;
};
struct Texto { QString nome, resumo, palavras, marcas; };

// "melhor idioma": 3 = português do Brasil, 2 = português, 1 = o original
static int peso(const QString &l) { return l.isEmpty() || l == QLatin1String("C") || l == QLatin1String("en") || l == QLatin1String("en-US") || l == QLatin1String("en_US") ? 1 : l == QLatin1String("pt-BR") || l == QLatin1String("pt_BR") ? 3 : l == QLatin1String("pt") || l == QLatin1String("pt-PT") || l == QLatin1String("pt_PT") ? 2 : 0; }
static QString limpo(QString t) { return t.simplified(); }

// texto rico do catálogo (p, ul, ol, li) → parágrafos simples
static QString paragrafos(QXmlStreamReader &x, const QString &fim)
{
    QString s, atual; int num = 0; bool ordenada = false;
    auto solta = [&](const QString &antes) { const QString l = limpo(atual); atual.clear(); if (!l.isEmpty()) { if (!s.isEmpty()) s += antes.isEmpty() || !s.section(QLatin1Char('\n'), -1).contains(QRegularExpression(QStringLiteral("^(• |\\d+\\. )"))) ? QStringLiteral("\n\n") : QStringLiteral("\n"); s += antes + l; } };
    while (!x.atEnd()) {
        x.readNext();
        if (x.isEndElement()) { if (x.name() == fim) break; if (x.name() == QLatin1String("p")) solta({}); else if (x.name() == QLatin1String("li")) solta(ordenada ? QStringLiteral("%1. ").arg(++num) : QStringLiteral("• ")); }
        else if (x.isStartElement()) { if (x.name() == QLatin1String("ol")) { ordenada = true; num = 0; } else if (x.name() == QLatin1String("ul")) ordenada = false; }
        else if (x.isCharacters()) atual += x.text();
    }
    solta({}); return s;
}
static QString paragrafos(const QString &html) { QXmlStreamReader x(QStringLiteral("<d>") + html + QStringLiteral("</d>")); x.readNextStartElement(); return paragrafos(x, QStringLiteral("d")); }

// ── Flathub ──
static void tela(QJsonArray &telas, const QList<std::tuple<QString, int, int, bool>> &imgs)   // url, largura, altura, original
{
    QString grande, media; int lm = 0, am = 0, lg = 0;
    for (const auto &[u, l, a, orig] : imgs) { if ((orig && lg < 100000) || (!orig && l > lg && l <= 1600 && lg != 100000)) { grande = u; lg = orig ? 100000 : l; } if (l >= 600 && l <= 1300 && (!lm || l < lm)) { media = u; lm = l; am = a; } }
    if (media.isEmpty()) for (const auto &[u, l, a, orig] : imgs) if (l > lm) { media = u; lm = l; am = a; }
    if (media.isEmpty()) media = grande; if (grande.isEmpty()) grande = media;
    if (!media.isEmpty()) telas.append(QJsonArray{media, grande, lm, am});
}
static bool componenteXml(QXmlStreamReader &x, Ficha &f)
{
    const QString tipo = x.attributes().value(QLatin1String("type")).toString();
    const bool serve = tipo == QLatin1String("desktop-application") || tipo == QLatin1String("desktop") || tipo == QLatin1String("web-application");
    if (!serve) { x.skipCurrentElement(); return false; }
    int pn = 0, pr = 0, pd = 0, pa = 0, pk = 0; const QLatin1String xl("http://www.w3.org/XML/1998/namespace");
    while (x.readNextStartElement()) {
        const QStringView t = x.name(); const QString l = x.attributes().value(xl, QLatin1String("lang")).toString(); const int p = peso(l);
        auto melhor = [&](QString &onde, int &tem) { const QString v = limpo(x.readElementText(QXmlStreamReader::IncludeChildElements)); if (p > tem && !v.isEmpty()) { onde = v; tem = p; } };
        if (t == QLatin1String("id")) f.id = x.readElementText();
        else if (t == QLatin1String("name")) { const QString v = limpo(x.readElementText()); if (p == 1) f.nomeOriginal = v; if (p > pn) { f.nome = v; pn = p; } }
        else if (t == QLatin1String("summary")) melhor(f.resumo, pr);
        else if (t == QLatin1String("description")) { if (p > pd) { f.descricao = paragrafos(x, QStringLiteral("description")); pd = p; } else x.skipCurrentElement(); }
        else if (t == QLatin1String("developer")) { while (x.readNextStartElement()) { const int q = peso(x.attributes().value(xl, QLatin1String("lang")).toString()); const QString v = limpo(x.readElementText(QXmlStreamReader::IncludeChildElements)); if (q > pa) { f.autor = v; pa = q; } } }
        else if (t == QLatin1String("developer_name")) melhor(f.autor, pa);
        else if (t == QLatin1String("project_license")) f.licenca = x.readElementText();
        else if (t == QLatin1String("url")) { const auto k = x.attributes().value(QLatin1String("type")).toString(); const QString v = x.readElementText(); if (k == QLatin1String("homepage")) f.sitio = v; else if (k == QLatin1String("donation")) f.doar = v; }
        else if (t == QLatin1String("launchable")) { const QString v = x.readElementText(); if (f.desktop.isEmpty()) f.desktop = v; }
        else if (t == QLatin1String("bundle")) { f.base = x.attributes().value(QLatin1String("runtime")).toString(); f.ref = x.readElementText(); }
        else if (t == QLatin1String("categories")) while (x.readNextStartElement()) f.cats << x.readElementText();
        else if (t == QLatin1String("keywords")) { if (p) { if (p > pk || pk == 0) pk = p; while (x.readNextStartElement()) f.palavras += QLatin1Char(' ') + x.readElementText(); } else x.skipCurrentElement(); }
        else if (t == QLatin1String("languages")) { while (x.readNextStartElement()) { const int pc = x.attributes().value(QLatin1String("percentage")).toInt(); const QString v = x.readElementText(); if (peso(v) >= 2) f.pt = qMax(f.pt, pc); } }
        else if (t == QLatin1String("provides")) while (x.readNextStartElement()) { const bool m = x.name() == QLatin1String("mediatype"); const QString v = x.readElementText(); if (m) f.tipos << v; }
        else if (t == QLatin1String("mimetypes")) while (x.readNextStartElement()) f.tipos << x.readElementText();
        else if (t == QLatin1String("content_rating")) { f.dinheiro |= 4; while (x.readNextStartElement()) { const QString k = x.attributes().value(QLatin1String("id")).toString(), v = x.readElementText(); if (v == QLatin1String("none")) continue; if (k == QLatin1String("money-purchasing")) f.dinheiro |= 1; else if (k == QLatin1String("money-advertising")) f.dinheiro |= 2; else if (k.startsWith(QLatin1String("sex-")) && v == QLatin1String("intense")) f.adulto = true; } }
        else if (t == QLatin1String("custom")) while (x.readNextStartElement()) { const QString k = x.attributes().value(QLatin1String("key")).toString(), v = x.readElementText(); if (k == QLatin1String("flathub::verification::verified")) f.verificado = v == QLatin1String("true"); }
        else if (t == QLatin1String("releases")) { while (x.readNextStartElement()) { if (f.data) { x.skipCurrentElement(); continue; } const auto a = x.attributes(); f.versao = a.value(QLatin1String("version")).toString(); f.data = a.value(QLatin1String("timestamp")).toLongLong(); if (!f.data) f.data = QDateTime::fromString(a.value(QLatin1String("date")).toString(), Qt::ISODate).toSecsSinceEpoch(); if (!f.data) f.data = 1; int pv = 0; while (x.readNextStartElement()) { const int q = peso(x.attributes().value(xl, QLatin1String("lang")).toString()); if (x.name() == QLatin1String("description") && q > pv) { f.novidades = paragrafos(x, QStringLiteral("description")); pv = q; } else x.skipCurrentElement(); } if (pv < 2) f.novidades.clear(); } }
        else if (t == QLatin1String("screenshots")) while (x.readNextStartElement()) {
            QList<std::tuple<QString, int, int, bool>> imgs;
            while (x.readNextStartElement()) { if (x.name() != QLatin1String("image")) { x.skipCurrentElement(); continue; } const auto a = x.attributes(); const int q = peso(a.value(xl, QLatin1String("lang")).toString()); const int w = a.value(QLatin1String("width")).toInt(), h = a.value(QLatin1String("height")).toInt(); const bool o = a.value(QLatin1String("type")) != QLatin1String("thumbnail"); const QString u = x.readElementText(); if (q) imgs.append({u, w, h, o}); }
            if (f.telas.size() < 8) tela(f.telas, imgs);
        }
        else x.skipCurrentElement();
    }
    f.ingles = pd < 2; f.resumoIngles = pr < 2;
    if (!f.ref.startsWith(QLatin1String("app/"))) return false;
    f.id = f.ref.section(QLatin1Char('/'), 1, 1); f.icone = f.id; if (f.desktop.isEmpty()) f.desktop = f.id + QStringLiteral(".desktop");
    return !f.nome.isEmpty();
}

// ── Debian (DEP-11) ──
static QVariant arvore(yaml_parser_t *p, yaml_event_t &e)   // o evento atual já foi lido
{
    if (e.type == YAML_SCALAR_EVENT) { const QString v = QString::fromUtf8(reinterpret_cast<const char *>(e.data.scalar.value), qsizetype(e.data.scalar.length)); yaml_event_delete(&e); return v; }
    if (e.type == YAML_SEQUENCE_START_EVENT) { yaml_event_delete(&e); QVariantList l; while (yaml_parser_parse(p, &e)) { if (e.type == YAML_SEQUENCE_END_EVENT) { yaml_event_delete(&e); break; } l << arvore(p, e); } return l; }
    if (e.type == YAML_MAPPING_START_EVENT) { yaml_event_delete(&e); QVariantMap m; while (yaml_parser_parse(p, &e)) { if (e.type == YAML_MAPPING_END_EVENT) { yaml_event_delete(&e); break; } const QString k = arvore(p, e).toString(); if (!yaml_parser_parse(p, &e)) break; m.insert(k, arvore(p, e)); } return m; }
    yaml_event_delete(&e); return {};
}
static QString porIdioma(const QVariant &v, int *q = nullptr) { const QVariantMap m = v.toMap(); int w = 0; QString r; for (auto i = m.begin(); i != m.end(); ++i) if (peso(i.key()) > w) { w = peso(i.key()); r = i.value().toString(); } if (q) *q = w; return r; }
static bool componenteYaml(const QVariantMap &m, const QString &media, const QString &origem, Ficha &f)
{
    if (m.value(QStringLiteral("Type")).toString() != QLatin1String("desktop-application")) return false;
    f.debian = true; f.livre = origem.endsWith(QLatin1String("-main")) ? 1 : origem.contains(QLatin1String("non-free")) ? 0 : -1; f.id = m.value(QStringLiteral("ID")).toString(); f.ref = m.value(QStringLiteral("Package")).toString();
    f.nome = limpo(porIdioma(m.value(QStringLiteral("Name")))); f.nomeOriginal = m.value(QStringLiteral("Name")).toMap().value(QStringLiteral("C")).toString(); int pr = 0; f.resumo = limpo(porIdioma(m.value(QStringLiteral("Summary")), &pr)); f.resumoIngles = pr < 2; int pd = 0; f.descricao = paragrafos(porIdioma(m.value(QStringLiteral("Description")), &pd)); f.ingles = pd < 2;
    f.cats = m.value(QStringLiteral("Categories")).toStringList(); f.licenca = m.value(QStringLiteral("ProjectLicense")).toString(); f.sitio = m.value(QStringLiteral("Url")).toMap().value(QStringLiteral("homepage")).toString();
    f.autor = limpo(porIdioma(m.value(QStringLiteral("Developer")).toMap().value(QStringLiteral("name")))); if (f.autor.isEmpty()) f.autor = limpo(porIdioma(m.value(QStringLiteral("DeveloperName"))));
    f.desktop = m.value(QStringLiteral("Launchable")).toMap().value(QStringLiteral("desktop-id")).toStringList().value(0); if (f.desktop.isEmpty()) f.desktop = f.id.endsWith(QLatin1String(".desktop")) ? f.id : f.id + QStringLiteral(".desktop");
    f.tipos = m.value(QStringLiteral("Provides")).toMap().value(QStringLiteral("mediatypes")).toStringList();
    const QVariantMap kw = m.value(QStringLiteral("Keywords")).toMap(); for (auto i = kw.begin(); i != kw.end(); ++i) if (peso(i.key())) f.palavras += QLatin1Char(' ') + i.value().toStringList().join(QLatin1Char(' '));
    const QVariantMap ic = m.value(QStringLiteral("Icon")).toMap(); QString nomeIc; int lado = 0; for (const QVariant &v : ic.value(QStringLiteral("cached")).toList()) { const int w = v.toMap().value(QStringLiteral("width")).toInt(); if (w > lado && w <= 128) { lado = w; nomeIc = v.toMap().value(QStringLiteral("name")).toString(); } }
    if (!nomeIc.isEmpty()) f.icone = origem + QLatin1Char('/') + nomeIc; else f.icone = QStringLiteral("tema:") + ic.value(QStringLiteral("stock")).toString();
    for (const QVariant &s : m.value(QStringLiteral("Screenshots")).toList()) { QList<std::tuple<QString, int, int, bool>> imgs; auto por = [&](const QVariantMap &i, bool o) { QString u = i.value(QStringLiteral("url")).toString(); if (u.isEmpty()) return; if (!u.startsWith(QLatin1String("http"))) u = media + QLatin1Char('/') + u; imgs.append({u, i.value(QStringLiteral("width")).toInt(), i.value(QStringLiteral("height")).toInt(), o}); }; por(s.toMap().value(QStringLiteral("source-image")).toMap(), true); for (const QVariant &t : s.toMap().value(QStringLiteral("thumbnails")).toList()) por(t.toMap(), false); if (f.telas.size() < 8) tela(f.telas, imgs); }
    const QVariantMap rel = m.value(QStringLiteral("Releases")).toList().value(0).toMap(); f.versao = rel.value(QStringLiteral("version")).toString(); f.data = rel.value(QStringLiteral("unix-timestamp")).toLongLong();
    const QVariantMap cr = m.value(QStringLiteral("ContentRating")).toMap(); for (auto i = cr.begin(); i != cr.end(); ++i) { f.dinheiro |= 4; const QVariantMap r = i.value().toMap(); if (r.contains(QStringLiteral("money-purchasing")) && r.value(QStringLiteral("money-purchasing")) != QLatin1String("none")) f.dinheiro |= 1; if (r.contains(QStringLiteral("money-advertising")) && r.value(QStringLiteral("money-advertising")) != QLatin1String("none")) f.dinheiro |= 2; if (r.value(QStringLiteral("sex-nudity")) == QLatin1String("intense")) f.adulto = true; }
    for (const QVariant &l : m.value(QStringLiteral("Languages")).toList()) if (peso(l.toMap().value(QStringLiteral("locale")).toString()) >= 2) f.pt = qMax(f.pt, l.toMap().value(QStringLiteral("percentage")).toInt());
    return !f.id.isEmpty() && !f.nome.isEmpty() && !f.ref.isEmpty();
}

// ── em que página da Loja o app fica ──
static std::pair<QString, QString> lugar(const Ficha &f)
{
    const QSet<QString> c(f.cats.begin(), f.cats.end()); auto t = [&](std::initializer_list<const char *> l) { for (auto *s : l) if (c.contains(QLatin1String(s))) return true; return false; };
    const QString J = QStringLiteral("jogos"), C = QStringLiteral("criar"), T = QStringLiteral("trabalho"), M = QStringLiteral("musica"), F = QStringLiteral("ferramentas"); auto s = [](const char *u) { return QString::fromUtf8(u); };
    if (t({"Game"})) {
        if (t({"Emulator"})) return {J, s("Emuladores")}; if (t({"PackageManager", "LauncherStore", "GameTool"})) return {J, s("Lojas e mods")}; if (t({"KidsGame"})) return {J, s("Crianças")};
        if (t({"RolePlaying"})) return {J, s("RPG")}; if (t({"StrategyGame"})) return {J, s("Estratégia")}; if (t({"LogicGame", "BlocksGame"})) return {J, s("Quebra-cabeça")}; if (t({"CardGame", "BoardGame"})) return {J, s("Cartas e tabuleiro")};
        if (t({"SportsGame"})) return {J, s("Corrida e esporte")}; if (t({"Simulation"})) return {J, s("Simulação")}; if (t({"AdventureGame"})) return {J, s("Aventura")}; if (t({"ActionGame", "ArcadeGame", "Shooter"})) return {J, s("Ação")};
        if (t({"Utility", "Network", "RemoteAccess", "System"})) return {J, s("Lojas e mods")}; return {J, s("Mais jogos")};
    }
    if (t({"Emulator"}) && !t({"System", "Development"})) return {J, s("Emuladores")};
    if (t({"AudioVideoEditing"}) || (t({"AudioVideo", "Audio"}) && t({"Midi", "Sequencer"}))) return {C, t({"Audio", "Midi", "Sequencer", "Music"}) && !t({"Video"}) ? s("Som") : s("Vídeo")};
    if (t({"Development"}) && !t({"Education"})) return {F, s("Programar")};
    if (t({"3DGraphics"}) || (t({"Graphics"}) && t({"Engineering"}))) return {C, s("3D e projetos")};
    if (t({"Graphics"}) && !t({"Viewer", "Scanning", "Office", "Education", "Science"})) return {C, t({"Photography", "ImageProcessing"}) ? s("Foto") : s("Desenho e imagem")};
    if (t({"Photography"})) return {C, s("Foto")}; if (t({"Publishing"})) return {C, s("Desenho e imagem")};
    if (t({"WebBrowser"})) return {F, s("Navegadores")}; if (t({"Email", "Calendar", "ContactManagement"})) return {T, s("E-mail e agenda")};
    if (t({"InstantMessaging", "Chat", "VideoConference", "Telephony", "IRCClient"})) return {F, s("Conversa")};
    if (t({"Finance"})) return {T, s("Dinheiro")}; if (t({"Languages", "KidsGame"})) return {T, s("Aprender")};
    if (t({"Science", "Math", "Engineering", "Astronomy", "Chemistry", "Physics", "Biology", "Geography", "Geoscience", "NumericalAnalysis", "DataVisualization", "Electronics", "MedicalSoftware"})) return {T, s("Ciência")};
    if (t({"Education", "Literature", "Dictionary"})) return {T, s("Aprender")};
    if (t({"Office", "WordProcessor", "Spreadsheet", "Presentation"})) return {T, t({"WordProcessor", "Spreadsheet", "Presentation"}) ? s("Escritório") : t({"Viewer"}) ? s("Leitura e PDF") : t({"ProjectManagement", "Utility", "TextEditor"}) ? s("Notas e tarefas") : s("Escritório")};
    if (t({"AudioVideo", "Audio", "Video"})) return {M, t({"Recorder"}) || t({"Network"}) ? s("Gravar e baixar") : t({"TV"}) || (t({"Video"}) && !t({"Music"})) ? s("Assistir") : t({"Mixer", "Settings"}) ? s("Ajustar o som") : t({"Player", "Music", "Audio"}) ? s("Ouvir") : s("Assistir")};
    if (t({"Security"})) return {F, s("Segurança")}; if (t({"FileTransfer", "P2P", "Archiving", "Compression", "FileTools", "FileManager", "DiscBurning", "Filesystem"})) return {F, s("Arquivos")};
    if (t({"TextEditor", "TextTools"})) return {T, s("Notas e tarefas")}; if (t({"RemoteAccess"})) return {F, s("Acesso remoto")}; if (t({"System", "Settings", "Monitor", "HardwareSettings", "TerminalEmulator"})) return {F, s("Sistema")}; if (t({"Network", "Feed", "News"})) return {F, s("Internet")};
    return {F, s("Utilidades")};
}

// 1 = código aberto, 0 = fechado, -1 = ninguém disse. A parte "main" do Debian só aceita programa livre: vale mesmo sem a licença escrita
static int livre(const Ficha &f)
{
    if (f.licenca.isEmpty()) return f.livre;
    const auto fechada = [&f](const char *t) { return f.licenca.contains(QLatin1String(t), Qt::CaseInsensitive); }; return !fechada("LicenseRef-proprietary") && !fechada("proprietary");
}
static QJsonObject json(const QString &c) { QFile f(c); return f.open(QIODevice::ReadOnly) ? QJsonDocument::fromJson(f.readAll()).object() : QJsonObject(); }

int main(int argc, char **argv)
{
    QCoreApplication app(argc, argv); QCommandLineParser a; const QString base = QStringLiteral("/usr/share/athena/loja/");
    auto op = [&](const char *n, const QString &d) { a.addOption({QString::fromLatin1(n), QString(), QStringLiteral("caminho"), d}); };
    op("flathub", QStringLiteral("/var/lib/flatpak/appstream/flathub/x86_64/active/appstream.xml.gz")); op("debian", QStringLiteral("/var/lib/swcatalog/yaml:/var/lib/apt/lists")); op("textos", base + QStringLiteral("textos.txt")); op("populares", base + QStringLiteral("populares.json")); op("notas", base + QStringLiteral("notas.json")); op("saida", QString());
    a.process(app); const QString saida = a.value(QStringLiteral("saida")); if (saida.isEmpty()) { qCritical("falta --saida"); return 2; }

    QHash<QString, Texto> textos; { QFile f(a.value(QStringLiteral("textos"))); if (f.open(QIODevice::ReadOnly)) while (!f.atEnd()) { const QString l = QString::fromUtf8(f.readLine()).trimmed(); if (l.isEmpty() || l.startsWith(QLatin1Char('#'))) continue; const QStringList p = l.split(QLatin1Char('|')); if (p.size() >= 5) textos.insert(p[0], {p[1], p[2], p[3], p[4]}); } }
    const QJsonObject pop = json(a.value(QStringLiteral("populares"))), notas = json(a.value(QStringLiteral("notas")));

    const QString tmp = saida + QStringLiteral(".novo"); QFile::remove(tmp); QDir().mkpath(QFileInfo(saida).path()); int total = 0, deb = 0;
    {
        QSqlDatabase db = QSqlDatabase::addDatabase(QStringLiteral("QSQLITE")); db.setDatabaseName(tmp); if (!db.open()) { qCritical() << db.lastError().text(); return 1; }
        QSqlQuery q(db); for (const char *s : {"PRAGMA journal_mode=OFF", "PRAGMA synchronous=OFF", "PRAGMA page_size=4096",
            "CREATE TABLE app(n INTEGER PRIMARY KEY, id TEXT, debian INT, nome TEXT, resumo TEXT, ingles INT, descricao TEXT, autor TEXT, livre INT, licenca TEXT, secao TEXT, sub TEXT, icone TEXT, telas TEXT, versao TEXT, data INT, novidades TEXT, sitio TEXT, doar TEXT, pt INT, dinheiro INT, desktop TEXT, ref TEXT, base TEXT, pop INT, nota REAL, votos INT, fora INT, verificado INT)",
            "CREATE TABLE tipo(mime TEXT, n INT)", "CREATE TABLE pacote(ref TEXT PRIMARY KEY, baixa INT, ocupa INT)", "CREATE TABLE meta(chave TEXT PRIMARY KEY, valor TEXT)",
            "CREATE VIRTUAL TABLE busca USING fts5(nome, palavras, resumo, descricao, content='', tokenize='unicode61 remove_diacritics 2', prefix='2 3')"}) if (!q.exec(QLatin1String(s))) { qCritical() << s << q.lastError().text(); return 1; }
        db.transaction(); QSqlQuery i(db), b(db), m(db); i.prepare(QStringLiteral("INSERT INTO app VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)")); b.prepare(QStringLiteral("INSERT INTO busca(rowid,nome,palavras,resumo,descricao) VALUES(?,?,?,?,?)")); m.prepare(QStringLiteral("INSERT INTO tipo VALUES(?,?)"));
        QSet<QString> ids, nomes; QHash<QString, std::pair<qint64, qint64>> tamanhos; QStringList doDebian; auto chave = [](QString s) { s = s.toLower(); if (s.endsWith(QLatin1String(".desktop"))) s.chop(8); return s; };
        // o mesmo app tem votos em nomes diferentes (org.mozilla.Firefox e org.mozilla.firefox, com e sem .desktop): somam
        QHash<QString, std::array<int, 5>> votosDe; for (auto x = notas.begin(); x != notas.end(); ++x) { auto &v = votosDe[chave(x.key())]; const QJsonObject o = x.value().toObject(); for (int e = 1; e <= 5; ++e) v[size_t(e - 1)] += o.value(QStringLiteral("star%1").arg(e)).toInt(); }
        auto grava = [&](Ficha &f) {
            const Texto t = textos.value(f.id); if (!t.nome.isEmpty()) f.nome = t.nome; if (!t.resumo.isEmpty()) { f.resumo = t.resumo; f.resumoIngles = false; } while (f.resumo.endsWith(QLatin1Char('.')) && !f.resumo.endsWith(QLatin1String(".."))) f.resumo.chop(1);
            auto [secao, sub] = lugar(f); int fora = f.debian || f.adulto || f.cats.contains(QStringLiteral("Adult")) ? 1 : 0; if (t.marcas == QLatin1String("fora")) fora = 1; else if (t.marcas.contains(QLatin1Char(':'))) { secao = t.marcas.section(QLatin1Char(':'), 0, 0); sub = t.marcas.section(QLatin1Char(':'), 1); }
            const std::array<int, 5> n = votosDe.value(chave(f.id)); double soma = 0; int votos = 0; for (int e = 1; e <= 5; ++e) { const int v = n[size_t(e - 1)]; soma += v * e; votos += v; }
            const int id = ++total; int k = 0; auto por = [&](const QVariant &v) { i.bindValue(k++, v); };
            por(id); por(f.id); por(int(f.debian)); por(f.nome); por(f.resumo); por(int(f.ingles) | int(f.resumoIngles) << 1); por(f.descricao); por(f.autor); por(livre(f)); por(f.licenca); por(secao); por(sub); por(f.icone); por(QString::fromUtf8(QJsonDocument(f.telas).toJson(QJsonDocument::Compact))); por(f.versao); por(f.data > 1 ? f.data : 0); por(f.novidades); por(f.sitio); por(f.doar); por(f.pt); por(f.dinheiro); por(f.desktop); por(f.ref); por(f.base); por(pop.value(f.id).toInt()); por(votos ? soma / votos : 0.); por(votos); por(fora); por(int(f.verificado));
            if (f.debian && !doDebian.contains(f.ref)) doDebian << f.ref;
            if (!i.exec()) qWarning() << f.id << i.lastError().text();
            b.bindValue(0, id); b.bindValue(1, f.nome == f.nomeOriginal ? f.nome : QString(f.nome + QLatin1Char(' ') + f.nomeOriginal)); b.bindValue(2, QString(t.palavras + QLatin1Char(' ') + (secao == QLatin1String("jogos") ? QStringLiteral("jogo game ") : QString()) + (fora ? QString() : sub) + f.palavras + QLatin1Char(' ') + f.id.section(QLatin1Char('.'), -1))); b.bindValue(3, f.resumo); b.bindValue(4, f.descricao.left(1500)); if (!b.exec()) qWarning() << b.lastError().text();
            for (const QString &x : std::as_const(f.tipos)) { m.bindValue(0, x); m.bindValue(1, id); m.exec(); }
            ids.insert(chave(f.id)); nomes.insert(f.nome.toLower()); if (!f.nomeOriginal.isEmpty()) nomes.insert(f.nomeOriginal.toLower());
        };
        QString fl = a.value(QStringLiteral("flathub")); if (!QFile::exists(fl) && fl.endsWith(QLatin1String(".gz")) && QFile::exists(fl.chopped(3))) fl.chop(3);      // o flatpak pode guardar só o arquivo aberto
        fprintf(stderr, "Flathub: %s (%lld bytes)\n", qPrintable(QFileInfo(fl).canonicalFilePath()), QFileInfo(fl).size()); if (QFile::exists(fl)) { Descompactado d(fl); QXmlStreamReader x(&d); if (x.readNextStartElement()) while (x.readNextStartElement()) { if (x.name() != QLatin1String("component")) { x.skipCurrentElement(); continue; } Ficha f; if (componenteXml(x, f) && !ids.contains(chave(f.id))) grava(f); } if (x.hasError()) { qCritical() << "Flathub:" << x.errorString() << x.lineNumber(); return 1; } }
        QStringList yml; for (const QString &p : a.value(QStringLiteral("debian")).split(QLatin1Char(':'), Qt::SkipEmptyParts)) { if (QFileInfo(p).isFile()) { yml << p; continue; } const QStringList l = QDir(p).entryList({QStringLiteral("*.yml.gz"), QStringLiteral("*Components-amd64.yml")}, QDir::Files); for (const QString &n : l) yml << p + QLatin1Char('/') + n; if (!yml.isEmpty()) break; }
        // sem a lista do Debian no disco (o sistema recém-instalado ainda não procurou atualizações): valem os do catálogo que veio com ele
        const QString veio = base + QStringLiteral("catalogo.db"); if (yml.isEmpty() && QFile::exists(veio) && QFileInfo(veio) != QFileInfo(saida)) {
            { QSqlDatabase v = QSqlDatabase::addDatabase(QStringLiteral("QSQLITE"), QStringLiteral("veio")); v.setDatabaseName(veio); v.setConnectOptions(QStringLiteral("QSQLITE_OPEN_READONLY")); if (v.open()) { QSqlQuery r(v), t(v); r.exec(QStringLiteral("SELECT id,nome,resumo,ingles,descricao,autor,licenca,icone,telas,versao,data,novidades,sitio,doar,pt,dinheiro,desktop,ref,livre,n FROM app WHERE debian=1")); while (r.next()) { Ficha f; f.debian = true; int c = 0; auto s = [&] { return r.value(c++).toString(); }; f.id = s(); f.nome = s(); f.resumo = s(); { const int e = r.value(c++).toInt(); f.ingles = e & 1; f.resumoIngles = e & 2; } f.descricao = s(); f.autor = s(); f.licenca = s(); f.icone = s(); f.telas = QJsonDocument::fromJson(s().toUtf8()).array(); f.versao = s(); f.data = r.value(c++).toLongLong(); f.novidades = s(); f.sitio = s(); f.doar = s(); f.pt = r.value(c++).toInt(); f.dinheiro = r.value(c++).toInt(); f.desktop = s(); f.ref = s(); f.livre = r.value(c++).toInt(); t.exec(QStringLiteral("SELECT mime FROM tipo WHERE n=%1").arg(r.value(c).toInt())); while (t.next()) f.tipos << t.value(0).toString(); if (!ids.contains(chave(f.id)) && !nomes.contains(f.nome.toLower())) { grava(f); ++deb; } } t.exec(QStringLiteral("SELECT ref,baixa,ocupa FROM pacote")); while (t.next()) tamanhos.insert(t.value(0).toString(), {t.value(1).toLongLong(), t.value(2).toLongLong()}); } } QSqlDatabase::removeDatabase(QStringLiteral("veio"));
        }
        for (const QString &c : std::as_const(yml)) {
            gzFile g = gzopen(QFile::encodeName(c).constData(), "rb"); if (!g) continue; yaml_parser_t p; yaml_parser_initialize(&p); yaml_parser_set_input(&p, [](void *d, unsigned char *buf, size_t n, size_t *lidos) { const int l = gzread(static_cast<gzFile>(d), buf, unsigned(n)); *lidos = l > 0 ? size_t(l) : 0; return l >= 0 ? 1 : 0; }, g);
            QString media, origem; yaml_event_t e; bool fim = false; while (!fim && yaml_parser_parse(&p, &e)) { if (e.type == YAML_STREAM_END_EVENT) { fim = true; yaml_event_delete(&e); } else if (e.type == YAML_MAPPING_START_EVENT) { const QVariantMap m = arvore(&p, e).toMap(); if (m.contains(QStringLiteral("MediaBaseUrl"))) { media = m.value(QStringLiteral("MediaBaseUrl")).toString(); origem = m.value(QStringLiteral("Origin")).toString(); continue; } Ficha f; if (componenteYaml(m, media, origem, f) && !ids.contains(chave(f.id)) && !nomes.contains(f.nome.toLower()) && !nomes.contains(f.nomeOriginal.toLower())) { grava(f); ++deb; } } else yaml_event_delete(&e); }
            if (!fim) qWarning() << "Debian:" << c << p.problem; yaml_parser_delete(&p); gzclose(g);
        }
        // quanto cada pacote do Debian baixa e ocupa: as listas do apt dizem (na ISO elas são apagadas depois, por isso fica no catálogo)
        for (qsizetype de = 0; de < doDebian.size(); de += 400) {
            QProcess apt; apt.start(QStringLiteral("apt-cache"), QStringList{QStringLiteral("show"), QStringLiteral("--no-all-versions")} + doDebian.mid(de, 400)); if (!apt.waitForFinished(60000)) { apt.kill(); apt.waitForFinished(2000); break; }
            QString ref; for (const QByteArray &l : apt.readAllStandardOutput().split('\n')) { if (l.startsWith("Package: ")) ref = QString::fromUtf8(l.mid(9).trimmed()); else if (l.startsWith("Size: ")) tamanhos[ref].first = l.mid(6).trimmed().toLongLong(); else if (l.startsWith("Installed-Size: ")) tamanhos[ref].second = l.mid(16).trimmed().toLongLong() * 1024; }
        }
        q.prepare(QStringLiteral("INSERT OR IGNORE INTO pacote VALUES(?,?,?)")); int medidos = 0; for (const QString &x : std::as_const(doDebian)) if (const auto t = tamanhos.value(x); t.second > 0) { q.bindValue(0, x); q.bindValue(1, t.first); q.bindValue(2, t.second); if (q.exec()) ++medidos; }
        fprintf(stderr, "Tamanho de %d dos %lld pacotes do Debian\n", medidos, static_cast<long long>(doDebian.size()));
        q.prepare(QStringLiteral("INSERT INTO meta VALUES(?,?)")); auto meta = [&](const char *k, const QVariant &v) { q.bindValue(0, QLatin1String(k)); q.bindValue(1, v); q.exec(); };
        meta("versao", 1); meta("flathub", QFileInfo(QFileInfo(fl).canonicalFilePath()).dir().dirName()); meta("feito", QDateTime::currentSecsSinceEpoch()); meta("apps", total - deb); meta("debian", deb);
        for (const char *s : {"CREATE UNIQUE INDEX app_id ON app(id)", "CREATE INDEX app_lista ON app(fora, secao, sub, pop DESC)", "CREATE INDEX app_pop ON app(fora, pop DESC)", "CREATE INDEX app_desktop ON app(desktop)", "CREATE INDEX tipo_mime ON tipo(mime)", "INSERT INTO busca(busca) VALUES('optimize')"}) if (!q.exec(QLatin1String(s))) qWarning() << s << q.lastError().text();
        if (!db.commit()) { qCritical() << db.lastError().text(); return 1; } q.exec(QStringLiteral("VACUUM")); db.close();
    }
    QSqlDatabase::removeDatabase(QSqlDatabase::defaultConnection);
    if (total - deb < 100) { qCritical("catálogo do Flathub vazio (%d)", total - deb); QFile::remove(tmp); return 1; }
    QFile::remove(saida); if (!QFile::rename(tmp, saida)) return 1; printf("%d apps do Flathub e %d do Debian em %s (%lld KB)\n", total - deb, deb, qPrintable(saida), QFileInfo(saida).size() / 1024); return 0;
}
