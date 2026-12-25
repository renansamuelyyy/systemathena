#include "acervo.h"
#include "capas.h"
#include "tocador.h"
#include <QCollator>
#include <QCoreApplication>
#include <QCryptographicHash>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDataStream>
#include <QDateTime>
#include <QDesktopServices>
#include <QDir>
#include <QDirIterator>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QPointer>
#include <QProcess>
#include <QRegularExpression>
#include <QSaveFile>
#include <QSettings>
#include <QStandardPaths>
#include <QThreadPool>
#include <taglib/fileref.h>
#include <taglib/tag.h>
#include <taglib/tpropertymap.h>
#include <algorithm>

static QString q(const char *t) { return QString::fromUtf8(t); }
static QString de(const TagLib::String &s) { return QString::fromUtf8(s.toCString(true)).simplified(); }
static QString semAcento(const QString &t) { QString r; r.reserve(t.size()); for (const QChar c : t.normalized(QString::NormalizationForm_D)) if (c.category() != QChar::Mark_NonSpacing) r += c.toLower(); return r; }
static QString curto(const QString &t) { return QString::fromLatin1(QCryptographicHash::hash(t.toUtf8(), QCryptographicHash::Sha1).toHex().left(16)); }
static const QCollator &ordemDeNomes() { static const QCollator c = [] { QCollator x(QLocale(QLocale::Portuguese, QLocale::Brazil)); x.setNumericMode(true); x.setCaseSensitivity(Qt::CaseInsensitive); x.setIgnorePunctuation(true); return x; }(); return c; }

QString Acervo::raiz() { return QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + q("/athena/musica"); }
QString Acervo::pastaPadrao() { return QStandardPaths::writableLocation(QStandardPaths::MusicLocation); }
bool Acervo::ehMusica(const QString &n)
{
    static const QSet<QString> e{q("mp3"), q("flac"), q("ogg"), q("oga"), q("opus"), q("m4a"), q("aac"), q("wav"), q("wma"), q("aif"), q("aiff"), q("ape"), q("wv"), q("mpc"), q("mka"), q("alac"), q("dsf"), q("m4b"), q("spx"), q("tta")};
    return e.contains(n.section(QLatin1Char('.'), -1).toLower());
}
QString Acervo::chaveDaCapa(const Faixa &f) { return f.chave.isEmpty() ? q("f") + curto(f.caminho) : f.chave; }

Acervo::Acervo(QObject *pai) : QObject(pai)
{
    QDir().mkpath(raiz() + q("/listas"));
    m_esperar.setSingleShot(true); m_esperar.setInterval(2500); connect(&m_esperar, &QTimer::timeout, this, &Acervo::ler);
    m_salvar.setSingleShot(true); m_salvar.setInterval(1500); connect(&m_salvar, &QTimer::timeout, this, &Acervo::guardarDados);
    m_andamento.setInterval(300); connect(&m_andamento, &QTimer::timeout, this, &Acervo::lendoMudou);
    connect(&m_vigia, &QFileSystemWatcher::directoryChanged, this, [this] { m_esperar.start(); });
    carregar(); lerListas();
    QTimer::singleShot(400, this, &Acervo::ler);
}
Acervo::~Acervo() { m_parar = true; if (m_salvar.isActive()) guardarDados(); QThreadPool::globalInstance()->waitForDone(3000); }

// ─── ler as pastas
Faixa Acervo::lerArquivo(const QString &c, qint64 mexida, qint64 tamanho)
{
    Faixa f; f.caminho = c; f.mexida = mexida; f.tamanho = tamanho;
    const TagLib::FileRef r(QFile::encodeName(c).constData(), true, TagLib::AudioProperties::Fast);
    if (!r.isNull()) {
        if (const auto *t = r.tag()) { f.titulo = de(t->title()); f.artista = de(t->artist()); f.album = de(t->album()); f.genero = de(t->genre()); f.ano = int(t->year()); f.numero = int(t->track()); }
        if (const auto *a = r.audioProperties()) f.segundos = a->lengthInSeconds();
        const auto p = r.properties(); const auto um = [&](const char *k) { return p.contains(k) && !p[k].isEmpty() ? de(p[k].front()) : QString(); };
        f.artistaAlbum = um("ALBUMARTIST"); f.disco = um("DISCNUMBER").section(QLatin1Char('/'), 0, 0).toInt();
        if (p.contains("ARTIST") && p["ARTIST"].size() > 1) { QStringList l; for (const auto &x : p["ARTIST"]) l << de(x); f.artista = l.join(q(", ")); }
    }
    if (f.titulo.isEmpty()) {
        // sem etiqueta: "01 - Artista - Nome.mp3" ou "Nome.mp3"
        QString n = QFileInfo(c).completeBaseName().replace(QLatin1Char('_'), QLatin1Char(' ')).simplified(); static const QRegularExpression num(QStringLiteral("^(\\d{1,3})\\s*[-.) ]\\s*(?=\\D)"));
        if (const auto m = num.match(n); m.hasMatch()) { if (!f.numero) f.numero = m.captured(1).toInt(); n = n.mid(m.capturedEnd()); }
        if (f.artista.isEmpty() && n.contains(q(" - "))) { f.artista = n.section(q(" - "), 0, 0).trimmed(); n = n.section(q(" - "), 1).trimmed(); }
        f.titulo = n;
    }
    const QString dono = f.artistaAlbum.isEmpty() ? f.artista : f.artistaAlbum;
    // o álbum é o nome + o artista do álbum; sem artista do álbum, a pasta (as coletâneas não se espalham)
    if (!f.album.isEmpty()) f.chave = curto(semAcento(f.album) + QLatin1Char('|') + (f.artistaAlbum.isEmpty() ? QFileInfo(c).absolutePath() : semAcento(dono)));
    return f;
}
void Acervo::ler()
{
    if (m_lendo) { m_deNovo = true; return; }
    m_lendo = true; m_lidas = 0; m_andamento.start(); Q_EMIT lendoMudou();
    QHash<QString, QPair<qint64, qint64>> tenho; for (const Faixa &f : std::as_const(m_f)) if (!f.fora) tenho.insert(f.caminho, {f.mexida, f.tamanho});
    const QStringList pastas = m_pastas; QPointer<Acervo> eu(this); auto *parar = &m_parar; auto *lidas = &m_lidas;
    QThreadPool::globalInstance()->start([=] {
        QList<Faixa> novas; QSet<QString> existem; QStringList dirs;
        for (const QString &p : pastas) {
            if (!QFileInfo(p).isDir()) continue;
            dirs << p; QDirIterator it(p, QDir::Files | QDir::Dirs | QDir::NoDotAndDotDot, QDirIterator::Subdirectories | QDirIterator::FollowSymlinks);
            while (it.hasNext()) {
                if (*parar) return;
                const QFileInfo i = it.nextFileInfo(); if (i.isDir()) { if (dirs.size() < 3000) dirs << i.filePath(); continue; }
                if (!ehMusica(i.fileName()) || i.size() < 1024) continue;
                const QString c = i.absoluteFilePath(); if (existem.contains(c)) continue; existem.insert(c);
                const qint64 m = i.lastModified().toSecsSinceEpoch(); const auto v = tenho.constFind(c); if (v != tenho.cend() && v->first == m && v->second == i.size()) continue;
                Faixa f = lerArquivo(c, m, i.size()); f.chegou = m; novas << f; ++*lidas;
            }
        }
        QMetaObject::invokeMethod(qApp, [=] { if (eu) eu->juntar(novas, existem, dirs); }, Qt::QueuedConnection);
    });
}
void Acervo::juntar(const QList<Faixa> &novas, const QSet<QString> &existem, const QStringList &dirs)
{
    const qint64 agora = QDateTime::currentSecsSinceEpoch(); QStringList foram; QList<int> perdidas;
    // uma pasta que sumiu inteira (pendrive tirado, disco desligado) não apaga as curtidas nem as listas
    // (o número de cada música não muda enquanto o app está aberto: a fila usa ele. Quem sumiu só deixa de aparecer)
    for (int i = 0; i < m_f.size(); ++i) if (!m_f[i].fora && !existem.contains(m_f[i].caminho)) { perdidas << i; foram << m_f[i].caminho; m_f[i].fora = true; }
    bool listas = false;
    for (Faixa f : novas) {
        Capas::esquecer(chaveDaCapa(f));        // o arquivo mudou: a capa pode ser outra
        if (const auto v = m_por.constFind(f.caminho); v != m_por.cend()) { Faixa &a = m_f[*v]; f.chegou = a.fora ? agora : a.chegou; f.vezes = a.vezes; f.ouvida = a.ouvida; a = f; continue; }
        f.chegou = m_primeira ? f.mexida : agora;
        // o mesmo arquivo com outro nome ou em outra pasta: leva junto as curtidas e as listas
        bool mudouDeLugar = false;
        for (qsizetype i = 0; i < perdidas.size(); ++i) if (const Faixa a = m_f[perdidas[i]]; a.tamanho == f.tamanho && a.segundos == f.segundos && a.titulo == f.titulo && a.artista == f.artista) {
            f.chegou = a.chegou; f.vezes = a.vezes; f.ouvida = a.ouvida; if (const auto k = m_curtidas.indexOf(a.caminho); k >= 0) m_curtidas[k] = f.caminho;
            for (Lista &l : m_listas) { bool m = false; for (QString &c : l.caminhos) if (c == a.caminho) { c = f.caminho; m = true; } if (m) { gravarLista(l); listas = true; } }
            foram.removeAll(a.caminho); m_por.remove(a.caminho); m_por.insert(f.caminho, perdidas[i]); m_f[perdidas[i]] = f; perdidas.removeAt(i); mudouDeLugar = true; break;
        }
        if (mudouDeLugar) continue;
        m_por.insert(f.caminho, int(m_f.size())); m_f << f;
    }
    const bool mudouAlgo = !novas.isEmpty() || !foram.isEmpty();
    if (!m_vigia.directories().isEmpty()) m_vigia.removePaths(m_vigia.directories()); if (!dirs.isEmpty()) m_vigia.addPaths(dirs);
    m_lendo = false; m_andamento.stop(); m_primeira = false; Q_EMIT lendoMudou();
    if (mudouAlgo || m_versao == 0) { arrumar(); guardar(); ++m_versao; if (!foram.isEmpty()) Q_EMIT sumiu(foram); Q_EMIT mudou(); if (listas) Q_EMIT listasMudaram(); }
    if (m_deNovo) { m_deNovo = false; m_esperar.start(); }
}
void Acervo::arrumar()
{
    QMutexLocker trava(&m_travaCapas); m_albuns.clear(); m_artistas.clear(); m_capas.clear(); m_total = 0; const QSet<QString> cur(m_curtidas.cbegin(), m_curtidas.cend());
    static const QRegularExpression feat(QStringLiteral("\\s*[(\\[]?\\s*(feat|ft|part|com participação de)\\.?\\s.*$"), QRegularExpression::CaseInsensitiveOption);
    for (int i = 0; i < m_f.size(); ++i) {
        Faixa &f = m_f[i]; f.curtida = cur.contains(f.caminho); m_capas.insert(chaveDaCapa(f), f.caminho); if (f.fora) continue;
        ++m_total; QString dono = f.artistaAlbum.isEmpty() ? QString(f.artista).remove(feat) : f.artistaAlbum; if (dono.isEmpty()) dono = q("Artista desconhecido"); m_artistas[dono] << i;
        if (f.chave.isEmpty()) continue;
        Album &a = m_albuns[f.chave]; if (a.chave.isEmpty()) { a.chave = f.chave; a.nome = f.album; a.artista = dono; } else if (a.artista != dono) a.artista = f.artistaAlbum.isEmpty() ? q("Vários artistas") : a.artista;
        a.ano = qMax(a.ano, f.ano); a.chegou = qMax(a.chegou, f.chegou); a.ouvido = qMax(a.ouvido, f.ouvida); a.faixas << i;
    }
    for (Album &a : m_albuns) std::sort(a.faixas.begin(), a.faixas.end(), [this](int x, int y) { const Faixa &a = m_f[x], &b = m_f[y]; return a.disco != b.disco ? a.disco < b.disco : a.numero != b.numero ? a.numero < b.numero : ordemDeNomes().compare(a.titulo, b.titulo) < 0; });
}

// ─── guardar
static constexpr quint32 VERSAO = 0x41544d32;
void Acervo::guardar() const
{
    QSaveFile a(raiz() + q("/acervo.dat")); if (!a.open(QIODevice::WriteOnly)) return;
    QDataStream s(&a); s.setVersion(QDataStream::Qt_6_0); int n = 0; for (const Faixa &f : m_f) n += !f.fora; s << VERSAO << n;
    for (const Faixa &f : m_f) if (!f.fora) s << f.caminho << f.titulo << f.artista << f.artistaAlbum << f.album << f.genero << f.chave << f.ano << f.numero << f.disco << f.segundos << f.vezes << f.mexida << f.tamanho << f.chegou << f.ouvida;
    a.commit();
}
void Acervo::guardarDados() const
{
    guardar(); QSaveFile a(raiz() + q("/dados.json")); if (!a.open(QIODevice::WriteOnly)) return;
    a.write(QJsonDocument(QJsonObject{{q("pastas"), QJsonArray::fromStringList(m_pastas)}, {q("curtidas"), QJsonArray::fromStringList(m_curtidas)}, {q("ultimo"), QJsonObject::fromVariantMap(m_ultimo)}}).toJson()); a.commit();
}
void Acervo::carregar()
{
    QFile a(raiz() + q("/dados.json")); const QJsonObject o = a.open(QIODevice::ReadOnly) ? QJsonDocument::fromJson(a.readAll()).object() : QJsonObject();
    for (const auto &x : o[q("pastas")].toArray()) m_pastas << x.toString(); for (const auto &x : o[q("curtidas")].toArray()) m_curtidas << x.toString(); m_ultimo = o[q("ultimo")].toObject().toVariantMap();
    if (m_pastas.isEmpty()) {
        m_primeira = true; m_pastas << pastaPadrao();
        // as pastas que o tocador antigo (o do KDE) conhecia
        QSettings e(QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + q("/elisarc"), QSettings::IniFormat); for (const QString &k : {q("ElisaFileIndexer/RootPath"), q("ElisaFileIndexer/RootPath[$e]")}) for (QString p : e.value(k).toStringList()) { p.replace(q("$HOME"), QDir::homePath()); while (p.size() > 1 && p.endsWith(QLatin1Char('/'))) p.chop(1); if (QFileInfo(p).isDir() && !m_pastas.contains(p)) m_pastas << p; }
    }
    QFile f(raiz() + q("/acervo.dat")); if (f.open(QIODevice::ReadOnly)) {
        QDataStream s(&f); s.setVersion(QDataStream::Qt_6_0); quint32 v; int n; s >> v >> n;
        if (v == VERSAO) for (int i = 0; i < n && s.status() == QDataStream::Ok; ++i) { Faixa t; s >> t.caminho >> t.titulo >> t.artista >> t.artistaAlbum >> t.album >> t.genero >> t.chave >> t.ano >> t.numero >> t.disco >> t.segundos >> t.vezes >> t.mexida >> t.tamanho >> t.chegou >> t.ouvida; if (s.status() == QDataStream::Ok) { m_por.insert(t.caminho, int(m_f.size())); m_f << t; } }
    }
    if (!m_f.isEmpty()) { arrumar(); m_versao = 1; }
}

// ─── o que as telas mostram
int Acervo::idOuFora(const QString &c)
{
    const QFileInfo i(c); const QString p = i.absoluteFilePath(); if (const int id = idDe(p); id >= 0) return id; if (!i.isFile()) return -1;
    Faixa f = lerArquivo(p, i.lastModified().toSecsSinceEpoch(), i.size()); f.fora = true; f.curtida = m_curtidas.contains(p); m_por.insert(p, int(m_f.size())); m_f << f; { QMutexLocker l(&m_travaCapas); m_capas.insert(chaveDaCapa(f), p); } return int(m_f.size()) - 1;
}
QVariantMap Acervo::mapa(int id) const
{
    const Faixa *f = faixa(id); if (!f) return {};
    return {{q("id"), id}, {q("titulo"), f->titulo}, {q("artista"), f->artista.isEmpty() ? q("Artista desconhecido") : f->artista}, {q("dono"), f->artistaAlbum.isEmpty() ? f->artista : f->artistaAlbum}, {q("album"), f->album}, {q("chave"), f->chave}, {q("capa"), chaveDaCapa(*f)}, {q("ano"), f->ano}, {q("numero"), f->numero}, {q("genero"), f->genero},
            {q("segundos"), f->segundos}, {q("caminho"), f->caminho}, {q("curtida"), f->curtida}, {q("vezes"), f->vezes}, {q("fora"), f->fora}};
}
QVariantMap Acervo::mapaAlbum(const Album &a) const { return {{q("chave"), a.chave}, {q("capa"), a.chave}, {q("nome"), a.nome}, {q("artista"), a.artista}, {q("ano"), a.ano}, {q("quantas"), int(a.faixas.size())}, {q("sub"), a.artista + (a.ano ? q(", ") + QString::number(a.ano) : QString())}}; }
QVariantMap Acervo::album(const QString &c) const { return m_albuns.contains(c) ? mapaAlbum(m_albuns.value(c)) : QVariantMap(); }
QVariantList Acervo::albuns(const QString &ordem, const QString &artista, int quantos) const
{
    QList<const Album *> l; for (const Album &a : m_albuns) { if (!artista.isEmpty() && a.artista != artista && std::none_of(a.faixas.cbegin(), a.faixas.cend(), [&](int i) { return m_f[i].artistaAlbum == artista || m_f[i].artista == artista; })) continue; if (ordem == q("ouvidos") && !a.ouvido) continue; l << &a; }
    const auto &c = ordemDeNomes(); const auto nome = [&](const Album *a, const Album *b) { const int x = c.compare(a->nome, b->nome); return x ? x < 0 : a->chave < b->chave; };
    std::sort(l.begin(), l.end(), [&](const Album *a, const Album *b) {
        if (ordem == q("chegaram") && a->chegou != b->chegou) return a->chegou > b->chegou;
        if (ordem == q("ouvidos") && a->ouvido != b->ouvido) return a->ouvido > b->ouvido;
        if (ordem == q("ano") && a->ano != b->ano) return a->ano > b->ano;
        if (ordem == q("artista")) if (const int x = c.compare(a->artista, b->artista); x) return x < 0;
        return nome(a, b);
    });
    if (quantos > 0 && l.size() > quantos) l.resize(quantos);
    QVariantList r; for (const Album *a : std::as_const(l)) r << mapaAlbum(*a); return r;
}
static QString quantasMusicas(qsizetype n) { return n == 1 ? q("1 música") : QLocale(QLocale::Portuguese, QLocale::Brazil).toString(n) + q(" músicas"); }
QVariantList Acervo::artistas() const
{
    QStringList l = m_artistas.keys(); std::sort(l.begin(), l.end(), [](const QString &a, const QString &b) { return ordemDeNomes().compare(a, b) < 0; });
    QVariantList r; for (const QString &n : std::as_const(l)) { const auto f = m_artistas.value(n); int melhor = f.first(); for (int i : f) if (!m_f[i].chave.isEmpty() && (m_f[melhor].chave.isEmpty() || m_f[i].vezes > m_f[melhor].vezes)) melhor = i; r << QVariantMap{{q("nome"), n}, {q("capa"), chaveDaCapa(m_f[melhor])}, {q("sub"), quantasMusicas(f.size())}}; }
    return r;
}
QVariantMap Acervo::buscar(const QString &t) const
{
    const QStringList p = semAcento(t).split(QLatin1Char(' '), Qt::SkipEmptyParts); if (p.isEmpty()) return {};
    const auto tem = [&](const QString &x) { const QString s = semAcento(x); for (const QString &y : p) if (!s.contains(y)) return false; return true; };
    QVariantList al, ar; for (const auto &a : albuns()) if (tem(a.toMap()[q("nome")].toString() + QLatin1Char(' ') + a.toMap()[q("artista")].toString()) && al.size() < 12) al << a;
    for (const auto &a : artistas()) if (tem(a.toMap()[q("nome")].toString()) && ar.size() < 12) ar << a; return {{q("albuns"), al}, {q("artistas"), ar}};
}
QList<int> Acervo::origem(const QString &o) const
{
    QList<int> r; const QString t = o.section(QLatin1Char(':'), 0, 0), v = o.section(QLatin1Char(':'), 1);
    if (t == q("todas")) { for (int i = 0; i < m_f.size(); ++i) if (!m_f[i].fora) r << i; }
    else if (t == q("album")) r = m_albuns.value(v).faixas;
    else if (t == q("artista")) { r = m_artistas.value(v); std::sort(r.begin(), r.end(), [this](int x, int y) { const Faixa &a = m_f[x], &b = m_f[y]; return a.ano != b.ano ? a.ano > b.ano : a.chave != b.chave ? a.chave < b.chave : a.disco != b.disco ? a.disco < b.disco : a.numero < b.numero; }); }
    else if (t == q("curtidas")) { for (auto it = m_curtidas.crbegin(); it != m_curtidas.crend(); ++it) if (const int i = idDe(*it); i >= 0) r << i; }
    else if (t == q("lista")) { if (const Lista *l = lista(v)) for (const QString &c : l->caminhos) if (const int i = idDe(c); i >= 0) r << i; }
    else if (t == q("pasta")) { for (int i = 0; i < m_f.size(); ++i) if (!m_f[i].fora && QFileInfo(m_f[i].caminho).absolutePath() == v) r << i; std::sort(r.begin(), r.end(), [this](int a, int b) { return ordemDeNomes().compare(QFileInfo(m_f[a].caminho).fileName(), QFileInfo(m_f[b].caminho).fileName()) < 0; }); }
    else if (t == q("tudoEm")) { for (int i = 0; i < m_f.size(); ++i) if (!m_f[i].fora && m_f[i].caminho.startsWith(v + QLatin1Char('/'))) r << i; std::sort(r.begin(), r.end(), [this](int a, int b) { return ordemDeNomes().compare(m_f[a].caminho, m_f[b].caminho) < 0; }); }
    else if (t == q("ouvidas")) { for (int i = 0; i < m_f.size(); ++i) if (!m_f[i].fora && m_f[i].vezes > 0) r << i; std::sort(r.begin(), r.end(), [this](int a, int b) { return m_f[a].vezes != m_f[b].vezes ? m_f[a].vezes > m_f[b].vezes : m_f[a].ouvida > m_f[b].ouvida; }); }
    else if (t == q("busca")) {
        const QStringList p = semAcento(v).split(QLatin1Char(' '), Qt::SkipEmptyParts); if (p.isEmpty()) return r; QList<QPair<int, int>> l;
        for (int i = 0; i < m_f.size(); ++i) { const Faixa &f = m_f[i]; if (f.fora) continue; const QString ti = semAcento(f.titulo), tudo = ti + QLatin1Char('\n') + semAcento(f.artista + QLatin1Char('\n') + f.album + QLatin1Char('\n') + f.artistaAlbum); bool ok = true; for (const QString &y : p) ok = ok && tudo.contains(y); if (ok) l << qMakePair(ti.startsWith(p.first()) ? 0 : ti.contains(p.first()) ? 1 : 2, i); }
        std::stable_sort(l.begin(), l.end(), [](const auto &a, const auto &b) { return a.first < b.first; }); for (const auto &x : l) r << x.second;
    }
    return r;
}
QString Acervo::capaDe(const QString &o) const { if (o.startsWith(q("album:"))) return o.mid(6); const auto l = origem(o); return l.isEmpty() ? QString() : chaveDaCapa(m_f[l.first()]); }
QString Acervo::tempo(const QString &o) const
{
    const auto l = origem(o); qint64 s = 0; for (int i : l) s += m_f[i].segundos; const qint64 m = (s + 30) / 60, h = m / 60;
    return quantasMusicas(l.size()) + (s < 30 ? QString() : h ? (h == 1 ? q(", 1 hora") : q(", %1 horas").arg(h)) + (h < 10 && m % 60 ? q(" e %1 min").arg(m % 60) : QString()) : m == 1 ? q(", 1 minuto") : q(", %1 minutos").arg(m));
}
QString Acervo::caminhoDaCapa(const QString &c) const { QMutexLocker l(&m_travaCapas); return m_capas.value(c); }      // chamada de outros fios
QColor Acervo::corDaCapa(const QString &c) const { return Capas::cor(c); }
void Acervo::tocou(int id, const QString &o)
{
    if (id < 0 || id >= m_f.size()) return; Faixa &f = m_f[id]; f.ouvida = QDateTime::currentSecsSinceEpoch(); ++f.vezes; if (m_albuns.contains(f.chave)) m_albuns[f.chave].ouvido = f.ouvida;
    m_ultimo = {{q("origem"), o}, {q("caminho"), f.caminho}}; m_salvar.start(); ++m_versao; Q_EMIT mudou();
}
QVariantMap Acervo::continuar() const
{
    QString o = m_ultimo.value(q("origem")).toString(); const int id = idDe(m_ultimo.value(q("caminho")).toString()); const Faixa *f = faixa(id);
    if (f && !(o.startsWith(q("lista:")) || o == q("curtidas") || o.startsWith(q("album:")))) o = f->chave.isEmpty() ? QString() : q("album:") + f->chave;       // de "todas as músicas", o que se continua é o álbum dela
    QVariantMap r{{q("parou"), true}, {q("id"), id}};
    if (o.startsWith(q("lista:")) && lista(o.mid(6)) && !origem(o).isEmpty()) { r[q("nome")] = o.mid(6); r[q("sub")] = tempo(o); }
    else if (o == q("curtidas") && !m_curtidas.isEmpty()) { r[q("nome")] = q("Curtidas"); r[q("sub")] = tempo(o); }
    else if (o.startsWith(q("album:")) && m_albuns.contains(o.mid(6))) { const QVariantMap a = album(o.mid(6)); r[q("nome")] = a[q("nome")]; r[q("sub")] = a[q("sub")]; }
    else {
        // ainda não ouviu nada: um dos que chegaram há pouco
        const auto l = albuns(q("chegaram"), {}, 1); if (l.isEmpty()) return m_total ? QVariantMap{{q("parou"), false}, {q("id"), -1}, {q("nome"), q("Todas as músicas")}, {q("sub"), tempo(q("todas"))}, {q("origem"), q("todas")}, {q("capa"), capaDe(q("todas"))}} : QVariantMap();
        const auto a = l.first().toMap(); return {{q("parou"), false}, {q("id"), -1}, {q("nome"), a[q("nome")]}, {q("sub"), a[q("sub")]}, {q("origem"), QString(q("album:") + a[q("chave")].toString())}, {q("capa"), a[q("chave")]}};
    }
    r[q("origem")] = o; r[q("capa")] = o.startsWith(q("album:")) || !f ? capaDe(o) : chaveDaCapa(*f); return r;
}
QVariantMap Acervo::pasta(const QString &c) const
{
    // sem caminho: as pastas escolhidas (se é uma só, já abre nela)
    QString p = c; if (p.isEmpty() && m_pastas.size() == 1) p = m_pastas.first();
    QMap<QString, int> d; QVariantList dentro, mig;
    if (p.isEmpty()) { for (const QString &x : m_pastas) d[x] = 0; for (const Faixa &f : m_f) for (const QString &x : m_pastas) if (!f.fora && f.caminho.startsWith(x + QLatin1Char('/'))) ++d[x]; }
    else for (const Faixa &f : m_f) if (!f.fora && f.caminho.startsWith(p + QLatin1Char('/'))) if (const QString r = f.caminho.mid(p.size() + 1); r.contains(QLatin1Char('/'))) ++d[p + QLatin1Char('/') + r.section(QLatin1Char('/'), 0, 0)];
    QStringList k = d.keys(); std::sort(k.begin(), k.end(), [](const QString &a, const QString &b) { return ordemDeNomes().compare(QFileInfo(a).fileName(), QFileInfo(b).fileName()) < 0; });
    for (const QString &x : std::as_const(k)) dentro << QVariantMap{{q("nome"), QFileInfo(x).fileName()}, {q("caminho"), x}, {q("sub"), quantasMusicas(d[x])}, {q("falta"), !QFileInfo(x).isDir()}};
    if (!p.isEmpty()) for (const QString &x : m_pastas) if (p == x || p.startsWith(x + QLatin1Char('/'))) { if (m_pastas.size() > 1) mig << QVariantMap{{q("nome"), q("Pastas")}, {q("caminho"), QString()}}; mig << QVariantMap{{q("nome"), QFileInfo(x).fileName()}, {q("caminho"), x}}; QString a = x; for (const QString &s : p.mid(x.size()).split(QLatin1Char('/'), Qt::SkipEmptyParts)) { a += QLatin1Char('/') + s; mig << QVariantMap{{q("nome"), s}, {q("caminho"), a}}; } break; }
    return {{q("caminho"), p}, {q("nome"), p.isEmpty() ? q("Pastas") : QFileInfo(p).fileName()}, {q("migalhas"), mig}, {q("dentro"), dentro}};
}

// ─── curtidas e listas (.m3u8, que qualquer tocador abre)
void Acervo::curtir(int id)
{
    if (id < 0 || id >= m_f.size()) return; Faixa &f = m_f[id]; f.curtida = !f.curtida; m_curtidas.removeAll(f.caminho); if (f.curtida) m_curtidas << f.caminho; guardarDados(); ++m_versao; Q_EMIT curtiu(id); Q_EMIT mudou();
}
QString Acervo::arquivoDaLista(const QString &n) { return raiz() + q("/listas/") + QString(n).replace(QLatin1Char('/'), QLatin1Char('-')) + q(".m3u8"); }
Acervo::Lista *Acervo::lista(const QString &n) { for (Lista &l : m_listas) if (l.nome == n) return &l; return nullptr; }
static QStringList lerM3u(const QString &arq)
{
    QFile f(arq); if (!f.open(QIODevice::ReadOnly) || f.size() > 32 * 1024 * 1024) return {}; const QByteArray d = f.readAll(); QString t = QString::fromUtf8(d); if (t.contains(QChar::ReplacementCharacter)) t = QString::fromLatin1(d);
    QStringList r; for (QString l : t.split(QLatin1Char('\n'))) { l = l.trimmed(); if (l.startsWith(QChar(0xFEFF))) l.remove(0, 1); if (l.isEmpty() || l.startsWith(QLatin1Char('#'))) continue; if (l.startsWith(q("file://"))) l = QUrl(l).toLocalFile(); else if (l.contains(q("://"))) continue; l.replace(QLatin1Char('\\'), QLatin1Char('/')); r << QDir::cleanPath(QFileInfo(arq).dir().absoluteFilePath(l)); } return r;
}
void Acervo::lerListas() { m_listas.clear(); for (const QFileInfo &f : QDir(raiz() + q("/listas")).entryInfoList({q("*.m3u8")}, QDir::Files, QDir::Name)) m_listas << Lista{f.completeBaseName(), lerM3u(f.absoluteFilePath())}; std::sort(m_listas.begin(), m_listas.end(), [](const Lista &a, const Lista &b) { return ordemDeNomes().compare(a.nome, b.nome) < 0; }); Q_EMIT listasMudaram(); }
bool Acervo::gravarLista(const Lista &l) const
{
    QSaveFile f(arquivoDaLista(l.nome)); if (!f.open(QIODevice::WriteOnly)) return false; QString t = q("#EXTM3U\n"); for (const QString &c : l.caminhos) { if (const Faixa *x = faixa(idDe(c))) t += q("#EXTINF:%1,%2 - %3\n").arg(x->segundos).arg(x->artista, x->titulo); t += c + QLatin1Char('\n'); } f.write(t.toUtf8()); return f.commit();
}
QVariantList Acervo::listas() const { QVariantList r; for (const Lista &l : m_listas) r << QVariantMap{{q("nome"), l.nome}, {q("quantas"), int(l.caminhos.size())}}; return r; }
QString Acervo::novaLista(const QString &nome, const QVariantList &ids)
{
    QString b = nome.simplified().replace(QLatin1Char('/'), QLatin1Char('-')); if (b.isEmpty()) b = q("Lista"); QString n = b; for (int i = 2; lista(n) || QFile::exists(arquivoDaLista(n)); ++i) n = b + QLatin1Char(' ') + QString::number(i);
    Lista l{n, {}}; for (const QVariant &i : ids) if (const Faixa *f = faixa(i.toInt())) l.caminhos << f->caminho; if (!gravarLista(l)) { Q_EMIT aviso(q("Não consegui guardar a lista"), false); return {}; } lerListas(); ++m_versao; Q_EMIT mudou(); return n;
}
void Acervo::porNaLista(const QString &nome, const QVariantList &ids)
{
    Lista *l = lista(nome); if (!l) return; int n = 0; for (const QVariant &i : ids) if (const Faixa *f = faixa(i.toInt()); f && !l->caminhos.contains(f->caminho)) { l->caminhos << f->caminho; ++n; }
    if (n) gravarLista(*l); ++m_versao; Q_EMIT listasMudaram(); Q_EMIT mudou(); Q_EMIT aviso(n == 0 ? q("Já está em ") + nome : n == 1 ? q("Posta em ") + nome : q("%1 músicas postas em ").arg(n) + nome, false);
}
void Acervo::tirarDaLista(const QString &nome, int linha)
{
    Lista *l = lista(nome); const auto ids = origem(q("lista:") + nome); if (!l || linha < 0 || linha >= ids.size()) return; l->caminhos.removeOne(m_f[ids[linha]].caminho); gravarLista(*l); ++m_versao; Q_EMIT listasMudaram(); Q_EMIT mudou();
}
void Acervo::moverNaLista(const QString &nome, int de, int para)
{
    Lista *l = lista(nome); const auto ids = origem(q("lista:") + nome); if (!l || de < 0 || para < 0 || de >= ids.size() || para >= ids.size() || de == para) return;
    const auto a = l->caminhos.indexOf(m_f[ids[de]].caminho), b = l->caminhos.indexOf(m_f[ids[para]].caminho); if (a < 0 || b < 0) return; l->caminhos.move(a, b); gravarLista(*l); ++m_versao; Q_EMIT mudou();
}
bool Acervo::mudarNomeDaLista(const QString &nome, const QString &novo0)
{
    const QString novo = novo0.simplified().replace(QLatin1Char('/'), QLatin1Char('-')); Lista *l = lista(nome); if (!l || novo.isEmpty() || (novo != nome && QFile::exists(arquivoDaLista(novo)))) return false;
    if (novo == nome) return true; if (!QFile::rename(arquivoDaLista(nome), arquivoDaLista(novo))) return false; if (m_ultimo.value(q("origem")).toString() == q("lista:") + nome) m_ultimo[q("origem")] = QString(q("lista:") + novo); lerListas(); ++m_versao; Q_EMIT mudou(); return true;
}
void Acervo::apagarLista(const QString &nome) { Lista *l = lista(nome); if (!l) return; m_apagada = *l; QFile::remove(arquivoDaLista(nome)); lerListas(); ++m_versao; Q_EMIT mudou(); Q_EMIT aviso(q("Lista apagada"), true); }
void Acervo::desfazer() { if (m_apagada.nome.isEmpty()) return; gravarLista(m_apagada); m_apagada = {}; lerListas(); ++m_versao; Q_EMIT mudou(); }
QString Acervo::trazerLista(const QUrl &u)
{
    const QStringList c = lerM3u(u.toLocalFile()); QVariantList ids; for (const QString &x : c) if (const int i = idDe(x); i >= 0) ids << i;
    if (ids.isEmpty()) { Q_EMIT aviso(c.isEmpty() ? q("Essa lista está vazia") : q("Nenhuma música dessa lista está nas suas pastas"), false); return {}; }
    const QString n = novaLista(QFileInfo(u.toLocalFile()).completeBaseName(), ids); if (ids.size() < c.size()) Q_EMIT aviso(q("%1 músicas da lista não estão nas suas pastas").arg(c.size() - ids.size()), false); return n;
}

// ─── pastas e arquivos
void Acervo::porPasta(const QUrl &u) { QString p = u.toLocalFile(); while (p.size() > 1 && p.endsWith(QLatin1Char('/'))) p.chop(1); if (p.isEmpty() || m_pastas.contains(p)) return; for (const QString &x : m_pastas) if (p.startsWith(x + QLatin1Char('/'))) { Q_EMIT aviso(q("Essa pasta já está dentro de ") + QFileInfo(x).fileName(), false); return; } m_pastas << p; guardarDados(); ++m_versao; Q_EMIT mudou(); ler(); }
void Acervo::tirarPasta(const QString &p) { m_pastas.removeAll(p); if (m_pastas.isEmpty()) m_pastas << pastaPadrao(); guardarDados(); ++m_versao; Q_EMIT mudou(); ler(); }
void Acervo::mostrarNaPasta(int id) const { if (const Faixa *f = faixa(id)) QProcess::startDetached(q("athena-arquivos"), {q("--selecionar"), f->caminho}); }
void Acervo::abrirPastaDeMusicas() const { QDir().mkpath(m_pastas.first()); QDesktopServices::openUrl(QUrl::fromLocalFile(m_pastas.first())); }
bool Acervo::corrigir(int id, const QVariantMap &d)
{
    if (!faixa(id)) return false; const QString c = m_f[id].caminho; const auto s = [](const QString &x) { return TagLib::String(x.toUtf8().constData(), TagLib::String::UTF8); };
    TagLib::FileRef r(QFile::encodeName(c).constData()); if (r.isNull() || !r.tag()) { Q_EMIT aviso(q("Esse tipo de arquivo não guarda os dados da música"), false); return false; }
    r.tag()->setTitle(s(d[q("titulo")].toString())); r.tag()->setArtist(s(d[q("artista")].toString())); r.tag()->setAlbum(s(d[q("album")].toString())); r.tag()->setYear(d[q("ano")].toUInt()); r.tag()->setTrack(d[q("numero")].toUInt());
    if (!r.save()) { Q_EMIT aviso(q("Não consegui mudar o arquivo. Ele pode estar protegido"), false); return false; }
    ler(); return true;
}
void Acervo::paraLixeira(int id) { const Faixa *f = faixa(id); if (!f) return; const QString c = f->caminho; if (!QFile::moveToTrash(c)) { Q_EMIT aviso(q("Não consegui mandar para a Lixeira"), false); return; } Q_EMIT aviso(q("Mandada para a Lixeira"), false); ler(); }

// ─── linhas
Acervo *Faixas::acervo = nullptr; Tocador *Faixas::tocador = nullptr;
Faixas::Faixas(QObject *pai) : QAbstractListModel(pai)
{
    connect(acervo, &Acervo::mudou, this, [this] { if (!m_movendo) refazer(); });
    connect(acervo, &Acervo::curtiu, this, [this](int id) { for (int i = 0; i < m_ids.size(); ++i) if (m_ids[i] == id) Q_EMIT dataChanged(index(i), index(i), {Curtida}); });
    connect(tocador, &Tocador::filaMudou, this, [this] { if (m_origem == q("fila") && !m_movendo) refazer(); });
}
QHash<int, QByteArray> Faixas::roleNames() const { return {{Fid, "fid"}, {Titulo, "titulo"}, {Artista, "artista"}, {NomeAlbum, "album"}, {Chave, "chave"}, {Capa, "capa"}, {Tempo, "tempo"}, {Curtida, "curtida"}, {Numero, "numero"}, {Disco, "disco"}, {Caminho, "caminho"}}; }
QVariant Faixas::data(const QModelIndex &i, int r) const
{
    if (!i.isValid() || i.row() >= m_ids.size()) return {}; const int id = m_ids[i.row()]; const Faixa *f = acervo->faixa(id); if (!f) return {};
    switch (r) { case Fid: return id; case Titulo: return f->titulo; case Artista: return f->artista.isEmpty() ? q("Artista desconhecido") : f->artista; case NomeAlbum: return f->album; case Chave: return f->chave; case Capa: return Acervo::chaveDaCapa(*f); case Curtida: return f->curtida; case Numero: return f->numero; case Disco: return f->disco; case Caminho: return f->caminho;
    case Tempo: return f->segundos >= 3600 ? QStringLiteral("%1:%2:%3").arg(f->segundos / 3600).arg(f->segundos / 60 % 60, 2, 10, QLatin1Char('0')).arg(f->segundos % 60, 2, 10, QLatin1Char('0')) : QStringLiteral("%1:%2").arg(f->segundos / 60).arg(f->segundos % 60, 2, 10, QLatin1Char('0')); }
    return {};
}
void Faixas::refazer()
{
    QList<int> l = m_origem == q("fila") ? tocador->fila() : acervo->origem(m_origem);
    if (!m_ordem.isEmpty()) {
        const auto &c = ordemDeNomes(); const auto f = [](int i) { return acervo->faixa(i); };
        // chaves prontas: comparar nomes com acento é caro em milhares de músicas
        const auto porTexto = [&](auto chave) { QList<QPair<QCollatorSortKey, int>> k; k.reserve(l.size()); for (int i : l) k.append({c.sortKey(chave(*f(i))), i}); std::stable_sort(k.begin(), k.end(), [](const auto &a, const auto &b) { return a.first.compare(b.first) < 0; }); for (qsizetype i = 0; i < l.size(); ++i) l[i] = k[i].second; };
        if (m_ordem == q("titulo")) porTexto([](const Faixa &x) { return x.titulo; });
        else if (m_ordem == q("artista")) porTexto([](const Faixa &x) { return QString(x.artista + QLatin1Char('\t') + x.album + QLatin1Char('\t') + QString::number(x.disco * 1000 + x.numero).rightJustified(6, QLatin1Char('0'))); });
        else if (m_ordem == q("album")) porTexto([](const Faixa &x) { return QString(x.album + QLatin1Char('\t') + QString::number(x.disco * 1000 + x.numero).rightJustified(6, QLatin1Char('0'))); });
        else if (m_ordem == q("tempo")) std::stable_sort(l.begin(), l.end(), [&](int a, int b) { return f(a)->segundos < f(b)->segundos; });
        else if (m_ordem == q("chegou")) std::stable_sort(l.begin(), l.end(), [&](int a, int b) { return f(a)->chegou > f(b)->chegou; });
        if (m_contrario) std::reverse(l.begin(), l.end());
    }
    if (m_limite > 0 && l.size() > m_limite) l.resize(m_limite);
    if (l == m_ids && !l.isEmpty()) { Q_EMIT dataChanged(index(0), index(int(l.size()) - 1)); return; }
    beginResetModel(); m_ids = l; endResetModel(); Q_EMIT contagemMudou();
}
void Faixas::mover(int de, int para)
{
    if (de == para || de < 0 || para < 0 || de >= m_ids.size() || para >= m_ids.size()) return;
    m_movendo = true; beginMoveRows({}, de, de, {}, para > de ? para + 1 : para); m_ids.move(de, para); endMoveRows();
    if (m_origem == q("fila")) tocador->moverNaFila(de, para); else if (m_origem.startsWith(q("lista:"))) acervo->moverNaLista(m_origem.mid(6), de, para);
    m_movendo = false;
}
