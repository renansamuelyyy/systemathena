#pragma once
// Teclado na barra (desenho "Athena OS · Barra e doca", prancha 5): a sigla do layout em uso (BR, US…).
// Só aparece quando há mais de um layout. Fala com o módulo de teclado do KDE (org.kde.keyboard /Layouts):
// ele avisa quando o layout troca (Meta + Espaço, ou por aqui) e quando a lista muda (Configurações › Teclado).
#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusServiceWatcher>
#include <KConfigGroup>
#include <KSharedConfig>
#include <QObject>
#include <QVariant>

class Teclado : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QVariantList lista READ lista NOTIFY mudou)    // [{sigla, nome, atual}]
    Q_PROPERTY(QString sigla READ sigla NOTIFY mudou)
public:
    explicit Teclado(QObject *pai = nullptr) : QObject(pai)
    {
        auto bus = QDBusConnection::sessionBus();
        bus.connect(QStringLiteral("org.kde.keyboard"), QStringLiteral("/Layouts"), QStringLiteral("org.kde.KeyboardLayouts"),
                    QStringLiteral("layoutChanged"), this, SLOT(reler()));
        bus.connect(QStringLiteral("org.kde.keyboard"), QStringLiteral("/Layouts"), QStringLiteral("org.kde.KeyboardLayouts"),
                    QStringLiteral("layoutListChanged"), this, SLOT(reler()));
        // o módulo de teclado pode subir depois da barra
        auto *vigia = new QDBusServiceWatcher(QStringLiteral("org.kde.keyboard"), bus, QDBusServiceWatcher::WatchForRegistration, this);
        connect(vigia, &QDBusServiceWatcher::serviceRegistered, this, &Teclado::reler);
        reler();
    }
    QVariantList lista() const { return m_lista; }
    QString sigla() const { return m_sigla; }

    Q_INVOKABLE void escolher(int i)
    {
        QDBusMessage m = QDBusMessage::createMethodCall(QStringLiteral("org.kde.keyboard"), QStringLiteral("/Layouts"),
                                                        QStringLiteral("org.kde.KeyboardLayouts"), QStringLiteral("setLayout"));
        m << uint(i);
        QDBusConnection::sessionBus().call(m, QDBus::NoBlock);
    }

    // os mesmos nomes da página Configurações › Teclado
    static QString nomeDe(const QString &layout, const QString &variante, const QString &doKde)
    {
        static const QList<std::array<const char *, 3>> conhecidos = {
            {"br", "", "Português (Brasil, ABNT2)"}, {"br", "thinkpad", "Português (Brasil, notebook ThinkPad)"},
            {"us", "", "Inglês (EUA)"}, {"us", "intl", "Inglês (EUA, internacional)"}, {"pt", "", "Português (Portugal)"},
            {"latam", "", "Espanhol (América Latina)"}, {"es", "", "Espanhol (Espanha)"}, {"fr", "", "Francês"},
            {"de", "", "Alemão"}, {"it", "", "Italiano"}, {"gb", "", "Inglês (Reino Unido)"}};
        for (const auto &c : conhecidos)
            if (layout == QLatin1String(c[0]) && variante == QLatin1String(c[1])) return QString::fromUtf8(c[2]);
        return doKde.isEmpty() ? layout : doKde;
    }

Q_SIGNALS:
    void mudou();

private Q_SLOTS:
    void reler()
    {
        // sem segurar a barra: as duas perguntas vão juntas e a resposta chega quando chegar
        const auto chamar = [](const QString &metodo) {
            return QDBusConnection::sessionBus().asyncCall(QDBusMessage::createMethodCall(
                QStringLiteral("org.kde.keyboard"), QStringLiteral("/Layouts"), QStringLiteral("org.kde.KeyboardLayouts"), metodo), 3000);
        };
        auto *wl = new QDBusPendingCallWatcher(chamar(QStringLiteral("getLayoutsList")), this);
        auto *wa = new QDBusPendingCallWatcher(chamar(QStringLiteral("getLayout")), this);
        auto prontos = [this, wl, wa]() {
            if (!wl->isFinished() || !wa->isFinished()) return;
            wl->deleteLater(); wa->deleteLater();
            const QDBusMessage rl = wl->reply(), ra = wa->reply();
            QVariantList lista;
            QString sigla;
            if (rl.type() == QDBusMessage::ReplyMessage && !rl.arguments().isEmpty()) {
                const uint atual = ra.type() == QDBusMessage::ReplyMessage && !ra.arguments().isEmpty() ? ra.arguments().first().toUInt() : 0;
                const QDBusArgument arg = rl.arguments().first().value<QDBusArgument>();
                // a variante (ex.: "intl") não vem na resposta: está no kxkbrc, na mesma ordem
                KSharedConfig::Ptr kx = KSharedConfig::openConfig(QStringLiteral("kxkbrc"));
                kx->reparseConfiguration();
                const QStringList variantes = kx->group(QStringLiteral("Layout")).readEntry("VariantList", QString()).split(QLatin1Char(','));
                arg.beginArray();
                int i = 0;
                while (!arg.atEnd()) {
                    QString curto, variante, nome;
                    arg.beginStructure();
                    arg >> curto >> variante >> nome;
                    arg.endStructure();
                    const QString s = curto.left(2).toUpper();
                    if (variante.isEmpty()) variante = variantes.value(i).trimmed();
                    lista << QVariantMap{{QStringLiteral("sigla"), s}, {QStringLiteral("nome"), nomeDe(curto, variante, nome)},
                                         {QStringLiteral("atual"), uint(i) == atual}};
                    if (uint(i) == atual) sigla = s;
                    ++i;
                }
                arg.endArray();
            }
            if (lista != m_lista || sigla != m_sigla) {
                m_lista = lista;
                m_sigla = sigla;
                Q_EMIT mudou();
            }
        };
        connect(wl, &QDBusPendingCallWatcher::finished, this, prontos);
        connect(wa, &QDBusPendingCallWatcher::finished, this, prontos);
    }

private:
    QVariantList m_lista;
    QString m_sigla;
};
