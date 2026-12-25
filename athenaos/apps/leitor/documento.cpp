#include "documento.h"
#include <QClipboard>
#include <QCoreApplication>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QGuiApplication>
#include <QImage>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QMimeData>
#include <QPointer>
#include <QProcess>
#include <QSaveFile>
#include <QStandardPaths>
#include <QThread>
#include <QThreadPool>
#include <QUrl>
#include <QUuid>
#include <poppler-annotation.h>
#include <poppler-converter.h>
#include <poppler-form.h>
#include <poppler-link.h>
#include <sys/stat.h>
#include <unistd.h>

using namespace Poppler;
static QString q(const char *t) { return QString::fromUtf8(t); }
static QHash<int, std::weak_ptr<Miolo>> s_miolos; static QMutex s_tranca; static int s_id = 0;
std::shared_ptr<Miolo> Documento::miolo(int id) { QMutexLocker l(&s_tranca); return s_miolos.value(id).lock(); }

Documento::Documento(QObject *pai) : QObject(pai), m_id(++s_id), m_busca(std::make_shared<std::atomic<int>>(0)) {}
Documento::~Documento() { ++*m_busca; QMutexLocker l(&s_tranca); s_miolos.remove(m_id); }
QString Documento::nome() const { return QFileInfo(m_caminho).fileName(); }

void Documento::abrir(const QString &c, const QString &senha)
{
    m_caminho = c; auto m = std::make_shared<Miolo>(); const QByteArray s = senha.toUtf8(); m->pdf = Document::load(c, s, s); if (m->pdf && m->pdf->isLocked() && !senha.isEmpty()) { const QByteArray l = senha.toLatin1(); m->pdf = Document::load(c, l, l); }
    if (!m->pdf) { m_estado = q("ruim"); Q_EMIT abriu(); return; }
    if (m->pdf->isLocked()) { m_estado = q("senha"); Q_EMIT abriu(); return; }
    auto *d = m->pdf.get(); d->setRenderHint(Document::Antialiasing); d->setRenderHint(Document::TextAntialiasing); d->setRenderHint(Document::ThinLineSolid);
    const int n = d->numPages(); m->tamanhos.reserve(n); QSizeF antes(595, 842); for (int i = 0; i < n; ++i) { if (const auto p = d->page(i)) { const QSizeF t = p->pageSizeF(); if (t.width() > 1 && t.height() > 1) antes = t; } m->tamanhos << antes; }
    if (!n) { m_estado = q("ruim"); Q_EMIT abriu(); return; }
    m_m = m; { QMutexLocker l(&s_tranca); s_miolos[m_id] = m; }
    m_podeMarcar = d->okToAddNotes() || d->okToChange(); m_podeCopiar = d->okToCopy(); m_form = d->formType() == Document::AcroForm && (d->okToFillForm() || d->okToChange()); m_assinado = !d->signatures().empty();
    m_rev.clear(); m_folhas.clear(); m_feitos.clear(); m_passo = m_salvo = 0; m_a = m_b = {}; m_estado = q("aberto"); lerSumario(); Q_EMIT abriu(); Q_EMIT mudouEstado();
}
static void juntar(QVariantList &r, const QList<OutlineItem> &l, int nivel, Document *d, const QList<QSizeF> &t)
{
    for (const OutlineItem &i : l) {
        if (r.size() > 3000) return; int p = -1; double y = 0; QSharedPointer<const LinkDestination> dest = i.destination(); std::unique_ptr<LinkDestination> outro;
        const LinkDestination *k = dest.data(); if (k && !k->destinationName().isEmpty() && k->pageNumber() <= 0) { outro = d->linkDestination(k->destinationName()); k = outro.get(); }
        if (k) { p = k->pageNumber() - 1; if (k->isChangeTop()) y = qBound(0., k->top(), 1.); }
        r << QVariantMap{{q("nome"), i.name().simplified()}, {q("nivel"), nivel}, {q("pagina"), p >= 0 && p < t.size() ? p : -1}, {q("y"), y}, {q("filhos"), i.hasChildren()}}; if (nivel < 6) juntar(r, i.children(), nivel + 1, d, t);
    }
}
void Documento::lerSumario() { m_sumario.clear(); juntar(m_sumario, m_m->pdf->outline(), 0, m_m->pdf.get(), m_m->tamanhos); }
QVariantMap Documento::medidas() const { QVariantList l, a; if (m_m) for (const QSizeF &t : m_m->tamanhos) { l << (m_giro % 2 ? t.height() : t.width()); a << (m_giro % 2 ? t.width() : t.height()); } return {{q("l"), l}, {q("a"), a}}; }
void Documento::girar(int n) { m_giro = (m_giro + n) & 3; Q_EMIT girou(); }
void Documento::redesenhar(int p) { m_rev[p]++; Q_EMIT paginaMudou(p); }
QPointF Documento::paraDentro(double x, double y) const { switch (m_giro) { case 1: return {y, 1 - x}; case 2: return {1 - x, 1 - y}; case 3: return {1 - y, x}; default: return {x, y}; } }
QRectF Documento::paraFora(const QRectF &r) const { switch (m_giro) { case 1: return {1 - r.bottom(), r.left(), r.height(), r.width()}; case 2: return {1 - r.right(), 1 - r.bottom(), r.width(), r.height()}; case 3: return {r.top(), 1 - r.right(), r.height(), r.width()}; default: return r; } }
static QVariantMap emMapa(const QRectF &r) { return {{q("x"), r.x()}, {q("y"), r.y()}, {q("w"), r.width()}, {q("h"), r.height()}}; }

// ─── texto e ligações
Documento::Folha &Documento::folha(int p)
{
    Folha &f = m_folhas[p]; if (f.lida || !m_m || p < 0 || p >= paginas()) return f; f.lida = true; Trava t(m_m.get()); const auto pg = m_m->pdf->page(p); if (!pg) return f; const QSizeF s = m_m->tamanhos[p];
    const auto nr = [&](const QRectF &r) { return QRectF(r.x() / s.width(), r.y() / s.height(), r.width() / s.width(), r.height() / s.height()); };
    int w = 0, ln = 0; QRectF ant;
    for (const auto &b : pg->textList()) {
        const QRectF c = nr(b->boundingBox()); if (w) { const double m = c.center().y(); if (m < ant.top() || m > ant.bottom() || c.left() < ant.left() - .002) ++ln; } ant = c; const QString x = b->text();
        for (qsizetype i = 0; i < x.size(); ++i) { Letra l; l.r = nr(b->charBoundingBox(int(i))); l.r.setTop(c.top()); l.r.setBottom(c.bottom()); l.c = x.mid(i, 1); l.palavra = w; l.linha = ln; l.espaco = i == x.size() - 1 && b->hasSpaceAfter(); f.l << l; } ++w;
    }
    for (const auto &k : pg->links()) {
        QVariantMap o; if (k->linkType() == Link::Browse) { const QString u = static_cast<LinkBrowse *>(k.get())->url(); if (u.startsWith(q("http"), Qt::CaseInsensitive) || u.startsWith(q("mailto:"), Qt::CaseInsensitive)) o[q("url")] = u; }
        else if (k->linkType() == Link::Goto) { const auto *g = static_cast<LinkGoto *>(k.get()); if (!g->isExternal()) { LinkDestination d = g->destination(); if (d.pageNumber() <= 0 && !d.destinationName().isEmpty()) if (const auto r = m_m->pdf->linkDestination(d.destinationName())) d = *r; if (d.pageNumber() > 0 && d.pageNumber() <= paginas()) { o[q("pagina")] = d.pageNumber() - 1; o[q("y")] = d.isChangeTop() ? qBound(0., d.top(), 1.) : 0.; } } }
        if (!o.isEmpty()) f.links.append({k->linkArea().normalized(), o});
    }
    return f;
}
QString Documento::oQue(int p, double x, double y)
{
    if (p < 0 || p >= paginas()) return {}; const QPointF c = paraDentro(x, y); const auto &m = marcas(p);
    for (auto i = m.crbegin(); i != m.crend(); ++i) if (i->tipo != Marca::Realce) { if (i->caixa.contains(c)) return q("objeto"); }
    const Folha &f = folha(p); for (const auto &l : f.links) if (l.first.contains(c)) return q("link");
    for (auto i = m.crbegin(); i != m.crend(); ++i) if (i->tipo == Marca::Realce) for (const auto &k : i->quadros) if (k.boundingRect().contains(c)) return q("marca");
    for (const Letra &l : f.l) if (l.r.adjusted(-.004, -.001, .004, .001).contains(c)) return q("texto"); return {};
}
QVariantMap Documento::link(int p, double x, double y) { const QPointF c = paraDentro(x, y); for (const auto &l : folha(p).links) if (l.first.contains(c)) return l.second; return {}; }
int Documento::perto(int p, QPointF c, bool depois)
{
    const auto &l = folha(p).l; const QSizeF s = m_m->tamanhos.value(p); double melhor = 1e18; int k = 0;
    for (qsizetype i = 0; i < l.size(); ++i) { const QRectF &r = l[i].r; const double dy = (c.y() < r.top() ? r.top() - c.y() : c.y() > r.bottom() ? c.y() - r.bottom() : 0) * s.height(), dx = (c.x() < r.left() ? r.left() - c.x() : c.x() > r.right() ? c.x() - r.right() : 0) * s.width(), v = dy * 12 + dx; if (v < melhor) { melhor = v; k = int(i) + (depois && c.x() > r.center().x() ? 1 : 0); } }
    return k;
}
void Documento::comecar(int p, double x, double y) { m_a = m_b = {p, perto(p, paraDentro(x, y), true)}; Q_EMIT selecaoMudou(); }
void Documento::levar(int p, double x, double y) { if (m_a.p < 0) return; const Ponto n{p, perto(p, paraDentro(x, y), true)}; if (n.p == m_b.p && n.i == m_b.i) return; m_b = n; Q_EMIT selecaoMudou(); }
void Documento::palavra(int p, double x, double y) { const auto &l = folha(p).l; if (l.isEmpty()) return; const int i = perto(p, paraDentro(x, y), false), w = l[i].palavra; int a = i, b = i; while (a > 0 && l[a - 1].palavra == w) --a; while (b + 1 < l.size() && l[b + 1].palavra == w) ++b; m_a = {p, a}; m_b = {p, b + 1}; Q_EMIT selecaoMudou(); }
void Documento::linha(int p, double x, double y) { const auto &l = folha(p).l; if (l.isEmpty()) return; const int i = perto(p, paraDentro(x, y), false), w = l[i].linha; int a = i, b = i; while (a > 0 && l[a - 1].linha == w) --a; while (b + 1 < l.size() && l[b + 1].linha == w) ++b; m_a = {p, a}; m_b = {p, b + 1}; Q_EMIT selecaoMudou(); }
void Documento::tudo() { if (!paginas()) return; m_a = {0, 0}; m_b = {paginas() - 1, int(folha(paginas() - 1).l.size())}; Q_EMIT selecaoMudou(); }
QPair<int, int> Documento::trecho(int p) const
{
    if (m_a.p < 0) return {0, 0}; Ponto a = m_a, b = m_b; if (b.p < a.p || (b.p == a.p && b.i < a.i)) std::swap(a, b); if (p < a.p || p > b.p) return {0, 0};
    const int n = int(m_folhas.value(p).l.size()); return {p == a.p ? qMin(a.i, n) : 0, p == b.p ? qMin(b.i, n) : n};
}
QList<QRectF> Documento::linhas(int p) { if (m_a.p < 0) return {}; const auto &l = folha(p).l; const auto [a, b] = trecho(p); QList<QRectF> r; int ln = -1; for (int i = a; i < b; ++i) { if (l[i].linha != ln) { ln = l[i].linha; r << l[i].r; } else r.last() = r.last().united(l[i].r); } return r; }
QVariantList Documento::riscos(int p) { QVariantList r; if (temSelecao()) for (const QRectF &x : linhas(p)) r << emMapa(paraFora(x)); return r; }
QString Documento::textoEscolhido()
{
    if (!temSelecao()) return {}; QString r; const int p0 = qMin(m_a.p, m_b.p), p1 = qMax(m_a.p, m_b.p);
    for (int p = p0; p <= p1; ++p) {
        const auto &l = folha(p).l; const auto [a, b] = trecho(p); double dir = 0; for (int i = a; i < b; ++i) dir = qMax(dir, l[i].r.right()); if (p > p0) r += q("\n\n");
        for (int i = a; i < b; ++i) {
            if (i > a && l[i].linha != l[i - 1].linha) {        // a linha quebrou no meio da frase (emenda) ou acabou o parágrafo?
                const QRectF &x = l[i - 1].r, &y = l[i].r; const bool segue = x.right() > dir * .82 && y.top() - x.bottom() < x.height() * 1.1 && y.top() > x.top(); if (segue && r.endsWith(QLatin1Char('-')) && l[i].c[0].isLower()) r.chop(1); else { while (r.endsWith(QLatin1Char(' '))) r.chop(1); r += segue ? QLatin1Char(' ') : QLatin1Char('\n'); }
            }
            r += l[i].c; if (l[i].espaco) r += QLatin1Char(' ');
        }
        while (r.endsWith(QLatin1Char(' '))) r.chop(1);
    }
    return r;
}
void Documento::copiar() { if (!temSelecao()) return; if (!m_podeCopiar) { Q_EMIT aviso(q("Quem fez este PDF não deixa copiar o texto dele")); return; } QGuiApplication::clipboard()->setText(textoEscolhido()); }

// ─── procurar (numa outra linha de execução, página por página)
void Documento::procurar(const QString &t)
{
    const int vez = ++*m_busca; m_procurado = t.simplified(); m_achados.clear(); m_total = 0; m_atual = -1; m_procurando = !m_procurado.isEmpty() && m_m; Q_EMIT achadosMudaram(); if (!m_procurando) return;
    QString s = m_procurado; { QString r; for (const QChar c : s.normalized(QString::NormalizationForm_D)) if (c.category() != QChar::Mark_NonSpacing) r += c; s = r; }
    QThreadPool::globalInstance()->start([m = m_m, tk = m_busca, vez, s, eu = QPointer<Documento>(this)] {
        for (int p = 0; p < m->tamanhos.size() && *tk == vez; ++p) {
            while (m->querem > 0 && *tk == vez) QThread::usleep(500);
            QList<QRectF> l; { QMutexLocker k(&m->tranca); if (const auto pg = m->pdf->page(p)) l = pg->search(s, Poppler::Page::IgnoreCase | Poppler::Page::IgnoreDiacritics); } const QSizeF z = m->tamanhos[p]; for (QRectF &r : l) r = QRectF(r.x() / z.width(), r.y() / z.height(), r.width() / z.width(), r.height() / z.height());
            if (!l.isEmpty()) QMetaObject::invokeMethod(qApp, [eu, tk, vez, p, l] { if (*tk != vez || !eu) return; eu->m_achados[p] = l; eu->m_total += int(l.size()); Q_EMIT eu->achadosMudaram(); }, Qt::QueuedConnection);
        }
        QMetaObject::invokeMethod(qApp, [eu, tk, vez] { if (*tk == vez && eu) { eu->m_procurando = false; Q_EMIT eu->achadosMudaram(); } }, Qt::QueuedConnection);
    });
}
QVariantList Documento::achadosEm(int p) const { QVariantList r; const auto l = m_achados.value(p); int antes = 0; if (m_atual >= 0) for (auto i = m_achados.cbegin(); i != m_achados.cend(); ++i) if (i.key() < p) antes += int(i->size()); for (qsizetype i = 0; i < l.size(); ++i) { QVariantMap m = emMapa(paraFora(l[i])); m[q("este")] = m_atual == antes + i; r << m; } return r; }
QVariantMap Documento::irAchado(bool voltar, int daPagina)
{
    if (!m_total) return {}; QList<int> k = m_achados.keys(); std::sort(k.begin(), k.end());
    if (daPagina >= 0) { int n = 0; m_atual = 0; for (int p : std::as_const(k)) { if (p >= daPagina) { m_atual = n; break; } n += int(m_achados[p].size()); } } else m_atual = (m_atual + (voltar ? m_total - 1 : 1)) % m_total;
    int n = m_atual; Q_EMIT achadosMudaram(); for (int p : std::as_const(k)) { const auto &l = m_achados[p]; if (n < l.size()) { QVariantMap m = emMapa(paraFora(l[n])); m[q("pagina")] = p; return m; } n -= int(l.size()); } return {};
}

// ─── marcas
static std::unique_ptr<Annotation> criar(const Marca &m)
{
    std::unique_ptr<Annotation> a; Annotation::Style s;
    if (m.tipo == Marca::Realce) { auto h = std::make_unique<HighlightAnnotation>(); h->setHighlightType(HighlightAnnotation::HighlightType(m.estilo)); QList<HighlightAnnotation::Quad> l; for (const QPolygonF &p : m.quadros) { HighlightAnnotation::Quad k; for (int i = 0; i < 4; ++i) k.points[i] = p.value(i); k.capStart = k.capEnd = false; k.feather = .1; l << k; } h->setHighlightQuads(l); s.setColor(m.cor); h->setContents(m.texto); a = std::move(h); }
    else if (m.tipo == Marca::Texto) { auto t = std::make_unique<TextAnnotation>(TextAnnotation::InPlace); QFont f(q("Liberation Sans")); f.setPointSizeF(m.tam); t->setTextFont(f); t->setTextColor(m.cor); t->setContents(m.texto); t->setInplaceIntent(TextAnnotation::TypeWriter); s.setColor(Qt::transparent); s.setWidth(0); a = std::move(t); }
    else { auto t = std::make_unique<InkAnnotation>(); t->setInkPaths(m.tracos); s.setColor(m.cor); s.setWidth(m.grossura); a = std::move(t); }
    a->setStyle(s); a->setBoundary(m.caixa); a->setUniqueName(m.nome); const auto agora = QDateTime::currentDateTime(); a->setCreationDate(agora); a->setModificationDate(agora); return a;
}
const QList<Marca> &Documento::marcas(int p)
{
    Folha &f = m_folhas[p]; if (f.marcasLidas || !m_m) return f.marcas; f.marcasLidas = true; f.marcas.clear(); Trava t(m_m.get()); const auto pg = m_m->pdf->page(p); if (!pg) return f.marcas;
    for (const auto &a : pg->annotations({Annotation::AHighlight, Annotation::AText, Annotation::AInk})) {
        Marca m; m.pagina = p; m.caixa = a->boundary(); m.texto = a->contents(); m.cor = a->style().color(); if (a->uniqueName().isEmpty()) a->setUniqueName(QUuid::createUuid().toString(QUuid::WithoutBraces)); m.nome = a->uniqueName();
        if (a->subType() == Annotation::AHighlight) { const auto *h = static_cast<HighlightAnnotation *>(a.get()); m.tipo = Marca::Realce; m.estilo = h->highlightType(); for (const auto &k : h->highlightQuads()) { QPolygonF g; for (const QPointF &x : k.points) g << x; m.quadros << g; } }
        else if (a->subType() == Annotation::AText) { const auto *h = static_cast<TextAnnotation *>(a.get()); if (h->textType() != TextAnnotation::InPlace) continue; m.tipo = Marca::Texto; m.cor = h->textColor(); m.tam = h->textFont().pointSizeF() > 1 ? h->textFont().pointSizeF() : 13; }
        else { const auto *h = static_cast<InkAnnotation *>(a.get()); m.tipo = Marca::Tinta; m.tracos = h->inkPaths(); m.grossura = a->style().width(); }
        f.marcas << m;
    }
    return f.marcas;
}
void Documento::por(const Marca &m) { { Trava t(m_m.get()); if (const auto pg = m_m->pdf->page(m.pagina)) { const auto a = criar(m); pg->addAnnotation(a.get()); } } m_folhas[m.pagina].marcasLidas = false; redesenhar(m.pagina); }
void Documento::tirar(int p, const QString &nome) { { Trava t(m_m.get()); if (const auto pg = m_m->pdf->page(p)) { auto l = pg->annotations(); for (auto &a : l) if (a->uniqueName() == nome) { pg->removeAnnotation(a.release()); break; } } } m_folhas[p].marcasLidas = false; redesenhar(p); }
void Documento::fez(const Feito &f) { while (m_feitos.size() > m_passo) m_feitos.removeLast(); if (m_salvo > m_passo) m_salvo = -1; m_feitos << f; ++m_passo; Q_EMIT mudouEstado(); }
static bool soLeitura(bool pode, Documento *d) { if (!pode) Q_EMIT d->aviso(q("Este PDF não deixa fazer marcas nele")); return !pode; }
bool Documento::marcar(const QColor &cor)
{
    if (!temSelecao() || soLeitura(m_podeMarcar, this)) return false; const int p0 = qMin(m_a.p, m_b.p), p1 = qMax(m_a.p, m_b.p);
    for (int p = p0; p <= p1; ++p) {
        const auto l = linhas(p); if (l.isEmpty()) continue; Marca m; m.pagina = p; m.cor = cor; m.nome = q("athena-") + QUuid::createUuid().toString(QUuid::Id128); const double my = 1. / m_m->tamanhos[p].height();
        for (QRectF r : l) { r.adjust(0, -.6 * my, 0, .6 * my); m.quadros << QPolygonF{r.bottomLeft(), r.bottomRight(), r.topRight(), r.topLeft()}; m.caixa = m.caixa.united(r); }
        // marcou de novo o mesmo trecho: só troca a cor
        Marca velha; for (const Marca &x : marcas(p)) if (x.tipo == Marca::Realce && qAbs(x.caixa.x() - m.caixa.x()) < .003 && qAbs(x.caixa.y() - m.caixa.y()) < .003 && qAbs(x.caixa.right() - m.caixa.right()) < .003 && qAbs(x.caixa.bottom() - m.caixa.bottom()) < .003) velha = x;
        Feito f; f.depois = m; f.ficou = true; if (!velha.nome.isEmpty()) { f.antes = velha; f.tinha = true; f.depois.texto = velha.texto; tirar(p, velha.nome); } por(f.depois); fez(f);
    }
    largar(); return true;
}
QVariantMap Documento::paraQml(const Marca &m) const
{
    QVariantMap o = emMapa(paraFora(m.caixa)); o[q("pagina")] = m.pagina; o[q("nome")] = m.nome; o[q("cor")] = m.cor; o[q("texto")] = m.texto; o[q("tam")] = m.tam; o[q("grossura")] = m.grossura; o[q("tipo")] = m.tipo == Marca::Realce ? q("realce") : m.tipo == Marca::Texto ? q("texto") : q("tinta"); o[q("comum")] = m.estilo == 0;
    if (m.tipo == Marca::Tinta) { const QRectF k = paraFora(m.caixa); QVariantList l; for (const auto &t : m.tracos) { QVariantList r; for (const QPointF &x : t) { const QPointF v = paraFora(QRectF(x, QSizeF(0, 0))).topLeft(); r << QPointF(k.width() > 0 ? (v.x() - k.x()) / k.width() : 0, k.height() > 0 ? (v.y() - k.y()) / k.height() : 0); } l << QVariant(r); } o[q("tracos")] = l; }
    return o;
}
QVariantMap Documento::marcaEm(int p, double x, double y) { const QPointF c = paraDentro(x, y); const auto &l = marcas(p); for (auto i = l.crbegin(); i != l.crend(); ++i) if (i->tipo == Marca::Realce) for (const auto &k : i->quadros) if (k.boundingRect().contains(c)) return paraQml(*i); return {}; }
void Documento::mudarMarca(int p, const QString &nome, const QVariantMap &o)
{
    if (soLeitura(m_podeMarcar, this)) return; for (const Marca &x : marcas(p)) if (x.nome == nome) { Feito f; f.antes = f.depois = x; f.tinha = f.ficou = true; if (o.contains(q("cor"))) f.depois.cor = o[q("cor")].value<QColor>(); if (o.contains(q("texto"))) f.depois.texto = o[q("texto")].toString(); if (f.antes == f.depois) return; tirar(p, nome); por(f.depois); fez(f); return; }
}
void Documento::apagarMarca(int p, const QString &nome) { if (soLeitura(m_podeMarcar, this)) return; for (const Marca &x : marcas(p)) if (x.nome == nome) { Feito f; f.antes = x; f.tinha = true; tirar(p, nome); fez(f); return; } }
QVariantMap Documento::pegar(int p, double x, double y)
{
    if (!m_podeMarcar) return {}; const QPointF c = paraDentro(x, y); const auto l = marcas(p); for (auto i = l.crbegin(); i != l.crend(); ++i) if (i->tipo != Marca::Realce && i->caixa.contains(c)) { m_pega = *i; m_temPega = true; tirar(p, i->nome); return paraQml(m_pega); } return {};
}
void Documento::soltar(const QVariantMap &o)
{
    Marca m; const bool tinha = m_temPega && o.value(q("nome")).toString() == m_pega.nome; if (tinha) m = m_pega; else m.nome = q("athena-") + QUuid::createUuid().toString(QUuid::Id128); m_temPega = false;
    m.tipo = o.value(q("tipo")).toString() == q("texto") ? Marca::Texto : Marca::Tinta; m.pagina = o.value(q("pagina")).toInt(); m.cor = o.value(q("cor")).value<QColor>(); m.texto = o.value(q("texto")).toString(); if (m.tipo == Marca::Texto) m.tam = o.value(q("tam")).toDouble(); else m.grossura = o.value(q("grossura")).toDouble();
    const QRectF v(o.value(q("x")).toDouble(), o.value(q("y")).toDouble(), o.value(q("w")).toDouble(), o.value(q("h")).toDouble()); m.caixa = QRectF(paraDentro(v.left(), v.top()), paraDentro(v.right(), v.bottom())).normalized();
    if (m.tipo == Marca::Tinta) { m.tracos.clear(); for (const QVariant &t : o.value(q("tracos")).toList()) { QVector<QPointF> r; for (const QVariant &x : t.toList()) { const QPointF z = x.toPointF(); r << paraDentro(v.x() + z.x() * v.width(), v.y() + z.y() * v.height()); } if (!r.isEmpty()) m.tracos << r; } }
    const bool some = o.value(q("apagar")).toBool() || (m.tipo == Marca::Texto ? m.texto.trimmed().isEmpty() : m.tracos.isEmpty()); Feito f; f.tinha = tinha; if (tinha) f.antes = m_pega;
    if (some) { if (tinha) { redesenhar(m.pagina); fez(f); } return; }
    const auto igual = [](const QRectF &a, const QRectF &b) { return qAbs(a.x() - b.x()) < 1e-4 && qAbs(a.y() - b.y()) < 1e-4 && qAbs(a.width() - b.width()) < 2e-3 && qAbs(a.height() - b.height()) < 2e-3; };
    if (tinha && m.cor == m_pega.cor && m.texto == m_pega.texto && qAbs(m.tam - m_pega.tam) < .01 && (igual(m.caixa, m_pega.caixa) || (m.tipo == Marca::Texto && qAbs(m.caixa.x() - m_pega.caixa.x()) < 1e-4 && qAbs(m.caixa.y() - m_pega.caixa.y()) < 1e-4))) { por(m_pega); return; }        // só olhou: fica como estava
    f.depois = m; f.ficou = true; por(m); fez(f);
}
void Documento::desfazer() { if (m_passo < 1) return; const Feito f = m_feitos[--m_passo]; if (f.tipo == 1) valor(f.pagina, f.campo, f.v0); else { if (f.ficou) tirar(f.depois.pagina, f.depois.nome); if (f.tinha) por(f.antes); } Q_EMIT mudouEstado(); }
void Documento::refazer() { if (m_passo >= m_feitos.size()) return; const Feito f = m_feitos[m_passo++]; if (f.tipo == 1) valor(f.pagina, f.campo, f.v1); else { if (f.tinha) tirar(f.antes.pagina, f.antes.nome); if (f.ficou) por(f.depois); } Q_EMIT mudouEstado(); }

// ─── formulário
QVariantList Documento::campos(int p)
{
    QVariantList r; if (!m_form || !m_m || p < 0 || p >= paginas()) return r; Trava t(m_m.get()); const auto pg = m_m->pdf->page(p); if (!pg) return r;
    for (const auto &c : pg->formFields()) {
        if (!c->isVisible()) continue; QVariantMap o = emMapa(paraFora(c->rect().normalized())); o[q("id")] = c->id(); o[q("trava")] = c->isReadOnly(); o[q("dica")] = c->uiName();
        if (c->type() == FormField::FormText) { const auto *x = static_cast<FormFieldText *>(c.get()); if (x->textType() == FormFieldText::FileSelect) continue; o[q("tipo")] = q("texto"); o[q("valor")] = x->text(); o[q("linhas")] = x->textType() == FormFieldText::Multiline; o[q("segredo")] = x->isPassword(); o[q("max")] = x->maximumLength(); o[q("tam")] = x->getFontSize(); o[q("alinha")] = int(x->textAlignment() & Qt::AlignHorizontal_Mask); }
        else if (c->type() == FormField::FormButton) { const auto *x = static_cast<FormFieldButton *>(c.get()); if (x->buttonType() == FormFieldButton::Push) continue; o[q("tipo")] = x->buttonType() == FormFieldButton::CheckBox ? q("caixa") : q("bola"); o[q("valor")] = x->state(); }
        else if (c->type() == FormField::FormChoice) { const auto *x = static_cast<FormFieldChoice *>(c.get()); o[q("tipo")] = q("lista"); o[q("opcoes")] = x->choices(); const auto k = x->currentChoices(); o[q("valor")] = k.isEmpty() ? -1 : k.first(); }
        else continue;
        r << o;
    }
    return r;
}
void Documento::valor(int p, int id, const QVariant &v)
{
    { Trava t(m_m.get()); if (const auto pg = m_m->pdf->page(p)) for (const auto &c : pg->formFields()) if (c->id() == id) { if (c->type() == FormField::FormText) static_cast<FormFieldText *>(c.get())->setText(v.toString()); else if (c->type() == FormField::FormButton) static_cast<FormFieldButton *>(c.get())->setState(v.toBool()); else if (c->type() == FormField::FormChoice) static_cast<FormFieldChoice *>(c.get())->setCurrentChoices(v.toInt() < 0 ? QList<int>() : QList<int>{v.toInt()}); break; } }
    redesenhar(p);
}
void Documento::preencher(int p, int id, const QVariant &v)
{
    for (const QVariant &x : campos(p)) { const QVariantMap o = x.toMap(); if (o[q("id")].toInt() != id || o[q("valor")] == v) continue; Feito f; f.tipo = 1; f.pagina = p; f.campo = id; f.v0 = o[q("valor")]; f.v1 = v; valor(p, id, v); fez(f); return; }
}

// ─── salvar
static QString escrever(Document *d, const QString &c) { const auto k = d->pdfConverter(); k->setOutputFileName(c); k->setPDFOptions(k->pdfOptions() | PDFConverter::WithChanges); if (k->convert() && QFileInfo(c).size() > 0) return {}; QFile::remove(c); return q("Não consegui salvar este PDF"); }
bool Documento::salvar(const QString &para)
{
    if (!m_m) return false; const QString c = para.isEmpty() ? m_caminho : para; const QFileInfo i(c); const QString real = i.isSymLink() ? i.canonicalFilePath() : c;
    if (!QFileInfo(QFileInfo(real).absolutePath()).isWritable() || (i.exists() && !i.isWritable())) { Q_EMIT aviso(q("sem-permissao")); return false; }
    // escreve ao lado e troca de uma vez: se faltar luz ou espaço, o PDF antigo continua inteiro
    const QString tmp = QFileInfo(real).absolutePath() + q("/.") + QFileInfo(real).fileName().left(80) + q(".athena-") + QUuid::createUuid().toString(QUuid::Id128).left(6); QString erro; { Trava t(m_m.get()); erro = escrever(m_m->pdf.get(), tmp); }
    if (!erro.isEmpty()) { Q_EMIT aviso(erro); return false; }
    struct stat st; if (::stat(QFile::encodeName(QFile::exists(real) ? real : m_caminho).constData(), &st) == 0) ::chmod(QFile::encodeName(tmp).constData(), st.st_mode & 0777);
    { QFile f(tmp); if (f.open(QIODevice::ReadWrite)) ::fsync(f.handle()); } if (::rename(QFile::encodeName(tmp).constData(), QFile::encodeName(real).constData()) != 0) { QFile::remove(tmp); Q_EMIT aviso(q("Não consegui salvar este PDF")); return false; }
    const bool outro = c != m_caminho; m_caminho = c; m_salvo = m_passo; Q_EMIT mudouEstado(); if (outro) Q_EMIT abriu(); return true;
}
QString Documento::paraImprimir() { if (!m_m) return {}; if (!mudado()) return m_caminho; const QString c = QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation) + q("/athena-leitor-impressao.pdf"); Trava t(m_m.get()); return escrever(m_m->pdf.get(), c).isEmpty() ? c : m_caminho; }

// ─── geral
QString Leitor::pasta() { const QString p = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + q("/athena/leitor"); QDir().mkpath(p); return p; }
Leitor::Leitor(QObject *pai) : QObject(pai)
{
    if (QFile f(pasta() + q("/lembrar.json")); f.open(QIODevice::ReadOnly)) m_lembra = QJsonDocument::fromJson(f.readAll()).object().toVariantMap();
    if (QFile f(pasta() + q("/assinaturas.json")); f.open(QIODevice::ReadOnly)) m_ass = QJsonDocument::fromJson(f.readAll()).array().toVariantList();
    m_grava.setSingleShot(true); m_grava.setInterval(400); connect(&m_grava, &QTimer::timeout, this, [this] { QSaveFile f(pasta() + q("/lembrar.json")); if (f.open(QIODevice::WriteOnly)) { f.setPermissions(QFile::ReadOwner | QFile::WriteOwner); f.write(QJsonDocument(QJsonObject::fromVariantMap(m_lembra)).toJson(QJsonDocument::Compact)); f.commit(); } });
    connect(qApp, &QCoreApplication::aboutToQuit, this, [this] { if (m_grava.isActive()) { m_grava.stop(); QMetaObject::invokeMethod(&m_grava, "timeout"); } });
}
bool Leitor::temCelular() const { return !QStandardPaths::findExecutable(q("kdeconnect-cli")).isEmpty(); }
QVariantList Leitor::recentes() const
{
    QList<QVariantMap> l; for (auto i = m_lembra.cbegin(); i != m_lembra.cend(); ++i) if (QFile::exists(i.key())) { QVariantMap m = i->toMap(); m[q("caminho")] = i.key(); m[q("nome")] = QFileInfo(i.key()).completeBaseName(); l << m; }
    std::sort(l.begin(), l.end(), [](const auto &a, const auto &b) { return a[q("quando")].toLongLong() > b[q("quando")].toLongLong(); }); QVariantList r; for (const auto &m : l.mid(0, 12)) r << m; return r;
}
void Leitor::lembrar(const QString &c, const QVariantMap &o)
{
    if (c.isEmpty()) return; QVariantMap m = m_lembra.value(c).toMap(); const bool novo = m.isEmpty(); for (auto i = o.cbegin(); i != o.cend(); ++i) m[i.key()] = i.value(); if (novo || o.contains(q("quando"))) m[q("quando")] = QDateTime::currentMSecsSinceEpoch(); m_lembra[c] = m;
    if (m_lembra.size() > 400) { QString velho; qint64 v = LLONG_MAX; for (auto i = m_lembra.cbegin(); i != m_lembra.cend(); ++i) if (const qint64 k = i->toMap()[q("quando")].toLongLong(); k < v) { v = k; velho = i.key(); } m_lembra.remove(velho); }
    m_grava.start(); if (novo || o.contains(q("quando"))) Q_EMIT recentesMudaram();
}
void Leitor::esquecer(const QString &c) { m_lembra.remove(c); m_grava.start(); Q_EMIT recentesMudaram(); }
void Leitor::vazia() { m_j.por(new Documento(this)); }
void Leitor::abrir(const QStringList &l, Documento *aqui)
{
    for (const QString &x : l) {
        const QString c = QFileInfo(x.startsWith(q("file:")) ? QUrl(x).toLocalFile() : x).absoluteFilePath(); bool ja = false; for (Documento *d : std::as_const(m_j.l)) if (d->caminho() == c && d->estado() != q("ruim")) { Q_EMIT trazer(d); ja = true; } if (ja) continue;
        if (!QFile::exists(c)) { esquecer(c); Q_EMIT aviso(q("“%1” não existe mais").arg(QFileInfo(c).fileName())); if (m_j.l.isEmpty()) vazia(); continue; }
        Documento *d = aqui && aqui->estado() == q("vazio") ? aqui : nullptr; if (!d) for (Documento *k : std::as_const(m_j.l)) if (k->estado() == q("vazio")) d = k; const bool novo = !d; if (novo) d = new Documento(this); d->abrir(c); if (d->estado() != q("ruim")) lembrar(c, {{q("quando"), 1}}); if (novo) m_j.por(d); else Q_EMIT trazer(d); aqui = nullptr;
    }
}
static void gravarAss(const QString &p, const QVariantList &l) { QSaveFile f(p + q("/assinaturas.json")); if (f.open(QIODevice::WriteOnly)) { f.setPermissions(QFile::ReadOwner | QFile::WriteOwner); f.write(QJsonDocument(QJsonArray::fromVariantList(l)).toJson(QJsonDocument::Compact)); f.commit(); } }
void Leitor::guardarAssinatura(const QVariantMap &a) { m_ass.prepend(QVariant(a)); while (m_ass.size() > 4) m_ass.removeLast(); gravarAss(pasta(), m_ass); Q_EMIT assinaturasMudaram(); }
void Leitor::apagarAssinatura(int i) { if (i < 0 || i >= m_ass.size()) return; m_ass.removeAt(i); gravarAss(pasta(), m_ass); Q_EMIT assinaturasMudaram(); }
void Leitor::copiarArquivo(const QString &c) const { auto *m = new QMimeData; const QUrl u = QUrl::fromLocalFile(c); m->setUrls({u}); m->setData(q("x-special/gnome-copied-files"), "copy\n" + u.toEncoded()); QGuiApplication::clipboard()->setMimeData(m); }
void Leitor::enviarPorEmail(const QString &c) { if (!QProcess::startDetached(q("xdg-email"), {q("--attach"), c})) Q_EMIT aviso(q("Não achei um app de e-mail")); }
void Leitor::enviarAoCelular(const QString &c)
{
    auto *p = new QProcess(this); connect(p, &QProcess::finished, this, [this, p, c] { const QString id = QString::fromUtf8(p->readAllStandardOutput()).split(QLatin1Char('\n'), Qt::SkipEmptyParts).value(0).trimmed(); p->deleteLater(); if (id.isEmpty()) { Q_EMIT aviso(q("Nenhum celular conectado. Conecte em Configurações, Celular")); return; } QProcess::startDetached(q("kdeconnect-cli"), {q("-d"), id, q("--share"), c}); Q_EMIT aviso(q("Enviando para o celular")); });
    p->start(q("kdeconnect-cli"), {q("-a"), q("--id-only")});
}
void Leitor::mostrarNaPasta(const QString &c) const { auto m = QDBusMessage::createMethodCall(q("org.freedesktop.FileManager1"), q("/org/freedesktop/FileManager1"), q("org.freedesktop.FileManager1"), q("ShowItems")); m << QStringList{QUrl::fromLocalFile(c).toString(QUrl::FullyEncoded)} << QString(); QDBusConnection::sessionBus().send(m); }
