#include "tocador.h"
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRandomGenerator>
#include <QRegularExpression>
#include <QSaveFile>
#include <mpv/client.h>
#include <taglib/fileref.h>
#include <taglib/tpropertymap.h>
#include <algorithm>

static QString q(const char *t) { return QString::fromUtf8(t); }

Tocador::Tocador(Acervo *a, QObject *pai) : QObject(pai), m_a(a)
{
    m_relogio.setInterval(250); connect(&m_relogio, &QTimer::timeout, this, [this] {
        double p = 0; if (m_mpv && mpv_get_property(m_mpv, "time-pos", MPV_FORMAT_DOUBLE, &p) >= 0 && qAbs(p - m_pos) > .01) { m_pos = p; Q_EMIT posicaoMudou(); acharLinha(); }
        // conta como ouvida depois de 20 segundos (ou metade, se é curta)
        if (!m_contada && m_tocando && m_pos > qMin(20., duracao() / 2)) { m_contada = true; m_a->tocou(atual(), m_origem); }
    });
    m_parar.setSingleShot(true); connect(&m_parar, &QTimer::timeout, this, [this] { pausar(); Q_EMIT modoMudou(); });
    m_salvar.setInterval(15000); connect(&m_salvar, &QTimer::timeout, this, &Tocador::guardarEstado);
    connect(a, &Acervo::sumiu, this, [this](const QStringList &) { const int eu = atual(); QList<int> l; int novo = -1; for (int i = 0; i < m_fila.size(); ++i) { const Faixa *f = m_a->faixa(m_fila[i]); if (i == m_i || (f && QFile::exists(f->caminho))) { if (i == m_i) novo = int(l.size()); l << m_fila[i]; } } if (l.size() != m_fila.size()) { m_fila = l; m_i = novo; prepararProxima(); Q_EMIT filaMudou(); } Q_UNUSED(eu) });
    connect(a, &Acervo::curtiu, this, [this](int id) { if (id == atual()) Q_EMIT atualMudou(); });
    connect(a, &Acervo::mudou, this, [this] { if (m_fila.isEmpty()) restaurar(); });
    restaurar();
}
Tocador::~Tocador() { guardarEstado(); if (m_mpv) { mpv_set_wakeup_callback(m_mpv, nullptr, nullptr); mpv_terminate_destroy(m_mpv); } }

// ─── mpv
bool Tocador::ligar()
{
    if (m_mpv) return true;
    m_mpv = mpv_create(); if (!m_mpv) { Q_EMIT aviso(q("O som não abriu")); return false; }
    for (const auto &[k, v] : {std::pair{"config", "no"}, {"terminal", "no"}, {"vid", "no"}, {"sid", "no"}, {"audio-display", "no"}, {"ytdl", "no"}, {"load-scripts", "no"}, {"osc", "no"}, {"input-default-bindings", "no"}, {"idle", "yes"}, {"gapless-audio", "weak"}, {"prefetch-playlist", "yes"}, {"audio-client-name", "Música"},
                              {"demuxer-max-bytes", "12MiB"}, {"demuxer-max-back-bytes", "4MiB"}, {"volume-max", "100"}, {"autoload-files", "no"}, {"cover-art-auto", "no"}, {"resume-playback", "no"}}) mpv_set_option_string(m_mpv, k, v);
    mpv_set_option_string(m_mpv, "replaygain", m_igualar ? "track" : "no"); mpv_set_option_string(m_mpv, "replaygain-clip", "no"); mpv_set_option_string(m_mpv, "volume", QByteArray::number(m_volume).constData()); mpv_set_option_string(m_mpv, "mute", m_mudo ? "yes" : "no");
    if (mpv_initialize(m_mpv) < 0) { mpv_terminate_destroy(m_mpv); m_mpv = nullptr; Q_EMIT aviso(q("O som não abriu")); return false; }
    mpv_observe_property(m_mpv, 1, "duration", MPV_FORMAT_DOUBLE);
    mpv_set_wakeup_callback(m_mpv, [](void *eu) { QMetaObject::invokeMethod(static_cast<Tocador *>(eu), [t = static_cast<Tocador *>(eu)] { t->eventos(); }, Qt::QueuedConnection); }, this);
    return true;
}
void Tocador::mandar(const QStringList &c) { if (!m_mpv) return; QList<QByteArray> b; for (const QString &x : c) b << x.toUtf8(); QList<const char *> a; for (const QByteArray &x : std::as_const(b)) a << x.constData(); a << nullptr; mpv_command(m_mpv, a.data()); }
void Tocador::por(const char *n, const char *v) { if (m_mpv) mpv_set_property_string(m_mpv, n, v); }
static qint64 abrirNoMpv(mpv_handle *m, const QString &caminho, const char *como, double de)
{
    // devolve o número da entrada, para saber qual delas começou
    const QByteArray c = QFile::encodeName(caminho), s = "start=" + QByteArray::number(de, 'f', 2);
    const char *a[] = {"loadfile", c.constData(), como, "-1", de > 0 ? s.constData() : "", nullptr}; mpv_node r; if (mpv_command_ret(m, a, &r) < 0) return -1;
    qint64 id = -1; if (r.format == MPV_FORMAT_NODE_MAP) for (int i = 0; i < r.u.list->num; ++i) if (qstrcmp(r.u.list->keys[i], "playlist_entry_id") == 0 && r.u.list->values[i].format == MPV_FORMAT_INT64) id = r.u.list->values[i].u.int64; mpv_free_node_contents(&r); return id;
}
void Tocador::eventos()
{
    while (m_mpv) {
        const mpv_event *e = mpv_wait_event(m_mpv, 0); if (e->event_id == MPV_EVENT_NONE) break;
        if (e->event_id == MPV_EVENT_PROPERTY_CHANGE) { const auto *p = static_cast<mpv_event_property *>(e->data); if (p->format == MPV_FORMAT_DOUBLE) { m_dur = *static_cast<double *>(p->data); Q_EMIT posicaoMudou(); } }
        else if (e->event_id == MPV_EVENT_START_FILE) {
            const qint64 id = static_cast<mpv_event_start_file *>(e->data)->playlist_entry_id;
            if (id == m_idProx && id >= 0) {        // passou para a próxima sozinho
                m_idAtual = id; m_idProx = -1; const bool mesma = m_prox == m_i; m_i = m_prox; m_pos = 0; m_dur = 0; mandar({q("playlist-remove"), q("0")}); trocou(); if (mesma) Q_EMIT pulou(); prepararProxima();
                if (m_noFim) { m_noFim = false; pausar(); Q_EMIT modoMudou(); }
            }
        } else if (e->event_id == MPV_EVENT_FILE_LOADED) m_erros = 0;
        else if (e->event_id == MPV_EVENT_PLAYBACK_RESTART) Q_EMIT pulou();
        else if (e->event_id == MPV_EVENT_END_FILE) {
            const auto *f = static_cast<mpv_event_end_file *>(e->data);
            if (f->playlist_entry_id != m_idAtual) continue;
            if (f->reason == MPV_END_FILE_REASON_ERROR) { const QString n = faixa().value(q("titulo")).toString(); Q_EMIT aviso(q("Não consegui tocar “%1”").arg(n)); if (++m_erros > 5 || m_idProx < 0) { m_tocando = false; m_carregada = false; m_relogio.stop(); Q_EMIT tocandoMudou(); } }
            else if (f->reason == MPV_END_FILE_REASON_EOF && m_idProx < 0) {      // acabou a fila: volta para o começo, parado
                m_tocando = false; m_carregada = false; m_noFim = false; m_relogio.stop(); m_pos = 0; if (!m_fila.isEmpty() && m_repetir != 2) { m_i = 0; trocou(false); } Q_EMIT posicaoMudou(); Q_EMIT tocandoMudou(); Q_EMIT modoMudou(); guardarEstado();
            }
        }
    }
}

// ─── a fila
int Tocador::seguinte() const { if (m_fila.isEmpty() || m_i < 0) return -1; if (m_repetir == 2) return m_i; if (m_i + 1 < m_fila.size()) return m_i + 1; return m_repetir == 1 ? 0 : -1; }
void Tocador::prepararProxima()
{
    if (!m_mpv || !m_carregada) return; mandar({q("playlist-clear")}); m_idProx = -1; m_prox = m_noFim ? -1 : seguinte();
    if (const Faixa *f = m_prox >= 0 ? m_a->faixa(m_fila[m_prox]) : nullptr) m_idProx = abrirNoMpv(m_mpv, f->caminho, "append", 0);
}
void Tocador::carregar(double d)
{
    const Faixa *f = m_a->faixa(atual()); if (!f || !ligar()) return;
    por("pause", "no"); m_idAtual = abrirNoMpv(m_mpv, f->caminho, "replace", d); m_idProx = -1; m_carregada = true; m_pos = d; m_dur = f->segundos; m_tocando = true; m_relogio.start(); m_salvar.start(); prepararProxima(); Q_EMIT tocandoMudou(); Q_EMIT posicaoMudou();
}
void Tocador::trocou(bool) { m_contada = false; m_linha = -1; lerLetra(); Q_EMIT atualMudou(); Q_EMIT filaMudou(); Q_EMIT posicaoMudou(); Q_EMIT linhaMudou(); }
double Tocador::duracao() const { if (m_carregada && m_dur > 0) return m_dur; const Faixa *f = m_a->faixa(atual()); return f ? f->segundos : 0; }

static QList<int> deVar(const QVariantList &l) { QList<int> r; for (const QVariant &v : l) r << v.toInt(); return r; }
void Tocador::tocar(const QVariantList &ids, int i, const QString &o)
{
    m_original = deVar(ids); if (m_original.isEmpty()) return; i = qBound(0, i, int(m_original.size()) - 1); m_origem = o; m_fila = m_original; m_i = i; m_erros = 0;
    if (m_misturar) { const int esta = m_fila.takeAt(i); std::shuffle(m_fila.begin(), m_fila.end(), *QRandomGenerator::global()); m_fila.prepend(esta); m_i = 0; }
    trocou(); carregar(); guardarEstado();
}
void Tocador::tocarMisturado(const QVariantList &ids, const QString &o) { if (ids.isEmpty()) return; if (!m_misturar) { m_misturar = true; Q_EMIT modoMudou(); } tocar(ids, QRandomGenerator::global()->bounded(int(ids.size())), o); }
void Tocador::tocarArquivos(const QStringList &l) { QVariantList ids; for (const QString &c : l) if (const int i = m_a->idOuFora(c); i >= 0) ids << i; if (ids.isEmpty()) { Q_EMIT aviso(q("Esse arquivo não existe mais")); return; } tocar(ids, 0, q("arquivos")); }
void Tocador::continuarDe(const QString &o, int id)
{
    if (id >= 0 && id == atual()) { tocarAgora(); return; }
    const auto l = m_a->origem(o); QVariantList v; for (int i : l) v << i; tocar(v, qMax(0, int(l.indexOf(id))), o);
}
void Tocador::emSeguida(const QVariantList &ids) { if (m_fila.isEmpty()) { tocar(ids, 0, q("fila")); return; } int p = m_i + 1; for (int i : deVar(ids)) { m_fila.insert(p++, i); m_original << i; } prepararProxima(); Q_EMIT filaMudou(); Q_EMIT aviso(ids.size() == 1 ? q("Toca em seguida") : q("Tocam em seguida")); }
void Tocador::porNoFim(const QVariantList &ids) { if (m_fila.isEmpty()) { tocar(ids, 0, q("fila")); return; } const auto l = deVar(ids); m_fila << l; m_original << l; prepararProxima(); Q_EMIT filaMudou(); Q_EMIT aviso(q("No fim da fila")); }
void Tocador::tocarOuPausar()
{
    if (atual() < 0) return; if (!m_carregada) { carregar(m_pos); return; }
    m_tocando = !m_tocando; por("pause", m_tocando ? "no" : "yes"); if (m_tocando) { m_relogio.start(); m_salvar.start(); } else { m_relogio.stop(); m_salvar.stop(); guardarEstado(); } Q_EMIT tocandoMudou();
}
void Tocador::irPara(int l) { if (l < 0 || l >= m_fila.size()) return; m_i = l; m_pos = 0; trocou(); carregar(); }
void Tocador::proxima() { const int n = m_repetir == 2 ? (m_i + 1 < m_fila.size() ? m_i + 1 : 0) : seguinte(); if (n < 0) return; const bool tocava = m_tocando || !m_carregada; m_i = n; m_pos = 0; trocou(); carregar(); if (!tocava) tocarOuPausar(); }
void Tocador::anterior()
{
    if (m_pos > 3 || (m_i <= 0 && m_repetir != 1)) { buscar(0); return; }
    m_i = m_i > 0 ? m_i - 1 : int(m_fila.size()) - 1; m_pos = 0; const bool tocava = m_tocando || !m_carregada; trocou(); carregar(); if (!tocava) tocarOuPausar();
}
void Tocador::buscar(double s) { s = qBound(0., s, qMax(0., duracao() - .5)); m_pos = s; if (m_carregada) mandar({q("seek"), QString::number(s, 'f', 2), q("absolute+exact")}); Q_EMIT posicaoMudou(); Q_EMIT pulou(); acharLinha(); }
void Tocador::tirarDaFila(int l) { if (l < 0 || l >= m_fila.size()) return; m_original.removeOne(m_fila[l]); m_fila.removeAt(l); if (l < m_i) --m_i; else if (l == m_i) { if (m_fila.isEmpty()) { limparFila(); return; } m_i = qMin(m_i, int(m_fila.size()) - 1); m_pos = 0; const bool t = m_tocando; trocou(); if (t) carregar(); else { m_carregada = false; mandar({q("stop")}); } return; } prepararProxima(); Q_EMIT filaMudou(); }
void Tocador::limparFila()
{
    // fica só a que está tocando
    if (m_tocando && m_i >= 0) { const int e = atual(); m_fila = {e}; m_original = {e}; m_i = 0; prepararProxima(); Q_EMIT filaMudou(); return; }
    m_fila.clear(); m_original.clear(); m_i = -1; m_pos = 0; m_carregada = false; m_tocando = false; m_relogio.stop(); mandar({q("stop")}); trocou(false); Q_EMIT tocandoMudou(); guardarEstado();
}
void Tocador::moverNaFila(int de, int para) { if (de < 0 || para < 0 || de >= m_fila.size() || para >= m_fila.size()) return; m_fila.move(de, para); if (m_i == de) m_i = para; else if (de < m_i && para >= m_i) --m_i; else if (de > m_i && para <= m_i) ++m_i; prepararProxima(); Q_EMIT filaMudou(); }

// ─── modos
void Tocador::setVolume(int v) { v = qBound(0, v, 100); if (v == m_volume && !m_mudo) return; m_volume = v; if (m_mudo) { m_mudo = false; por("mute", "no"); } por("volume", QByteArray::number(v).constData()); Q_EMIT volumeMudou(); }
void Tocador::setMudo(bool m) { if (m == m_mudo) return; m_mudo = m; por("mute", m ? "yes" : "no"); Q_EMIT volumeMudou(); }
void Tocador::setMisturar(bool m)
{
    if (m == m_misturar) return; m_misturar = m; const int e = atual();
    if (e >= 0) { if (m) { m_fila.removeAt(m_i); std::shuffle(m_fila.begin(), m_fila.end(), *QRandomGenerator::global()); m_fila.prepend(e); m_i = 0; } else { m_fila = m_original; m_i = qMax(0, int(m_fila.indexOf(e))); } prepararProxima(); }
    Q_EMIT modoMudou(); Q_EMIT filaMudou();
}
void Tocador::setRepetir(int r) { r = ((r % 3) + 3) % 3; if (r == m_repetir) return; m_repetir = r; prepararProxima(); Q_EMIT modoMudou(); Q_EMIT filaMudou(); }
void Tocador::setIgualar(bool i) { if (i == m_igualar) return; m_igualar = i; por("replaygain", i ? "track" : "no"); Q_EMIT modoMudou(); }
void Tocador::pararDaquiA(int m) { m_noFim = m < 0; if (m > 0) m_parar.start(m * 60000); else m_parar.stop(); prepararProxima(); Q_EMIT modoMudou(); }

// ─── letra: a do arquivo .lrc ao lado ou a que está dentro da música
void Tocador::lerLetra()
{
    m_letra.clear(); if (const Faixa *f = m_a->faixa(atual())) {
        QString t; const QFileInfo i(f->caminho); for (const QString &e : {q(".lrc"), q(".LRC"), q(".txt")}) { QFile a(i.absolutePath() + QLatin1Char('/') + i.completeBaseName() + e); if (a.open(QIODevice::ReadOnly) && a.size() < 512 * 1024) { const QByteArray d = a.readAll(); t = QString::fromUtf8(d); if (t.contains(QChar::ReplacementCharacter)) t = QString::fromLatin1(d); break; } }
        if (t.isEmpty()) { const TagLib::FileRef r(QFile::encodeName(f->caminho).constData(), false); if (!r.isNull()) { const auto p = r.properties(); for (const char *k : {"LYRICS", "UNSYNCEDLYRICS", "SYNCEDLYRICS"}) if (p.contains(k) && !p[k].isEmpty()) { t = QString::fromUtf8(p[k].front().toCString(true)); if (!t.trimmed().isEmpty()) break; } } }
        static const QRegularExpression tempo(QStringLiteral("\\[(\\d{1,3}):(\\d{1,2}(?:[.:]\\d{1,3})?)\\]")), dado(QStringLiteral("^\\[(ar|ti|al|au|by|length|offset|re|ve|la|tool|#):?.*\\]$"), QRegularExpression::CaseInsensitiveOption);
        QList<QPair<double, QString>> com; QStringList sem;
        for (const QString &l0 : t.remove(QLatin1Char('\r')).split(QLatin1Char('\n'))) { const QString l = l0.trimmed(); if (dado.match(l).hasMatch()) continue; QList<double> ts; qsizetype fim = 0; for (auto m = tempo.globalMatch(l); m.hasNext();) { const auto x = m.next(); if (x.capturedStart() > fim + 1) break; ts << x.captured(1).toInt() * 60 + x.captured(2).replace(QLatin1Char(':'), QLatin1Char('.')).toDouble(); fim = x.capturedEnd(); } const QString s = l.mid(fim).trimmed(); if (ts.isEmpty()) sem << s; else for (double d : ts) com.append({d, s}); }
        if (!com.isEmpty()) { std::stable_sort(com.begin(), com.end(), [](const auto &a, const auto &b) { return a.first < b.first; }); for (const auto &[d, s] : std::as_const(com)) m_letra << QVariantMap{{q("t"), d}, {q("texto"), s}}; }
        else { while (!sem.isEmpty() && sem.first().isEmpty()) sem.removeFirst(); while (!sem.isEmpty() && sem.last().isEmpty()) sem.removeLast(); for (const QString &s : std::as_const(sem)) m_letra << QVariantMap{{q("t"), -1.}, {q("texto"), s}}; }
    }
    Q_EMIT letraMudou();
}
void Tocador::acharLinha() { int l = -1; if (!m_letra.isEmpty() && m_letra.first().toMap()[q("t")].toDouble() >= 0) for (int i = 0; i < m_letra.size(); ++i) { if (m_letra[i].toMap()[q("t")].toDouble() > m_pos + .15) break; l = i; } if (l != m_linha) { m_linha = l; Q_EMIT linhaMudou(); } }

// ─── lembrar onde parou
void Tocador::guardarEstado()
{
    QJsonArray f, o; const auto poe = [this](QJsonArray &a, const QList<int> &l) { for (int i : l) if (const Faixa *x = m_a->faixa(i); x && a.size() < 5000) a << x->caminho; }; poe(f, m_fila); if (m_misturar) poe(o, m_original);
    QSaveFile a(Acervo::raiz() + q("/estado.json")); if (!a.open(QIODevice::WriteOnly)) return;
    a.write(QJsonDocument(QJsonObject{{q("fila"), f}, {q("original"), o}, {q("indice"), m_i}, {q("posicao"), m_pos}, {q("origem"), m_origem}, {q("volume"), m_volume}, {q("mudo"), m_mudo}, {q("misturar"), m_misturar}, {q("repetir"), m_repetir}, {q("igualar"), m_igualar}}).toJson(QJsonDocument::Compact)); a.commit();
}
void Tocador::restaurar()
{
    QFile a(Acervo::raiz() + q("/estado.json")); if (!a.open(QIODevice::ReadOnly)) return; const QJsonObject o = QJsonDocument::fromJson(a.readAll()).object();
    m_volume = o[q("volume")].toInt(80); m_mudo = o[q("mudo")].toBool(); m_misturar = o[q("misturar")].toBool(); m_repetir = o[q("repetir")].toInt(); m_igualar = o[q("igualar")].toBool(); m_origem = o[q("origem")].toString();
    const int i = o[q("indice")].toInt(-1); int k = 0; m_i = -1; for (const auto &x : o[q("fila")].toArray()) { const int id = m_a->idDe(x.toString()); if (id >= 0) { if (k == i) m_i = int(m_fila.size()); m_fila << id; } ++k; }
    if (m_misturar) for (const auto &x : o[q("original")].toArray()) if (const int id = m_a->idDe(x.toString()); id >= 0) m_original << id; if (m_original.isEmpty()) m_original = m_fila;
    if (m_fila.isEmpty()) return; if (m_i < 0) m_i = 0; else m_pos = o[q("posicao")].toDouble();
    m_contada = false; lerLetra(); Q_EMIT atualMudou(); Q_EMIT filaMudou(); Q_EMIT posicaoMudou(); Q_EMIT modoMudou(); Q_EMIT volumeMudou();
}
