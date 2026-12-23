#include "editor.h"
#include <QColorSpace>
#include <QDir>
#include <QImageReader>
#include <QFile>
#include <QFutureWatcher>
#include <QImageWriter>
#include <QQuickWindow>
#include <QSGSimpleTextureNode>
#include <QTransform>
#include <QUuid>
#include <QtConcurrent>
#include <fcntl.h>
#include <sys/stat.h>
#include <unistd.h>
#include "exif.h"
#include "imagens.h"

Editor::Editor(Biblioteca *b, QObject *pai) : QObject(pai), m_b(b) {}

static bool gravaEsse(const QString &c)
{
    const QByteArray e = QFileInfo(c).suffix().toLower().toLatin1();
    static const QSet<QByteArray> bons{"jpg", "jpeg", "jpe", "jfif", "png", "webp", "bmp", "tif", "tiff"};
    return bons.contains(e);
}

void Editor::abrir(int id)
{
    const Foto &f = m_b->foto(id);
    if (f.caminho.isEmpty() || f.video) return;
    m_id = id;
    m_caminho = f.caminho;
    m_mesmo = gravaEsse(m_caminho) && QFileInfo(m_caminho).isWritable() && QFileInfo(QFileInfo(m_caminho).absolutePath()).isWritable();
    m_r = m_salva = {};
    m_origem = m_caminho;
    const auto e = m_b->edicao(m_caminho);
    if (!e.original.isEmpty() && QFileInfo::exists(e.original)) { m_origem = e.original; m_r = m_salva = Receita::ler(e.receita); }
    m_passos = {m_r};
    m_passo = 0;
    m_base = m_retocada = {};
    const int p = ++m_pedido;
    Q_EMIT abriu();
    Q_EMIT receitaMudou();
    auto *v = new QFutureWatcher<QImage>(this);
    connect(v, &QFutureWatcher<QImage>::finished, this, [this, v, p] {
        v->deleteLater();
        if (p != m_pedido) return;
        const QImage i = v->result();
        if (i.isNull()) { Q_EMIT falhou(QStringLiteral("Não consegui abrir esta foto para editar")); return; }
        m_base = i;
        ++m_versaoBase;
        refazerRetoques();
        Q_EMIT abriu();
        Q_EMIT receitaMudou();
    });
    v->setFuture(QtConcurrent::run([o = m_origem] { QImage i = lerImagem(o, QSize(1800, 1800)); if (!i.isNull()) i.convertTo(i.hasAlphaChannel() ? QImage::Format_ARGB32 : QImage::Format_RGB32); return i; }));
}

void Editor::fechar()
{
    ++m_pedido;
    m_id = -1;
    m_base = m_retocada = {};
    m_passos.clear();
    m_r = m_salva = {};
    Q_EMIT abriu();
}

void Editor::refazerRetoques()
{
    m_retocada = m_base;
    for (const auto &q : std::as_const(m_r.retoques)) retocar(m_retocada, q);
}

void Editor::mexeu(bool fim)
{
    if (fim) passo();
    Q_EMIT receitaMudou();
}
void Editor::passo()
{
    if (m_passos.isEmpty() || m_passos[m_passo].json() == m_r.json()) return;
    m_passos.resize(m_passo + 1);
    m_passos << m_r;
    if (m_passos.size() > 60) m_passos.removeFirst();
    m_passo = m_passos.size() - 1;
    Q_EMIT receitaMudou();
}
void Editor::desfazer() { passo(); if (!podeDesfazer()) return; m_r = m_passos[--m_passo]; refazerRetoques(); Q_EMIT receitaMudou(); }
void Editor::refazer() { if (!podeRefazer()) return; m_r = m_passos[++m_passo]; refazerRetoques(); Q_EMIT receitaMudou(); }
void Editor::zerar() { m_r = {}; refazerRetoques(); mexeu(true); }
void Editor::melhorarSozinho() { if (!pronto()) return; m_r.filtro = 0; melhorar(virarECortar(m_retocada, m_r, true), m_r); mexeu(true); }

void Editor::setCorte(const QRectF &c)
{
    const QRectF q = c.intersected(QRectF(0, 0, 1, 1));
    if (q == m_r.corte || q.width() < .01 || q.height() < .01) return;
    m_r.corte = q;
    mexeu(false);
}
void Editor::girar(int n)
{
    // o corte gira junto com a foto
    n = ((n % 4) + 4) % 4;
    for (int k = 0; k < n; ++k) { const QRectF c = m_r.corte; m_r.corte = QRectF(1 - c.y() - c.height(), c.x(), c.height(), c.width()); }
    m_r.giro = (m_r.giro + (m_r.espelho ? 4 - n : n)) % 4;
    mexeu(true);
}
void Editor::espelhar()
{
    m_r.espelho = !m_r.espelho;
    m_r.nivel = -m_r.nivel;
    m_r.corte.moveLeft(1 - m_r.corte.x() - m_r.corte.width());
    mexeu(true);
}

void Editor::retoque(const QVariantList &pontos, double raio)
{
    if (!pronto() || pontos.isEmpty()) return;
    // da foto mostrada (virada, nivelada e cortada) para a foto como ela é no arquivo
    const QSizeF v = virada(), b = m_base.size();
    const double a = std::abs(m_r.nivel) * M_PI / 180, w = v.width(), h = v.height();
    const double esc = m_r.nivel == 0 ? 1 : std::max((w * std::cos(a) + h * std::sin(a)) / w, (w * std::sin(a) + h * std::cos(a)) / h);
    QTransform t;
    t.translate(w / 2, h / 2); t.rotate(m_r.nivel); t.scale(esc, esc); if (m_r.espelho) t.scale(-1, 1); t.rotate(90 * m_r.giro); t.translate(-b.width() / 2, -b.height() / 2);
    const QTransform volta = t.inverted();
    Receita::Retoque q;
    for (const QVariant &p : pontos) {
        const QPointF o = p.toPointF();
        const QPointF n = volta.map(QPointF((m_r.corte.x() + o.x() * m_r.corte.width()) * w, (m_r.corte.y() + o.y() * m_r.corte.height()) * h));
        q.pontos << QPointF(n.x() / b.width(), n.y() / b.height());
    }
    q.raio = raio * m_r.corte.width() * w / esc / b.width();
    q.de = acharPedaco(m_retocada, q);
    retocar(m_retocada, q);
    m_r.retoques << q;
    mexeu(true);
}

void Editor::tirarRetoque() { if (m_r.retoques.isEmpty()) return; m_r.retoques.removeLast(); refazerRetoques(); mexeu(true); }

QVariantList Editor::textos() const
{
    QVariantList r;
    const QSizeF c = cortada();
    for (const auto &t : m_r.textos) {
        const QRectF q = c.isEmpty() ? QRectF() : caixaDoTexto(t, c);
        r << QVariantMap{{QStringLiteral("t"), t.t}, {QStringLiteral("x"), t.x}, {QStringLiteral("y"), t.y}, {QStringLiteral("tam"), t.tam}, {QStringLiteral("cor"), t.cor}, {QStringLiteral("fonte"), t.fonte}, {QStringLiteral("faixa"), t.faixa},
                         {QStringLiteral("caixa"), c.isEmpty() ? QRectF() : QRectF(q.x() / c.width(), q.y() / c.height(), q.width() / c.width(), q.height() / c.height())}};
    }
    return r;
}
int Editor::porTexto(const QString &s) { Receita::Texto t; t.t = s; if (const QSizeF c = cortada(); !c.isEmpty()) t.tam = .09 * std::min(1.0, c.width() / c.height()); t.y = .5 + .12 * (m_r.textos.size() % 3); m_r.textos << t; mexeu(true); return m_r.textos.size() - 1; }
void Editor::mudarTexto(int i, const QVariantMap &m, bool fim)
{
    if (i < 0 || i >= m_r.textos.size()) return;
    auto &t = m_r.textos[i];
    if (m.contains(QStringLiteral("t"))) {
        t.t = m[QStringLiteral("t")].toString();
        // não deixa a frase passar das bordas enquanto a pessoa digita
        const QSizeF c = cortada();
        const double w = c.isEmpty() ? 0 : caixaDoTexto(t, c).width();
        if (w > c.width() * .94) t.tam = std::max(.02, t.tam * c.width() * .94 / w);
    }
    if (m.contains(QStringLiteral("x"))) t.x = std::clamp(m[QStringLiteral("x")].toDouble(), 0.0, 1.0);
    if (m.contains(QStringLiteral("y"))) t.y = std::clamp(m[QStringLiteral("y")].toDouble(), 0.0, 1.0);
    if (m.contains(QStringLiteral("tam"))) t.tam = std::clamp(m[QStringLiteral("tam")].toDouble(), .02, .5);
    if (m.contains(QStringLiteral("cor"))) t.cor = m[QStringLiteral("cor")].toString();
    if (m.contains(QStringLiteral("fonte"))) t.fonte = m[QStringLiteral("fonte")].toInt();
    if (m.contains(QStringLiteral("faixa"))) t.faixa = m[QStringLiteral("faixa")].toBool();
    mexeu(fim);
}
void Editor::tirarTexto(int i) { if (i >= 0 && i < m_r.textos.size()) { m_r.textos.removeAt(i); mexeu(true); } }

QImage Editor::previa(bool antes, bool semCorte, bool semTexto) const
{
    if (!pronto()) return {};
    QImage i = virarECortar(antes ? m_base : m_retocada, m_r, !semCorte);
    if (antes) return i;
    i.detach();
    if (i.format() != QImage::Format_RGB32 && i.format() != QImage::Format_ARGB32) i.convertTo(i.hasAlphaChannel() ? QImage::Format_ARGB32 : QImage::Format_RGB32);
    colorir(i, m_r);
    if (!semCorte && !semTexto) escrever(i, m_r.textos);
    return i;
}
QImage Editor::comFiltro(int f) const
{
    if (!pronto()) return {};
    QImage i = m_base.scaled(98, 98, Qt::KeepAspectRatioByExpanding, Qt::SmoothTransformation);
    i = i.copy((i.width() - 98) / 2, (i.height() - 98) / 2, 98, 98).convertToFormat(QImage::Format_RGB32);
    Receita r; r.filtro = f;
    colorir(i, r);
    return i;
}

// ── salvar ─────────────────────────────────────────────────────────────────

static QString guardarOriginal(const QString &c)
{
    const QString p = Biblioteca::pastaDados() + QStringLiteral("/originais");
    QDir().mkpath(p);
    const QString d = p + QLatin1Char('/') + QUuid::createUuid().toString(QUuid::WithoutBraces) + QLatin1Char('.') + QFileInfo(c).suffix();
    // no mesmo disco não gasta tempo nem espaço: é o próprio arquivo com um segundo nome
    if (::link(QFile::encodeName(c).constData(), QFile::encodeName(d).constData()) == 0) return d;
    return QFile::copy(c, d) ? d : QString();
}
static void mesmaData(const QString &c, qint64 ms)
{
    struct timespec t[2]; t[0].tv_nsec = UTIME_OMIT; t[0].tv_sec = 0; t[1].tv_sec = ms / 1000; t[1].tv_nsec = (ms % 1000) * 1000000;
    ::utimensat(AT_FDCWD, QFile::encodeName(c).constData(), t, 0);
}

void Editor::salvar()
{
    if (!pronto() || m_salvando) return;
    passo();
    if (!mudou()) { Q_EMIT salvou(m_id); return; }
    m_salvando = true;
    Q_EMIT salvandoMudou();
    struct Feito { QString erro, original, saida; bool voltou = false; };
    const Receita r = m_r;
    const QString c = m_caminho, origem = m_origem;
    const bool mesmo = m_mesmo;
    const qint64 mt = m_b->foto(m_id).mtime;
    auto *v = new QFutureWatcher<Feito>(this);
    connect(v, &QFutureWatcher<Feito>::finished, this, [this, v, r, id = m_id] {
        v->deleteLater();
        const Feito f = v->result();
        m_salvando = false;
        Q_EMIT salvandoMudou();
        if (!f.erro.isEmpty()) { Q_EMIT falhou(f.erro); return; }
        if (f.voltou) m_b->esquecerEdicao(m_caminho);
        else if (m_mesmo) m_b->guardarEdicao(m_caminho, {f.original, r.json()});
        m_salva = r;
        m_b->arquivoMudou(f.saida);
        const int novo = m_b->idDe(f.saida);
        Q_EMIT receitaMudou();
        Q_EMIT salvou(novo >= 0 ? novo : id);
    });
    v->setFuture(QtConcurrent::run([=]() -> Feito {
        Feito f;
        f.saida = c;
        if (r.neutra() && origem != c) {              // voltou à original: o arquivo guardado volta para o lugar
            const QString tmp = c + QStringLiteral(".athena-novo");
            QFile::remove(tmp);
            if (!QFile::copy(origem, tmp) || ::rename(QFile::encodeName(tmp).constData(), QFile::encodeName(c).constData()) != 0) { QFile::remove(tmp); f.erro = QStringLiteral("Não consegui salvar: a pasta está cheia ou protegida"); return f; }
            QFile::remove(origem);
            mesmaData(c, mt + 1000);
            f.voltou = true;
            return f;
        }
        QImage i = lerImagem(origem);
        if (i.isNull()) { f.erro = QStringLiteral("Não consegui ler a foto inteira"); return f; }
        const auto cs = i.colorSpace();
        i = aplicar(std::move(i), r);
        i.setColorSpace(cs);
        const QFileInfo fi(c);
        QByteArray tipo = fi.suffix().toLower().toLatin1();
        if (mesmo) { QImageReader q(c); q.setDecideFormatFromContent(true); const QByteArray real = q.format(); if (QImageWriter::supportedImageFormats().contains(real)) tipo = real; }
        else {
            // HEIC, RAW, GIF…: a foto fica como está e a editada vira um .jpg ao lado (ou nas Imagens, se a pasta não deixar)
            tipo = "jpg";
            QString pasta = fi.absolutePath();
            if (!QFileInfo(pasta).isWritable()) pasta = QStandardPaths::writableLocation(QStandardPaths::PicturesLocation);
            QString s = pasta + QLatin1Char('/') + fi.completeBaseName() + QStringLiteral(" (editada).jpg");
            for (int k = 2; QFileInfo::exists(s); ++k) s = pasta + QLatin1Char('/') + fi.completeBaseName() + QStringLiteral(" (editada %1).jpg").arg(k);
            f.saida = s;
        }
        const QString tmp = f.saida + QStringLiteral(".athena-novo");
        {
            QImageWriter w(tmp, tipo);
            const bool jpg = tipo == "jpg" || tipo == "jpeg" || tipo == "jpe" || tipo == "jfif";
            if (jpg) { w.setFormat("jpg"); w.setQuality(94); w.setOptimizedWrite(true); w.setProgressiveScanWrite(false); i.convertTo(QImage::Format_RGB32); }
            else if (tipo == "webp") w.setQuality(94);
            if (!w.write(i)) { QFile::remove(tmp); f.erro = QStringLiteral("Não consegui salvar: a pasta está cheia ou protegida"); return f; }
            if (jpg) copiarExif(origem, tmp);
        }
        if (mesmo) {
            f.original = origem != c ? origem : guardarOriginal(c);
            if (f.original.isEmpty()) { QFile::remove(tmp); f.erro = QStringLiteral("Não consegui guardar a original, então não mudei nada"); return f; }
            QFile::setPermissions(tmp, QFile::permissions(c));
        }
        if (::rename(QFile::encodeName(tmp).constData(), QFile::encodeName(f.saida).constData()) != 0) { QFile::remove(tmp); f.erro = QStringLiteral("Não consegui salvar nesta pasta"); return f; }
        // a data do arquivo continua a da foto (senão ela pularia para hoje); 1 s a mais para a miniatura ser refeita
        mesmaData(f.saida, mt + 1000);
        return f;
    }));
}

void Editor::voltarAOriginal(int id)
{
    const Foto &f = m_b->foto(id);
    const auto e = m_b->edicao(f.caminho);
    if (e.original.isEmpty() || !QFileInfo::exists(e.original)) return;
    const QString tmp = f.caminho + QStringLiteral(".athena-novo");
    QFile::remove(tmp);
    if (!QFile::copy(e.original, tmp) || ::rename(QFile::encodeName(tmp).constData(), QFile::encodeName(f.caminho).constData()) != 0) { QFile::remove(tmp); Q_EMIT falhou(QStringLiteral("Não consegui voltar à original: a pasta está cheia ou protegida")); return; }
    QFile::remove(e.original);
    mesmaData(f.caminho, f.mtime + 1000);
    const QString c = f.caminho;
    m_b->esquecerEdicao(c);
    m_b->arquivoMudou(c);
    Q_EMIT salvou(m_b->idDe(c));
}

// ── na tela ────────────────────────────────────────────────────────────────

Previa::Previa(QQuickItem *pai) : QQuickItem(pai)
{
    setFlag(ItemHasContents);
    connect(this, &Previa::opcaoMudou, this, [this] { m_suja = true; update(); });
}
void Previa::setEditor(Editor *e)
{
    if (e == m_e) return;
    if (m_e) m_e->disconnect(this);
    m_e = e;
    if (e) {
        connect(e, &Editor::receitaMudou, this, [this] { m_suja = true; update(); });
        connect(e, &Editor::abriu, this, [this] { m_suja = true; update(); });
    }
    m_suja = true;
    update();
    Q_EMIT editorMudou();
}
QSGNode *Previa::updatePaintNode(QSGNode *velho, UpdatePaintNodeData *)
{
    auto *n = static_cast<QSGSimpleTextureNode *>(velho);
    if (!m_e || !m_e->pronto() || width() <= 0) { delete n; m_suja = true; return nullptr; }
    if (!n) { n = new QSGSimpleTextureNode; n->setOwnsTexture(true); n->setFiltering(QSGTexture::Linear); m_suja = true; }
    if (m_suja) {
        const QImage i = m_e->previa(m_antes, m_semCorte, false);
        if (i.isNull()) { delete n; return nullptr; }
        n->setTexture(window()->createTextureFromImage(i, i.hasAlphaChannel() ? QQuickWindow::CreateTextureOptions(QQuickWindow::TextureHasAlphaChannel) : QQuickWindow::CreateTextureOptions()));
        m_suja = false;
    }
    n->setRect(boundingRect());
    return n;
}
