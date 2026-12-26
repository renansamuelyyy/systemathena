#include "impressoras.h"
#include <KConfig>
#include <KConfigGroup>
#include <QColor>
#include <QCoreApplication>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFontMetricsF>
#include <QLocale>
#include <QMimeDatabase>
#include <QMutex>
#include <QPageSize>
#include <QPainter>
#include <QPdfWriter>
#include <QPointer>
#include <QProcess>
#include <QRegularExpression>
#include <QStandardPaths>
#include <QTcpSocket>
#include <QTemporaryFile>
#include <QThreadPool>
#include <QUrl>
#include <cups/adminutil.h>
#include <cups/cups.h>
#include <cups/ppd.h>
#include <memory>

namespace {
QThreadPool *fila() { static QThreadPool *p = [] { auto *p = new QThreadPool; p->setMaxThreadCount(3); return p; }(); return p; }
// as mudanças vão uma de cada vez, na ordem: duas juntas na mesma impressora apagariam uma à outra
QThreadPool *filaMudar() { static QThreadPool *p = [] { auto *p = new QThreadPool; p->setMaxThreadCount(1); return p; }(); return p; }
struct Fecha { void operator()(http_t *h) const { httpClose(h); } };
using Http = std::unique_ptr<http_t, Fecha>;
Http ligar()
{
    cupsSetPasswordCB2([](const char *, http_t *, const char *, const char *, void *) -> const char * { return nullptr; }, nullptr);     // nunca pergunta senha no terminal
    return Http(httpConnect2(cupsServer(), ippPort(), nullptr, AF_UNSPEC, cupsEncryption(), 1, 5000, nullptr));
}
QString uriDe(const QString &id) { char u[HTTP_MAX_URI]; httpAssembleURIf(HTTP_URI_CODING_ALL, u, sizeof u, "ipp", nullptr, "localhost", 0, "/printers/%s", id.toUtf8().constData()); return QString::fromUtf8(u); }
QString texto(ipp_t *r, const char *n, int i = 0) { ipp_attribute_t *a = ippFindAttribute(r, n, IPP_TAG_ZERO); return a ? QString::fromUtf8(ippGetString(a, i, nullptr)) : QString(); }
bool pedir(http_t *h, ipp_op_t op, const QString &id, const std::function<void(ipp_t *)> &mais = {}, const char *recurso = "/admin/")
{
    ipp_t *p = ippNewRequest(op); ippAddString(p, IPP_TAG_OPERATION, IPP_TAG_URI, "printer-uri", nullptr, uriDe(id).toUtf8().constData()); ippAddString(p, IPP_TAG_OPERATION, IPP_TAG_NAME, "requesting-user-name", nullptr, cupsUser()); if (mais) mais(p);
    ippDelete(cupsDoRequest(h, p, recurso)); return cupsLastError() <= IPP_STATUS_OK_CONFLICTING;
}
struct Papel { const char *pwg, *nome; };
const Papel PAPEIS[] = {{"iso_a4_210x297mm", "A4"}, {"na_letter_8.5x11in", "Carta"}, {"na_legal_8.5x14in", "Ofício"}, {"iso_a5_148x210mm", "A5"}, {"iso_a3_297x420mm", "A3"}, {"iso_a6_105x148mm", "A6"}, {"na_index-4x6_4x6in", "Foto 10 x 15"}, {"om_small-photo_100x150mm", "Foto 10 x 15 cm"}, {"na_5x7_5x7in", "Foto 13 x 18"}, {"oe_photo-l_3.5x5in", "Foto 9 x 13"}, {"iso_dl_110x220mm", "Envelope DL"}, {"na_number-10_4.125x9.5in", "Envelope nº 10"}};
QString limpo(QString n) { return n.replace(QLatin1Char('_'), QLatin1Char(' ')).simplified(); }

// o que a impressora está dizendo, em português. "Problema" é o que faz ela parar
QString motivo(const QStringList &rs, bool *problema)
{
    static const QList<std::tuple<const char *, const char *, bool>> t{{"media-jam", "Papel preso", true}, {"door-open", "Tampa aberta", true}, {"cover-open", "Tampa aberta", true}, {"media-empty", "Sem papel", true}, {"media-needed", "Sem papel", true}, {"marker-supply-empty", "Sem tinta", true}, {"toner-empty", "Sem tinta", true},
        {"cups-ipp-missing", "Falta o programa dela", true}, {"cups-missing-filter", "Falta o programa dela", true}, {"cups-insecure-filter", "Falta o programa dela", true}, {"offline", "Desligada ou fora da rede", true}, {"timed-out", "Desligada ou fora da rede", true}, {"input-tray-missing", "Sem a bandeja de papel", true}, {"output-area-full", "Bandeja de saída cheia", true},
        {"marker-supply-low", "Tinta acabando", false}, {"toner-low", "Tinta acabando", false}, {"media-low", "Papel acabando", false}, {"spool-area-full", "Sem espaço para o documento", true}};
    for (const auto &[ch, tx, pr] : t) for (const QString &r : rs) if (r.startsWith(QLatin1String(ch))) { *problema = pr; return QString::fromUtf8(tx); }
    return {};
}
QVariantList tintas(ipp_t *r)
{
    ipp_attribute_t *n = ippFindAttribute(r, "marker-names", IPP_TAG_ZERO), *v = ippFindAttribute(r, "marker-levels", IPP_TAG_ZERO), *c = ippFindAttribute(r, "marker-colors", IPP_TAG_ZERO), *t = ippFindAttribute(r, "marker-types", IPP_TAG_ZERO); QVariantList l; if (!v) return l;
    for (int i = 0; i < ippGetCount(v) && l.size() < 8; ++i) {
        const int q = ippGetInteger(v, i); const QString tipo = t && i < ippGetCount(t) ? QString::fromUtf8(ippGetString(t, i, nullptr)) : QString(), nome = n && i < ippGetCount(n) ? QString::fromUtf8(ippGetString(n, i, nullptr)) : QString(); QString cor = c && i < ippGetCount(c) ? QString::fromUtf8(ippGetString(c, i, nullptr)) : QString();
        if (q < 0 || q > 100 || (!tipo.isEmpty() && !tipo.contains(QLatin1String("ink"), Qt::CaseInsensitive) && !tipo.contains(QLatin1String("toner"), Qt::CaseInsensitive)) || tipo.contains(QLatin1String("waste"), Qt::CaseInsensitive)) continue;
        const QColor q0(cor.left(7)); QString nm = nome, cx = QStringLiteral("#8E8E93"); const QString b = nome.toLower();
        const auto parece = [&](const char *pal, const QColor &k) { return b.contains(QLatin1String(pal)) || (q0.isValid() && std::abs(q0.red() - k.red()) + std::abs(q0.green() - k.green()) + std::abs(q0.blue() - k.blue()) < 90); };
        if (parece("black", Qt::black) || b.contains(QLatin1String("preto"))) { nm = QStringLiteral("preta"); cx = QStringLiteral("#1C1F26"); } else if (parece("cyan", Qt::cyan)) { nm = QStringLiteral("ciano"); cx = QStringLiteral("#0AA5D6"); } else if (parece("magenta", Qt::magenta)) { nm = QStringLiteral("magenta"); cx = QStringLiteral("#D6337C"); } else if (parece("yellow", Qt::yellow)) { nm = QStringLiteral("amarela"); cx = QStringLiteral("#F2B705"); } else if (q0.isValid()) cx = q0.name();
        l << QVariantMap{{QStringLiteral("nome"), nm}, {QStringLiteral("nivel"), q}, {QStringLiteral("cor"), cx}};
    }
    return l;
}
QVariantList trabalhos(http_t *h, const QString &id)
{
    ipp_t *p = ippNewRequest(IPP_OP_GET_JOBS); ippAddString(p, IPP_TAG_OPERATION, IPP_TAG_URI, "printer-uri", nullptr, uriDe(id).toUtf8().constData()); ippAddString(p, IPP_TAG_OPERATION, IPP_TAG_NAME, "requesting-user-name", nullptr, cupsUser());
    static const char *const at[] = {"job-id", "job-name", "job-state", "job-impressions", "job-impressions-completed", "job-media-sheets", "job-media-sheets-completed"}; ippAddStrings(p, IPP_TAG_OPERATION, IPP_TAG_KEYWORD, "requested-attributes", 7, nullptr, at);
    ipp_t *r = cupsDoRequest(h, p, "/"); QVariantList l; if (!r) return l;
    QMimeDatabase db; QVariantMap j; int feitas = 0, total = 0; bool dentro = false;
    const auto fecha = [&] {
        if (!j.contains(QStringLiteral("id"))) return;
        const int e = j.value(QStringLiteral("estado")).toInt(); QString t = e == IPP_JSTATE_PROCESSING ? (total > 1 ? QStringLiteral("página %1 de %2").arg(qMin(feitas + 1, total)).arg(total) : total == 1 || feitas < 1 ? QStringLiteral("imprimindo") : QStringLiteral("página %1").arg(feitas)) : e == IPP_JSTATE_HELD ? QStringLiteral("guardado") : e == IPP_JSTATE_STOPPED ? QStringLiteral("parado") : QStringLiteral("esperando");
        const QString nome = j.value(QStringLiteral("nome")).toString(); const QMimeType m = db.mimeTypeForFile(nome, QMimeDatabase::MatchExtension);
        j[QStringLiteral("texto")] = t; j[QStringLiteral("agora")] = e == IPP_JSTATE_PROCESSING; j[QStringLiteral("icone")] = m.isDefault() ? QStringLiteral("text-x-generic") : m.iconName(); l << j;
    };
    for (ipp_attribute_t *a = ippFirstAttribute(r); a; a = ippNextAttribute(r)) {
        if (ippGetGroupTag(a) != IPP_TAG_JOB) { if (dentro) fecha(); dentro = false; j.clear(); feitas = total = 0; continue; }
        dentro = true; const QByteArray n = ippGetName(a);
        if (n == "job-id") j[QStringLiteral("id")] = ippGetInteger(a, 0); else if (n == "job-name") j[QStringLiteral("nome")] = QString::fromUtf8(ippGetString(a, 0, nullptr)); else if (n == "job-state") j[QStringLiteral("estado")] = ippGetInteger(a, 0);
        else if (n == "job-impressions" || n == "job-media-sheets") total = qMax(total, ippGetInteger(a, 0)); else if (n == "job-impressions-completed" || n == "job-media-sheets-completed") feitas = qMax(feitas, ippGetInteger(a, 0));
    }
    if (dentro) fecha();
    ippDelete(r); return l;
}
QVariantList tudo()
{
    const Http h = ligar(); if (!h) return {};
    QString sempre; { ipp_t *q = ippNewRequest(IPP_OP_CUPS_GET_DEFAULT); ippAddString(q, IPP_TAG_OPERATION, IPP_TAG_KEYWORD, "requested-attributes", nullptr, "printer-name"); if (ipp_t *a = cupsDoRequest(h.get(), q, "/")) { sempre = texto(a, "printer-name"); ippDelete(a); } }
    ipp_t *p = ippNewRequest(IPP_OP_CUPS_GET_PRINTERS); ippAddString(p, IPP_TAG_OPERATION, IPP_TAG_NAME, "requesting-user-name", nullptr, cupsUser());
    static const char *const at[] = {"printer-name", "printer-info", "printer-make-and-model", "printer-state", "printer-state-reasons", "printer-is-accepting-jobs", "marker-names", "marker-levels", "marker-colors", "marker-types", "media-default", "media-supported", "sides-default", "sides-supported", "print-color-mode-default", "print-color-mode-supported", "color-supported", "device-uri"};
    ippAddStrings(p, IPP_TAG_OPERATION, IPP_TAG_KEYWORD, "requested-attributes", int(std::size(at)), nullptr, at);
    ipp_t *r = cupsDoRequest(h.get(), p, "/"); QVariantList l;
    // cada impressora vira um pedaço próprio da resposta
    QList<ipp_t *> cada; ipp_t *atual = nullptr;
    for (ipp_attribute_t *a = r ? ippFirstAttribute(r) : nullptr; a; a = ippNextAttribute(r)) { if (ippGetGroupTag(a) != IPP_TAG_PRINTER) { atual = nullptr; continue; } if (!atual) { atual = ippNew(); cada << atual; } ippCopyAttribute(atual, a, 0); }
    for (ipp_t *i : std::as_const(cada)) {
        const QString id = texto(i, "printer-name"), info = texto(i, "printer-info");
        const auto tem = [&](const char *atr, const char *v) { ipp_attribute_t *a = ippFindAttribute(i, atr, IPP_TAG_ZERO); return a && ippContainsString(a, v); };
        QStringList rs; if (ipp_attribute_t *a = ippFindAttribute(i, "printer-state-reasons", IPP_TAG_ZERO)) for (int k = 0; k < ippGetCount(a); ++k) rs << QString::fromUtf8(ippGetString(a, k, nullptr));
        ipp_attribute_t *es = ippFindAttribute(i, "printer-state", IPP_TAG_ENUM); const int estado = es ? ippGetInteger(es, 0) : 0; bool prob = false; QString mot = motivo(rs, &prob);
        // "conectando" é normal no começo de cada documento; se dura, a impressora não está respondendo
        { static QMutex mx; static QHash<QString, qint64> desde; const QMutexLocker tr(&mx); if (!rs.contains(QStringLiteral("connecting-to-device"))) desde.remove(id); else { const qint64 agora = QDateTime::currentSecsSinceEpoch(); const qint64 d0 = desde.value(id, agora); desde[id] = d0; if (mot.isEmpty()) { prob = agora - d0 > 12; mot = prob ? QStringLiteral("Desligada ou fora da rede") : QStringLiteral("Conectando à impressora"); } } }
        const QVariantList tr = trabalhos(h.get(), id); QString agora; for (const QVariant &v : tr) if (v.toMap().value(QStringLiteral("agora")).toBool()) agora = v.toMap().value(QStringLiteral("texto")).toString();
        const bool parada = estado == IPP_PSTATE_STOPPED || rs.contains(QStringLiteral("paused")); QString t = !mot.isEmpty() && (prob || agora.isEmpty()) ? mot : parada ? QStringLiteral("Pausada") : estado == IPP_PSTATE_PROCESSING ? (agora.startsWith(QStringLiteral("página")) ? QStringLiteral("Imprimindo a ") + agora : QStringLiteral("Imprimindo")) : QStringLiteral("Pronta");
        QVariantList papeis; const QString papel = texto(i, "media-default"); bool achou = false; for (const Papel &x : PAPEIS) if (tem("media-supported", x.pwg)) { papeis << QVariantMap{{QStringLiteral("id"), QString::fromLatin1(x.pwg)}, {QStringLiteral("nome"), QString::fromUtf8(x.nome)}}; if (papel == QLatin1String(x.pwg) || papel == QString::fromUtf8(x.nome)) achou = true; }
        if (!achou && !papel.isEmpty()) { const pwg_media_t *m = pwgMediaForPWG(papel.toUtf8().constData()); if (!m) m = pwgMediaForPPD(papel.toUtf8().constData()); if (m && m->pwg) for (const QVariant &v : std::as_const(papeis)) if (v.toMap().value(QStringLiteral("id")) == QLatin1String(m->pwg)) achou = true; if (!achou) papeis.prepend(QVariantMap{{QStringLiteral("id"), papel}, {QStringLiteral("nome"), m ? QStringLiteral("%1 x %2 mm").arg(m->width / 100).arg(m->length / 100) : papel}}); }
        const pwg_media_t *mp = pwgMediaForPWG(papel.toUtf8().constData()); if (!mp) mp = pwgMediaForPPD(papel.toUtf8().constData());
        const bool padrao = id == sempre;
        l << QVariantMap{{QStringLiteral("id"), id}, {QStringLiteral("nome"), limpo(info.isEmpty() ? id : info)}, {QStringLiteral("modelo"), texto(i, "printer-make-and-model")}, {QStringLiteral("texto"), padrao ? t + QStringLiteral(". É a que o PC usa sempre") : t}, {QStringLiteral("padrao"), padrao}, {QStringLiteral("parada"), parada}, {QStringLiteral("problema"), prob}, {QStringLiteral("tinta"), tintas(i)}, {QStringLiteral("trabalhos"), tr},
            {QStringLiteral("papeis"), papeis}, {QStringLiteral("papel"), mp && mp->pwg ? QString::fromLatin1(mp->pwg) : papel}, {QStringLiteral("temDuplex"), tem("sides-supported", "two-sided-long-edge")}, {QStringLiteral("duplex"), texto(i, "sides-default").startsWith(QLatin1String("two-sided"))},
            {QStringLiteral("temCor"), tem("print-color-mode-supported", "color") && tem("print-color-mode-supported", "monochrome")}, {QStringLiteral("pb"), texto(i, "print-color-mode-default") == QLatin1String("monochrome")}, {QStringLiteral("uri"), texto(i, "device-uri")}};
        ippDelete(i);
    }
    ippDelete(r);
    std::stable_sort(l.begin(), l.end(), [](const QVariant &a, const QVariant &b) { return a.toMap().value(QStringLiteral("padrao")).toBool() > b.toMap().value(QStringLiteral("padrao")).toBool(); });
    return l;
}
QString rodar(const QString &prog, const QStringList &a, int seg, int *cod = nullptr)
{
    QProcess p; auto e = QProcessEnvironment::systemEnvironment(); e.insert(QStringLiteral("LC_ALL"), QStringLiteral("C.UTF-8")); p.setProcessEnvironment(e); p.setProcessChannelMode(QProcess::MergedChannels); p.setStandardInputFile(QProcess::nullDevice());
    p.start(prog, a); const bool ok = p.waitForFinished(seg * 1000); if (!ok) { p.kill(); p.waitForFinished(500); } if (cod) *cod = ok && p.exitStatus() == QProcess::NormalExit ? p.exitCode() : -1; return QString::fromUtf8(p.readAll());
}
// o melhor programa ("driver") que o sistema tem para o modelo
QString programaPara(const QString &deviceId, const QString &modelo)
{
    for (const QStringList &a : {QStringList{QStringLiteral("--device-id"), deviceId, QStringLiteral("-m")}, QStringList{QStringLiteral("--make-and-model"), modelo, QStringLiteral("-m")}}) {
        if (a[1].trimmed().isEmpty()) continue; int c; const QString s = rodar(QStringLiteral("lpinfo"), a, 60, &c); if (c) continue;
        for (const QString &l : s.split(QLatin1Char('\n'), Qt::SkipEmptyParts)) { const QString m = l.section(QLatin1Char(' '), 0, 0); if (m.contains(QLatin1Char('/')) && m != QLatin1String("everywhere") && !m.startsWith(QLatin1String("raw"))) return m; }
    }
    return {};
}
}

Impressoras::~Impressoras() = default;
void Impressoras::fora(const std::function<void()> &f, bool mudar)
{
    if (!mudar) { fila()->start([f] { f(); }); return; }
    ++m_mudando; QPointer<Impressoras> eu(this); filaMudar()->start([eu, f] { f(); QMetaObject::invokeMethod(qApp, [eu] { if (eu && --eu->m_mudando == 0) eu->ler(); }); });
}
bool Impressoras::tem() const { static const bool t = !QStandardPaths::findExecutable(QStringLiteral("lpadmin"), {QStringLiteral("/usr/sbin"), QStringLiteral("/usr/bin")}).isEmpty(); return t; }

void Impressoras::ler()
{
    if (m_lendo || m_mudando || !tem()) return; m_lendo = true; QPointer<Impressoras> eu(this);
    fora([eu] { const QVariantList l = tudo(); QMetaObject::invokeMethod(qApp, [eu, l] { if (!eu) return; eu->m_lendo = false; if (eu->m_mudando) return; const bool novo = !eu->m_leu; eu->m_leu = true; if (l != eu->m_lista || novo) { eu->m_lista = l; Q_EMIT eu->mudou();
        // para a folha Imprimir dos apps já abrir com o que está escolhido aqui (dois lados, preto e branco)
        KConfig c(QStringLiteral("athenarc"), KConfig::NoGlobals); KConfigGroup g = c.group(QStringLiteral("Impressoras")); for (const QVariant &v : l) { const QVariantMap m = v.toMap(); const QString n = m.value(QStringLiteral("id")).toString(), x = QStringLiteral("%1,%2").arg(int(m.value(QStringLiteral("duplex")).toBool())).arg(int(m.value(QStringLiteral("pb")).toBool())); if (g.readEntry(n, QString()) != x) g.writeEntry(n, x); } c.sync();
        eu->juntar(eu->m_brutas, !eu->m_procurando); } }); });
}
void Impressoras::procurar()
{
    if (m_procurando || !tem()) return; m_procurando = true; const int ped = ++m_ped; Q_EMIT pertoMudou(); QPointer<Impressoras> eu(this);
    fora([eu, ped] {
        const auto mostra = [eu, ped](const QVariantList &l, bool fim) { QMetaObject::invokeMethod(qApp, [eu, ped, l, fim] { if (!eu || eu->m_ped != ped) return; if (fim && !eu->m_leu) { eu->m_procurando = false; Q_EMIT eu->pertoMudou(); } eu->juntar(l, fim); }); };
        // 1) as de rede e as USB novas, que funcionam sem programa (IPP): respondem em 1 ou 2 segundos
        QVariantList l;
        cupsEnumDests(0, 4000, nullptr, CUPS_PRINTER_DISCOVERED, CUPS_PRINTER_DISCOVERED, [](void *dado, unsigned f, cups_dest_t *d) {
            if (f & CUPS_DEST_FLAGS_REMOVED) return 1; const auto op = [&](const char *n) { const char *v = cupsGetOption(n, d->num_options, d->options); return QString::fromUtf8(v ? v : ""); };
            const QString uri = op("device-uri"); QString nome = op("printer-info"); if (uri.isEmpty()) return 1; if (nome.isEmpty()) nome = QString::fromUtf8(d->name); const bool usb = nome.contains(QLatin1String("(USB)"));
            nome.remove(QStringLiteral("(USB)")); nome = limpo(nome.section(QLatin1String(" @ "), 0, 0));
            *static_cast<QVariantList *>(dado) << QVariantMap{{QStringLiteral("id"), uri}, {QStringLiteral("nome"), nome}, {QStringLiteral("modelo"), op("printer-make-and-model")}, {QStringLiteral("deviceId"), QString()}, {QStringLiteral("uri"), uri}, {QStringLiteral("ipp"), true}, {QStringLiteral("texto"), usb ? QStringLiteral("Ligada no USB") : QStringLiteral("Na rede")}};
            return 1;
        }, &l);
        mostra(l, false);
        // 2) as mais antigas, que precisam do programa do modelo
        if (const Http h = ligar()) cupsGetDevices(h.get(), 10, "usb,dnssd,hp", nullptr, [](const char *classe, const char *id, const char *info, const char *modelo, const char *uri, const char *, void *dado) {
            const QString u = QString::fromUtf8(uri); if (!u.contains(QLatin1String("://"))) return;
            const bool rede = qstrcmp(classe, "network") == 0; QString nome = QString::fromUtf8(info); if (rede) nome = QUrl::fromPercentEncoding(u.section(QStringLiteral("://"), 1).section(QStringLiteral("._"), 0, 0).toUtf8());
            *static_cast<QVariantList *>(dado) << QVariantMap{{QStringLiteral("id"), u}, {QStringLiteral("nome"), limpo(nome.section(QLatin1String(" @ "), 0, 0))}, {QStringLiteral("modelo"), QString::fromUtf8(modelo)}, {QStringLiteral("deviceId"), QString::fromUtf8(id)}, {QStringLiteral("uri"), u}, {QStringLiteral("ipp"), u.contains(QLatin1String("._ipp._tcp")) || u.contains(QLatin1String("._ipps._tcp"))}, {QStringLiteral("texto"), rede ? QStringLiteral("Na rede") : QStringLiteral("Ligada no USB")}};
        }, &l);
        mostra(l, true);
    });
}
// a mesma impressora se anuncia de vários jeitos: fica o que funciona sem programa (IPP), e não repete as que já estão adicionadas
void Impressoras::juntar(const QVariantList &l, bool fim)
{
    m_brutas = l; if (!m_leu) return;         // ainda não sabe quais já são da pessoa
    QVariantList r; const auto chave = [](const QString &n) { QString s = n.toLower(); s.remove(QRegularExpression(QStringLiteral("[^a-z0-9]|series"))); return s; };
    const auto base = [](const QString &u) { return u.section(QStringLiteral("://"), 1).section(QStringLiteral("._"), 0, 0); };
    for (const QVariant &v : l) {
        const QVariantMap m = v.toMap(); const QString k = chave(m.value(QStringLiteral("nome")).toString()), u = m.value(QStringLiteral("uri")).toString(); bool pula = false;
        for (const QVariant &j : std::as_const(m_lista)) { const QVariantMap q = j.toMap(); const QString qu = q.value(QStringLiteral("uri")).toString(); if (qu == u || (u.contains(QLatin1String("._")) && base(qu) == base(u)) || chave(q.value(QStringLiteral("nome")).toString()) == k) pula = true; }
        for (int i = 0; i < r.size() && !pula; ++i) { const QVariantMap o = r[i].toMap(); if (chave(o.value(QStringLiteral("nome")).toString()) != k) continue; pula = true; if (m.value(QStringLiteral("ipp")).toBool() && !o.value(QStringLiteral("ipp")).toBool()) { QVariantMap n = m; if (o.value(QStringLiteral("texto")) == QLatin1String("Ligada no USB")) n[QStringLiteral("texto")] = o.value(QStringLiteral("texto")); r[i] = n; } }
        if (!pula) r << m;
    }
    if (fim) m_procurando = false;
    // enquanto ainda procura, não tira da tela quem já tinha aparecido
    if (!fim) for (const QVariant &v : std::as_const(m_perto)) { bool tem = false; for (const QVariant &n : std::as_const(r)) if (n.toMap().value(QStringLiteral("id")) == v.toMap().value(QStringLiteral("id"))) tem = true; if (!tem) { bool minha = false; for (const QVariant &j : std::as_const(m_lista)) if (j.toMap().value(QStringLiteral("uri")) == v.toMap().value(QStringLiteral("uri"))) minha = true; if (!minha) r << v; } }
    if (r != m_perto || fim) { m_perto = r; Q_EMIT pertoMudou(); }
}
void Impressoras::adicionar(const QVariantMap &q)
{
    QPointer<Impressoras> eu(this); QStringList usados; for (const QVariant &v : std::as_const(m_lista)) usados << v.toMap().value(QStringLiteral("id")).toString().toLower(); const bool primeira = m_lista.isEmpty();
    fora([eu, q, usados, primeira] {
        const QString id = q.value(QStringLiteral("id")).toString(), nome = q.value(QStringLiteral("nome")).toString(), uri = q.value(QStringLiteral("uri")).toString(); QString erro;
        QString n = nome.normalized(QString::NormalizationForm_D); n.remove(QRegularExpression(QStringLiteral("[^A-Za-z0-9 _.-]"))); n = n.simplified().replace(QLatin1Char(' '), QLatin1Char('_')).left(100); if (n.isEmpty()) n = QStringLiteral("Impressora"); const QString base = n; for (int i = 2; usados.contains(n.toLower()); ++i) n = base + QLatin1Char('_') + QString::number(i);
        const QStringList papel{QStringLiteral("-o"), QLocale::system().measurementSystem() == QLocale::ImperialUSSystem ? QStringLiteral("PageSize=Letter") : QStringLiteral("PageSize=A4")};
        // 1) sem programa, com a descrição feita na hora pelo próprio IPP da impressora; 2) o mesmo, feito pelo CUPS; 3) o programa do modelo
        QStringList progs; if (q.value(QStringLiteral("ipp")).toBool()) progs = {QStringLiteral("driverless:") + uri, QStringLiteral("everywhere")};
        int c = -1; QString s; bool tentouModelo = false;
        for (int i = 0; c && i <= progs.size(); ++i) {
            QString prog = progs.value(i); if (prog.isEmpty()) { prog = programaPara(q.value(QStringLiteral("deviceId")).toString(), q.value(QStringLiteral("modelo")).toString()); tentouModelo = true; if (prog.isEmpty()) break; }
            s = rodar(QStringLiteral("/usr/sbin/lpadmin"), {QStringLiteral("-p"), n, QStringLiteral("-v"), uri, QStringLiteral("-m"), prog, QStringLiteral("-D"), nome, QStringLiteral("-o"), QStringLiteral("printer-error-policy=retry-current-job"), papel[0], papel[1], QStringLiteral("-E")}, 90, &c);
            if (c) { qWarning("impressoras: %s: %s", qPrintable(prog), qPrintable(s)); int x; rodar(QStringLiteral("/usr/sbin/lpadmin"), {QStringLiteral("-x"), n}, 10, &x); if (s.contains(QLatin1String("orbidden")) || s.contains(QLatin1String("uthorized"))) break; }
            else if (prog == QLatin1String("everywhere")) rodar(QStringLiteral("/usr/sbin/lpadmin"), {QStringLiteral("-p"), n, papel[0], papel[1]}, 15);      // aqui o papel só pega depois de criada
        }
        if (!c) { if (primeira) rodar(QStringLiteral("/usr/sbin/lpadmin"), {QStringLiteral("-d"), n}, 10); }
        else if (s.contains(QLatin1String("orbidden")) || s.contains(QLatin1String("uthorized"))) erro = QStringLiteral("Esta conta não pode adicionar impressoras");
        else if (progs.isEmpty() && tentouModelo && c == -1) erro = QStringLiteral("O sistema não tem o programa dessa impressora");
        else erro = QStringLiteral("A impressora não respondeu. Veja se ela está ligada e tente de novo");
        QMetaObject::invokeMethod(qApp, [eu, id, erro] { if (!eu) return; if (erro.isEmpty()) { QVariantList r; for (const QVariant &v : std::as_const(eu->m_perto)) if (v.toMap().value(QStringLiteral("id")).toString() != id) r << v; eu->m_perto = r; Q_EMIT eu->pertoMudou(); } Q_EMIT eu->adicionou(id, erro); eu->ler(); });
    }, true);
}
void Impressoras::olharEndereco(const QString &t)
{
    QPointer<Impressoras> eu(this);
    fora([eu, t] {
        QVariantMap r; const QUrl u(t.contains(QLatin1String("://")) ? t : QStringLiteral("ipp://") + t); const QString host = u.host(); const int porta = u.port(631);
        if (!host.isEmpty()) for (const bool seguro : {false, true}) {
            http_t *h = httpConnect2(host.toUtf8().constData(), porta, nullptr, AF_UNSPEC, seguro ? HTTP_ENCRYPTION_ALWAYS : HTTP_ENCRYPTION_IF_REQUESTED, 1, 3500, nullptr); if (!h) break;
            QStringList caminhos{QStringLiteral("/ipp/print"), QStringLiteral("/ipp/printer"), QStringLiteral("/ipp"), QStringLiteral("/")}; if (u.path().size() > 1) caminhos.prepend(u.path());
            for (const QString &c : std::as_const(caminhos)) {
                const QString uri = QStringLiteral("%1://%2:%3%4").arg(seguro ? QStringLiteral("ipps") : QStringLiteral("ipp"), host.contains(QLatin1Char(':')) ? QLatin1Char('[') + host + QLatin1Char(']') : host).arg(porta).arg(c);
                ipp_t *p = ippNewRequest(IPP_OP_GET_PRINTER_ATTRIBUTES); ippAddString(p, IPP_TAG_OPERATION, IPP_TAG_URI, "printer-uri", nullptr, uri.toUtf8().constData()); static const char *const at[] = {"printer-make-and-model", "printer-name", "printer-info", "ipp-versions-supported"}; ippAddStrings(p, IPP_TAG_OPERATION, IPP_TAG_KEYWORD, "requested-attributes", 4, nullptr, at);
                ipp_t *a = cupsDoRequest(h, p, c.toUtf8().constData()); const QString m = a && cupsLastError() <= IPP_STATUS_OK_CONFLICTING ? texto(a, "printer-make-and-model") : QString(), n = a ? texto(a, "printer-info") : QString(); ippDelete(a);
                if (!m.isEmpty() || !n.isEmpty()) { r = {{QStringLiteral("id"), uri}, {QStringLiteral("nome"), limpo(m.isEmpty() ? n : m)}, {QStringLiteral("modelo"), m}, {QStringLiteral("uri"), uri}, {QStringLiteral("ipp"), true}, {QStringLiteral("texto"), QStringLiteral("Achei. Funciona sem instalar nada")}}; break; }
            }
            httpClose(h); if (!r.isEmpty()) break;
        }
        if (r.isEmpty() && !host.isEmpty()) {       // as mais antigas: pergunta o modelo (SNMP) e usa a porta 9100
            QTcpSocket s; s.connectToHost(host, 9100); const bool abre = s.waitForConnected(2500); s.abort();
            if (abre) {
                const QString l = rodar(QStringLiteral("/usr/lib/cups/backend/snmp"), {host}, 8); static const QRegularExpression re(QStringLiteral("^network\\s+(\\S+)\\s+\"([^\"]*)\"\\s+\"([^\"]*)\"\\s+\"([^\"]*)\""), QRegularExpression::MultilineOption); const auto m = re.match(l);
                const QString modelo = m.captured(2), prog = m.hasMatch() ? programaPara(m.captured(4), modelo) : QString();
                if (!prog.isEmpty()) r = {{QStringLiteral("id"), m.captured(1)}, {QStringLiteral("nome"), limpo(modelo)}, {QStringLiteral("modelo"), modelo}, {QStringLiteral("deviceId"), m.captured(4)}, {QStringLiteral("uri"), m.captured(1)}, {QStringLiteral("ipp"), false}, {QStringLiteral("texto"), QStringLiteral("Achei. O sistema já tem o programa dela")}};
                else r = {{QStringLiteral("erro"), modelo.isEmpty() ? QStringLiteral("Tem uma impressora aí, mas ela não disse o modelo") : QStringLiteral("Achei uma %1, mas o sistema não tem o programa dela").arg(modelo)}};
            } else r = {{QStringLiteral("erro"), QStringLiteral("Nenhuma impressora respondeu nesse endereço")}};
        }
        QMetaObject::invokeMethod(qApp, [eu, t, r] { if (eu) Q_EMIT eu->achou(t, r); });
    });
}
void Impressoras::usarSempre(const QString &id)
{
    // vale para o computador todo; se algum app já tinha guardado outra só para esta conta, ela sai do caminho
    QFile f(QDir::homePath() + QStringLiteral("/.cups/lpoptions"));
    if (f.open(QIODevice::ReadOnly)) { const QByteArray t = f.readAll(); f.close(); if (QByteArray n = "\n" + t; n.contains("\nDefault ")) { n.replace("\nDefault ", "\nDest "); if (f.open(QIODevice::WriteOnly)) f.write(n.mid(1)); } }
    QPointer<Impressoras> eu(this);
    fora([eu, id] { int c; rodar(QStringLiteral("/usr/sbin/lpadmin"), {QStringLiteral("-d"), id}, 10, &c); QMetaObject::invokeMethod(qApp, [eu, id, c] { if (!eu) return; if (c) Q_EMIT eu->aviso(id, QStringLiteral("Esta conta não pode mudar as impressoras")); eu->ler(); }); }, true);
}
// papel, dois lados e cor ficam guardados na própria fila, com os nomes que o programa da impressora usa: valem para todos os apps
void Impressoras::opcao(const QString &id, const QString &chave, const QString &valor)
{
    // a tela já mostra o novo; se a impressora recusar, a próxima leitura desfaz
    for (QVariant &v : m_lista) { QVariantMap m = v.toMap(); if (m.value(QStringLiteral("id")) != id) continue; if (chave == QLatin1String("media")) m[QStringLiteral("papel")] = valor; else if (chave == QLatin1String("sides")) m[QStringLiteral("duplex")] = valor != QLatin1String("one-sided"); else m[QStringLiteral("pb")] = valor == QLatin1String("monochrome"); v = m; } Q_EMIT mudou();
    QPointer<Impressoras> eu(this);
    fora([eu, id, chave, valor] {
        QStringList o; const Http h = ligar(); char arq[1024] = ""; time_t quando = 0;
QT_WARNING_PUSH
QT_WARNING_DISABLE_DEPRECATED
        if (h && cupsGetPPD3(h.get(), id.toUtf8().constData(), &quando, arq, sizeof arq) == HTTP_STATUS_OK) if (ppd_file_t *p = ppdOpenFile(arq)) {
            ppdLocalize(p);
            if (chave == QLatin1String("media")) {
                const pwg_media_t *m = pwgMediaForPWG(valor.toUtf8().constData()); if (m && m->ppd && ppdPageSize(p, m->ppd)) o = {QStringLiteral("PageSize=") + QLatin1String(m->ppd)};
                for (int i = 0; m && o.isEmpty() && i < p->num_sizes; ++i) if (std::abs(p->sizes[i].width * 2540 / 72 - m->width) < 150 && std::abs(p->sizes[i].length * 2540 / 72 - m->length) < 150) o = {QStringLiteral("PageSize=") + QString::fromUtf8(p->sizes[i].name)};
            } else if (chave == QLatin1String("sides")) {
                for (const char *n : {"Duplex", "JCLDuplex", "EFDuplex", "EFDuplexing", "KD03Duplex", "ARDuplex"}) if (ppd_option_t *op = ppdFindOption(p, n)) { for (const char *v : valor == QLatin1String("one-sided") ? std::initializer_list<const char *>{"None", "False", "Off", "Simplex"} : std::initializer_list<const char *>{"DuplexNoTumble", "DuplexTumble", "True", "On"}) if (ppdFindChoice(op, v)) { o = {QLatin1String(n) + QLatin1Char('=') + QLatin1String(v)}; break; } if (!o.isEmpty()) break; }
            } else for (const char *n : {"ColorModel", "HPColorMode", "Color", "ColorMode", "Ink", "BRMonoColor"}) if (ppd_option_t *op = ppdFindOption(p, n)) { for (const char *v : valor == QLatin1String("monochrome") ? std::initializer_list<const char *>{"Gray", "KGray", "Grayscale", "GrayScale", "Black", "BlackOnly", "Mono", "Monochrome", "CMYGray", "MONO"} : std::initializer_list<const char *>{"RGB", "CMYK", "Color", "COLOR", "Colour", "DeviceRGB", "FullColor", "Auto"}) if (ppdFindChoice(op, v)) { o = {QLatin1String(n) + QLatin1Char('=') + QLatin1String(v)}; break; } if (!o.isEmpty()) break; }
            ppdClose(p);
        }
QT_WARNING_POP
        if (*arq) QFile::remove(QString::fromUtf8(arq));
        if (o.isEmpty()) o = {(chave == QLatin1String("media") ? QStringLiteral("media-default=") : chave == QLatin1String("sides") ? QStringLiteral("sides-default=") : QStringLiteral("print-color-mode-default=")) + valor};
        int c; const QString s = rodar(QStringLiteral("/usr/sbin/lpadmin"), {QStringLiteral("-p"), id, QStringLiteral("-o"), o.first()}, 15, &c); if (c) qWarning("impressoras: %s", qPrintable(s));
        QMetaObject::invokeMethod(qApp, [eu, id, c] { if (!eu) return; if (c) Q_EMIT eu->aviso(id, QStringLiteral("Esta conta não pode mudar as impressoras")); eu->ler(); });
    }, true);
}
void Impressoras::cancelar(const QString &id, int j)
{
    QPointer<Impressoras> eu(this); fora([eu, id, j] { const Http h = ligar(); cupsCancelJob2(h.get(), id.toUtf8().constData(), j, 0); QMetaObject::invokeMethod(qApp, [eu] { if (eu) eu->ler(); }); }, true);
}
void Impressoras::pausar(const QString &id, bool sim)
{
    QPointer<Impressoras> eu(this); fora([eu, id, sim] { const Http h = ligar(); const bool ok = pedir(h.get(), sim ? IPP_OP_PAUSE_PRINTER : IPP_OP_RESUME_PRINTER, id); QMetaObject::invokeMethod(qApp, [eu, id, ok] { if (!eu) return; if (!ok) Q_EMIT eu->aviso(id, QStringLiteral("Esta conta não pode mexer na fila")); eu->ler(); }); }, true);
}
void Impressoras::tirar(const QString &id)
{
    QPointer<Impressoras> eu(this); fora([eu, id] { const Http h = ligar(); const bool ok = pedir(h.get(), IPP_OP_CUPS_DELETE_PRINTER, id); QMetaObject::invokeMethod(qApp, [eu, id, ok] { if (!eu) return; if (!ok) Q_EMIT eu->aviso(id, QStringLiteral("Esta conta não pode tirar impressoras")); eu->ler(); eu->procurar(); }); }, true);
}
// a página de teste: mostra se as cores saem certas, se falta alguma tinta e se as linhas finas estão inteiras
void Impressoras::teste(const QString &id)
{
    QVariantMap q; for (const QVariant &v : std::as_const(m_lista)) if (v.toMap().value(QStringLiteral("id")) == id) q = v.toMap();
    const QString arq = QDir(QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation)).filePath(QStringLiteral("athena-pagina-de-teste.pdf"));
    {
        QPdfWriter w(arq); const pwg_media_t *m = pwgMediaForPWG(q.value(QStringLiteral("papel")).toString().toUtf8().constData()); w.setPageSize(m && m->width > 9000 ? QPageSize(QSizeF(m->width / 100., m->length / 100.), QPageSize::Millimeter) : QPageSize(QPageSize::A4)); w.setPageMargins(QMarginsF(15, 15, 15, 15), QPageLayout::Millimeter); w.setResolution(300); w.setTitle(QStringLiteral("Página de teste da Athena"));
        QPainter p(&w); const qreal mm = 300 / 25.4, L = w.width(); QFont f(QStringLiteral("Inter"));
        const auto escreve = [&](qreal y, const QString &t, qreal pt, int peso, const QColor &c) { f.setPointSizeF(pt); f.setWeight(QFont::Weight(peso)); p.setFont(f); p.setPen(c); p.drawText(QRectF(0, y * mm, L, 40 * mm), Qt::AlignLeft | Qt::AlignTop | Qt::TextWordWrap, t); };
        escreve(0, QStringLiteral("A impressora está funcionando"), 24, 700, Qt::black);
        escreve(14, q.value(QStringLiteral("nome")).toString() + QStringLiteral(", ") + QLocale(QStringLiteral("pt_BR")).toString(QDateTime::currentDateTime(), QStringLiteral("d 'de' MMMM 'de' yyyy, HH:mm")), 11, 400, QColor(90, 94, 104));
        const QList<std::pair<QString, QColor>> cs{{QStringLiteral("Preta"), Qt::black}, {QStringLiteral("Ciano"), QColor(0, 174, 239)}, {QStringLiteral("Magenta"), QColor(236, 0, 140)}, {QStringLiteral("Amarela"), QColor(255, 221, 0)}, {QStringLiteral("Vermelha"), QColor(220, 38, 38)}, {QStringLiteral("Verde"), QColor(22, 150, 72)}, {QStringLiteral("Azul"), QColor(37, 84, 214)}};
        const qreal lar = L / cs.size(); for (int i = 0; i < cs.size(); ++i) { p.fillRect(QRectF(i * lar, 30 * mm, lar - 2 * mm, 26 * mm), cs[i].second); f.setPointSizeF(9); f.setWeight(QFont::Normal); p.setFont(f); p.setPen(Qt::black); p.drawText(QRectF(i * lar, 57 * mm, lar, 6 * mm), Qt::AlignLeft | Qt::AlignTop, cs[i].first); }
        escreve(70, QStringLiteral("Do branco ao preto"), 11, 600, Qt::black); for (int i = 0; i < 16; ++i) { const int c = 255 - i * 17; p.fillRect(QRectF(i * L / 16, 77 * mm, L / 16 + 1, 14 * mm), QColor(c, c, c)); } p.setPen(QPen(QColor(150, 150, 150), 1)); p.setBrush(Qt::NoBrush); p.drawRect(QRectF(0, 77 * mm, L, 14 * mm));
        escreve(98, QStringLiteral("Linhas finas"), 11, 600, Qt::black); for (int i = 0; i < 6; ++i) { p.setPen(QPen(Qt::black, 1 + i)); const qreal y = (106 + i * 4) * mm; p.drawLine(QPointF(0, y), QPointF(L, y)); }
        escreve(134, QStringLiteral("Letras"), 11, 600, Qt::black); qreal y = 141; for (const qreal pt : {6., 8., 10., 12., 16.}) { escreve(y, QStringLiteral("À noite, vovô Kowalsky vê o ímã cair no pé do pinguim"), pt, 400, Qt::black); y += pt * .55 + 2; }
        escreve(y + 6, QStringLiteral("Se faltar uma cor ou aparecerem riscos brancos, a tinta está acabando ou a cabeça de impressão precisa de limpeza."), 10, 400, QColor(90, 94, 104));
    }
    QPointer<Impressoras> eu(this);
    fora([eu, id, arq] { const Http h = ligar(); const int j = cupsPrintFile2(h.get(), id.toUtf8().constData(), arq.toUtf8().constData(), "Página de teste", 0, nullptr); if (!j) qWarning("impressoras: %s", cupsLastErrorString()); QFile::remove(arq); QMetaObject::invokeMethod(qApp, [eu, id, j] { if (!eu) return; if (!j) Q_EMIT eu->aviso(id, QStringLiteral("A impressora não aceitou a página de teste")); eu->ler(); }); });
}
