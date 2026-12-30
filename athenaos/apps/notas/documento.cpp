#include "documento.h"
#include <QAbstractTextDocumentLayout>
#include <QImage>
#include <QRegularExpression>
#include <QSyntaxHighlighter>
#include <QTextBlock>
#include <QTextLayout>
#include <QTextDocumentFragment>
#include <QTextTable>

// ─── a aparência das linhas (letra do título, tarefa feita riscada, links): não entra no "desfazer" nem no arquivo
class Realce : public QSyntaxHighlighter
{
public:
    Realce(QTextDocument *d, Documento *dono) : QSyntaxHighlighter(d), m_dono(dono) {}
    QColor suave, link; QString procurar;
protected:
    void highlightBlock(const QString &t) override
    {
        const int tipo = currentBlock().blockFormat().intProperty(Documento::TipoDaLinha);
        QTextCharFormat base; bool tem = true;
        if (tipo == Documento::Titulo) { base.setProperty(QTextFormat::FontPixelSize, 34); base.setFontWeight(700); base.setFontLetterSpacingType(QFont::AbsoluteSpacing); base.setFontLetterSpacing(-1.02); }
        else if (tipo == Documento::Subtitulo) { base.setProperty(QTextFormat::FontPixelSize, 22); base.setFontWeight(700); base.setFontLetterSpacingType(QFont::AbsoluteSpacing); base.setFontLetterSpacing(-.3); }
        else if (tipo == Documento::Feita) { base.setFontStrikeOut(true); base.setForeground(suave); }
        else tem = false;
        if (tem) setFormat(0, int(t.size()), base);
        static const QRegularExpression url(QStringLiteral("(?:https?://|www\\.)[^\\s<>\"]+[^\\s<>\".,;:!?)\\]]"));
        if (t.contains(QLatin1String("http")) || t.contains(QLatin1String("www."))) for (auto it = url.globalMatch(t); it.hasNext();) { const auto m = it.next(); pintar(int(m.capturedStart()), int(m.capturedLength()), [this](QTextCharFormat &f) { f.setForeground(link); f.setFontUnderline(true); }); }
        for (auto it = currentBlock().begin(); !it.atEnd(); ++it) if (it.fragment().charFormat().isAnchor()) pintar(it.fragment().position() - currentBlock().position(), it.fragment().length(), [this](QTextCharFormat &f) { f.setForeground(link); f.setFontUnderline(true); });
        if (procurar.size() > 1) for (qsizetype i = t.indexOf(procurar, 0, Qt::CaseInsensitive); i >= 0; i = t.indexOf(procurar, i + procurar.size(), Qt::CaseInsensitive)) pintar(int(i), int(procurar.size()), [](QTextCharFormat &f) { f.setBackground(QColor(255, 212, 59, 150)); });
    }
private:
    template<typename F> void pintar(int de, int n, F f) { for (int i = de; i < de + n; ++i) { QTextCharFormat c = format(i); f(c); setFormat(i, 1, c); } }
    Documento *m_dono;
};

Documento::Documento(QObject *pai) : QObject(pai)
{
    m_depois.setSingleShot(true); m_depois.setInterval(0);
    connect(&m_depois, &QTimer::timeout, this, [this] { verMarcas(); });
    m_arruma.setSingleShot(true); m_arruma.setInterval(0);
    connect(&m_arruma, &QTimer::timeout, this, &Documento::arrumar);
}

void Documento::setAlvo(QQuickTextDocument *a)
{
    if (a == m_alvo) return;
    m_alvo = a;
    if (QTextDocument *d = doc()) {
        d->setUndoRedoEnabled(true);
        m_realce = new Realce(d, this); m_realce->suave = m_corSuave; m_realce->link = m_corLink; m_realce->procurar = m_procurar;
        connect(d, &QTextDocument::contentsChange, this, &Documento::chegou);
        connect(d->documentLayout(), &QAbstractTextDocumentLayout::documentSizeChanged, &m_depois, qOverload<>(&QTimer::start));
        connect(d->documentLayout(), &QAbstractTextDocumentLayout::update, &m_depois, qOverload<>(&QTimer::start));
    }
    Q_EMIT alvoMudou();
}
void Documento::setCorSuave(const QColor &c) { if (c == m_corSuave) return; m_corSuave = c; if (m_realce) { m_realce->suave = c; const bool x = m_carregando; m_carregando = true; m_realce->rehighlight(); m_carregando = x; } Q_EMIT coresMudaram(); }
void Documento::setCorLink(const QColor &c) { if (c == m_corLink) return; m_corLink = c; if (m_realce) { m_realce->link = c; const bool x = m_carregando; m_carregando = true; m_realce->rehighlight(); m_carregando = x; } Q_EMIT coresMudaram(); }
void Documento::setProcurar(const QString &t) { if (t == m_procurar) return; m_procurar = t; if (m_realce) { m_realce->procurar = t; const bool x = m_carregando; m_carregando = true; m_realce->rehighlight(); m_carregando = x; } Q_EMIT coresMudaram(); }

QTextBlockFormat Documento::formato(int tipo)
{
    QTextBlockFormat f; f.setProperty(TipoDaLinha, tipo);
    const auto medida = [&](qreal alto, qreal em, qreal embaixo, qreal esq = 0) { if (alto > 0) f.setLineHeight(alto, QTextBlockFormat::FixedHeight); f.setTopMargin(em); f.setBottomMargin(embaixo); f.setLeftMargin(esq); };
    switch (tipo) {
    case Titulo: medida(39, 0, 12); break;
    case Subtitulo: medida(29, 14, 8); break;
    case Ponto: case Numero: medida(26.4, 1, 5, 34); break;
    case Tarefa: case Feita: medida(26.4, 11.6, 11.6, 34); break;
    case Anexo: medida(0, 20, 16); break;
    default: medida(26.4, 12, 14);
    }
    return f;
}

// ─── Markdown → nota
static QString semEscapes(QString s) { static const QRegularExpression e(QStringLiteral("\\\\([\\\\*_~`\\[\\]#|<>-])")); return s.replace(e, QStringLiteral("\\1")); }

void Documento::inserirLinha(QTextCursor &c, const QString &t)
{
    // **negrito**, *itálico*, ~~riscado~~, [texto](endereço), <br>, \* (sem efeito)
    bool n = false, i = false, r = false; QString junto;
    const auto solta = [&] {
        if (junto.isEmpty()) return;
        QTextCharFormat f; if (n) f.setFontWeight(QFont::Bold); if (i) f.setFontItalic(true); if (r) f.setFontStrikeOut(true);
        c.insertText(junto, f); junto.clear();
    };
    static const QRegularExpression link(QStringLiteral("\\G\\[((?:\\\\.|[^\\]\\\\])+)\\]\\(([^)\\s]+)\\)"));
    for (qsizetype k = 0; k < t.size(); ++k) {
        const QChar ch = t[k]; const QStringView resto = QStringView(t).mid(k);
        if (ch == QLatin1Char('\\') && k + 1 < t.size() && QStringLiteral("\\*_~`[]#|<>-").contains(t[k + 1])) { junto += t[++k]; continue; }
        if (resto.startsWith(QLatin1String("**")) || resto.startsWith(QLatin1String("__"))) { solta(); n = !n; ++k; continue; }
        if (resto.startsWith(QLatin1String("~~"))) { solta(); r = !r; ++k; continue; }
        if (ch == QLatin1Char('*') || (ch == QLatin1Char('_') && (i || k == 0 || !t[k - 1].isLetterOrNumber()))) {
            // um * sozinho, com espaço dos dois lados, é um * mesmo
            if (!i && (k + 1 >= t.size() || t[k + 1].isSpace())) { junto += ch; continue; }
            solta(); i = !i; continue;
        }
        if (resto.startsWith(QLatin1String("<br>"))) { junto += QChar::LineSeparator; k += 3; continue; }
        if (ch == QLatin1Char('[')) if (const auto m = link.match(t, k); m.hasMatch()) {
            solta(); QTextCharFormat f; f.setAnchor(true); f.setAnchorHref(m.captured(2)); if (n) f.setFontWeight(QFont::Bold); if (i) f.setFontItalic(true);
            c.insertText(semEscapes(m.captured(1)), f); k = m.capturedEnd() - 1; continue;
        }
        junto += ch;
    }
    solta();
}

void Documento::inserirAnexo(QTextCursor &c, const QString &arquivo, const QString &legenda)
{
    static const QImage vazio = [] { QImage i(1, 1, QImage::Format_ARGB32_Premultiplied); i.fill(Qt::transparent); return i; }();
    QTextImageFormat f; const QString nome = QStringLiteral("anexo:") + arquivo;
    c.document()->addResource(QTextDocument::ImageResource, QUrl(nome), vazio);
    const bool voz = !arquivo.endsWith(QLatin1String(".desenho")) && !QStringList{QStringLiteral("jpg"), QStringLiteral("jpeg"), QStringLiteral("png"), QStringLiteral("webp"), QStringLiteral("gif"), QStringLiteral("bmp"), QStringLiteral("svg"), QStringLiteral("avif"), QStringLiteral("heic")}.contains(arquivo.section(QLatin1Char('.'), -1).toLower());
    f.setName(nome); f.setWidth(40); f.setHeight(voz ? 64 : 232); f.setProperty(Arquivo, arquivo); f.setProperty(Legenda, legenda);
    c.insertImage(f);
}

void Documento::montarTabela(QTextCursor &c, const QStringList &linhas)
{
    QList<QStringList> cel; int col = 0;
    static const QRegularExpression regua(QStringLiteral("^\\|?[\\s:|-]+\\|?$"));
    for (const QString &l : linhas) {
        if (regua.match(l).hasMatch() && l.contains(QLatin1Char('-'))) continue;
        QString s = l.trimmed(); if (s.startsWith(QLatin1Char('|'))) s.remove(0, 1); if (s.endsWith(QLatin1Char('|')) && !s.endsWith(QLatin1String("\\|"))) s.chop(1);
        QStringList p; QString a; for (qsizetype i = 0; i < s.size(); ++i) { if (s[i] == QLatin1Char('\\') && i + 1 < s.size()) { a += s[i]; a += s[++i]; } else if (s[i] == QLatin1Char('|')) { p << a.trimmed(); a.clear(); } else a += s[i]; } p << a.trimmed();
        cel << p; col = qMax(col, int(p.size()));
    }
    if (cel.isEmpty() || !col) return;
    QTextTable *t = c.insertTable(int(cel.size()), col); tabelaBonita(t);
    for (int i = 0; i < cel.size(); ++i) for (int j = 0; j < cel[i].size(); ++j) { QTextCursor k = t->cellAt(i, j).firstCursorPosition(); inserirLinha(k, cel[i][j]); }
    c = t->lastCursorPosition(); c.movePosition(QTextCursor::NextBlock);
}
void Documento::tabelaBonita(QTextTable *t)
{
    QTextTableFormat f = t->format();
    f.setBorder(1); f.setBorderCollapse(true); f.setBorderStyle(QTextFrameFormat::BorderStyle_Solid); f.setBorderBrush(QColor(128, 130, 138, 90));
    f.setCellPadding(10); f.setCellSpacing(0); f.setTopMargin(6); f.setBottomMargin(18); f.setWidth(QTextLength(QTextLength::PercentageLength, 100));
    QList<QTextLength> l; for (int i = 0; i < t->columns(); ++i) l << QTextLength(QTextLength::PercentageLength, 100. / t->columns()); f.setColumnWidthConstraints(l);
    t->setFormat(f);
    QTextBlockFormat b;
    for (int i = 0; i < t->rows(); ++i) for (int j = 0; j < t->columns(); ++j) { QTextCursor k = t->cellAt(i, j).firstCursorPosition(); k.setBlockFormat(b); }
}

void Documento::montar(QTextCursor &c, const QStringList &linhas, bool primeira, bool vazia)
{
    static const QRegularExpression cab(QStringLiteral("^(#{1,6})\\s+(.*)$")), tarefa(QStringLiteral("^\\s*[-*+]\\s+\\[([ xX])\\]\\s?(.*)$")), ponto(QStringLiteral("^\\s*[-*+]\\s+(.*)$")), numero(QStringLiteral("^\\s*\\d{1,3}[.)]\\s+(.*)$")),
        foto(QStringLiteral("^!\\[(.*?)\\]\\((?:\\.\\./)*\\.anexos/([^)]+)\\)$")), voz(QStringLiteral("^\\[(.*?)\\]\\((?:\\.\\./)*\\.anexos/([^)]+)\\)$"));
    bool nova = primeira || vazia, titulo = primeira;       // "nova": o cursor já está numa linha vazia para usar
    const auto linha = [&](int tipo) { if (nova) { c.setBlockFormat(formato(tipo)); c.setBlockCharFormat({}); nova = false; } else c.insertBlock(formato(tipo), {}); c.setCharFormat({}); };
    if (titulo && !linhas.isEmpty() && !linhas.first().startsWith(QLatin1String("# "))) { linha(Titulo); titulo = false; }
    for (qsizetype i = 0; i < linhas.size(); ++i) {
        QString l = linhas[i]; const QString s = l.trimmed();
        if (s.isEmpty()) continue;
        if (s == QLatin1String("&nbsp;")) { linha(Paragrafo); continue; }
        if (s.startsWith(QLatin1Char('|'))) {
            QStringList t; while (i < linhas.size() && linhas[i].trimmed().startsWith(QLatin1Char('|'))) t << linhas[i++].trimmed(); --i;
            linha(Paragrafo); montarTabela(c, t); nova = true; c.setBlockFormat(formato(Paragrafo)); continue;
        }
        if (const auto m = foto.match(s); m.hasMatch()) { linha(Anexo); inserirAnexo(c, QUrl::fromPercentEncoding(m.captured(2).toUtf8()), semEscapes(m.captured(1))); continue; }
        if (const auto m = voz.match(s); m.hasMatch()) { linha(Anexo); inserirAnexo(c, QUrl::fromPercentEncoding(m.captured(2).toUtf8()), semEscapes(m.captured(1))); continue; }
        if (const auto m = cab.match(s); m.hasMatch()) { linha(titulo ? Titulo : Subtitulo); titulo = false; inserirLinha(c, m.captured(2)); continue; }
        if (const auto m = tarefa.match(l); m.hasMatch()) { linha(m.captured(1) == QLatin1String(" ") ? Tarefa : Feita); inserirLinha(c, m.captured(2)); continue; }
        if (const auto m = ponto.match(l); m.hasMatch()) { linha(Ponto); inserirLinha(c, m.captured(1)); continue; }
        if (const auto m = numero.match(l); m.hasMatch()) { linha(Numero); inserirLinha(c, m.captured(1)); continue; }
        // parágrafo: linhas seguidas são o mesmo parágrafo
        QString p = s;
        while (i + 1 < linhas.size()) {
            const QString n = linhas[i + 1].trimmed();
            if (n.isEmpty() || n.startsWith(QLatin1Char('|')) || n == QLatin1String("&nbsp;") || cab.match(n).hasMatch() || ponto.match(n).hasMatch() || numero.match(n).hasMatch() || foto.match(n).hasMatch() || voz.match(n).hasMatch()) break;
            p += QLatin1Char(' ') + n; ++i;
        }
        linha(Paragrafo); inserirLinha(c, p);
    }
}

void Documento::carregar(const QString &md)
{
    QTextDocument *d = doc(); if (!d) return;
    m_carregando = true; m_pendNegrito = m_pendItalico = m_pendRiscado = -1;
    d->setUndoRedoEnabled(false);
    QTextCursor c(d); c.beginEditBlock(); c.select(QTextCursor::Document); c.removeSelectedText(); c.setBlockFormat(formato(Titulo)); c.setCharFormat({}); c.setBlockCharFormat({});
    QString t = md;
    if (t.startsWith(QLatin1String("---\n"))) { const int fim = int(t.indexOf(QLatin1String("\n---"), 4)); if (fim > 0) t = t.mid(fim + 4); }
    montar(c, t.split(QLatin1Char('\n')), true);
    c.endEditBlock();
    // depois de uma foto ou tabela no fim, uma linha para continuar escrevendo
    if (tipoDe(d->lastBlock()) == Anexo) { QTextCursor f(d); f.movePosition(QTextCursor::End); f.insertBlock(formato(Paragrafo), {}); }
    d->setUndoRedoEnabled(true);
    m_carregando = false;
    verMarcas(true);        // (nota nova: avisa sempre, mesmo sem nenhuma marca; senão as caixinhas e a foto da anterior continuavam desenhadas)
}

// ─── nota → Markdown
static QString comEscapes(QString s)
{
    static const QRegularExpression e(QStringLiteral("([\\\\*~`|]|(?<![\\p{L}\\p{N}])_|_(?![\\p{L}\\p{N}])|\\[(?=[^\\]]*\\]\\())")); s.replace(e, QStringLiteral("\\\\1"));
    return s.replace(QChar::LineSeparator, QStringLiteral("<br>")).remove(QChar::ObjectReplacementCharacter);
}
QString Documento::linhaMarkdown(const QTextBlock &b)
{
    QString r;
    for (auto it = b.begin(); !it.atEnd(); ++it) {
        const QTextCharFormat f = it.fragment().charFormat(); QString t = it.fragment().text();
        const QString miolo = t.trimmed(); if (miolo.isEmpty()) { r += comEscapes(t); continue; }
        // os sinais ficam colados nas palavras: "**negrito** " e não "**negrito **"
        const qsizetype a = t.indexOf(miolo[0]), fim = t.lastIndexOf(miolo[miolo.size() - 1]) + 1;
        QString m = comEscapes(t.mid(a, fim - a));
        if (f.isAnchor()) m = QLatin1Char('[') + m + QStringLiteral("](") + f.anchorHref() + QLatin1Char(')');
        if (f.fontItalic()) m = QLatin1Char('*') + m + QLatin1Char('*');
        if (f.fontWeight() >= QFont::DemiBold) m = QStringLiteral("**") + m + QStringLiteral("**");
        if (f.fontStrikeOut()) m = QStringLiteral("~~") + m + QStringLiteral("~~");
        r += t.left(a) + m + t.mid(fim);
    }
    return r;
}
QString Documento::markdown() const { return markdownDe(doc()); }
QString Documento::markdownDe(const QTextDocument *d)
{
    if (!d) return {};
    QStringList s; int antes = -1, n = 0;
    const auto por = [&](const QString &l, int tipo) {
        const bool lista = tipo >= Ponto && tipo <= Feita, colada = lista && (antes == tipo || (tipo >= Tarefa && antes >= Tarefa && antes <= Feita));
        if (!s.isEmpty() && !colada) s << QString();
        s << l; antes = tipo;
    };
    for (auto it = d->rootFrame()->begin(); !it.atEnd(); ++it) {
        if (auto *t = qobject_cast<QTextTable *>(it.currentFrame())) {
            QStringList l;
            for (int i = 0; i < t->rows(); ++i) {
                QString x = QStringLiteral("|");
                for (int j = 0; j < t->columns(); ++j) { QStringList p; const auto c = t->cellAt(i, j); for (auto k = c.begin(); !k.atEnd(); ++k) p << linhaMarkdown(k.currentBlock()); x += QLatin1Char(' ') + p.join(QStringLiteral("<br>")) + QStringLiteral(" |"); }
                l << x; if (i == 0) l << QStringLiteral("|") + QStringLiteral(" --- |").repeated(t->columns());
            }
            por(l.join(QLatin1Char('\n')), 50); continue;
        }
        const QTextBlock b = it.currentBlock(); if (!b.isValid()) continue;
        const int tipo = tipoDe(b);
        for (auto f = b.begin(); !f.atEnd(); ++f) if (const QTextCharFormat c = f.fragment().charFormat(); c.hasProperty(Arquivo) && f.fragment().text().contains(QChar::ObjectReplacementCharacter)) {
            const QString a = c.stringProperty(Arquivo); const bool voz = c.toImageFormat().height() < 100;
            por((voz ? QStringLiteral("[") : QStringLiteral("![")) + comEscapes(c.stringProperty(Legenda)) + QStringLiteral("](.anexos/") + QString::fromLatin1(QUrl::toPercentEncoding(a)) + QLatin1Char(')'), Anexo);
        }
        if (tipo == Anexo) continue;
        QString l = linhaMarkdown(b);
        if (tipo == Titulo) { por(QStringLiteral("# ") + l, Titulo); continue; }
        if (tipo == Paragrafo || tipo == Subtitulo) {
            // (a linha vazia que o Qt sempre põe antes de uma tabela não é da nota)
            auto prox = it; ++prox; if (l.trimmed().isEmpty() && !prox.atEnd() && qobject_cast<QTextTable *>(prox.currentFrame())) continue;
            if (l.trimmed().isEmpty()) { if (b == d->lastBlock()) continue; por(QStringLiteral("&nbsp;"), Paragrafo); continue; }
            static const QRegularExpression parece(QStringLiteral("^(\\s*)([-+#]|\\d{1,3}[.)])(?=\\s)")); if (tipo == Paragrafo) l.replace(parece, QStringLiteral("\\1\\\\2"));
        }
        if (tipo == Numero) n = antes == Numero ? n + 1 : 1;
        por(tipo == Subtitulo ? QStringLiteral("## ") + l : tipo == Ponto ? QStringLiteral("- ") + l : tipo == Numero ? QString::number(n) + QStringLiteral(". ") + l
            : tipo == Tarefa ? QStringLiteral("- [ ] ") + l : tipo == Feita ? QStringLiteral("- [x] ") + l : l, tipo);
    }
    return s.join(QLatin1Char('\n')) + QLatin1Char('\n');
}
QString Documento::titulo() const { return doc() ? doc()->firstBlock().text().simplified() : QString(); }
QString Documento::textoPuro() const { return textoDe(doc()); }
QString Documento::textoDe(const QTextDocument *d)
{
    if (!d) return {};
    QStringList l; int n = 0;
    for (QTextBlock b = d->begin(); b.isValid(); b = b.next()) {
        const int t = tipoDe(b); if (t == Anexo) continue;
        n = t == Numero ? n + 1 : 0;
        l << (t == Tarefa ? QStringLiteral("☐ ") : t == Feita ? QStringLiteral("☑ ") : t == Ponto ? QStringLiteral("• ") : t == Numero ? QString::number(n) + QStringLiteral(". ") : QString()) + b.text().replace(QChar::LineSeparator, QLatin1Char('\n'));
    }
    return l.join(QLatin1Char('\n')).trimmed();
}
void Documento::limparDesfazer() { if (doc()) doc()->clearUndoRedoStacks(); }

// ─── o que está ligado onde está o cursor
QVariantMap Documento::estado(int de, int ate) const
{
    QTextDocument *d = doc(); if (!d) return {};
    QTextCursor c(d); c.setPosition(qBound(0, de < ate ? de + 1 : de, d->characterCount() - 1)); const QTextCharFormat f = c.charFormat(); const int t = tipoDe(c.block());
    return {{QStringLiteral("tipo"), t}, {QStringLiteral("negrito"), m_pendNegrito >= 0 ? m_pendNegrito == 1 : f.fontWeight() >= QFont::DemiBold}, {QStringLiteral("italico"), m_pendItalico >= 0 ? m_pendItalico == 1 : f.fontItalic()},
            {QStringLiteral("riscado"), m_pendRiscado >= 0 ? m_pendRiscado == 1 : f.fontStrikeOut()}, {QStringLiteral("tabela"), tabelaEm(d, c.position()) != nullptr}};
}
QTextTable *Documento::tabelaEm(QTextDocument *d, int pos) { QTextCursor c(d); c.setPosition(qBound(0, pos, d->characterCount() - 1)); return c.currentTable(); }

// ─── teclas
bool Documento::tecla(int k, int mods, const QString &texto, int de, int ate)
{
    QTextDocument *d = doc(); if (!d) return false;
    QTextCursor c(d); c.setPosition(de); QTextBlock b = c.block(); const int tipo = tipoDe(b); QTextTable *tab = c.currentTable();
    const bool simples = !(mods & (Qt::ControlModifier | Qt::AltModifier | Qt::MetaModifier));
    if (tab && (k == Qt::Key_Tab || k == Qt::Key_Backtab)) {
        const QTextTableCell x = tab->cellAt(c); int i = x.row() * tab->columns() + x.column() + (k == Qt::Key_Tab ? 1 : -1);
        if (i >= tab->rows() * tab->columns()) mexerTabela(QStringLiteral("linha"), de);
        if (i >= 0) Q_EMIT irPara(tab->cellAt(i / tab->columns(), i % tab->columns()).firstCursorPosition().position());
        return true;
    }
    if (tab) return false;
    if ((k == Qt::Key_Return || k == Qt::Key_Enter) && simples) {
        c.beginEditBlock();
        if (ate > de) { c.setPosition(ate, QTextCursor::KeepAnchor); c.removeSelectedText(); b = c.block(); }
        if (mods & Qt::ShiftModifier) c.insertText(QString(QChar::LineSeparator));
        else if (tipo >= Ponto && tipo <= Feita && b.text().isEmpty()) c.setBlockFormat(formato(Paragrafo));
        else if (tipo >= Ponto && tipo <= Feita) c.insertBlock(formato(tipo == Feita ? Tarefa : tipo), c.charFormat());
        else if (tipo == Subtitulo && c.atBlockStart() && !b.text().isEmpty()) { const QTextBlockFormat f = c.blockFormat(); c.insertBlock(f); QTextCursor p(d); p.setPosition(de); p.setBlockFormat(formato(Paragrafo)); }
        else c.insertBlock(formato(Paragrafo), tipo == Paragrafo ? c.charFormat() : QTextCharFormat());
        c.endEditBlock(); Q_EMIT irPara(c.position());
        return true;
    }
    if (k == Qt::Key_Backspace && de == ate && simples && c.atBlockStart()) {
        if (tipo >= Subtitulo && tipo <= Feita) { c.setBlockFormat(formato(Paragrafo)); return true; }
        const QTextBlock a = b.previous();
        if (a.isValid() && tipoDe(a) == Anexo) {
            // depois de uma foto: a linha vazia some; com texto, o cursor vai para o lado da foto
            if (b.text().isEmpty() && b.next().isValid()) { c.deletePreviousChar(); }
            Q_EMIT irPara(a.position() + a.length() - 1);
            return true;
        }
        if (a.isValid() && b.text().isEmpty() && QTextCursor(a).currentTable()) return true;
        return false;
    }
    if ((k == Qt::Key_Backspace || k == Qt::Key_Delete) && de == ate && tipo == Anexo) { tirarAnexo(b.blockNumber()); return true; }
    if (k == Qt::Key_Delete && de == ate && c.atBlockEnd() && b.next().isValid() && tipoDe(b.next()) == Anexo) { tirarAnexo(b.next().blockNumber()); return true; }
    if (!simples || texto.isEmpty() || !texto[0].isPrint()) return false;
    if (tipo == Anexo && de == ate) {      // escrever ao lado de uma foto: começa uma linha embaixo dela
        c.movePosition(QTextCursor::EndOfBlock); c.insertBlock(formato(Paragrafo), {}); Q_EMIT irPara(c.position());
        c.insertText(texto); Q_EMIT irPara(c.position()); return true;
    }
    if (texto == QLatin1String(" ") && de == ate && tipo != Titulo) {
        const QString antes = b.text().left(de - b.position());
        static const QHash<QString, int> sinais{{QStringLiteral("-"), Ponto}, {QStringLiteral("*"), Ponto}, {QStringLiteral("1."), Numero}, {QStringLiteral("1)"), Numero}, {QStringLiteral("[]"), Tarefa}, {QStringLiteral("[ ]"), Tarefa}, {QStringLiteral("[x]"), Feita}, {QStringLiteral("#"), Subtitulo}, {QStringLiteral("##"), Subtitulo}};
        const auto s = sinais.constFind(antes);
        if (s != sinais.cend() && (tipo == Paragrafo || tipo == Ponto)) {
            c.beginEditBlock(); c.setPosition(b.position()); c.setPosition(de, QTextCursor::KeepAnchor); c.removeSelectedText(); c.setBlockFormat(formato(*s)); c.endEditBlock(); return true;
        }
    }
    return false;
}

void Documento::alternar(int tipo, int de, int ate)
{
    QTextDocument *d = doc(); if (!d) return;
    QTextBlock a = d->findBlock(de), z = d->findBlock(ate); QList<int> l; bool todos = true;
    for (QTextBlock b = a; b.isValid() && b.blockNumber() <= z.blockNumber(); b = b.next()) {
        const int t = tipoDe(b); if (t == Titulo || t == Anexo || tabelaEm(d, b.position())) continue;
        l << b.blockNumber(); todos = todos && (t == tipo || (tipo == Tarefa && t == Feita));
    }
    if (l.isEmpty()) {       // só o título: a lista começa na linha de baixo
        if (tipoDe(a) != Titulo || tabelaEm(d, de)) return;
        QTextCursor c(d); c.setPosition(a.position() + a.length() - 1); c.insertBlock(formato(tipo), {}); Q_EMIT irPara(c.position()); return;
    }
    QTextCursor c(d); c.beginEditBlock();
    for (int n : l) { c.setPosition(d->findBlockByNumber(n).position()); c.setBlockFormat(formato(todos ? Paragrafo : tipo)); }
    c.endEditBlock();
}
void Documento::marcar(int n)
{
    QTextDocument *d = doc(); if (!d) return;
    const QTextBlock b = d->findBlockByNumber(n); const int t = tipoDe(b); if (t != Tarefa && t != Feita) return;
    QTextCursor c(b); c.setBlockFormat(formato(t == Tarefa ? Feita : Tarefa));
}
void Documento::letra(const QString &qual, int de, int ate)
{
    QTextDocument *d = doc(); if (!d) return;
    const QVariantMap e = estado(de, ate); const bool ligar = !e.value(qual).toBool();
    if (de == ate) { (qual == QLatin1String("negrito") ? m_pendNegrito : qual == QLatin1String("italico") ? m_pendItalico : m_pendRiscado) = ligar; return; }
    QTextCharFormat f;
    if (qual == QLatin1String("negrito")) f.setFontWeight(ligar ? QFont::Bold : QFont::Normal); else if (qual == QLatin1String("italico")) f.setFontItalic(ligar); else f.setFontStrikeOut(ligar);
    QTextCursor c(d); c.setPosition(de); c.setPosition(ate, QTextCursor::KeepAnchor); c.mergeCharFormat(f);
}

// ─── anexos e tabelas
void Documento::porAnexo(const QString &arquivo, const QString &legenda, int de, int ate)
{
    QTextDocument *d = doc(); if (!d) return;
    QTextCursor c(d); c.setPosition(de); c.beginEditBlock();
    if (ate > de) { c.setPosition(ate, QTextCursor::KeepAnchor); c.removeSelectedText(); }
    if (QTextTable *t = c.currentTable()) { c = t->lastCursorPosition(); c.movePosition(QTextCursor::NextBlock); }
    const int tipo = tipoDe(c.block());
    if (tipo != Titulo && c.block().text().isEmpty()) c.setBlockFormat(formato(Anexo));
    else { c.movePosition(QTextCursor::EndOfBlock); c.insertBlock(formato(Anexo), {}); }
    inserirAnexo(c, arquivo, legenda);
    const QTextBlock n = c.block().next();
    if (!n.isValid() || tipoDe(n) == Anexo) c.insertBlock(formato(Paragrafo), {}); else c.setPosition(n.position());
    c.endEditBlock(); Q_EMIT irPara(c.position());
}
void Documento::trocarAnexo(const QString &velho, const QString &novo)
{
    QTextDocument *d = doc(); if (!d) return;
    for (QTextBlock b = d->begin(); b.isValid(); b = b.next()) for (auto it = b.begin(); !it.atEnd(); ++it) if (it.fragment().charFormat().stringProperty(Arquivo) == velho) {
        const QString leg = it.fragment().charFormat().stringProperty(Legenda); QTextCursor c(d); c.beginEditBlock(); c.setPosition(it.fragment().position()); c.deleteChar(); inserirAnexo(c, novo, leg); c.endEditBlock(); return;
    }
}
void Documento::tirarAnexo(int n)
{
    QTextDocument *d = doc(); if (!d) return;
    const QTextBlock b = d->findBlockByNumber(n); if (!b.isValid() || tipoDe(b) != Anexo) return;
    QTextCursor c(b); c.beginEditBlock(); c.movePosition(QTextCursor::EndOfBlock, QTextCursor::KeepAnchor); c.removeSelectedText(); c.setBlockFormat(formato(Paragrafo)); c.setCharFormat({});
    if (b.next().isValid() && b.next().text().isEmpty() && tipoDe(b.next()) == Paragrafo && !QTextCursor(b.next()).currentTable()) c.deleteChar();
    c.endEditBlock(); Q_EMIT irPara(c.position());
}
void Documento::porTabela(int linhas, int colunas, int de, int ate)
{
    QTextDocument *d = doc(); if (!d) return;
    QTextCursor c(d); c.setPosition(qMax(de, ate)); if (c.currentTable()) return;
    c.beginEditBlock();
    if (!c.block().text().isEmpty() || tipoDe(c.block()) != Paragrafo) { c.movePosition(QTextCursor::EndOfBlock); c.insertBlock(formato(Paragrafo), {}); }
    QTextTable *t = c.insertTable(linhas, colunas); tabelaBonita(t);
    c.endEditBlock();
    // a linha depois da tabela tem o jeito de um parágrafo (o Qt cria uma sozinho)
    QTextCursor f = t->lastCursorPosition(); f.movePosition(QTextCursor::NextBlock); if (!f.currentTable()) f.setBlockFormat(formato(Paragrafo));
    Q_EMIT irPara(t->cellAt(0, 0).firstCursorPosition().position());
}
void Documento::mexerTabela(const QString &como, int pos)
{
    QTextDocument *d = doc(); if (!d) return;
    QTextTable *t = tabelaEm(d, pos); if (!t) return;
    QTextCursor c(d); c.setPosition(pos); const QTextTableCell x = t->cellAt(c); const int l = x.row(), k = x.column();
    QTextCursor e(d); e.beginEditBlock();
    if (como == QLatin1String("linha")) { t->insertRows(l + 1, 1); tabelaBonita(t); }
    else if (como == QLatin1String("coluna")) { t->insertColumns(k + 1, 1); tabelaBonita(t); }
    else if (como == QLatin1String("tirarLinha") && t->rows() > 1) t->removeRows(l, 1);
    else if (como == QLatin1String("tirarColuna") && t->columns() > 1) { t->removeColumns(k, 1); tabelaBonita(t); }
    else t->removeRows(0, t->rows());
    e.endEditBlock();
}
QVariantMap Documento::trecho(int de, int ate) const
{
    QTextDocument *d = doc(); if (!d || ate <= de) return {};
    QTextCursor c(d); c.setPosition(de); const QTextBlock b0 = c.block(); c.setPosition(ate, QTextCursor::KeepAnchor);
    QTextDocument x; QTextCursor k(&x); k.insertFragment(c.selection());
    // a primeira linha leva o tipo dela só se foi pega desde o começo; pedaço de uma linha é só texto
    const bool pedaco = b0 == d->findBlock(ate) && !(de == b0.position() && ate == b0.position() + b0.length() - 1);
    { QTextCursor p(x.firstBlock()); if (!p.currentTable()) p.setBlockFormat(de == b0.position() && !pedaco ? b0.blockFormat() : formato(Paragrafo)); }
    const QString md = markdownDe(&x); QString t = textoDe(&x);
    return {{QStringLiteral("md"), md.trimmed()}, {QStringLiteral("texto"), t}};
}
void Documento::colarNota(const QString &md, int de, int ate)
{
    QTextDocument *d = doc(); if (!d) return;
    const QStringList l = md.split(QLatin1Char('\n'));
    static const QRegularExpression bloco(QStringLiteral("^(#{1,6} |[-*+] |\\d{1,3}[.)] |\\||!\\[|\\[[^\\]]*\\]\\(\\.anexos/)"));
    QTextCursor c(d); c.setPosition(de); c.beginEditBlock();
    if (ate > de) { c.setPosition(ate, QTextCursor::KeepAnchor); c.removeSelectedText(); }
    if (l.size() == 1 && !bloco.match(l.first()).hasMatch()) inserirLinha(c, l.first());
    else if (c.currentTable()) { QTextDocument x; QTextCursor k(&x); Documento y; y.montar(k, l, false, true); c.insertText(textoDe(&x).replace(QLatin1Char('\n'), QChar::LineSeparator)); }
    else { const bool vazia = c.block().text().isEmpty() && tipoDe(c.block()) != Titulo; if (!vazia && !c.atBlockEnd() && !c.atBlockStart()) { c.insertBlock(formato(Paragrafo), {}); c.movePosition(QTextCursor::PreviousBlock); c.movePosition(QTextCursor::EndOfBlock); } montar(c, l, false, vazia); }
    c.endEditBlock(); Q_EMIT irPara(c.position());
}
void Documento::colarTexto(const QString &texto, int de, int ate)
{
    QTextDocument *d = doc(); if (!d) return;
    QTextCursor c(d); c.setPosition(de); c.beginEditBlock();
    if (ate > de) { c.setPosition(ate, QTextCursor::KeepAnchor); c.removeSelectedText(); }
    QString t = texto; t.replace(QStringLiteral("\r\n"), QStringLiteral("\n")); t.replace(QLatin1Char('\r'), QLatin1Char('\n'));
    while (t.endsWith(QLatin1Char('\n'))) t.chop(1);
    if (c.currentTable() || !t.contains(QLatin1Char('\n'))) c.insertText(t.replace(QLatin1Char('\n'), QChar::LineSeparator));
    else {
        // cada linha colada é uma linha da nota; "- ", "1. " e "[ ]" viram lista e tarefa
        static const QRegularExpression tarefa(QStringLiteral("^\\s*(?:[-*+]\\s+)?(?:\\[([ xX]?)\\]|([☐☑☒✓✔]))\\s*(.*)$")), ponto(QStringLiteral("^\\s*[-*+•·–]\\s+(.*)$")), numero(QStringLiteral("^\\s*\\d{1,3}[.)]\\s+(.*)$")), cab(QStringLiteral("^#{1,6}\\s+(.*)$"));
        const QStringList ls = t.split(QLatin1Char('\n')); bool primeira = true;
        for (const QString &l : ls) {
            int tipo = Paragrafo; QString s = l;
            if (const auto m = tarefa.match(l); m.hasMatch()) { tipo = m.captured(1).toLower() == QLatin1String("x") || (!m.captured(2).isEmpty() && m.captured(2) != QStringLiteral("☐")) ? Feita : Tarefa; s = m.captured(3); }
            else if (const auto m2 = ponto.match(l); m2.hasMatch()) { tipo = Ponto; s = m2.captured(1); }
            else if (const auto m3 = numero.match(l); m3.hasMatch()) { tipo = Numero; s = m3.captured(1); }
            else if (const auto m4 = cab.match(l); m4.hasMatch()) { tipo = Subtitulo; s = m4.captured(1); }
            if (primeira) { if (c.block().text().isEmpty() && tipoDe(c.block()) != Titulo) c.setBlockFormat(formato(tipo)); primeira = false; }
            else { if (l.trimmed().isEmpty() && tipoDe(c.block()) == Paragrafo) continue; c.insertBlock(formato(tipo), {}); }       // linha em branco entre parágrafos: o espaço já existe
            c.insertText(s.trimmed());
        }
    }
    c.endEditBlock(); Q_EMIT irPara(c.position());
}
QString Documento::linkEm(int pos) const
{
    QTextDocument *d = doc(); if (!d || pos < 0) return {};
    QTextCursor c(d); c.setPosition(qMin(pos + 1, d->characterCount() - 1)); if (c.charFormat().isAnchor()) return c.charFormat().anchorHref();
    const QTextBlock b = d->findBlock(pos); const QString t = b.text(); const int p = pos - b.position();
    static const QRegularExpression url(QStringLiteral("(?:https?://|www\\.)[^\\s<>\"]+[^\\s<>\".,;:!?)\\]]"));
    for (auto it = url.globalMatch(t); it.hasNext();) { const auto m = it.next(); if (p >= m.capturedStart() && p < m.capturedEnd()) return m.captured().startsWith(QLatin1String("www")) ? QStringLiteral("https://") + m.captured() : m.captured(); }
    return {};
}

// ─── depois de cada mudança
void Documento::chegou(int pos, int tirou, int pos2)
{
    m_depois.start();
    if (m_carregando) return;
    if (pos2 > 0 && (m_pendNegrito >= 0 || m_pendItalico >= 0 || m_pendRiscado >= 0) && pos2 <= 40 && tirou <= 1) { m_novoDe = pos; m_novoAte = pos + pos2; }
    m_arruma.start();
    Q_EMIT mudou();
}
void Documento::arrumar()
{
    QTextDocument *d = doc(); if (!d) return;
    if (m_novoDe >= 0) {
        QTextCharFormat f; if (m_pendNegrito >= 0) f.setFontWeight(m_pendNegrito ? QFont::Bold : QFont::Normal); if (m_pendItalico >= 0) f.setFontItalic(m_pendItalico); if (m_pendRiscado >= 0) f.setFontStrikeOut(m_pendRiscado);
        const int a = m_novoDe, z = qMin(m_novoAte, d->characterCount() - 1); m_novoDe = -1; m_pendNegrito = m_pendItalico = m_pendRiscado = -1;
        QTextCursor c(d); c.setPosition(a); c.setPosition(z, QTextCursor::KeepAnchor);
        if (c.hasSelection() && !c.selectedText().contains(QChar::ParagraphSeparator)) { c.joinPreviousEditBlock(); c.mergeCharFormat(f); c.endEditBlock(); }
    }
    // a primeira linha é sempre o título; e só ela
    if (tipoDe(d->firstBlock()) != Titulo && !QTextCursor(d->firstBlock()).currentTable()) { QTextCursor c(d->firstBlock()); c.joinPreviousEditBlock(); c.setBlockFormat(formato(Titulo)); c.endEditBlock(); }
    for (QTextBlock b = d->firstBlock().next(); b.isValid(); b = b.next()) if (tipoDe(b) == Titulo) { QTextCursor c(b); c.joinPreviousEditBlock(); c.setBlockFormat(formato(Paragrafo)); c.endEditBlock(); }
}
void Documento::verMarcas(bool sempre)
{
    QTextDocument *d = doc(); if (!d) return;
    QVariantList l; int n = 0; auto *lay = d->documentLayout();
    for (QTextBlock b = d->begin(); b.isValid(); b = b.next()) {
        const int t = tipoDe(b); n = t == Numero ? n + 1 : 0;
        if (t < Ponto) continue;
        const QRectF r = lay->blockBoundingRect(b);
        QVariantMap m{{QStringLiteral("tipo"), t}, {QStringLiteral("bloco"), b.blockNumber()}, {QStringLiteral("y"), r.y()}, {QStringLiteral("h"), r.height()}, {QStringLiteral("pos"), b.position()}};
        if (t == Numero) m[QStringLiteral("n")] = n;
        if (t == Anexo) {
            QString a, leg; for (auto it = b.begin(); !it.atEnd(); ++it) if (it.fragment().charFormat().hasProperty(Arquivo)) { a = it.fragment().charFormat().stringProperty(Arquivo); leg = it.fragment().charFormat().stringProperty(Legenda); }
            if (a.isEmpty()) continue;
            m[QStringLiteral("arquivo")] = a; m[QStringLiteral("legenda")] = leg;
        }
        l << m;
    }
    const bool st = d->firstBlock().text().isEmpty(), vz = d->characterCount() <= 1;
    if (sempre || l != m_marcas || st != m_semTitulo || vz != m_vazia) { m_marcas = l; m_semTitulo = st; m_vazia = vz; Q_EMIT marcasMudaram(); }
}

// ─── para o papel
QString Documento::html(const QString &md, bool semTitulo)
{
    Documento x; QTextDocument d; QTextCursor c(&d); QString t = md;
    if (t.startsWith(QLatin1String("---\n"))) { const int fim = int(t.indexOf(QLatin1String("\n---"), 4)); if (fim > 0) t = t.mid(fim + 4); }
    c.setBlockFormat(formato(Titulo)); x.montar(c, t.split(QLatin1Char('\n')), true);
    QString h = QStringLiteral("<html><body style='font-family:Inter; font-size:11pt; color:#1C1F26'>"); int n = 0;
    const auto linha = [](const QTextBlock &b) {
        QString r;
        for (auto it = b.begin(); !it.atEnd(); ++it) {
            const auto f = it.fragment().charFormat(); if (f.hasProperty(Arquivo)) continue;
            QString s = it.fragment().text().toHtmlEscaped().replace(QChar::LineSeparator, QStringLiteral("<br>"));
            if (f.isAnchor()) s = QStringLiteral("<a href='%1'>%2</a>").arg(f.anchorHref().toHtmlEscaped(), s);
            if (f.fontWeight() >= QFont::DemiBold) s = QStringLiteral("<b>") + s + QStringLiteral("</b>");
            if (f.fontItalic()) s = QStringLiteral("<i>") + s + QStringLiteral("</i>");
            if (f.fontStrikeOut()) s = QStringLiteral("<s>") + s + QStringLiteral("</s>");
            r += s;
        }
        return r;
    };
    for (auto it = d.rootFrame()->begin(); !it.atEnd(); ++it) {
        if (auto *tb = qobject_cast<QTextTable *>(it.currentFrame())) {
            h += QStringLiteral("<table width='100%' border='1' cellspacing='0' cellpadding='6' style='border-collapse:collapse; border-style:solid; border-width:1px; border-color:#B9BCC6; margin-top:8px; margin-bottom:12px'>");
            for (int i = 0; i < tb->rows(); ++i) { h += QStringLiteral("<tr>"); for (int j = 0; j < tb->columns(); ++j) { QStringList p; const auto ce = tb->cellAt(i, j); for (auto k = ce.begin(); !k.atEnd(); ++k) p << linha(k.currentBlock()); h += QStringLiteral("<td style='border-style:solid; border-width:1px; border-color:#B9BCC6'>") + p.join(QStringLiteral("<br>")) + QStringLiteral("</td>"); } h += QStringLiteral("</tr>"); }
            h += QStringLiteral("</table>"); continue;
        }
        const QTextBlock b = it.currentBlock(); const int tp = tipoDe(b); const QString s = linha(b); n = tp == Numero ? n + 1 : 0;
        switch (tp) {
        case Titulo: if (!semTitulo && !s.isEmpty()) h += QStringLiteral("<p style='font-size:22pt; font-weight:700; margin-top:0; margin-bottom:14px'>") + s + QStringLiteral("</p>"); break;
        case Subtitulo: h += QStringLiteral("<p style='font-size:15pt; font-weight:700; margin-top:16px; margin-bottom:7px'>") + s + QStringLiteral("</p>"); break;
        case Ponto: h += QStringLiteral("<p style='margin-top:0; margin-bottom:5px; margin-left:24px; text-indent:-21px'>•&nbsp;&nbsp;") + s + QStringLiteral("</p>"); break;
        case Numero: h += QStringLiteral("<p style='margin-top:0; margin-bottom:5px; margin-left:24px; text-indent:-15px'>%1.&nbsp;").arg(n) + s + QStringLiteral("</p>"); break;
        case Tarefa: h += QStringLiteral("<p style='margin-top:0; margin-bottom:7px'>☐&nbsp;&nbsp;") + s + QStringLiteral("</p>"); break;
        case Feita: h += QStringLiteral("<p style='margin-top:0; margin-bottom:7px; color:#777A82'>☑&nbsp;&nbsp;<s>") + s + QStringLiteral("</s></p>"); break;
        case Anexo: for (auto f = b.begin(); !f.atEnd(); ++f) { const auto cf = f.fragment().charFormat(); if (!cf.hasProperty(Arquivo)) continue; if (cf.toImageFormat().height() > 100) h += QStringLiteral("<p style='margin-top:11px; margin-bottom:11px'><img src='%1'></p>").arg(cf.stringProperty(Arquivo).toHtmlEscaped()); else h += QStringLiteral("<p style='margin-top:8px; margin-bottom:8px; color:#777A82'>♪ %1</p>").arg(cf.stringProperty(Legenda).toHtmlEscaped()); } break;
        default: h += QStringLiteral("<p style='margin-top:0; margin-bottom:11px'>") + (s.isEmpty() ? QStringLiteral("&nbsp;") : s) + QStringLiteral("</p>");
        }
    }
    return h + QStringLiteral("</body></html>");
}
