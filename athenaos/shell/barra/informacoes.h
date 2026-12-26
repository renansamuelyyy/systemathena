#pragma once
// "Propriedades" de um ícone da área de trabalho: quem abre é o Plasma, com a janela do KDE. Ela é trocada pela janela Informações
// do Arquivos antes de aparecer na tela.
#include <KPropertiesDialog>
#include <QApplication>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QEvent>

class TrocaPropriedades : public QObject
{
public:
    explicit TrocaPropriedades(QObject *pai) : QObject(pai) { qApp->installEventFilter(this); }
    bool eventFilter(QObject *o, QEvent *e) override
    {
        if (e->type() != QEvent::Polish || !o->isWidgetType()) return false;
        auto *d = qobject_cast<KPropertiesDialog *>(o);
        if (!d || d->testAttribute(Qt::WA_DontShowOnScreen)) return false;
        QStringList uris;
        for (const KFileItem &i : d->items()) { bool local = false; const QUrl u = i.mostLocalUrl(&local); uris << (local ? u : i.url()).toString(QUrl::FullyEncoded); }
        if (uris.isEmpty()) return false;
        d->setAttribute(Qt::WA_DontShowOnScreen);
        d->deleteLater();
        auto m = QDBusMessage::createMethodCall(QStringLiteral("org.freedesktop.FileManager1"), QStringLiteral("/org/freedesktop/FileManager1"), QStringLiteral("org.freedesktop.FileManager1"), QStringLiteral("ShowItemProperties"));
        m << uris << QString();
        QDBusConnection::sessionBus().asyncCall(m);
        return false;
    }
};
