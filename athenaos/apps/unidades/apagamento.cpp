#include "apagamento.h"
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDateTime>
#include <QDesktopServices>
#include <QDir>
#include <QFont>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLocale>
#include <QPainter>
#include <QPdfWriter>
#include <QStandardPaths>
#include <QUrl>

namespace
{
const QString SERVICO = QStringLiteral("org.athena.Apagamento"), CAMINHO = QStringLiteral("/org/athena/Apagamento"),
              INTERFACE = QStringLiteral("org.athena.Apagamento1");
QDBusMessage chamada(const QString &metodo, const QVariantList &args)
{
    QDBusMessage m = QDBusMessage::createMethodCall(SERVICO, CAMINHO, INTERFACE, metodo);
    m.setArguments(args);
    m.setInteractiveAuthorizationAllowed(true);
    return m;
}
QString tamanho(double b)
{
    const char *u[] = {"B", "KB", "MB", "GB", "TB"};
    int i = 0;
    while (b >= 1000 && i < 4) { b /= 1000; ++i; }
    return QLocale(QLocale::Portuguese, QLocale::Brazil).toString(b, 'f', b < 10 && i > 0 ? 1 : 0) + QLatin1Char(' ') + QLatin1String(u[i]);
}
}

Apagamento::Apagamento(QObject *pai) : QObject(pai)
{
    auto bus = QDBusConnection::systemBus();
    bus.connect(SERVICO, CAMINHO, INTERFACE, QStringLiteral("Progresso"), this, SLOT(sinalProgresso(QString, QString, int)));
    bus.connect(SERVICO, CAMINHO, INTERFACE, QStringLiteral("Terminou"), this, SLOT(sinalTerminou(QString, bool, QString)));
}

QVariantMap Apagamento::capacidades(const QString &dispositivo)
{
    const QDBusMessage r = QDBusConnection::systemBus().call(chamada(QStringLiteral("Capacidades"), {dispositivo}), QDBus::Block, 30000);
    if (r.type() != QDBusMessage::ReplyMessage || r.arguments().isEmpty()) return {{QStringLiteral("erro"), r.errorMessage()}};
    return QJsonDocument::fromJson(r.arguments().first().toString().toUtf8()).object().toVariantMap();
}

void Apagamento::comecar(const QString &dispositivo, const QString &metodo, bool conferir, bool relatorio, const QString &senha)
{
    m_dispositivo = dispositivo;
    m_pdf = relatorio;
    auto *w = new QDBusPendingCallWatcher(QDBusConnection::systemBus().asyncCall(chamada(QStringLiteral("Comecar"), {dispositivo, metodo, conferir, senha}), 60000), this);
    connect(w, &QDBusPendingCallWatcher::finished, this, [this, w] {
        w->deleteLater();
        const QDBusPendingReply<QString> r = *w;
        const QString resp = r.isError() ? QStringLiteral("erro: ") + r.error().message() : r.value();
        if (resp.isEmpty()) { m_trabalhando = true; Q_EMIT trabalhandoMudou(); }
        Q_EMIT comecou(resp);
    });
}

void Apagamento::sinalProgresso(const QString &dispositivo, const QString &etapa, int porcento)
{
    if (dispositivo == m_dispositivo) Q_EMIT progresso(etapa, porcento);
}

void Apagamento::sinalTerminou(const QString &dispositivo, bool ok, const QString &relatorio)
{
    if (dispositivo != m_dispositivo) return;
    QVariantMap r = QJsonDocument::fromJson(relatorio.toUtf8()).object().toVariantMap();
    if (m_pdf) r.insert(QStringLiteral("pdf"), gerarPdf(r));
    m_trabalhando = false;
    Q_EMIT trabalhandoMudou();
    Q_EMIT terminou(ok, r);
}

void Apagamento::abrirRelatorio(const QString &arquivo)
{
    if (!arquivo.isEmpty()) QDesktopServices::openUrl(QUrl::fromLocalFile(arquivo));
}

// relatório de apagamento (campos que o NIST SP 800-88 pede no registro de sanitização)
QString Apagamento::gerarPdf(const QVariantMap &r) const
{
    const QString pasta = QStandardPaths::writableLocation(QStandardPaths::DocumentsLocation) + QStringLiteral("/Relatórios de apagamento");
    QDir().mkpath(pasta);
    const QDateTime fim = QDateTime::fromString(r.value(QStringLiteral("fim")).toString(), Qt::ISODate);
    QString modelo = r.value(QStringLiteral("modelo")).toString();
    if (modelo.isEmpty()) modelo = r.value(QStringLiteral("dispositivo")).toString().section(QLatin1Char('/'), -1);
    modelo.replace(QLatin1Char('/'), QLatin1Char('-'));
    const QString arquivo = pasta + QLatin1Char('/') + fim.toString(QStringLiteral("yyyy-MM-dd HH-mm")) + QStringLiteral(" ") + modelo + QStringLiteral(".pdf");
    QPdfWriter pdf(arquivo);
    pdf.setPageSize(QPageSize(QPageSize::A4));
    pdf.setResolution(150);
    pdf.setTitle(QStringLiteral("Relatório de apagamento"));
    pdf.setCreator(QStringLiteral("Athena OS · Unidades"));
    QPainter p(&pdf);
    const int m = 110, w = pdf.width() - 2 * m;
    int y = m;
    QFont titulo(QStringLiteral("Inter"), 20, QFont::Bold), rotulo(QStringLiteral("Inter"), 10, QFont::DemiBold), texto(QStringLiteral("Inter"), 10);
    p.setFont(titulo);
    p.setPen(QColor(0x1C, 0x1F, 0x26));
    p.drawText(QRect(m, y, w, 60), Qt::AlignLeft | Qt::AlignVCenter, QStringLiteral("Relatório de apagamento"));
    y += 70;
    const bool ok = r.value(QStringLiteral("resultado")).toString() == QLatin1String("apagado");
    p.setFont(texto);
    p.setPen(ok ? QColor(0x24, 0x8A, 0x3D) : QColor(0xD7, 0x00, 0x15));
    p.drawText(QRect(m, y, w, 40), Qt::AlignLeft, ok ? QStringLiteral("Resultado: apagado e conferido") : QStringLiteral("Resultado: FALHOU — ") + r.value(QStringLiteral("erro")).toString());
    y += 60;
    const QLocale br(QLocale::Portuguese, QLocale::Brazil);
    const qint64 s = qint64(r.value(QStringLiteral("segundos")).toDouble());
    const QList<QPair<QString, QString>> linhas{
        {QStringLiteral("Padrão"), r.value(QStringLiteral("padrao")).toString()},
        {QStringLiteral("Disco"), r.value(QStringLiteral("modelo")).toString()},
        {QStringLiteral("Número de série"), r.value(QStringLiteral("serie")).toString()},
        {QStringLiteral("Tamanho"), tamanho(r.value(QStringLiteral("tamanho")).toDouble())},
        {QStringLiteral("Tipo"), r.value(QStringLiteral("tipo")).toString()},
        {QStringLiteral("Categoria (NIST)"), r.value(QStringLiteral("categoria")).toString()},
        {QStringLiteral("Método"), r.value(QStringLiteral("nomeMetodo")).toString()},
        {QStringLiteral("Ferramenta"), r.value(QStringLiteral("ferramenta")).toString()},
        {QStringLiteral("Começo"), br.toString(QDateTime::fromString(r.value(QStringLiteral("inicio")).toString(), Qt::ISODate), QStringLiteral("dd/MM/yyyy HH:mm:ss"))},
        {QStringLiteral("Fim"), br.toString(fim, QStringLiteral("dd/MM/yyyy HH:mm:ss"))},
        {QStringLiteral("Duração"), QStringLiteral("%1 min %2 s").arg(s / 60).arg(s % 60)},
        {QStringLiteral("Conferência"), r.value(QStringLiteral("conferido")).toBool()
             ? QStringLiteral("%1 de %2 pedaços de 4 KiB espalhados pelo disco: %3").arg(r.value(QStringLiteral("amostrasCertas")).toInt()).arg(r.value(QStringLiteral("amostras")).toInt()).arg(r.value(QStringLiteral("esperado")).toString())
             : QStringLiteral("não pedida")},
        {QStringLiteral("Feito por"), r.value(QStringLiteral("operador")).toString() + QStringLiteral(" · ") + r.value(QStringLiteral("computador")).toString()}};
    for (const auto &l : linhas) {
        p.setFont(rotulo);
        p.setPen(QColor(0x6B, 0x6E, 0x76));
        p.drawText(QRect(m, y, 330, 40), Qt::AlignLeft | Qt::AlignTop, l.first);
        p.setFont(texto);
        p.setPen(QColor(0x1C, 0x1F, 0x26));
        const QRect caixa = p.boundingRect(QRect(m + 340, y, w - 340, 400), Qt::AlignLeft | Qt::TextWordWrap, l.second);
        p.drawText(caixa, Qt::AlignLeft | Qt::TextWordWrap, l.second);
        y += qMax(48, caixa.height() + 18);
    }
    y += 30;
    p.setPen(QColor(0x9A, 0x9C, 0xA2));
    p.drawText(QRect(m, y, w, 200), Qt::AlignLeft | Qt::TextWordWrap,
               QStringLiteral("Gerado pela Athena OS. Purgar: técnica que protege até contra recuperação em laboratório. Limpar: protege contra "
                              "programas de recuperação. Sanitize/Secure Erase são comandos do próprio disco."));
    p.end();
    return arquivo;
}
