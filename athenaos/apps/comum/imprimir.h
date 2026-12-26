#pragma once
// Imprimir um PDF (Editor, Leitor e Notas), com as impressoras do sistema (CUPS): a folha FolhaImprimir.qml mostra as opções
#include <QObject>
#include <QProcess>
#include <QSettings>
#include <QStandardPaths>
#include <QStringList>
#include <QVariantMap>

class Imprimir : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QVariantList impressoras READ impressoras NOTIFY mudou)     // [{id, nome, padrao, duplex, pb}]
    Q_PROPERTY(bool lendo READ lendo NOTIFY mudou)
public:
    using QObject::QObject;
    QVariantList impressoras() const { return m_l; }
    bool lendo() const { return m_lendo; }
    Q_INVOKABLE void ler()
    {
        if (m_lendo) return; m_lendo = true; Q_EMIT mudou(); auto *p = new QProcess(this);
        connect(p, &QProcess::errorOccurred, this, [this, p](QProcess::ProcessError e) { if (e == QProcess::FailedToStart) { p->deleteLater(); m_lendo = false; m_l.clear(); Q_EMIT mudou(); } });
        connect(p, &QProcess::finished, this, [this, p] {
            // "lpstat -e" dá os nomes; "-d", a padrão; "-l -p", a descrição de cada uma
            const QString t = QString::fromUtf8(p->readAllStandardOutput()); p->deleteLater(); m_lendo = false; m_l.clear(); const QStringList partes = t.split(QStringLiteral("\n==\n"));
            const QString padrao = partes.value(1).section(QStringLiteral(": "), 1).trimmed();
            for (const QString &n : partes.value(0).split(QLatin1Char('\n'), Qt::SkipEmptyParts)) { QString nome = n.trimmed(); const qsizetype i = partes.value(2).indexOf(QStringLiteral("printer ") + nome + QLatin1Char(' ')); if (i >= 0) if (const qsizetype d = partes.value(2).indexOf(QStringLiteral("Description: "), i); d >= 0) { const QString s = partes.value(2).mid(d + 13).section(QLatin1Char('\n'), 0, 0).trimmed(); if (!s.isEmpty()) nome = s; } m_l << QVariantMap{{QStringLiteral("id"), n.trimmed()}, {QStringLiteral("nome"), nome.replace(QLatin1Char('_'), QLatin1Char(' '))}, {QStringLiteral("padrao"), n.trimmed() == padrao}}; }
            // o que a pessoa deixou escolhido em Configurações › Impressoras: a folha já abre assim
            const QSettings s(QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + QStringLiteral("/athenarc"), QSettings::IniFormat);
            for (QVariant &v : m_l) { QVariantMap m = v.toMap(); const QStringList o = s.value(QStringLiteral("Impressoras/") + m.value(QStringLiteral("id")).toString()).toStringList(); m[QStringLiteral("duplex")] = o.value(0).trimmed() == QLatin1String("1"); m[QStringLiteral("pb")] = o.value(1).trimmed() == QLatin1String("1"); v = m; }
            Q_EMIT mudou();
        });
        auto e = QProcessEnvironment::systemEnvironment(); e.insert(QStringLiteral("LC_ALL"), QStringLiteral("C.UTF-8")); p->setProcessEnvironment(e);
        p->start(QStringLiteral("sh"), {QStringLiteral("-c"), QStringLiteral("lpstat -e 2>/dev/null; echo; echo ==; lpstat -d 2>/dev/null; echo; echo ==; lpstat -l -p 2>/dev/null")});
    }
    // o: {impressora, copias, paginas ("" ou "1-3,5"), frenteEVerso, pb, porFolha}
    Q_INVOKABLE void mandar(const QString &pdf, const QVariantMap &o, const QString &nome)
    {
        QStringList a{QStringLiteral("-d"), o.value(QStringLiteral("impressora")).toString(), QStringLiteral("-n"), QString::number(qMax(1, o.value(QStringLiteral("copias")).toInt())), QStringLiteral("-t"), nome, QStringLiteral("-o"), QStringLiteral("fit-to-page")};       // o papel é o que está escolhido na impressora
        if (const QString p = o.value(QStringLiteral("paginas")).toString().remove(QLatin1Char(' ')); !p.isEmpty()) a << QStringLiteral("-P") << p;
        a << QStringLiteral("-o") << (o.value(QStringLiteral("frenteEVerso")).toBool() ? QStringLiteral("sides=two-sided-long-edge") : QStringLiteral("sides=one-sided"));
        if (o.value(QStringLiteral("pb")).toBool()) a << QStringLiteral("-o") << QStringLiteral("print-color-mode=monochrome") << QStringLiteral("-o") << QStringLiteral("ColorModel=Gray");
        else a << QStringLiteral("-o") << QStringLiteral("print-color-mode=color");
        if (const int n = o.value(QStringLiteral("porFolha")).toInt(); n > 1) a << QStringLiteral("-o") << QStringLiteral("number-up=%1").arg(n);
        auto *p = new QProcess(this); a << QStringLiteral("--") << pdf;
        connect(p, &QProcess::finished, this, [this, p](int c) { const bool ok = c == 0; p->deleteLater(); Q_EMIT foi(ok, ok ? QStringLiteral("Mandado para a impressora") : QStringLiteral("A impressora não aceitou. Veja se ela está ligada")); });
        connect(p, &QProcess::errorOccurred, this, [this, p](QProcess::ProcessError e) { if (e == QProcess::FailedToStart) { p->deleteLater(); Q_EMIT foi(false, QStringLiteral("Falta a parte de impressão do sistema")); } });
        p->start(QStringLiteral("lp"), a);
    }
Q_SIGNALS:
    void mudou();
    void foi(bool ok, const QString &texto);
private:
    QVariantList m_l; bool m_lendo = false;
};
