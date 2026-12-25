#include "editor.h"
#include "../comum/texto_grande.h"
#include <KSyntaxHighlighting/Definition>
#include <KSyntaxHighlighting/Repository>
#include <KSyntaxHighlighting/SyntaxHighlighter>
#include <KSyntaxHighlighting/Theme>
#include <QAbstractTextDocumentLayout>
#include <QClipboard>
#include <QCryptographicHash>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QGuiApplication>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLocale>
#include <QPainter>
#include <QPdfWriter>
#include <QProcess>
#include <QRegularExpression>
#include <QSaveFile>
#include <QSettings>
#include <QStandardPaths>
#include <QTextBlock>
#include <QTextCursor>
#include <QTextDocument>
#include <QUuid>
#include <Sonnet/Speller>
#include <algorithm>

static QString q(const char *t) { return QString::fromUtf8(t); }
static constexpr qint64 LIMITE = 6 * 1024 * 1024;       // acima disso, só o começo, sem editar
static QString semAcento(const QString &t) { QString r; r.reserve(t.size()); for (const QChar c : t) { const QString d = c.decomposition().isEmpty() ? QString(c) : c.decomposition(); r += c.decompositionTag() == QChar::Canonical ? d.at(0).toLower() : c.toLower(); } return r; }     // mesma quantidade de letras: as posições valem

// ─── texto comum e Markdown
void Prosa::highlightBlock(const QString &t)
{
    if (markdown) {
        static const QRegularExpression cab(QStringLiteral("^#{1,6}\\s")), neg(QStringLiteral("(\\*\\*|__)(?=\\S)(.+?)(?<=\\S)\\1")), ita(QStringLiteral("(?<![*\\w])\\*(?=[^*\\s])([^*]+?)(?<=[^\\s])\\*(?!\\*)")), cod(QStringLiteral("`[^`]+`")), lig(QStringLiteral("\\[[^\\]]+\\]\\([^)]+\\)|https?://\\S+"));
        if (cab.match(t).hasMatch()) { QTextCharFormat f; f.setFontWeight(QFont::Bold); setFormat(0, int(t.size()), f); }
        const auto cada = [&](const QRegularExpression &r, const QTextCharFormat &f) { for (auto it = r.globalMatch(t); it.hasNext();) { const auto m = it.next(); QTextCharFormat g = format(int(m.capturedStart())); g.merge(f); setFormat(int(m.capturedStart()), int(m.capturedLength()), g); } };
        QTextCharFormat n; n.setFontWeight(QFont::Bold); cada(neg, n); QTextCharFormat i; i.setFontItalic(true); cada(ita, i); QTextCharFormat c; c.setFontFamilies({q("JetBrains Mono")}); cada(cod, c); QTextCharFormat l; l.setForeground(link); cada(lig, l);
        if (t.startsWith(QLatin1Char('>'))) { QTextCharFormat f; f.setForeground(suave); setFormat(0, int(t.size()), f); }
    }
    auto *velho = static_cast<Erros *>(currentBlockUserData()); QList<QPair<int, int>> erros; const auto fim = [&] { if ((velho ? velho->l : QList<QPair<int, int>>()) == erros) return; auto *e = new Erros; e->l = erros; setCurrentBlockUserData(e); Q_EMIT riscou(); };
    if (!corrigir || t.size() > 20000) { fim(); return; }
    static const QRegularExpression palavra(QStringLiteral("(?<![\\p{L}\\p{N}@./_-])\\p{L}[\\p{L}'’]*\\p{L}(?:-\\p{L}+)*(?![\\p{L}\\p{N}@/_]|\\.\\p{L})"));
    for (auto it = palavra.globalMatch(t); it.hasNext();) {
        const auto m = it.next(); const QString p = m.captured(); if (p == p.toUpper() || (escrevendo >= 0 && escrevendo >= currentBlock().position() + m.capturedStart() && escrevendo <= currentBlock().position() + m.capturedEnd()) || m_e->certa(p)) continue;       // sigla não é erro
        erros.append({int(m.capturedStart()), int(m.capturedLength())});
    }
    fim();
}

// ─── uma aba
Pagina::Pagina(Editor *e) : QObject(e), m_e(e)
{
    m_conta.setSingleShot(true); m_conta.setInterval(120); connect(&m_conta, &QTimer::timeout, this, [this] { contar(); acharTudo(); });
    // o que não foi salvo vai para um rascunho 2 segundos depois de parar de escrever: faltou luz, ele volta
    m_guarda.setSingleShot(true); m_guarda.setInterval(2000); connect(&m_guarda, &QTimer::timeout, this, [this] {
        if (!m_mudado || !doc()) return; if (m_rascunho.isEmpty()) m_rascunho = Editor::pastaRascunhos() + QLatin1Char('/') + QUuid::createUuid().toString(QUuid::Id128).left(12) + q(".json");
        QSaveFile f(m_rascunho); if (f.open(QIODevice::WriteOnly)) { f.setPermissions(QFile::ReadOwner | QFile::WriteOwner); f.write(QJsonDocument(QJsonObject{{q("caminho"), m_caminho}, {q("texto"), doc()->toPlainText()}}).toJson(QJsonDocument::Compact)); f.commit(); }
    });
    m_fora.setSingleShot(true); m_fora.setInterval(350); connect(&m_fora, &QTimer::timeout, this, [this] {
        if (!m_vigia.files().contains(m_caminho) && QFile::exists(m_caminho)) m_vigia.addPath(m_caminho);
        QFile f(m_caminho); if (!f.open(QIODevice::ReadOnly)) return; const QByteArray r = QCryptographicHash::hash(f.read(LIMITE + 1), QCryptographicHash::Sha1); if (r == m_disco) return; m_disco = r; if (m_mudado) { m_porFora = true; Q_EMIT porForaMudou(); } else recarregar();
    });
    connect(&m_vigia, &QFileSystemWatcher::fileChanged, this, [this] { m_fora.start(); });
    connect(e, &Editor::gostoMudou, this, &Pagina::vestir);
}
Pagina::~Pagina() = default;
void Pagina::setAlvo(QQuickTextDocument *a)
{
    if (a == m_alvo) return; m_alvo = a; Q_EMIT alvoMudou(); if (!doc()) return;
    connect(doc(), &QTextDocument::contentsChange, this, [this](int de, int t, int p) { if (m_pondo || (!t && !p)) return; if (m_prosa) m_prosa->escrevendo = p <= 2 ? de + p : -1; if (!m_mudado) { m_mudado = true; Q_EMIT mudadoMudou(); } if (m_caminho.isEmpty()) Q_EMIT nomeMudou(); m_conta.start(); m_guarda.start(); if (p > 500 || t > 500) TextoGrande::conferir(m_alvo); });
    connect(doc(), &QTextDocument::modificationChanged, this, [this](bool m) { if (!m_pondo && !m && m_mudado && !m_temEspera && doc()->availableUndoSteps() >= 0 && !m_porFora) { m_mudado = false; m_guarda.stop(); apagarRascunho(); Q_EMIT mudadoMudou(); } });      // desfez tudo: voltou a ser o que está no disco
    if (m_temEspera) { const bool m = m_mudado; por(m_espera); m_espera.clear(); m_temEspera = false; if (m) { m_mudado = true; doc()->setModified(true); Q_EMIT mudadoMudou(); } } else por({});
}
void Pagina::por(const QString &t)
{
    if (!doc()) { m_espera = t; m_temEspera = true; return; }
    m_pondo = true; doc()->setUndoRedoEnabled(false); doc()->setPlainText(t); TextoGrande::conferir(m_alvo); vestir(); doc()->setUndoRedoEnabled(true); doc()->setModified(false); m_pondo = false; contar(); acharTudo(); Q_EMIT lido();
}
QString Pagina::nome() const
{
    if (!m_caminho.isEmpty()) return QFileInfo(m_caminho).fileName();
    // sem arquivo ainda: a primeira linha é o nome
    const QString p = (doc() ? doc()->firstBlock().text() : m_espera.section(QLatin1Char('\n'), 0, 0)).simplified(); return p.isEmpty() ? q("Sem nome") : p.size() > 28 ? p.left(27).trimmed() + QChar(0x2026) : p;
}
QString Pagina::nomeSugerido() const { if (!m_caminho.isEmpty()) return QFileInfo(m_caminho).fileName(); static const QRegularExpression ruim(QStringLiteral("[/\\\\:*?\"<>|]")); QString p = doc() ? doc()->firstBlock().text().simplified().left(60).remove(ruim).trimmed() : QString(); return (p.isEmpty() ? q("Texto") : p) + q(".txt"); }

void Pagina::comecar(const QString &c) { m_caminho = c; descobrirTipo(); por({}); Q_EMIT nomeMudou(); }
bool Pagina::lerArquivo(const QString &c)
{
    QFile f(c); if (!f.open(QIODevice::ReadOnly)) return false;
    m_caminho = c; m_motivo.clear(); m_antigo = m_bom = false; m_cod = QStringConverter::Utf8; const bool grande = f.size() > LIMITE; m_grande = grande; const QByteArray d = f.read(grande ? 2 * 1024 * 1024 : LIMITE + 1); sabe(grande ? d + f.read(LIMITE + 1 - d.size()) : d); QString t;
    if (grande) m_motivo = q("Este arquivo é grande demais para mexer aqui (%1). Aparece só o começo").arg(QLocale(QLocale::Portuguese, QLocale::Brazil).formattedDataSize(f.size(), 0, QLocale::DataSizeSIFormat));
    if (const auto e = QStringConverter::encodingForData(d); e) { m_cod = *e; m_bom = true; QStringDecoder dec(*e); t = dec(d); }
    else { QStringDecoder dec(QStringConverter::Utf8); t = dec(d); if (dec.hasError() && !grande) { QStringDecoder w("windows-1252"); m_antigo = true; t = w.isValid() ? QString(w(d)) : QString::fromLatin1(d); } }
    if (t.startsWith(QChar(0xFEFF))) t.remove(0, 1);
    if (d.contains('\0') && m_cod == QStringConverter::Utf8) { if (m_motivo.isEmpty()) m_motivo = q("Este arquivo não é de texto. Mexer nele aqui o estragaria"); t.replace(QChar(0), QChar(0xFFFD)); }
    m_crlf = t.contains(q("\r\n")); if (m_crlf) t.replace(q("\r\n"), q("\n")); t.replace(QLatin1Char('\r'), QLatin1Char('\n'));
    if (m_motivo.isEmpty() && !QFileInfo(c).isWritable() && !QFileInfo(QFileInfo(c).absolutePath()).isWritable()) m_motivo.clear();       // protegido: deixa escrever; a senha é pedida ao guardar
    descobrirTipo(); m_mudado = false; m_porFora = false; por(t); vigiar(); m_e->lembrar(c); Q_EMIT nomeMudou(); Q_EMIT mudadoMudou(); Q_EMIT porForaMudou(); return true;
}
void Pagina::lerRascunho(const QString &r, const QString &) { QFile f(r); if (!f.open(QIODevice::ReadOnly)) return; const QJsonObject o = QJsonDocument::fromJson(f.readAll()).object(); const QString c = o[q("caminho")].toString(); if (!c.isEmpty() && QFile::exists(c)) lerArquivo(c); else m_caminho = c; m_rascunho = r; descobrirTipo(); m_mudado = true; por(o[q("texto")].toString()); if (doc()) doc()->setModified(true); Q_EMIT nomeMudou(); Q_EMIT mudadoMudou(); }
void Pagina::sabe(const QByteArray &d) { m_disco = QCryptographicHash::hash(d, QCryptographicHash::Sha1); }
void Pagina::vigiar() { if (!m_vigia.files().isEmpty()) m_vigia.removePaths(m_vigia.files()); if (!m_caminho.isEmpty()) m_vigia.addPath(m_caminho); }
void Pagina::recarregar() { apagarRascunho(); m_porFora = false; lerArquivo(m_caminho); Q_EMIT porForaMudou(); }
void Pagina::apagarRascunho() { m_guarda.stop(); if (!m_rascunho.isEmpty()) QFile::remove(m_rascunho); m_rascunho.clear(); }
QString Pagina::formato() const { QStringList l; if (m_antigo) l << q("Windows-1252"); else if (m_cod != QStringConverter::Utf8) l << q("UTF-16"); if (m_crlf) l << q("linhas do Windows"); return l.join(q(", ")); }

QByteArray Pagina::emBytes(bool *perdeu) const
{
    QString t = doc()->toPlainText(); if (m_crlf) t.replace(QLatin1Char('\n'), q("\r\n")); *perdeu = false;
    if (m_antigo) { QStringEncoder w("windows-1252"); if (w.isValid()) { const QByteArray b = w(t); if (!w.hasError()) return b; } *perdeu = true; return t.toUtf8(); }      // um símbolo que o formato antigo não tem: vira UTF-8
    QStringEncoder e(m_cod, m_bom ? QStringConverter::Flag::WriteBom : QStringConverter::Flag::Default); return e(t);
}
bool Pagina::guardar(const QString &para)
{
    if (!doc() || !m_motivo.isEmpty()) return true; const QString c = para.isEmpty() ? m_caminho : para; if (c.isEmpty()) return false;
    bool perdeu; const QByteArray b = emBytes(&perdeu); if (perdeu) { m_antigo = false; m_cod = QStringConverter::Utf8; }
    // troca o arquivo inteiro de uma vez, mantendo dono e permissões; atalho (link) grava no arquivo de verdade
    const QString real = QFileInfo(c).isSymLink() ? QFileInfo(c).canonicalFilePath() : c; sabe(b); QSaveFile f(real.isEmpty() ? c : real); f.setDirectWriteFallback(true);
    if (!f.open(QIODevice::WriteOnly) || f.write(b) != b.size() || !f.commit()) {
        if (!QFileInfo(real).isWritable() && QFile::exists(real)) { m_espera = c; Q_EMIT aviso(q("senha")); return true; }
        Q_EMIT aviso(q("Não consegui salvar. ") + f.errorString()); return true;
    }
    const bool outro = c != m_caminho; m_caminho = c; if (outro) { descobrirTipo(); vestir(); m_e->lembrar(c); } apagarRascunho(); m_porFora = false; m_mudado = false; m_pondo = true; doc()->setModified(false); m_pondo = false; vigiar(); Q_EMIT nomeMudou(); Q_EMIT mudadoMudou(); Q_EMIT porForaMudou(); return true;
}
void Pagina::guardarComSenha()
{
    // arquivo do sistema: grava numa cópia e o sistema, com a senha da pessoa, copia por cima (dono e permissões ficam)
    const QString alvo = m_caminho, t = QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation) + q("/athena-editor-") + QUuid::createUuid().toString(QUuid::Id128).left(8); bool perdeu; { QFile f(t); if (!f.open(QIODevice::WriteOnly)) return; f.setPermissions(QFile::ReadOwner | QFile::WriteOwner); f.write(emBytes(&perdeu)); }
    auto *p = new QProcess(this); connect(p, &QProcess::finished, this, [this, p, t](int c) { p->deleteLater(); QFile::remove(t); if (c == 0) { bool x; sabe(emBytes(&x)); apagarRascunho(); m_mudado = false; m_pondo = true; doc()->setModified(false); m_pondo = false; Q_EMIT mudadoMudou(); Q_EMIT aviso(q("Salvo")); } else Q_EMIT aviso(q("Não foi salvo")); });
    p->start(q("pkexec"), {q("cp"), q("--no-preserve=all"), q("--"), t, alvo});
}

// ─── aparência
void Pagina::descobrirTipo()
{
    m_ling.clear(); m_codigo = false; const QFileInfo i(m_caminho); const QString e = i.suffix().toLower();
    if (!m_caminho.isEmpty() && e != q("txt") && e != q("md") && e != q("markdown")) {
        const auto d = m_e->cores()->definitionForFileName(i.fileName()); if (d.isValid() && d.name() != q("None")) { m_ling = d.name(); m_codigo = true; }
        else if (e == q("log") || e == q("csv") || e == q("tsv") || e == q("cfg") || e == q("conf") || i.fileName().startsWith(QLatin1Char('.'))) { m_codigo = true; }
    }
    Q_EMIT tipoMudou();
}
void Pagina::vestir()
{
    QTextDocument *d = doc(); if (!d) return; const bool antes = m_pondo; m_pondo = true; const bool mod = d->isModified();
    const bool escuro = m_e->escuro(), leve = d->characterCount() > 1500000;
    delete m_prosa; m_prosa = nullptr; delete m_cores; m_cores = nullptr; QTextDocument vazio; QSyntaxHighlighter *h = nullptr;
    if (m_codigo && !m_ling.isEmpty() && !leve) {
        m_cores = new KSyntaxHighlighting::SyntaxHighlighter(&vazio); m_cores->setParent(this); auto t = m_e->cores()->theme(escuro ? q("GitHub Dark") : q("GitHub Light")); if (!t.isValid()) t = m_e->cores()->defaultTheme(escuro ? KSyntaxHighlighting::Repository::DarkTheme : KSyntaxHighlighting::Repository::LightTheme); m_cores->setTheme(t); m_cores->setDefinition(m_e->cores()->definitionForName(m_ling)); h = m_cores;
    } else if (!m_codigo && !leve) {
        m_prosa = new Prosa(this, m_e); connect(m_prosa, &Prosa::riscou, this, &Pagina::riscou); m_prosa->markdown = m_caminho.endsWith(q(".md"), Qt::CaseInsensitive) || m_caminho.endsWith(q(".markdown"), Qt::CaseInsensitive); m_prosa->corrigir = m_e->corretor(); m_prosa->suave = escuro ? QColor(160, 164, 176) : QColor(110, 113, 122); m_prosa->link = escuro ? QColor(0x8F, 0xB6, 0xFF) : QColor(0x1F, 0x5F, 0xD6); h = m_prosa;
    }
    // Colorir fora de uma mudança faz o Qt refazer a página a cada linha (12 mil linhas = 17 segundos). Por isso as cores entram junto
    // com uma mudança de entrelinha (1,75 no texto, 1,5 no código), e a página é refeita uma vez só.
    if (h) h->setDocument(d);
    QObject vez; connect(d, &QTextDocument::contentsChange, &vez, [&] { if (h) { auto *x = h; h = nullptr; x->rehighlight(); } });
    const bool desfaz = d->isUndoRedoEnabled(), temPassos = desfaz && (d->isUndoAvailable() || d->isRedoAvailable()); QTextBlockFormat f; f.setLineHeight(m_codigo ? 128 : 144, QTextBlockFormat::ProportionalHeight);
    const bool todas = d->firstBlock().blockFormat().lineHeight() != f.lineHeight() || d->lastBlock().blockFormat().lineHeight() != f.lineHeight(); QTextCursor c(d); if (todas) c.select(QTextCursor::Document);
    if (temPassos && !todas && d->blockCount() < 1500) { if (h) { auto *x = h; h = nullptr; x->rehighlight(); } }       // texto curto: não mexe no refazer
    else if (!temPassos) { if (desfaz) d->setUndoRedoEnabled(false); c.mergeBlockFormat(f); if (desfaz) d->setUndoRedoEnabled(true); } else { c.joinPreviousEditBlock(); c.mergeBlockFormat(f); c.endEditBlock(); }
    d->setModified(mod); m_pondo = antes;
}

// ─── contar e achar
void Pagina::contar()
{
    QTextDocument *d = doc(); if (!d) return; const QLocale br(QLocale::Portuguese, QLocale::Brazil);
    if (m_codigo) { const int n = qMax(1, d->blockCount() - (d->lastBlock().length() <= 1 ? 1 : 0)); m_resumo = br.toString(n) + (n == 1 ? q(" linha") : q(" linhas")) + (m_ling.isEmpty() ? QString() : q(", ") + (m_ling.startsWith(q("Log File")) ? q("registro") : m_ling)); }
    else {
        qint64 n = 0; for (QTextBlock b = d->begin(); b.isValid(); b = b.next()) { const QString t = b.text(); bool dentro = false; for (const QChar c : t) { const bool l = c.isLetterOrNumber() || (dentro && (c == QLatin1Char('-') || c == QLatin1Char('\'') || c == QChar(0x2019) || c == QLatin1Char('.') || c == QLatin1Char(','))); if (l && !dentro) ++n; dentro = l; } }
        const qint64 m = n / 200; m_resumo = n == 0 ? QString() : (n == 1 ? q("1 palavra") : br.toString(n) + q(" palavras")) + (m < 1 ? q(", menos de 1 minuto de leitura") : m == 1 ? q(", 1 minuto de leitura") : m < 60 ? q(", %1 minutos de leitura").arg(m) : q(", %1 h de leitura").arg(br.toString(m / 60., 'f', 1)));
    }
    Q_EMIT contou();
}
static QList<QPair<int, int>> achar(const QTextDocument *d, const QString &o, bool igual, bool inteira)
{
    QList<QPair<int, int>> r; if (o.isEmpty() || !d) return r; const QString p = igual ? o : semAcento(o);
    for (QTextBlock b = d->begin(); b.isValid(); b = b.next()) { const QString t = igual ? b.text() : semAcento(b.text()); for (qsizetype i = t.indexOf(p); i >= 0; i = t.indexOf(p, i + p.size())) { if (inteira && ((i > 0 && t[i - 1].isLetterOrNumber()) || (i + p.size() < t.size() && t[i + p.size()].isLetterOrNumber()))) continue; r.append({b.position() + int(i), b.position() + int(i + p.size())}); if (r.size() > 100000) return r; } }
    return r;
}
void Pagina::acharTudo() { m_achados = achar(doc(), m_procurar, m_igual, m_inteira); Q_EMIT acharMudou(); }
void Pagina::setProcurar(const QString &t) { if (t == m_procurar) return; m_procurar = t; acharTudo(); }
void Pagina::setIgual(bool i) { if (i != m_igual) { m_igual = i; acharTudo(); } }
void Pagina::setInteira(bool i) { if (i != m_inteira) { m_inteira = i; acharTudo(); } }
QVariantList Pagina::acharEntre(int de, int ate) const { QVariantList r; auto it = std::lower_bound(m_achados.cbegin(), m_achados.cend(), de, [](const auto &a, int v) { return a.second < v; }); for (; it != m_achados.cend() && it->first <= ate && r.size() < 400; ++it) r << QVariantMap{{q("de"), it->first}, {q("ate"), it->second}}; return r; }
QVariantList Pagina::errosEntre(int de, int ate) const { QVariantList r; if (!m_prosa) return r; for (QTextBlock b = doc()->findBlock(de); b.isValid() && b.position() <= ate && r.size() < 400; b = b.next()) if (const auto *e = static_cast<Erros *>(b.userData())) for (const auto &p : e->l) { const int a = b.position() + p.first; if (a + p.second >= de && a <= ate) r << QVariantMap{{q("de"), a}, {q("ate"), a + p.second}}; } return r; }
int Pagina::proximo(int pos, bool voltar) const { if (m_achados.isEmpty()) return -1; if (voltar) { for (int i = int(m_achados.size()) - 1; i >= 0; --i) if (m_achados[i].second <= pos) return i; return int(m_achados.size()) - 1; } for (int i = 0; i < m_achados.size(); ++i) if (m_achados[i].first >= pos) return i; return 0; }
QVariantMap Pagina::achado(int i) const { return i >= 0 && i < m_achados.size() ? QVariantMap{{q("de"), m_achados[i].first}, {q("ate"), m_achados[i].second}} : QVariantMap(); }
int Pagina::vezesDe(const QString &p) const { return p.trimmed().size() < 2 || p.contains(QChar::ParagraphSeparator) || p.contains(QLatin1Char('\n')) ? 0 : int(achar(doc(), p.trimmed(), false, true).size()); }
void Pagina::trocarEste(int i, const QString &p) { if (i < 0 || i >= m_achados.size() || soLeitura()) return; QTextCursor c(doc()); c.setPosition(m_achados[i].first); c.setPosition(m_achados[i].second, QTextCursor::KeepAnchor); c.insertText(p); acharTudo(); }
int Pagina::trocarTodos(const QString &p) { if (soLeitura() || m_achados.isEmpty()) return 0; const auto l = m_achados; QTextCursor c(doc()); c.beginEditBlock(); for (qsizetype i = l.size() - 1; i >= 0; --i) { c.setPosition(l[i].first); c.setPosition(l[i].second, QTextCursor::KeepAnchor); c.insertText(p); } c.endEditBlock(); acharTudo(); return int(l.size()); }
int Pagina::colunaDe(int p) const { return doc() ? p - doc()->findBlock(p).position() + 1 : 1; }
int Pagina::posDaLinha(int n) const { return doc() ? doc()->findBlockByNumber(qBound(1, n, doc()->blockCount()) - 1).position() : 0; }
QVariantList Pagina::numeros(double de, double ate) const
{
    QVariantList r; QTextDocument *d = doc(); if (!d) return r; auto *l = d->documentLayout(); int p = l->hitTest(QPointF(0, de), Qt::FuzzyHit); QTextBlock b = d->findBlock(qMax(0, p)); if (b.previous().isValid()) b = b.previous();
    for (; b.isValid() && r.size() < 300; b = b.next()) { const QRectF k = l->blockBoundingRect(b); if (k.top() > ate) break; r << QVariantMap{{q("n"), b.blockNumber() + 1}, {q("y"), k.top()}, {q("h"), b.layout() && b.layout()->lineCount() ? b.layout()->lineAt(0).height() : k.height()}}; }
    return r;
}

// ─── escrever
bool Pagina::tecla(int k, int mods, int de, int ate)
{
    QTextDocument *d = doc(); if (!d || soLeitura()) return false; QTextCursor c(d);
    if ((k == Qt::Key_Return || k == Qt::Key_Enter) && !(mods & (Qt::ControlModifier | Qt::AltModifier))) {
        c.setPosition(de); const QString t = c.block().text().left(c.positionInBlock()); static const QRegularExpression rec(QStringLiteral("^[ \\t]*")), lista(QStringLiteral("^([ \\t]*)([-*+•]|(\\d{1,3})([.)]))( +)(\\[[ xX]\\] )?")); QString r = rec.match(t).captured();
        c.setPosition(ate, QTextCursor::KeepAnchor);
        if (!m_codigo) if (const auto m = lista.match(c.document()->findBlock(de).text()); m.hasMatch() && de - d->findBlock(de).position() >= m.capturedLength()) {
            if (d->findBlock(de).text().size() == m.capturedLength() && de == ate) { c.setPosition(d->findBlock(de).position()); c.movePosition(QTextCursor::EndOfBlock, QTextCursor::KeepAnchor); c.removeSelectedText(); Q_EMIT selecionar(c.position(), c.position()); return true; }       // Enter num item vazio sai da lista
            r = m.captured(1) + (m.captured(3).isEmpty() ? m.captured(2) : QString::number(m.captured(3).toInt() + 1) + m.captured(4)) + m.captured(5) + (m.captured(6).isEmpty() ? QString() : q("[ ] "));
        } else if (r.isEmpty()) return false;
        if (m_codigo && (t.trimmed().endsWith(QLatin1Char('{')) || t.trimmed().endsWith(QLatin1Char(':')) || t.trimmed().endsWith(QLatin1Char('(')) || t.trimmed().endsWith(QLatin1Char('[')))) r += t.contains(QLatin1Char('\t')) ? q("\t") : q("    ");
        c.beginEditBlock(); c.insertBlock(); c.insertText(r); c.endEditBlock(); Q_EMIT selecionar(c.position(), c.position()); return true;
    }
    if (k == Qt::Key_Tab || k == Qt::Key_Backtab) {
        const bool tira = k == Qt::Key_Backtab || mods & Qt::ShiftModifier; const QTextBlock a = d->findBlock(de), z = d->findBlock(ate > de ? ate - 1 : ate);
        // o arquivo recua com tab ou com espaços?
        QString passo = q("    "); if (!m_codigo) passo = q("\t"); else for (QTextBlock b = d->begin(); b.isValid() && b.blockNumber() < 400; b = b.next()) { if (b.text().startsWith(QLatin1Char('\t'))) { passo = q("\t"); break; } if (b.text().startsWith(q("  "))) { passo = b.text().startsWith(q("    ")) ? q("    ") : q("  "); break; } }
        if (!tira && a == z) { c.setPosition(de); c.setPosition(ate, QTextCursor::KeepAnchor); c.insertText(passo); Q_EMIT selecionar(c.position(), c.position()); return true; }
        int i = de, f = ate; c.beginEditBlock(); for (QTextBlock b = a; b.isValid() && b.blockNumber() <= z.blockNumber(); b = b.next()) { c.setPosition(b.position()); if (tira) { int n = 0; const QString t = b.text(); if (t.startsWith(QLatin1Char('\t'))) n = 1; else while (n < passo.size() && n < 4 && n < t.size() && t[n] == QLatin1Char(' ')) ++n; if (n) { c.setPosition(b.position() + n, QTextCursor::KeepAnchor); c.removeSelectedText(); if (b == a) i = qMax(b.position(), i - n); f -= n; } } else if (!b.text().isEmpty()) { c.insertText(passo); if (b == a) i += int(passo.size()); f += int(passo.size()); } } c.endEditBlock(); Q_EMIT selecionar(i, qMax(i, f)); return true;
    }
    return false;
}
QVariantMap Pagina::palavraEm(int pos) const
{
    QTextDocument *d = doc(); if (!d) return {}; const QTextBlock b = d->findBlock(pos); const QString t = b.text(); qsizetype a = pos - b.position(), z = a; const auto l = [&](qsizetype i) { return i >= 0 && i < t.size() && (t[i].isLetter() || t[i] == QLatin1Char('-') || t[i] == QLatin1Char('\'')); }; if (!l(a)) return {}; while (l(a - 1)) --a; while (l(z)) ++z;
    const QString p = t.mid(a, z - a); const bool errada = !m_codigo && m_e->corretor() && p.size() > 1 && p != p.toUpper() && !m_e->certa(p); QStringList s; if (errada && m_e->speller()) s = m_e->speller()->suggest(p).mid(0, 5);
    return {{q("de"), b.position() + int(a)}, {q("ate"), b.position() + int(z)}, {q("palavra"), p}, {q("errada"), errada}, {q("sugestoes"), s}};
}
void Pagina::trocarPalavra(int de, int ate, const QString &p) { QTextCursor c(doc()); c.setPosition(de); c.setPosition(ate, QTextCursor::KeepAnchor); c.insertText(p); }
void Pagina::ignorar(const QString &p) { if (m_e->speller()) m_e->speller()->addToPersonal(p); m_e->ignoradas.insert(p); if (m_prosa) m_prosa->rehighlight(); }
void Pagina::cursorEm(int pos) { if (!m_prosa || m_prosa->escrevendo < 0 || pos == m_prosa->escrevendo) return; const QTextBlock b = doc()->findBlock(m_prosa->escrevendo); m_prosa->escrevendo = -1; if (b.isValid()) m_prosa->rehighlightBlock(b); }
QVariantMap Pagina::paraPdf(const QString &destino) const
{
    const QString c = destino.isEmpty() ? QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation) + q("/athena-impressao.pdf") : destino; QPdfWriter w(c); w.setPageSize(QPageSize(QPageSize::A4)); w.setPageMargins(QMarginsF(18, 18, 18, 18), QPageLayout::Millimeter); w.setTitle(nome()); w.setResolution(300);
    QTextDocument d; QFont f(m_codigo || m_e->letra() == q("codigo") ? q("JetBrains Mono") : m_e->letra() == q("serifa") ? q("Noto Serif") : q("Inter")); f.setPointSizeF(m_codigo ? 9 : 11); d.setDefaultFont(f); d.documentLayout()->setPaintDevice(&w); d.setPageSize(QSizeF(w.width(), w.height())); d.setPlainText(doc()->toPlainText()); QTextCursor k(&d); k.select(QTextCursor::Document); QTextBlockFormat b; b.setLineHeight(m_codigo ? 120 : 140, QTextBlockFormat::ProportionalHeight); k.mergeBlockFormat(b); d.setDocumentMargin(0); d.print(&w); return {{q("caminho"), c}, {q("paginas"), d.pageCount()}};
}

// ─── o Editor
QString Editor::pastaRascunhos() { const QString p = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + q("/athena/editor/rascunhos"); QDir().mkpath(p); return p; }
static QString conf() { return QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + q("/athena-editorrc"); }
Editor::Editor(QObject *pai) : QObject(pai) { ler(); }
Editor::~Editor() = default;
void Editor::ler() { QSettings s(conf(), QSettings::IniFormat); m_letra = s.value(q("Letra"), q("normal")).toString(); m_tam = s.value(q("Tamanho"), 18).toInt(); m_larga = s.value(q("Larga"), false).toBool(); m_num = s.value(q("Numeros"), true).toBool(); m_quebrar = s.value(q("Quebrar"), true).toBool(); m_corretor = s.value(q("Corretor"), true).toBool(); m_recentes = s.value(q("Recentes")).toStringList(); }
void Editor::gosto() { QSettings s(conf(), QSettings::IniFormat); s.setValue(q("Letra"), m_letra); s.setValue(q("Tamanho"), m_tam); s.setValue(q("Larga"), m_larga); s.setValue(q("Numeros"), m_num); s.setValue(q("Quebrar"), m_quebrar); s.setValue(q("Corretor"), m_corretor); Q_EMIT gostoMudou(); }
KSyntaxHighlighting::Repository *Editor::cores() { if (!m_cores) m_cores = std::make_unique<KSyntaxHighlighting::Repository>(); return m_cores.get(); }
Sonnet::Speller *Editor::speller() { if (!m_sp) { m_sp = std::make_unique<Sonnet::Speller>(q("pt_BR")); if (!m_sp->isValid()) m_sp = std::make_unique<Sonnet::Speller>(); } return m_sp->isValid() ? m_sp.get() : nullptr; }
bool Editor::certa(const QString &p) { if (ignoradas.contains(p)) return true; if (const auto i = m_sei.constFind(p); i != m_sei.cend()) return *i; auto *s = speller(); if (!s) return true; bool ok = s->isCorrect(p); if (!ok && p.contains(QLatin1Char('-'))) { ok = true; for (const QString &x : p.split(QLatin1Char('-'), Qt::SkipEmptyParts)) ok = ok && (x.size() < 3 || s->isCorrect(x)); } if (m_sei.size() > 50000) m_sei.clear(); m_sei.insert(p, ok); return ok; }
static void ligar(Editor *e, Pagina *t) { QObject::connect(t, &Pagina::mudadoMudou, e, &Editor::semGuardarMudou); QObject::connect(t, &Pagina::nomeMudou, e, &Editor::semGuardarMudou); }
void Editor::nova() { auto *t = new Pagina(this); ligar(this, t); m_m.por(t); Q_EMIT abasMudaram(); m_atual = int(m_m.l.size()) - 1; Q_EMIT atualMudou(); }
void Editor::abrir(const QStringList &l, bool criar)
{
    for (const QString &x : l) {
        QString c = x.startsWith(q("file:")) ? QUrl(x).toLocalFile() : x; c = QFileInfo(c).absoluteFilePath(); bool ja = false; for (int i = 0; i < m_m.l.size(); ++i) if (m_m.l[i]->caminho() == c) { setAtual(i); ja = true; } if (ja) continue;
        if (QFileInfo(c).isDir()) { Q_EMIT aviso(q("“%1” é uma pasta").arg(QFileInfo(c).fileName())); continue; }
        // a aba vazia que abriu junto com o app dá lugar ao arquivo
        Pagina *t = m_atual < m_m.l.size() && m_m.l[m_atual]->vazio() ? m_m.l[m_atual] : nullptr; const bool nova = !t; if (nova) { t = new Pagina(this); ligar(this, t); }
        if (!QFile::exists(c) && criar && QFileInfo(QFileInfo(c).absolutePath()).isDir()) t->comecar(c);          // "athena-editor novo.txt": começa um arquivo com esse nome
        else if (!QFile::exists(c)) { if (nova) delete t; m_recentes.removeAll(c); Q_EMIT recentesMudaram(); Q_EMIT aviso(q("“%1” não existe mais").arg(QFileInfo(c).fileName())); continue; }
        else if (!t->lerArquivo(c)) { if (nova) delete t; Q_EMIT aviso(q("Não consegui abrir “%1”").arg(QFileInfo(c).fileName())); continue; }
        if (nova) { m_m.por(t); Q_EMIT abasMudaram(); m_atual = int(m_m.l.size()) - 1; Q_EMIT atualMudou(); }
    }
}
void Editor::fechar(int i)
{
    if (i < 0 || i >= m_m.l.size()) return; Pagina *t = m_m.tirar(i); if (!t->rascunho().isEmpty()) QFile::remove(t->rascunho()); if (m_atual > i || m_atual >= m_m.l.size()) m_atual = qMax(0, m_atual - 1); Q_EMIT abasMudaram(); Q_EMIT atualMudou(); Q_EMIT semGuardarMudou(); t->deleteLater();
}
void Editor::mover(int de, int para) { if (de < 0 || para < 0 || de >= m_m.l.size() || para >= m_m.l.size() || de == para) return; Pagina *a = m_m.l.value(m_atual); m_m.mover(de, para); m_atual = int(m_m.l.indexOf(a)); Q_EMIT abasMudaram(); Q_EMIT atualMudou(); }
void Editor::lembrar(const QString &c) { m_recentes.removeAll(c); m_recentes.prepend(c); while (m_recentes.size() > 12) m_recentes.removeLast(); QSettings(conf(), QSettings::IniFormat).setValue(q("Recentes"), m_recentes); Q_EMIT recentesMudaram(); }
void Editor::esquecerRecentes() { m_recentes.clear(); QSettings(conf(), QSettings::IniFormat).setValue(q("Recentes"), m_recentes); Q_EMIT recentesMudaram(); }
bool Editor::existe(const QString &c) const { return QFile::exists(c); }
void Editor::copiar(const QString &t) const { QGuiApplication::clipboard()->setText(t); }
void Editor::mostrarNaPasta(const QString &c) const { QProcess::startDetached(q("athena-arquivos"), {q("--selecionar"), c}); }
void Editor::sair() { for (Pagina *t : std::as_const(m_m.l)) if (!t->rascunho().isEmpty()) QFile::remove(t->rascunho()); }
int Editor::trazerRascunhos()
{
    int n = 0; for (const QFileInfo &f : QDir(pastaRascunhos()).entryInfoList({q("*.json")}, QDir::Files, QDir::Time | QDir::Reversed)) { auto *t = new Pagina(this); ligar(this, t); t->lerRascunho(f.absoluteFilePath(), {}); m_m.por(t); ++n; }
    if (n) { m_atual = int(m_m.l.size()) - 1; Q_EMIT abasMudaram(); Q_EMIT atualMudou(); Q_EMIT semGuardarMudou(); } return n;
}
