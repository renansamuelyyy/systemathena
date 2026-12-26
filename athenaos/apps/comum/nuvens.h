#pragma once
// As nuvens que a pessoa ligou em Configurações › Contas online (athenarc, [Contas]): aparecem como lugares no Arquivos
#include <KConfig>
#include <KConfigGroup>
#include <QUrl>
#include <QVariantMap>

namespace Nuvens {
inline QVariantList lista()
{
    const KConfig c(QStringLiteral("athenarc"), KConfig::NoGlobals); const KConfigGroup g = c.group(QStringLiteral("Contas")); QVariantList l;
    for (const QString &id : g.groupList()) { const KConfigGroup x = g.group(id); if (x.readEntry("Tipo", QString()) == QLatin1String("nextcloud") && x.readEntry("NoArquivos", true)) l << QVariantMap{{QStringLiteral("id"), id}, {QStringLiteral("nome"), QStringLiteral("Nextcloud")}, {QStringLiteral("url"), QUrl(x.readEntry("Url", QString()))}}; }
    if (l.size() > 1) for (QVariant &v : l) { QVariantMap m = v.toMap(); m[QStringLiteral("nome")] = QStringLiteral("Nextcloud (%1)").arg(m.value(QStringLiteral("id")).toString().section(QLatin1Char('@'), 1)); v = m; }
    return l;
}
// a nuvem de uma pasta: {nome, url da raiz}; vazio se não for de nenhuma
inline QVariantMap de(const QUrl &u)
{
    if (!u.scheme().startsWith(QLatin1String("webdav"))) return {};
    for (const QVariant &v : lista()) { const QUrl r = v.toMap().value(QStringLiteral("url")).toUrl(); if (r.host() == u.host() && r.scheme() == u.scheme() && (u.path() + QLatin1Char('/')).startsWith(r.path())) return v.toMap(); }
    return {};
}
}
