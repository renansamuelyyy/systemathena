#pragma once
// Peças comuns dos apps da Athena: tema (claro/escuro e destaque, os mesmos das Configurações, com aviso de
// mudança do KDE), ícones do tema pelo nome e símbolos do desenho pintados na cor pedida.
#include <KConfigGroup>
#include <KConfigWatcher>
#include <KSharedConfig>
#include <QColor>
#include <QFont>
#include <QGuiApplication>
#include <QIcon>
#include <QImageReader>
#include <QPainter>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickImageProvider>
#include "calendario_vivo.h"
#include "memoria.h"

class Aparencia : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool escuro READ escuro NOTIFY mudou)
    Q_PROPERTY(QColor destaque READ destaque NOTIFY mudou)
public:
    explicit Aparencia(QObject *pai = nullptr) : QObject(pai)
    {
        ler();
        m_globais = KConfigWatcher::create(KSharedConfig::openConfig(QStringLiteral("kdeglobals")));
        connect(m_globais.data(), &KConfigWatcher::configChanged, this, [this] { ler(); });
        m_athena = KConfigWatcher::create(KSharedConfig::openConfig(QStringLiteral("athenarc")));
        connect(m_athena.data(), &KConfigWatcher::configChanged, this, [this] { ler(); });
    }
    bool escuro() const { return m_escuro; }
    QColor destaque() const { return m_destaque; }
Q_SIGNALS:
    void mudou();

private:
    void ler()
    {
        auto globais = KSharedConfig::openConfig(QStringLiteral("kdeglobals"));
        auto athena = KSharedConfig::openConfig(QStringLiteral("athenarc"));
        globais->reparseConfiguration();
        athena->reparseConfiguration();
        const KConfigGroup g = globais->group(QStringLiteral("General"));
        const bool escuro = g.readEntry("ColorScheme", QString()).contains(QLatin1String("Escuro"));
        const QString propria = athena->group(QStringLiteral("Aparencia")).readEntry("Destaque", QString());
        const QString a = propria.isEmpty() ? g.readEntry("AccentColor", QString()) : propria;
        QColor c;
        if (a.contains(QLatin1Char(','))) {
            const auto p = a.split(QLatin1Char(','));
            if (p.size() >= 3) c = QColor(p[0].toInt(), p[1].toInt(), p[2].toInt());
        } else if (!a.isEmpty()) c = QColor(a);
        if (!c.isValid()) c = QColor(52, 120, 246);
        if (escuro == m_escuro && c == m_destaque) return;
        m_escuro = escuro;
        m_destaque = c;
        Q_EMIT mudou();
    }
    bool m_escuro = false;
    QColor m_destaque = QColor(52, 120, 246);
    KConfigWatcher::Ptr m_globais, m_athena;
};

// ícones do tema pelo nome (image://icone/<nome>), pedidos no tamanho em que aparecem
class IconeDoTema : public QQuickImageProvider
{
public:
    IconeDoTema() : QQuickImageProvider(QQuickImageProvider::Pixmap) {}
    QPixmap requestPixmap(const QString &id, QSize *size, const QSize &pedido) override
    {
        const QSize alvo = pedido.isValid() && !pedido.isEmpty() ? pedido : QSize(128, 128);
        if (CalendarioVivo::ehCalendario(id)) {        // o Calendário mostra o dia de hoje em todo lugar
            const QPixmap c = CalendarioVivo::icone(alvo);
            if (!c.isNull()) { if (size) *size = c.size(); return c; }
        }
        QIcon i = QIcon::fromTheme(id);
        if (i.isNull() && id.startsWith(QLatin1Char('/'))) i = QIcon(id);
        if (i.isNull()) i = QIcon::fromTheme(QStringLiteral("application-x-executable"));
        QPixmap p = i.pixmap(alvo, 1.0);
        if (p.size() != alvo) p = p.scaled(alvo, Qt::KeepAspectRatio, Qt::SmoothTransformation);
        if (size) *size = p.size();
        return p;
    }
};

// símbolos do desenho já pintados na cor pedida (image://simbolo/<nome>/<rrggbb ou aarrggbb>)
class SimboloPintado : public QQuickImageProvider
{
public:
    explicit SimboloPintado(const QString &modulo) : QQuickImageProvider(QQuickImageProvider::Image), m_modulo(modulo) {}
    QImage requestImage(const QString &id, QSize *size, const QSize &pedido) override
    {
        const QString nome = id.section(QLatin1Char('/'), 0, 0);
        const QColor cor = QColor::fromString(QLatin1Char('#') + id.section(QLatin1Char('/'), 1, 1));
        const QSize alvo = pedido.isValid() && !pedido.isEmpty() ? pedido : QSize(32, 32);
        QImageReader leitor(QStringLiteral(":/qt/qml/%1/icones/%2.svg").arg(m_modulo, nome));
        leitor.setScaledSize(alvo);
        QImage img = leitor.read().convertToFormat(QImage::Format_ARGB32_Premultiplied);
        if (img.isNull()) { img = QImage(alvo, QImage::Format_ARGB32_Premultiplied); img.fill(Qt::transparent); }
        QPainter p(&img);
        p.setCompositionMode(QPainter::CompositionMode_SourceIn);
        p.fillRect(img.rect(), cor.isValid() ? cor : QColor(Qt::black));
        p.end();
        if (size) *size = img.size();
        return img;
    }

private:
    QString m_modulo;   // "Athena/Mensagens"
};

// o que todo app faz ao abrir: fonte do desenho, provedores de imagem, tema
inline void prepararApp(QGuiApplication &app, QQmlApplicationEngine &engine, const QString &modulo, Aparencia *aparencia,
                        const QString &id, const QString &nome)
{
    app.setApplicationName(id);
    app.setApplicationDisplayName(nome);
    app.setDesktopFileName(id);
    app.setOrganizationName(QStringLiteral("Athena OS"));
    QFont f(QStringLiteral("Inter"));
    f.setPixelSize(13);
    app.setFont(f);
    engine.addImageProvider(QStringLiteral("icone"), new IconeDoTema);
    engine.addImageProvider(QStringLiteral("simbolo"), new SimboloPintado(QString(modulo).replace(QLatin1Char('.'), QLatin1Char('/'))));
    engine.rootContext()->setContextProperty(QStringLiteral("Aparencia"), aparencia);
    aliviarMemoria(app);
}
