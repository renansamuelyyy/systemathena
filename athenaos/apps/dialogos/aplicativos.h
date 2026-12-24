#pragma once
// "Abrir com": os apps que abrem um tipo de arquivo, todos os outros (busca) e a escolha de usar sempre o mesmo.
#include "nomes.h"
#include <KApplicationTrader>
#include <KConfig>
#include <KConfigGroup>
#include <QMimeDatabase>
#include <QObject>
#include <QProcess>
#include <QStandardPaths>
#include <QUrl>

class Aplicativos : public QObject
{
    Q_OBJECT
public:
    using QObject::QObject;
    // os que o pedido trouxe primeiro, depois os do tipo (o preferido na frente)
    Q_INVOKABLE QVariantList para(const QString &mime, const QStringList &pedidos) const
    {
        QVariantList r; QSet<QString> vistos;
        const auto por = [&](const KService::Ptr &s) { if (!s || s->noDisplay() || vistos.contains(s->desktopEntryName())) return; vistos.insert(s->desktopEntryName()); r.append(Nomes::mapa(s)); };
        if (!mime.isEmpty()) { por(KApplicationTrader::preferredService(mime)); for (const KService::Ptr &s : KApplicationTrader::queryByMimeType(mime)) por(s); }
        for (const QString &p : pedidos) por(Nomes::servico(p));
        return r;
    }
    Q_INVOKABLE QVariantList todos() const
    {
        QVariantList r; QSet<QString> vistos;
        KService::List l = KApplicationTrader::query([](const KService::Ptr &s) { return !s->noDisplay() && s->isApplication() && s->showInCurrentDesktop(); });
        std::sort(l.begin(), l.end(), [](const KService::Ptr &a, const KService::Ptr &b) { return QString::localeAwareCompare(a->name(), b->name()) < 0; });
        for (const KService::Ptr &s : std::as_const(l)) if (!vistos.contains(s->desktopEntryName())) { vistos.insert(s->desktopEntryName()); r.append(Nomes::mapa(s)); }
        return r;
    }
    Q_INVOKABLE QString nomeDoTipo(const QString &mime) const
    {
        if (mime == QLatin1String("application/pdf")) return QStringLiteral("PDF");
        if (mime == QLatin1String("inode/directory")) return QStringLiteral("pastas");
        if (mime.startsWith(QLatin1String("x-scheme-handler/http"))) return QStringLiteral("links da internet");
        if (mime.startsWith(QLatin1String("x-scheme-handler/"))) return QStringLiteral("links %1:").arg(mime.section(QLatin1Char('/'), 1));
        const QMimeType m = QMimeDatabase().mimeTypeForName(mime);
        const QString s = m.preferredSuffix();
        return s.isEmpty() ? (m.comment().isEmpty() ? mime : m.comment()) : QStringLiteral("arquivos .%1").arg(s);
    }
    // a pessoa já escolheu um app para este tipo?
    Q_INVOKABLE bool jaEscolhido(const QString &mime) const { return KConfig(QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + QStringLiteral("/mimeapps.list"), KConfig::SimpleConfig).group(QStringLiteral("Default Applications")).hasKey(mime); }
    Q_INVOKABLE void usarSempre(const QString &mime, const QString &id) const { if (const KService::Ptr s = Nomes::servico(id)) KApplicationTrader::setPreferredService(mime, s); }
    Q_INVOKABLE void acharNaLoja(const QString &mime) const { QProcess::startDetached(QStringLiteral("plasma-discover"), mime.isEmpty() ? QStringList() : QStringList{QStringLiteral("--mime"), mime}); }
    Q_INVOKABLE QVariantMap app(const QString &id) const { return Nomes::mapa(Nomes::servico(id)); }
};
